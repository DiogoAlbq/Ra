use ra_session::SessionEvent;
fn main() {
    let event = std::env::args().nth(1).unwrap_or_else(|| "start".into());
    let now = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .unwrap_or_default()
        .as_millis();
    println!(
        "{}",
        SessionEvent {
            event,
            timestamp_unix_ms: now
        }
        .to_json()
    );
}
