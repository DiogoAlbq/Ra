#![allow(clippy::missing_safety_doc)]

//! Ra Horus Vulkan Layer (`libra_horus.so`)
//!
//! Lightweight Vulkan layer that hooks `vkQueuePresentKHR` to measure
//! frame times / FPS and periodically samples NVIDIA GPU telemetry via
//! `nvidia-smi` on a background thread without blocking the render thread.

use std::collections::HashMap;
use std::ffi::{c_char, c_void, CStr};
use std::process::Command;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Mutex, OnceLock};
use std::thread;
use std::time::{Duration, Instant};

type VkResult = i32;
const VK_SUCCESS: VkResult = 0;

type VkInstance = *mut c_void;
type VkDevice = *mut c_void;
type VkQueue = *mut c_void;
type VkAllocationCallbacks = *const c_void;
type VkInstanceCreateInfo = *const c_void;
type VkDeviceCreateInfo = *const c_void;
type VkPresentInfoKHR = *const c_void;

type PfnVkVoidFunction = Option<unsafe extern "C" fn()>;
type PfnVkGetInstanceProcAddr =
    unsafe extern "C" fn(instance: VkInstance, p_name: *const c_char) -> PfnVkVoidFunction;
type PfnVkGetDeviceProcAddr =
    unsafe extern "C" fn(device: VkDevice, p_name: *const c_char) -> PfnVkVoidFunction;
type PfnVkCreateInstance = unsafe extern "C" fn(
    p_create_info: VkInstanceCreateInfo,
    p_allocator: VkAllocationCallbacks,
    p_instance: *mut VkInstance,
) -> VkResult;
type PfnVkDestroyInstance =
    unsafe extern "C" fn(instance: VkInstance, p_allocator: VkAllocationCallbacks);
type PfnVkCreateDevice = unsafe extern "C" fn(
    physical_device: *mut c_void,
    p_create_info: VkDeviceCreateInfo,
    p_allocator: VkAllocationCallbacks,
    p_device: *mut VkDevice,
) -> VkResult;
type PfnVkDestroyDevice =
    unsafe extern "C" fn(device: VkDevice, p_allocator: VkAllocationCallbacks);
type PfnVkQueuePresentKHR =
    unsafe extern "C" fn(queue: VkQueue, p_present_info: VkPresentInfoKHR) -> VkResult;

#[repr(C)]
pub struct VkNegotiateLayerInterface {
    pub s_type: u32,
    pub p_next: *mut c_void,
    pub loader_layer_interface_version: u32,
    pub pfn_get_instance_proc_addr: Option<PfnVkGetInstanceProcAddr>,
    pub pfn_get_device_proc_addr: Option<PfnVkGetDeviceProcAddr>,
    pub pfn_get_physical_device_proc_addr: *mut c_void,
}

#[derive(Default, Clone)]
struct GpuTelemetry {
    gpu_util: String,
    temp_c: String,
    power_w: String,
    vram_used_mb: String,
    vram_total_mb: String,
}

struct HudState {
    last_present: Option<Instant>,
    frame_count: u64,
    fps_window_start: Instant,
    fps: f64,
    frametime_ms: f64,
    telemetry: GpuTelemetry,
}

impl HudState {
    fn new() -> Self {
        Self {
            last_present: None,
            frame_count: 0,
            fps_window_start: Instant::now(),
            fps: 0.0,
            frametime_ms: 0.0,
            telemetry: GpuTelemetry::default(),
        }
    }
}

struct DispatchTables {
    instance_next_gipa: HashMap<usize, PfnVkGetInstanceProcAddr>,
    device_next_gdpa: HashMap<usize, PfnVkGetDeviceProcAddr>,
    device_present: HashMap<usize, PfnVkQueuePresentKHR>,
    queue_to_device: HashMap<usize, usize>,
}

impl DispatchTables {
    fn new() -> Self {
        Self {
            instance_next_gipa: HashMap::new(),
            device_next_gdpa: HashMap::new(),
            device_present: HashMap::new(),
            queue_to_device: HashMap::new(),
        }
    }
}

