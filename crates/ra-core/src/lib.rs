//! Shared, dependency-free profile semantics for the Rust build.

use std::collections::BTreeSet;

pub const BASE_PROFILES: &[&str] = &[
    "rt",
    "dlss",
    "perf",
    "fsync",
    "latency",
    "ngx",
    "dlss_upgrade",
    "gplasync",
    "cache_size",
    "cache_skip_cleanup",
    "vkd3d_cache",
    "vkd3d_latency",
    "hud",
];

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ResolvedProfiles {
    pub names: Vec<String>,
}

pub fn expand(input: &str, gpu_tier: &str) -> ResolvedProfiles {
    let mut names = BTreeSet::new();
    for raw in input.split(',').map(str::trim).filter(|x| !x.is_empty()) {
        let remove = raw.starts_with('-');
        let token = raw.trim_start_matches(['+', '-']);
        let expanded: Vec<&str> = match token {
            "auto" => match gpu_tier {
                "blackwell" | "ada" | "ampere" | "turing" | "rtx_generic" => {
                    vec!["dlss", "rt", "perf"]
                }
                "pre_rtx" => vec!["perf"],
                _ => vec![],
            },
            "full" => vec!["dlss", "rt", "perf", "fsync"],
            "comp" | "competitive" => vec!["perf", "latency"],
            "ultra" => match gpu_tier {
                "blackwell" | "ada" => vec![
                    "dlss",
                    "rt",
                    "perf",
                    "fsync",
                    "latency",
                    "ngx",
                    "dlss_upgrade",
                    "gplasync",
                    "cache_size",
                    "cache_skip_cleanup",
                    "vkd3d_cache",
                    "vkd3d_latency",
                ],
                "ampere" => vec![
                    "dlss",
                    "rt",
                    "perf",
                    "fsync",
                    "latency",
                    "gplasync",
                    "cache_size",
                    "cache_skip_cleanup",
                    "vkd3d_cache",
                    "vkd3d_latency",
                ],
                "turing" => vec![
                    "dlss",
                    "rt",
                    "perf",
                    "fsync",
                    "latency",
                    "ngx",
                    "dlss_upgrade",
                    "cache_size",
                    "cache_skip_cleanup",
                    "vkd3d_cache",
                ],
                "pre_rtx" => vec!["perf", "latency"],
                _ => vec![],
            },
            "re_engine" => vec![
                "dlss",
                "rt",
                "perf",
                "fsync",
                "latency",
                "ngx",
                "dlss_upgrade",
                "gplasync",
                "cache_size",
                "cache_skip_cleanup",
                "vkd3d_cache",
                "vkd3d_latency",
            ],
            base if BASE_PROFILES.contains(&base) => vec![base],
            _ => vec![],
        };
        for name in expanded {
            if remove {
                names.remove(name);
            } else {
                names.insert(name.to_string());
            }
        }
    }
    ResolvedProfiles {
        names: names.into_iter().collect(),
    }
}

pub fn parse_config_line(line: &str) -> Option<(String, String)> {
    let line = line.trim();
    if line.is_empty() || line.starts_with('#') {
        return None;
    }
    let (key, raw) = line.split_once('=')?;
    let key = key.trim();
    let known = [
        "RA_DEFAULT_PROFILES",
        "RA_BATTERY_PROFILE",
        "HELIOS_DEFAULT_PROFILES",
        "HELIOS_BATTERY_PROFILE",
    ]
    .contains(&key)
        || [
            "RA_APP_",
            "RA_ALIAS_",
            "RA_PROFILE_",
            "RA_COMPETITIVE_",
            "HELIOS_APP_",
            "HELIOS_ALIAS_",
            "HELIOS_PROFILE_",
            "HELIOS_COMPETITIVE_",
        ]
        .iter()
        .any(|prefix| key.starts_with(prefix));
    if !known {
        return None;
    }
    let value = raw.trim().trim_matches(['"', '\'']);
    if value.chars().any(|c| {
        matches!(
            c,
            '$' | '`' | ';' | '|' | '&' | '<' | '>' | '(' | ')' | '\\'
        )
    }) {
        return None;
    }
    Some((key.to_string(), value.to_string()))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn algebra_expands_and_removes() {
        assert!(!expand("ultra,-rt", "ada").names.iter().any(|x| x == "rt"));
        assert!(expand("auto", "ada").names.contains(&"dlss".to_string()));
    }

    #[test]
    fn parser_rejects_shell_metacharacters() {
        assert!(parse_config_line("RA_DEFAULT_PROFILES=auto; touch /tmp/x").is_none());
        assert_eq!(
            parse_config_line("RA_DEFAULT_PROFILES=\"perf\""),
            Some(("RA_DEFAULT_PROFILES".into(), "perf".into()))
        );
    }
}
