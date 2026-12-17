# Promotion & Community Materials

Ready-to-use drafts for sharing Helios manually. All claims below match the actual implementation.

## Short English Pitch

Helios is a pure-Bash Steam launch wrapper for NVIDIA GPUs on Linux. Instead of maintaining long `PROTON_ENABLE_NVAPI=1 DXVK_ENABLE_NVAPI=1 ... %command%` strings per game, you set `helios --auto -- %command%` (or `hx -- %command%`), and Helios detects your GPU tier via `nvidia-smi`, composes Proton/DXVK/VKD3D environment variables using profile algebra, and supports per-AppID overrides, `autotune` library scanning, and anticheat-aware profile filtering.

---

## Reddit (`r/linux_gaming`)

**Title:** Helios: a pure-Bash Steam launch wrapper for NVIDIA GPUs (GPU-tier profiles, per-AppID overrides, `autotune`, and anticheat filtering)

**Body:**
I got tired of copy-pasting long environment variable strings into Steam launch options for every Proton game, so I wrote **Helios** (`helios` / `hx`).

What it actually does:
- **GPU-aware profiles (`--auto`, `--ultra`, `--full`, `--comp`):** Queries `nvidia-smi` to classify RTX 20/30/40/50 vs GTX vs non-NVIDIA, and applies matching Proton/DXVK/VKD3D variables.
- **Profile algebra:** Combine or subtract base profiles on the fly, e.g. `helios --auto --no-rt -- %command%` or `helios --profile=ultra,-latency,-rt -- %command%`.
- **Per-game overrides & `autotune`:** `helios set <appid> <profiles>` or `helios autotune <appid> --yes` (scans `libraryfolders.vdf` / `appmanifest_<appid>.acf` for DLSS DLLs and DX12 indicators).
- **Anticheat filtering:** Strips hook-altering profiles (`rt`, `dlss`, `ngx`, `dlss_upgrade`, `gplasync`, `vkd3d_cache`, `vkd3d_latency`) on known competitive Linux Steam AppIDs unless `--unsafe` is passed.
- **DLSS DLL helper (`helios dll`):** `list`, `backup`, `swap` (verifies `MZ` PE header), and `restore`.
- **Fail-open & zero runtime dependencies:** Pure Bash (`set -euo pipefail`), line-by-line config parser (no `source`/`eval`), preserves Steam's internal `--` tokens.

Repo: https://github.com/DiogoAlbq/Helios

Feedback, bug reports, and PRs are welcome—especially around Proton/DXVK/VKD3D variable behavior across different NVIDIA driver versions.

---

## Hacker News (`Show HN`)

**Title:** Show HN: Helios – Pure-Bash Steam launch wrapper for NVIDIA GPUs on Linux

**Text:**
Helios (`https://github.com/DiogoAlbq/Helios`) is a single-file Bash wrapper for Steam launch options on Linux.

Instead of duplicating `PROTON_ENABLE_NVAPI=1`, `VKD3D_CONFIG=dxr,dxr11`, shader cache paths, and sync flags across dozens of games, Helios resolves profiles in priority order (CLI flags -> symlink alias -> per-AppID override -> config default -> `nvidia-smi` GPU tier) and `exec`s the game command with `--` preserved verbatim.

It also includes a line-by-line config parser (rejecting shell metacharacters, no `source`/`eval`), `flock`-protected atomic config writes, `autotune` for scanning Steam libraries, and an isolated 50-test Bash suite using mocked `nvidia-smi` and `sha256sum`.

---

## Social Media (Short)

Tired of pasting huge env var strings into Steam launch options on Linux?

Helios is a pure-Bash wrapper for NVIDIA GPUs:
- `nvidia-smi` GPU tier detection
- Profile algebra (`--auto --no-rt`)
- Per-AppID overrides & `autotune`
- Anticheat-aware profile filtering

https://github.com/DiogoAlbq/Helios

---

## Technical Pitch for Contributors

Helios is a single-file Bash (`set -euo pipefail`) CLI (`bin/helios`) with an isolated test suite (`tests/test_helios.sh`, 50 tests) that runs without a physical GPU or Steam install. Areas where contributions are especially valuable:
- Testing and refining Proton/DXVK/VKD3D environment variable sets across newer NVIDIA drivers and Proton Experimental / GE-Proton.
- Expanding `autotune` heuristics for non-Unreal engines.
- Packaging (AUR `PKGBUILD`, distro packages).

---

## Relevant Linux Gaming Communities

- `r/linux_gaming`
- `r/nvidia` (Linux driver / Proton threads)
- `r/SteamDeck` (for general Proton/launch-wrapper discussions)
- GamingOnLinux forums / community
- ProtonDB / Lutris / Heroic / CachyOS / Pop!_OS community Discords