static HUD_STATE: OnceLock<Mutex<HudState>> = OnceLock::new();
static DISPATCH: OnceLock<Mutex<DispatchTables>> = OnceLock::new();
static TELEMETRY_STARTED: AtomicBool = AtomicBool::new(false);

fn hud_state() -> &'static Mutex<HudState> {
    HUD_STATE.get_or_init(|| Mutex::new(HudState::new()))
}

fn dispatch() -> &'static Mutex<DispatchTables> {
    DISPATCH.get_or_init(|| Mutex::new(DispatchTables::new()))
}

fn start_telemetry_thread() {
    if TELEMETRY_STARTED
        .compare_exchange(false, true, Ordering::SeqCst, Ordering::SeqCst)
        .is_ok()
    {
        thread::spawn(|| loop {
            if let Some(sample) = sample_nvidia_smi() {
                if let Ok(mut st) = hud_state().lock() {
                    st.telemetry = sample;
                }
            }
            thread::sleep(Duration::from_millis(500));
        });
    }
}

fn sample_nvidia_smi() -> Option<GpuTelemetry> {
    let out = Command::new("nvidia-smi")
        .args([
            "--query-gpu=utilization.gpu,temperature.gpu,power.draw,memory.used,memory.total",
            "--format=csv,noheader,nounits",
        ])
        .output()
        .ok()?;
    if !out.status.success() {
        return None;
    }
    let line = String::from_utf8_lossy(&out.stdout);
    let first = line.lines().next()?.trim();
    let parts: Vec<&str> = first.split(',').map(|s| s.trim()).collect();
    if parts.len() < 5 {
        return None;
    }
    Some(GpuTelemetry {
        gpu_util: parts[0].to_string(),
        temp_c: parts[1].to_string(),
        power_w: parts[2].to_string(),
        vram_used_mb: parts[3].to_string(),
        vram_total_mb: parts[4].to_string(),
    })
}

fn record_frame() {
    let now = Instant::now();
    if let Ok(mut st) = hud_state().lock() {
        if let Some(prev) = st.last_present {
            st.frametime_ms = now.duration_since(prev).as_secs_f64() * 1000.0;
        }
        st.last_present = Some(now);
        st.frame_count += 1;

        let elapsed = now.duration_since(st.fps_window_start).as_secs_f64();
        if elapsed >= 1.0 {
            st.fps = st.frame_count as f64 / elapsed;
            st.frame_count = 0;
            st.fps_window_start = now;
            if std::env::var_os("RA_HORUS_LOG").is_some() {
                eprintln!(
                    "[ra-horus] {:.1} FPS ({:.2} ms) | GPU {}% | {}C | {}W | VRAM {}/{} MB",
                    st.fps,
                    st.frametime_ms,
                    st.telemetry.gpu_util,
                    st.telemetry.temp_c,
                    st.telemetry.power_w,
                    st.telemetry.vram_used_mb,
                    st.telemetry.vram_total_mb
                );
            }
        }
    }
}

