#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Integration {
    GameMode,
    Gamescope,
    Hdr,
    Vrr,
}

pub fn status(_integration: Integration) -> &'static str {
    "disabled by default; no system setting is changed by this crate"
}


#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn integrations_are_disabled_by_default() {
        for item in [Integration::GameMode, Integration::Gamescope, Integration::Hdr, Integration::Vrr] {
            assert!(status(item).contains("disabled by default"));
        }
    }
}
