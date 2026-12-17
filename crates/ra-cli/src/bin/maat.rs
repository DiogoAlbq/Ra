use std::fs;
use std::io::{self, Write};
fn timestamped(path: &str) -> String {
    let now = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .unwrap_or_default()
        .as_secs();
    format!("{path}.bak.{now}")
}
fn main() {
    match (std::env::args().nth(1).as_deref(), std::env::args().nth(2)) {
        (Some("diff"), Some(left)) => {
            let right = std::env::args().nth(3).unwrap_or_default();
            if right.is_empty() {
                eprintln!("Usage: maat diff <left> <right>");
                std::process::exit(2);
            }
            let parse = |path: &str| -> std::collections::BTreeMap<String, String> {
                fs::read_to_string(path)
                    .unwrap_or_default()
                    .lines()
                    .filter_map(ra_core::parse_config_line)
                    .collect()
            };
            let a = parse(&left);
            let b = parse(&right);
            let keys: std::collections::BTreeSet<_> = a.keys().chain(b.keys()).collect();
            for key in keys {
                if a.get(key) != b.get(key) {
                    println!("{}: {:?} -> {:?}", key, a.get(key), b.get(key));
                }
            }
        }
        (Some("validate"), Some(path)) => {
            let text = fs::read_to_string(path).unwrap_or_default();
            let mut errors = 0;
            for (n, line) in text.lines().enumerate() {
                if !line.trim().is_empty()
                    && !line.trim_start().starts_with('#')
                    && ra_core::parse_config_line(line).is_none()
                {
                    eprintln!("invalid config line {}", n + 1);
                    errors += 1;
                }
            }
            if errors > 0 {
                std::process::exit(1);
            }
            println!("valid");
        }
        (Some("backup"), Some(path)) => {
            let backup = timestamped(&path);
            fs::copy(&path, &backup).expect("backup failed");
            println!("backup={backup}");
        }
        (Some("restore"), Some(path)) => {
            let parent = std::path::Path::new(&path)
                .parent()
                .unwrap_or_else(|| std::path::Path::new("."));
            let prefix = format!(
                "{}.bak.",
                std::path::Path::new(&path)
                    .file_name()
                    .and_then(|n| n.to_str())
                    .unwrap_or("config")
            );
            let backup = std::fs::read_dir(parent)
                .ok()
                .into_iter()
                .flatten()
                .flatten()
                .filter_map(|e| e.file_name().into_string().ok())
                .filter(|n| n.starts_with(&prefix))
                .max()
                .map(|n| parent.join(n))
                .unwrap_or_else(|| std::path::PathBuf::from(format!("{path}.bak")));
            print!("Restore {path} from {}? [y/N] ", backup.display());
            io::stdout().flush().ok();
            let mut answer = String::new();
            io::stdin().read_line(&mut answer).ok();
            if answer.trim().eq_ignore_ascii_case("y") {
                fs::copy(backup, path).expect("restore failed");
                println!("restored");
            } else {
                println!("cancelled");
            }
        }
        (Some("reset"), Some(path)) => {
            print!("Reset {path}? [y/N] ");
            io::stdout().flush().ok();
            let mut answer = String::new();
            io::stdin().read_line(&mut answer).ok();
            if answer.trim().eq_ignore_ascii_case("y") {
                fs::write(path, "RA_DEFAULT_PROFILES=\"auto\"\n").expect("reset failed");
                println!("reset");
            } else {
                println!("cancelled");
            }
        }
        _ => {
            eprintln!("Usage: maat validate|diff|backup|restore|reset <config> [other]");
            std::process::exit(2);
        }
    }
}
