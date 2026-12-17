fn main() {
    let appid = match std::env::args().nth(1) {
        Some(v) if v.chars().all(|c| c.is_ascii_digit()) => v,
        _ => {
            eprintln!("Usage: hathor <appid> [steamapps-dir]");
            std::process::exit(2);
        }
    };
    let steamapps = std::env::args().nth(2).unwrap_or_else(|| {
        format!(
            "{}/.local/share/Steam/steamapps",
            std::env::var("HOME").unwrap_or_default()
        )
    });
    let manifest = std::path::Path::new(&steamapps).join(format!("appmanifest_{appid}.acf"));
    if !manifest.is_file() {
        eprintln!("AppID {appid} not found: {}", manifest.display());
        std::process::exit(1);
    }
    println!("AppID {appid} found: {}", manifest.display());
}
