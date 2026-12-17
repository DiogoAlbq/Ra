//! Read-only telemetry abstraction. Hardware adapters can implement `Provider`.

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Field<T> {
    Value(T),
    Unavailable,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Sample {
    pub gpu_name: Field<String>,
    pub driver: Field<String>,
    pub utilization_percent: Field<u32>,
    pub temperature_c: Field<u32>,
    pub power_draw_w: Field<u32>,
    pub vram_used_mb: Field<u64>,
    pub vram_total_mb: Field<u64>,
    pub fan_percent: Field<u32>,
    pub throttle_reasons: Field<String>,
}

impl Default for Sample {
    fn default() -> Self {
        Self {
            gpu_name: Field::Unavailable,
            driver: Field::Unavailable,
            utilization_percent: Field::Unavailable,
            temperature_c: Field::Unavailable,
            power_draw_w: Field::Unavailable,
            vram_used_mb: Field::Unavailable,
            vram_total_mb: Field::Unavailable,
            fan_percent: Field::Unavailable,
            throttle_reasons: Field::Unavailable,
        }
    }
}

pub trait Provider {
    fn sample(&self) -> Sample;
}

pub struct NvidiaSmiProvider;

impl Provider for NvidiaSmiProvider {
    fn sample(&self) -> Sample {
        let output = match std::process::Command::new("nvidia-smi")
            .args(["--query-gpu=name,driver_version,utilization.gpu,temperature.gpu,power.draw,memory.used,memory.total,fan.speed,clocks_throttle_reasons.active", "--format=csv,noheader,nounits"])
            .output()
        {
            Ok(output) if output.status.success() => output,
            _ => return Sample::default(),
        };
        let line = String::from_utf8_lossy(&output.stdout);
        let fields: Vec<_> = line
            .lines()
            .next()
            .unwrap_or_default()
            .split(',')
            .map(str::trim)
            .collect();
        if fields.len() < 9 {
            return Sample::default();
        }
        Sample {
            gpu_name: text(fields[0]),
            driver: text(fields[1]),
            utilization_percent: number(fields[2]),
            temperature_c: number(fields[3]),
            power_draw_w: number(fields[4]),
            vram_used_mb: number(fields[5]),
            vram_total_mb: number(fields[6]),
            fan_percent: number(fields[7]),
            throttle_reasons: text(fields[8]),
        }
    }
}

fn text(value: &str) -> Field<String> {
    if value.is_empty() || value.eq_ignore_ascii_case("n/a") {
        Field::Unavailable
    } else {
        Field::Value(value.to_string())
    }
}

fn number<T: std::str::FromStr>(value: &str) -> Field<T> {
    value
        .parse()
        .map(Field::Value)
        .unwrap_or(Field::Unavailable)
}

pub struct UnavailableProvider;
impl Provider for UnavailableProvider {
    fn sample(&self) -> Sample {
        Sample::default()
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn unsupported_is_not_zero() {
        assert_eq!(
            UnavailableProvider.sample().temperature_c,
            Field::Unavailable
        );
    }
}
