# Ra design decisions

## Initial migration boundary

The first migration keeps the existing Bash launcher as the execution engine so
Steam launch behavior remains unchanged while the public name changes to `ra`.
The new `bin/ra` entrypoint owns migration and Steam-option generation. Existing
profiles, configuration semantics, and `--` passthrough are delegated unchanged
during the compatibility period.

## Build status

The repository currently provides the Bash implementation. Rust and hybrid
components are staged behind separate binaries and must not be advertised as
available until their implementations and parity tests exist.

## Horus overlay decision (pending)

The existing Rust Vulkan code is a measurement prototype, not a production
layer: its instance/device creation path does not yet complete loader-chain
dispatch to the next driver. It is therefore not installed by default. The
installer only builds it when `RA_ENABLE_HORUS_PROTOYPE=1` is explicitly set.
The production choice between a corrected Vulkan implicit layer and a desktop
overlay remains open until prototypes are tested on NVIDIA Wayland and X11,
including 32-bit Vulkan titles.

### Research record

The Khronos loader documentation confirms that layers are inserted into a
driver call chain and must forward calls to the next layer/terminator; an
implicit layer is also automatically enabled and can affect applications that
do not explicitly request it. The Wayland overlay alternative depends on the
`wlr-layer-shell` protocol and compositor support, while X11 requires a
compositing-capable window path. Because support differs between compositors,
the current release keeps both prototypes disabled by default.

The current WSL validation environment has no `/usr/include/vulkan/vk_layer.h`
or `/usr/include/vulkan/vulkan.h`, so no production Vulkan layer is claimed
from this environment. A Linux validation host with Vulkan development headers,
NVIDIA Vulkan, and a Wayland/X11 compositor is required before enabling Horus.

References:

- https://github.com/KhronosGroup/Vulkan-Loader/blob/main/docs/LoaderLayerInterface.md
- https://github.com/KhronosGroup/Vulkan-Loader/blob/main/docs/LoaderInterfaceArchitecture.md
- https://wayland.app/protocols/wlr-layer-shell-unstable-v1

## Safety

Migration is explicit, creates a timestamped backup, preserves comments and
ordering through line-oriented rewriting, and never edits Steam files.

## Bash/Rust boundaries

- `bin/ra` owns ordinary Steam launch and profile resolution in every build.
- `bin/ra` calls `ra-rust` only for `telemetry`, `diag`, `session`, and `bench`.
- The installed deity tools are standalone Rust executables in the hybrid build.
- If `ra-rust` is absent, ordinary launch remains available; optional commands
  return an explicit unavailable error and do not silently fall back to system
  changes.
- `install.sh` builds Rust components only when Cargo is present and continues
  with the Bash build when compilation fails.

## Rust dependencies

The current crates intentionally use the Rust standard library only. This keeps
the launcher and read-only diagnostics buildable in the WSL validation
environment without downloading runtime code. An NVML adapter may be added
behind the `ra-telemetry::Provider` trait after its mock parity tests exist.
Vulkan and Wayland dependencies are deferred until the Horus prototype has a
validated platform choice.
