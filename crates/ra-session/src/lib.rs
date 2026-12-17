#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SessionEvent {
    pub event: String,
    pub timestamp_unix_ms: u128,
}

impl SessionEvent {
    pub fn to_json(&self) -> String {
        format!(
            "{{\"event\":\"{}\",\"timestamp_unix_ms\":{}}}",
            self.event.replace('"', "\\\""),
            self.timestamp_unix_ms
        )
    }

    pub fn append_jsonl(&self, path: impl AsRef<std::path::Path>) -> std::io::Result<()> {
        use std::io::Write;
        let mut file = std::fs::OpenOptions::new()
            .create(true)
            .append(true)
            .open(path)?;
        writeln!(file, "{}", self.to_json())
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn event_is_structured_json() {
        let event = SessionEvent {
            event: "start".into(),
            timestamp_unix_ms: 1,
        };
        assert_eq!(
            event.to_json(),
            r#"{"event":"start","timestamp_unix_ms":1}"#
        );
    }
}
