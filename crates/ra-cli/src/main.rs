use ra_bench::{compare, parse_csv};
use ra_core::expand;
use ra_diag::{command_check, environment_check};
use ra_session::SessionEvent;
use ra_telemetry::{NvidiaSmiProvider, Provider};

fn main() {
    let mut args = std::env::args().skip(1);
    match args.next().as_deref() {
        Some("version") | Some("--version") => println!("ra v1.0.0 (rust)"),
        Some("profiles") => {
            let profile = args.next().unwrap_or_else(|| "auto".into());
            let gpu = args.next().unwrap_or_else(|| "none".into());
            println!("{}", expand(&profile, &gpu).names.join(","));
        }
        Some("telemetry") => {
            let sample = NvidiaSmiProvider.sample();
            println!("{sample:?}");
        }
        Some("diag") => {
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
        Some("session") => {
            let mode = args.next().unwrap_or_else(|| "print".into());
            let event = args.next().unwrap_or_else(|| "start".into());
            let now = std::time::SystemTime::now()
                .duration_since(std::time::UNIX_EPOCH)
                .unwrap_or_default()
                .as_millis();
            let record = SessionEvent {
                event,
                timestamp_unix_ms: now,
            };
            if mode == "log" {
                let path = args.next().unwrap_or_else(|| "ra-session.jsonl".into());
                record
                    .append_jsonl(path)
                    .expect("unable to append session log");
            } else {
                println!("{}", record.to_json());
            }
        }
        Some("bench") => match (args.next().as_deref(), args.next(), args.next()) {
            (Some("compare"), Some(first), Some(second)) => {
                if first.is_empty() {
                    eprintln!("Usage: ra-rust bench compare <baseline.csv> <candidate.csv>");
                    std::process::exit(2);
                }
                let a = std::fs::read_to_string(first).unwrap_or_default();
                let b = std::fs::read_to_string(second).unwrap_or_default();
                let (a_fps, b_fps) = compare(&parse_csv(&a), &parse_csv(&b));
                println!("baseline_median_fps={a_fps:?} candidate_median_fps={b_fps:?}");
            }
            _ => eprintln!("Usage: ra-rust bench compare <baseline.csv> <candidate.csv>"),
        },
        _ => {
            eprintln!("ra-rust: use 'version' or 'profiles <list> <gpu-tier>'");
            std::process::exit(2);
        }
    }
}
