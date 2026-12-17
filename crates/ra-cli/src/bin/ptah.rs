fn main() {
    let path = std::env::args().nth(1).unwrap_or_else(|| ".".into());
    let info = ra_proton::inspect(path);
    println!("prefix={} exists={} (read-only)", info.path, info.exists);
}
