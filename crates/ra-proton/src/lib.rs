#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PrefixInfo {
    pub path: String,
    pub exists: bool,
}

pub fn inspect(path: impl Into<String>) -> PrefixInfo {
    let path = path.into();
    let exists = std::path::Path::new(&path).is_dir();
    PrefixInfo { path, exists }
}
