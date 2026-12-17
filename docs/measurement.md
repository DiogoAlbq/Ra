# Startup measurement

Measured in WSL on 2026-11-25 from the repository root, using the same
workspace and a warm filesystem cache. Five launches were measured for each
path with `/usr/bin/time -f '%e'`; all reported `0.00 s` at the tool's
hundredth-second resolution.

| Path | Command | Runs | Reported average |
|---|---|---:|---:|
| Bash | `./bin/ra --dry-run --auto -- true` | 5 | `0.00 s` |
| Hybrid feature boundary | `RA_RUST_BIN=./target/release/ra-rust ./bin/ra telemetry` | 5 | `0.00 s` |
| Rust | `./target/release/ra-rust version` | 5 | `0.00 s` |

The measurement resolution is too coarse to claim that one path is faster.
The hybrid launch path remains the default because it preserves the existing
Bash Steam launch path and avoids a compiled dependency during ordinary game
startup. The values were measured in WSL, not on a native Linux desktop with
Steam or a running game, so they are not a substitute for real-game profiling.