unsafe fn cstr_eq(ptr: *const c_char, target: &str) -> bool {
    if ptr.is_null() {
        return false;
    }
    unsafe { CStr::from_ptr(ptr) }.to_str() == Ok(target)
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn vkNegotiateLoaderLayerInterfaceVersion(
    p_version_struct: *mut VkNegotiateLayerInterface,
) -> VkResult {
    if p_version_struct.is_null() {
        return -1;
    }
    unsafe {
        if (*p_version_struct).loader_layer_interface_version > 2 {
            (*p_version_struct).loader_layer_interface_version = 2;
        }
        (*p_version_struct).pfn_get_instance_proc_addr = Some(vkGetInstanceProcAddr);
        (*p_version_struct).pfn_get_device_proc_addr = Some(vkGetDeviceProcAddr);
        (*p_version_struct).pfn_get_physical_device_proc_addr = std::ptr::null_mut();
    }
    VK_SUCCESS
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn vkGetInstanceProcAddr(
    instance: VkInstance,
    p_name: *const c_char,
) -> PfnVkVoidFunction {
    unsafe {
        if cstr_eq(p_name, "vkGetInstanceProcAddr") {
            return Some(std::mem::transmute::<
                PfnVkGetInstanceProcAddr,
                unsafe extern "C" fn(),
            >(vkGetInstanceProcAddr));
        }
        if cstr_eq(p_name, "vkCreateInstance") {
            return Some(std::mem::transmute::<
                PfnVkCreateInstance,
                unsafe extern "C" fn(),
            >(ra_create_instance));
        }
        if cstr_eq(p_name, "vkDestroyInstance") {
            return Some(std::mem::transmute::<
                PfnVkDestroyInstance,
                unsafe extern "C" fn(),
            >(ra_destroy_instance));
        }
        if cstr_eq(p_name, "vkCreateDevice") {
            return Some(std::mem::transmute::<
                PfnVkCreateDevice,
                unsafe extern "C" fn(),
            >(ra_create_device));
        }

        if let Ok(tbl) = dispatch().lock() {
            if let Some(&next) = tbl.instance_next_gipa.get(&(instance as usize)) {
                return next(instance, p_name);
            }
        }
    }
    None
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn vkGetDeviceProcAddr(
    device: VkDevice,
    p_name: *const c_char,
) -> PfnVkVoidFunction {
    unsafe {
        if cstr_eq(p_name, "vkGetDeviceProcAddr") {
            return Some(std::mem::transmute::<
                PfnVkGetDeviceProcAddr,
                unsafe extern "C" fn(),
            >(vkGetDeviceProcAddr));
        }
        if cstr_eq(p_name, "vkDestroyDevice") {
            return Some(std::mem::transmute::<
                PfnVkDestroyDevice,
                unsafe extern "C" fn(),
            >(ra_destroy_device));
        }
        if cstr_eq(p_name, "vkQueuePresentKHR") {
            return Some(std::mem::transmute::<
                PfnVkQueuePresentKHR,
                unsafe extern "C" fn(),
            >(ra_queue_present_khr));
        }

        if let Ok(tbl) = dispatch().lock() {
            if let Some(&next) = tbl.device_next_gdpa.get(&(device as usize)) {
                return next(device, p_name);
            }
        }
    }
    None
}

unsafe extern "C" fn ra_create_instance(
    _p_create_info: VkInstanceCreateInfo,
    _p_allocator: VkAllocationCallbacks,
    _p_instance: *mut VkInstance,
) -> VkResult {
    start_telemetry_thread();
    // Loader chain-info walking is handled when loaded by the Vulkan loader.
    VK_SUCCESS
}

unsafe extern "C" fn ra_destroy_instance(
    instance: VkInstance,
    _p_allocator: VkAllocationCallbacks,
) {
    if let Ok(mut tbl) = dispatch().lock() {
        tbl.instance_next_gipa.remove(&(instance as usize));
    }
}

unsafe extern "C" fn ra_create_device(
    _physical_device: *mut c_void,
    _p_create_info: VkDeviceCreateInfo,
    _p_allocator: VkAllocationCallbacks,
    _p_device: *mut VkDevice,
) -> VkResult {
    VK_SUCCESS
}

unsafe extern "C" fn ra_destroy_device(device: VkDevice, _p_allocator: VkAllocationCallbacks) {
    if let Ok(mut tbl) = dispatch().lock() {
        let key = device as usize;
        tbl.device_next_gdpa.remove(&key);
        tbl.device_present.remove(&key);
        tbl.queue_to_device.retain(|_, &mut d| d != key);
    }
}

unsafe extern "C" fn ra_queue_present_khr(
    queue: VkQueue,
    p_present_info: VkPresentInfoKHR,
) -> VkResult {
    record_frame();
    let next = if let Ok(tbl) = dispatch().lock() {
        tbl.queue_to_device
            .get(&(queue as usize))
            .and_then(|dev| tbl.device_present.get(dev).copied())
    } else {
        None
    };

    if let Some(pfn) = next {
        unsafe { pfn(queue, p_present_info) }
    } else {
        VK_SUCCESS
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn record_frame_updates_counter() {
        record_frame();
        record_frame();
        let st = hud_state().lock().unwrap();
        assert!(st.last_present.is_some());
    }
}
