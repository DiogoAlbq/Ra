# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html) (`0.1.x` while experimental features stabilize).

## [0.1.0] - 2026-12-17

Initial Ra release.

### Added
- Vendor-aware NVIDIA, AMD, and Intel GPU detection and performance profiles.
- Steam launch argument passthrough, profile composition, per-game overrides, and anticheat-aware filtering.
- Diagnostics (`ra scan` / `ra doctor`), Proton compatibility reporting, and safe config parsing without `source`/`eval`.
- DLSS/NGX integration, game autotuning, and guarded DLL inspection/replacement with backups.
- Configurable Gamescope cursor workaround (`--mouse-fix`) and MangoHud overlay presets.
- Experimental native Rust/Vulkan HUD (`ra-horus`) with read-only telemetry.
- Nix flake (`flake.nix`), NixOS/Home Manager modules, `nix/package.nix`, and GitHub Actions CI.

### Known Limitations
- The native Vulkan HUD (`ra-horus`) and `--mouse-fix` are experimental.
- No 32-bit (`i686`) build of the Vulkan overlay layer is provided yet.
- The native HUD has not been visually validated with Proton games on real hardware.
