use ra_telemetry::{NvidiaSmiProvider, Provider};
fn main() {
    let watch = std::env::args().any(|arg| arg == "--watch");
    loop {
        println!("{:?}", NvidiaSmiProvider.sample());
        if !watch {
            break;
        }
        std::thread::sleep(std::time::Duration::from_secs(1));
    }
}
