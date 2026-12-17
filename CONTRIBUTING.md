# Contributing to Helios

Thank you for your interest in contributing to Helios.

## Requirements

- Bash 4.0+ (developed and tested on Bash 5.x)
- Standard POSIX/GNU userland (`flock`, `mktemp`, `stat`, `sha256sum`, `find`, `od`)
- No external runtime dependencies in the game launch path

## Local setup and testing

1. Fork and clone the repository.
2. Make your changes to `bin/helios`, `install.sh`, or documentation.
3. Run syntax checks and the test suite:

```bash
bash -n bin/helios install.sh tests/test_helios.sh
./tests/test_helios.sh
```

All tests must pass without skipping or weakening assertions. The test suite uses mocked `nvidia-smi` and `sha256sum` binaries in temporary directories, so no physical NVIDIA GPU or Steam installation is required.

## Guidelines

- Keep `bin/helios` pure Bash with `set -euo pipefail`.
- Never use `source`, `.`, or `eval` on user configuration files.
- Preserve fail-open behavior: config errors, missing `nvidia-smi`, or broken symlinks must not block game launches.
- Update `README.md`, `cmd_help`, `cmd_modes`, and `tests/test_helios.sh` when adding or changing flags or subcommands.
