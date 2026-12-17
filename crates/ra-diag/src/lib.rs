#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Status {
    Supported,
    Available,
    Missing,
    Unsupported,
    UnableToDetermine,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Check {
    pub name: String,
    pub status: Status,
    pub detail: String,
}

pub fn unavailable(name: &str, detail: &str) -> Check {
    Check {
        name: name.into(),
        status: Status::UnableToDetermine,
        detail: detail.into(),
    }
}

pub fn command_check(name: &str, command: &str) -> Check {
    let found = std::process::Command::new("sh")
        .args(["-c", &format!("command -v {command}")])
        .output()
        .map(|o| o.status.success())
        .unwrap_or(false);
    Check {
        name: name.into(),
        status: if found {
            Status::Available
        } else {
            Status::Missing
        },
        detail: command.into(),
    }
}

pub fn environment_check(name: &str, variable: &str) -> Check {
    let value = std::env::var(variable).ok();
    Check {
        name: name.into(),
        status: if value.is_some() {
            Status::Available
        } else {
            Status::UnableToDetermine
        },
        detail: value.unwrap_or_else(|| format!("{variable} is unset")),
    }
}


#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn unavailable_returns_unable_to_determine() {
        let c = unavailable("nvidia-smi", "not installed");
        assert_eq!(c.name, "nvidia-smi");
        assert_eq!(c.status, Status::UnableToDetermine);
        assert_eq!(c.detail, "not installed");
    }
}
