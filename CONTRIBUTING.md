# Contributing to Ra

Thank you for your interest in contributing to Ra.

## Requirements

- Bash 4.0+ (developed and tested on Bash 5.x)
- Standard POSIX/GNU userland (`flock`, `mktemp`, `stat`, `sha256sum`, `find`, `od`)
- Rust toolchain (stable) for workspace crates and the experimental Vulkan HUD overlay
- No external runtime dependencies in the game launch path

## Local setup and testing

1. Fork and clone the repository.
2. Make your changes to `bin/ra`, `crates/`, `overlay/`, `install.sh`, or documentation.
3. Run syntax checks and the test suites:

```bash
bash -n bin/ra install.sh tests/test_ra.sh
bash tests/test_ra.sh
cargo test --workspace --exclude ra-dll
```

All tests must pass without skipping or weakening assertions. The Bash test suite uses mocked `nvidia-smi` and `sha256sum` binaries in temporary directories, so no physical NVIDIA GPU or Steam installation is required.

## Guidelines

- Keep `bin/ra` pure Bash with `set -euo pipefail`.
- Never use `source`, `.`, or `eval` on user configuration files.
- Preserve fail-open behavior: config errors, missing `nvidia-smi`, or broken symlinks must not block game launches.
- Update `README.md`, `show_help`, `show_modes`, and `tests/test_ra.sh` when adding or changing flags or subcommands.
