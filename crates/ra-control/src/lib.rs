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
