# Measuring --mouse-fix cost

Ra does not claim a performance change until someone measures it. This is the protocol. Run it on your own machine.

## Setup

- Same game, same scene, same graphics settings, same Proton version for every run.
- Close other GPU-heavy programs. Keep the Steam overlay setting unchanged.
- Use the same monitor mode for all runs.
- Record the GPU driver version (`ra info`).

## Configurations

1. Baseline: no Ra wrapper, `%command%` with no wrapper flags.
2. Default `--mouse-fix`: `RA_GAMESCOPE_MODE` unset (fullscreen), no scale, output detected.
3. Windowed: `RA_GAMESCOPE_MODE="windowed"`.
4. Borderless: `RA_GAMESCOPE_MODE="borderless"`.
5. Fullscreen with integer scale, if your game renders below monitor resolution: `RA_GAMESCOPE_SCALE="integer"` and `RA_GAMESCOPE_GAME` set to the lower size.

Check each configuration first with `ra --mouse-fix --dry-run --verbose -- <command>`. The printed gamescope line must match what you expect.

## Runs

- Three runs per configuration, about two minutes each, in the same scene.
- Record average FPS and 1% low FPS. Use any counter you trust (MangoHud's own log, or the game's built-in counter).
- Note visual problems: black bars, cursor behavior, camera speed, stuttering.

## Reporting

Write one line per configuration: average FPS, 1% lows, the three run values, and any visual notes. Do not compare across different scenes or Proton versions.

Ra's decision on defaults waits for these numbers.
