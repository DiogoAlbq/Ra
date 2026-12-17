use ra_diag::{command_check, environment_check};
fn main() {
    if std::env::args().nth(1).as_deref() == Some("--bundle") {
        let output = std::env::args()
            .nth(2)
            .unwrap_or_else(|| "ra-diagnostics.txt".into());
        let home = std::env::var("HOME").unwrap_or_else(|_| "<HOME>".into());
        let mut report = String::from("Ra diagnostics bundle\n\n");
        report.push_str(&format!(
            "nvidia-smi: {:?}\n",
            command_check("nvidia-smi", "nvidia-smi")
        ));
        report.push_str(&format!(
            "vulkan-loader: {:?}\n",
            command_check("vulkan-loader", "vulkaninfo")
        ));
        report.push_str(&format!(
            "wayland: {:?}\n",
            environment_check("wayland", "WAYLAND_DISPLAY")
        ));
        report.push_str(&format!("x11: {:?}\n", environment_check("x11", "DISPLAY")));
        report = report.replace(&home, "<HOME>");
        std::fs::write(&output, report).expect("unable to write diagnostic bundle");
        println!("written={output}");
        return;
    }
    if std::env::args().nth(1).as_deref() == Some("cache") {
        let path = std::env::args().nth(2).unwrap_or_else(|| "~/.cache".into());
        let root = if path == "~/.cache" {
            std::env::var("HOME")
                .map(|h| format!("{h}/.cache"))
                .unwrap_or(path)
        } else {
            path
        };
        let mut bytes = 0u64;
        fn walk(path: &std::path::Path, total: &mut u64) {
            if let Ok(entries) = std::fs::read_dir(path) {
                for entry in entries.flatten() {
                    let p = entry.path();
                    if let Ok(meta) = p.metadata() {
                        if meta.is_dir() {
                            walk(&p, total);
                        } else {
                            *total += meta.len();
                        }
                    }
                }
            }
        }
        walk(std::path::Path::new(&root), &mut bytes);
        println!("cache={} bytes={}", root, bytes);
        return;
    }
    for check in [
        command_check("nvidia-smi", "nvidia-smi"),
        command_check("vulkan-loader", "vulkaninfo"),
        command_check("gamescope", "gamescope"),
        command_check("mangohud", "mangohud"),
        environment_check("wayland", "WAYLAND_DISPLAY"),
        environment_check("x11", "DISPLAY"),
    ] {
        println!("{:?}: {} ({})", check.status, check.name, check.detail);
    }
}
