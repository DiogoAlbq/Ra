# Ra Architecture & Technical Notes

## 1. Profile Resolution & Precedence

Ra resolves active environment profiles in strict priority order (highest to lowest):

1. **CLI flags** (`--ultra`, `--profile=auto,-rt`, etc.)
2. **Symlink / Alias** (`ra-<alias>` or `RA_ALIAS_<name>`)
3. **Per-AppID override** (`RA_APP_<appid>` in `ra.conf`)
4. **Default profile** (`RA_DEFAULT_PROFILES` in `ra.conf`)
5. **Auto-detection** (GPU vendor + tier via `nvidia-smi` / `/proc/driver/nvidia`)

### Fail-Open Design
- **Config parsing**: `ra.conf` is parsed line-by-line with strict key/value validation. `source`, `.`, and `eval` are never used. Malformed lines or shell metacharacters (`$()`, `` ` ``, `;`, `|`) are rejected with warnings, without blocking game launch.
- **Missing hardware tools**: If `nvidia-smi` is missing or fails, Ra falls back to `/proc/driver/nvidia` or safe vendor-neutral defaults.
- **Anticheat filtering**: Known competitive/anticheat AppIDs filter out invasive or risky tweaks unless `--unsafe` is explicitly passed.

---

## 2. Known Limitations & Experimental Features

### Native Vulkan HUD (`ra-horus`) — Experimental
- **No 32-bit (`i686`) build**: Only `x86_64` (`libra_horus.so`) is built; 32-bit Vulkan games or Wine/Proton 32-bit prefixes will not load the layer and will fall back cleanly.
- **Limited swapchain/renderpass coverage**: Not yet visually validated across all Proton/DXVK/VKD3D titles on real hardware.
- **Opt-in**: Requires `RA_ENABLE_HORUS_PROTOTYPE=1` at runtime; otherwise MangoHud or DXVK/VKD3D HUD is used.

### Gamescope & `--mouse-fix` — Experimental
- Requires `gamescope` installed in `PATH` and explicit opt-in.
- Blocked automatically for competitive AppIDs to avoid anticheat issues.

---

## 3. Release Process

1. Ensure `main` is green in GitHub Actions (`Rust Tests`, `Bash Suite`, `Nix Flake Check`).
2. Update `CHANGELOG.md` and align `version` in `Cargo.toml`, `flake.nix`, `default.nix`, and `nix/package.nix`.
3. Tag and push:
   ```bash
   git tag -a vX.Y.Z -m "Ra vX.Y.Z"
   git push origin vX.Y.Z
   ```
4. Create the GitHub Release from the tag with generated notes:
   ```bash
   gh release create vX.Y.Z --title "Ra vX.Y.Z" --generate-notes
   ```
