fn main() {
    let mut args = std::env::args().skip(1);
    match args.next().as_deref() {
        Some("list") => {
            let dir = args.next().unwrap_or_else(|| ".".into());
            for entry in std::fs::read_dir(dir).into_iter().flatten().flatten() {
                let path = entry.path();
                if path.is_file()
                    && path
                        .file_name()
                        .and_then(|n| n.to_str())
                        .map(|n| n.contains("nvngx") && n.ends_with(".dll"))
                        .unwrap_or(false)
                {
                    println!(
                        "{} bytes={}",
                        path.display(),
                        std::fs::metadata(&path).map(|m| m.len()).unwrap_or(0)
                    );
                }
            }
        }
        Some("backup") => {
            let path = args.next().unwrap_or_default();
            let backup = format!("{path}.bak");
            std::fs::copy(&path, &backup).expect("backup failed");
            println!("backup={backup}");
        }
        Some("swap") => {
            let target = args.next().unwrap_or_default();
            let replacement = args.next().unwrap_or_default();
            let bytes = std::fs::read(&replacement).expect("replacement read failed");
            if !ra_dll::is_pe(&bytes) {
                eprintln!("replacement is not a PE DLL");
                std::process::exit(1);
            }
            let backup = format!("{target}.bak");
            std::fs::copy(&target, &backup).expect("backup failed");
            std::fs::write(&target, bytes).expect("swap failed");
            println!("swapped; backup={backup}");
        }
        Some("restore") => {
            let target = args.next().unwrap_or_default();
            let backup = format!("{target}.bak");
            std::fs::copy(&backup, &target).expect("restore failed");
            println!("restored={target}");
        }
        Some(path) => {
            let bytes = std::fs::read(path).unwrap_or_default();
            println!(
                "{} PE={} bytes={}",
                path,
                ra_dll::is_pe(&bytes),
                bytes.len()
            );
        }
        None => {
            eprintln!("Usage: khnum list|backup|swap|restore <path>...");
            std::process::exit(2);
        }
    }
}
