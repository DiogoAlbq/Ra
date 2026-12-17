//! Native overlay capability boundary.

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Preset {
    Compact,
    Full,
    Benchmark,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Availability {
    Available,
    Unavailable(&'static str),
}

pub fn availability() -> Availability {
    Availability::Unavailable("native Vulkan/desktop OSD prototype decision is pending")
}
