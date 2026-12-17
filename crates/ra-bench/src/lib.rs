#[derive(Debug, Clone, PartialEq)]
pub struct Measurement {
    pub fps: Option<f64>,
    pub frametime_ms: Option<f64>,
}

pub fn parse_csv(input: &str) -> Vec<Measurement> {
    input
        .lines()
        .skip(1)
        .filter_map(|line| {
            let mut fields = line.split(',').map(str::trim);
            let fps = fields.next()?.parse().ok();
            let frametime_ms = fields.next()?.parse().ok();
            Some(Measurement { fps, frametime_ms })
        })
        .collect()
}

pub fn compare(a: &[Measurement], b: &[Measurement]) -> (Option<f64>, Option<f64>) {
    fn median(values: impl Iterator<Item = f64>) -> Option<f64> {
        let mut v: Vec<_> = values.collect();
        if v.is_empty() {
            return None;
        }
        v.sort_by(|a, b| a.total_cmp(b));
        Some(v[v.len() / 2])
    }
    (
        median(a.iter().filter_map(|m| m.fps)),
        median(b.iter().filter_map(|m| m.fps)),
    )
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn missing_values_remain_missing() {
        let rows = parse_csv("fps,frametime_ms\n60,16.6\n,17.0\n");
        assert_eq!(rows.len(), 2);
        assert_eq!(rows[1].fps, None);
        assert_eq!(compare(&rows, &[]).0, Some(60.0));
    }
}
