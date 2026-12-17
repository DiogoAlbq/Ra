# Benchmark Protocol

> **Note:** No benchmark runs have been executed yet. This document defines a reproducible methodology for comparing Steam launches with and without Helios; no performance gains are claimed without measured data.

## Configurations to Compare

All four profiles exist in `bin/helios`:

1. **Baseline (no Helios):** Standard Steam launch with no extra wrapper or custom environment variables.
2. **Helios `auto`:** `helios --auto -- %command%` (on RTX GPUs: `dlss,rt,perf`; on GTX: `perf`).
3. **Helios `full`:** `helios --full -- %command%` (`dlss,rt,perf,fsync`).
4. **Helios `ultra`:** `helios --ultra -- %command%` (GPU-tiered full feature set).

## Controlled Variables

To keep comparisons fair, record and lock all of the following across every run:

- **Hardware:** CPU, RAM, GPU model (and VRAM), storage type (NVMe/SSD).
- **Software:** Linux distribution, kernel version (`uname -r`), NVIDIA driver version (`nvidia-smi`), desktop/compositor (X11 vs Wayland, VRR/G-Sync state), Proton version (e.g., Proton 9.0 / GE-Proton).
- **Game:** Exact Steam AppID, in-game graphics preset, resolution, upscaling mode (DLSS/FSR/native), ray tracing toggle, VSync off.
- **Thermal / Power:** Fixed power profile (e.g., `performance` governor), warm-up pass before recording to avoid cold shader-cache bias.

## Measurement Procedure

1. Clear or pre-warm shader caches consistently before each condition (document whether cold or warm cache is being tested).
2. Run MangoHud logging (`MANGOHUD=1 MANGOHUD_CONFIG=output_folder=...,log_duration=60`) over a fixed, repeatable in-game benchmark or camera path.
3. Repeat each condition at least 3 times and report median + 1% low / 0.1% low frametimes, not just average FPS.
4. Inspect `helios --verbose --dry-run -- %command%` before each run to verify the exact environment variables injected.
