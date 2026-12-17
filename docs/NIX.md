# Nix Support for Ra

This project provides full NixOS Flakes support and traditional Nix support.

## Quick Start

### Flakes (Recommended)

```bash
# Build the main package (bash wrapper + optional Rust tools)
nix build .#ra

# Build just the Rust workspace binaries
nix build .#ra-rust-all

# Build the Vulkan HUD overlay
nix build .#ra-horus-overlay

# Run ra directly
nix run .#ra -- --help

# Enter development shell
nix develop

# Run all checks (format, build, cargo-hakari)
nix flake check
```

### Traditional Nix

```bash
# Build default package
nix-build

# Enter development shell
nix-shell
```

## Available Packages

| Package | Description |
|---------|-------------|
| `ra` | Main package: bash wrapper + Rust tools |
| `ra-rust` | Main Rust CLI binary |
| `ra-rust-all` | All Rust deity binaries combined |
| `ra-horus-overlay` | Vulkan HUD overlay library |
| `thoth`, `khepri`, `seshat`, `sopdu`, `maat`, `khnum`, `ptah`, `wadjet`, `shu`, `horus`, `hathor` | Individual deity binaries |

## Available Apps

```bash
nix run .#thoth
nix run .#khepri
nix run .#seshat
# ... etc for all deity binaries
```

## NixOS Configuration

Add to your `configuration.nix`:

```nix
{ inputs, ... }: {
  imports = [ inputs.ra.nixosModules.default ];

  programs.ra = {
    enable = true;
    enableHorusOverlay = true;  # Enable experimental Vulkan HUD
    enableRustTools = true;     # Include Rust-built binaries
  };
}
```

## Home Manager Configuration

Add to your Home Manager config:

```nix
{ inputs, ... }: {
  imports = [ inputs.ra.homeManagerModules.default ];

  programs.ra = {
    enable = true;
    enableHorusOverlay = true;
    enableRustTools = true;
    steamLaunchOptions = "ra -- %command%";
  };
}
```

## Development Shell

The devShell includes:
- `ra` - Main package
- `ra-rust-all` - All Rust binaries
- `rustc`, `cargo` - From rust-toolchain.toml
- `rust-analyzer` - LSP server
- `bash-language-server` - Bash LSP
- `cargo-hakari` - Workspace hack management
- `nixpkgs-fmt` - Nix formatter
- `nil` - Nix LSP

## Workspace Optimization

The flake uses [crane](https://crane.dev/) for optimal Rust workspace builds:

1. **Dependency caching**: `cargoArtifacts` builds all workspace dependencies once
2. **Source filtering**: Each crate only sees its relevant source files
3. **Per-crate builds**: Individual binaries built separately for better caching
4. **Strict deps**: `strictDeps = true` for accurate dependency tracking

## Updating Dependencies

```bash
# Update Cargo.lock
cargo update

# Update flake inputs
nix flake update

# Update cargo-hakari workspace hack
cargo hakari generate
cargo hakari manage-deps
```

## Rust Toolchain

The Rust toolchain is defined in `rust-toolchain.toml` and uses oxalica/rust-overlay for reproducible toolchain management.

## Vulkan Overlay (Horus)

The experimental Horus Vulkan HUD overlay requires:
- `programs.ra.enableHorusOverlay = true` in NixOS/Home Manager
- `RA_ENABLE_HORUS_PROTOTYPE=1` at runtime
- Vulkan-compatible NVIDIA driver on Wayland or X11

## Troubleshooting

### Build fails with "cargo-hakari" errors
```bash
cargo hakari generate
cargo hakari manage-deps
```

### Flake evaluation fails
```bash
nix flake check --show-trace
```

### Vulkan layer not found
Ensure `VK_LAYER_PATH` includes the layer directory:
```bash
export VK_LAYER_PATH="$HOME/.nix-profile/share/vulkan/explicit_layer.d:$VK_LAYER_PATH"
```