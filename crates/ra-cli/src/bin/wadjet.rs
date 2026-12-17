fn main() {
    let executable = match std::env::args().nth(1) {
        Some(p) => p,
        None => {
            eprintln!("Usage: wadjet <executable>");
            std::process::exit(2);
        }
    };
    if !std::path::Path::new(&executable).is_file() {
        eprintln!("executable missing: {executable}");
        std::process::exit(1);
    }
    println!("executable present: {executable}");
    if let Some(prefix) = std::env::args().nth(2) {
        let path = std::path::Path::new(&prefix);
        if !path.is_dir() {
            eprintln!("Proton prefix missing or not a directory: {prefix}");
            std::process::exit(1);
        }
        println!("prefix present: {prefix}");
    }
    let parent = std::path::Path::new(&executable)
        .parent()
        .unwrap_or_else(|| std::path::Path::new("."));
    let mounted = std::process::Command::new("findmnt")
        .arg("-T")
        .arg(parent)
        .output()
        .map(|o| o.status.success())
        .unwrap_or(false);
    if mounted {
        println!("library filesystem mounted: {}", parent.display());
    } else {
        eprintln!(
            "unable to determine mounted library filesystem: {}",
            parent.display()
        );
    }
}
