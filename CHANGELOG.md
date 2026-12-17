# Changelog

## 0.1.0

Initial Ra release.

### Features

- Vendor-aware NVIDIA, AMD, and Intel GPU detection and performance profiles.
- Steam launch argument passthrough, profile composition, per-game overrides, and
  anticheat-aware filtering.
- Safe migration from Helios configuration, plus diagnostics and Proton
  compatibility reporting.
- DLSS/NGX integration, game autotuning, and guarded DLL inspection and
  replacement with backups.
- Configurable Gamescope cursor workaround and MangoHud overlay presets.
- Experimental native Rust/Vulkan HUD with read-only telemetry.

### Validation and limitations

- 113 Bash integration tests and 30 Rust HUD tests pass.
- The native HUD and `--mouse-fix` are experimental. The HUD has not been
  visually validated with Proton games on real hardware.
