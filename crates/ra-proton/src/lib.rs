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


#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn inspect_missing_path_returns_false() {
        let info = inspect("/nonexistent/proton/prefix/path");
        assert!(!info.exists);
        assert_eq!(info.path, "/nonexistent/proton/prefix/path");
    }
}
