#!/usr/bin/env bash
# Ra installer — installs ra and optional alias symlinks
# SPDX-License-Identifier: GPL-3.0-or-later
# Run as user (installs to ~/.local/bin) or root (installs to /usr/local/bin)

set -euo pipefail

readonly VERSION="0.1.0"
readonly PROG_NAME="ra"

PREFIX=""
CREATE_ALIASES=false
DRY_RUN=false
ADD_PATH=false
FORCE=false

usage() {
    cat <<EOF
Ra Installer v$VERSION

Usage: $0 [options]

Options:
  --prefix <path>       Install directory (default: ~/.local/bin for user, /usr/local/bin for root)
  --create-aliases      Create symlinks for aliases defined in config (or example config)
  --add-path            Add install directory to ~/.bashrc or ~/.zshrc (with backup)
  --dry-run             Show what would be done without making changes
  --force               Replace existing binaries/layer files and conflicting aliases
  --help, -h            Show this help

Examples:
  $0                           # Install to ~/.local/bin
  sudo $0                      # Install to /usr/local/bin
  $0 --prefix ~/bin            # Custom install directory
  $0 --create-aliases          # Also create alias symlinks from config
EOF
}

log_info() {
    printf '[ra-install] %s\n' "$*" >&2
}

log_warn() {
    printf '[ra-install][warn] %s\n' "$*" >&2
}

log_error() {
    printf '[ra-install][error] %s\n' "$*" >&2
}

die() {
    log_error "$*"
    exit 1
}

assert_overwrite_allowed() {
    local path="$1"
    [[ -e "$path" || -L "$path" ]] || return 0
    $FORCE || die "$path already exists; use --force to overwrite"
    [[ ! -d "$path" || -L "$path" ]] || die "$path is a directory; refusing to overwrite"
}

install_file() {
    local source="$1" destination="$2" mode="$3" tmp
    tmp=$(mktemp "${destination}.XXXXXX") || die "Failed to create temporary file for $destination"
    cp "$source" "$tmp" || {
        rm -f "$tmp"
        die "Failed to copy $source"
    }
    chmod "$mode" "$tmp" || {
        rm -f "$tmp"
        die "Failed to chmod temporary file for $destination"
    }
    mv -f "$tmp" "$destination" || {
        rm -f "$tmp"
        die "Failed to install $destination"
    }
}

# Parse arguments
while [[ $# -gt 0 ]]; do
    case "$1" in
        --prefix)
            [[ $# -lt 2 || -z "$2" ]] && die "--prefix requires a non-empty path"
            PREFIX="$2"
            shift 2
            ;;
        --prefix=*)
            PREFIX="${1#*=}"
            [[ -n "$PREFIX" ]] || die "--prefix= requires a non-empty path"
            shift
            ;;
        --create-aliases)
            CREATE_ALIASES=true
            shift
            ;;
        --add-path)
            ADD_PATH=true
            shift
            ;;
        --dry-run)
            DRY_RUN=true
            shift
            ;;
        --force)
            FORCE=true
            shift
            ;;
        --help|-h)
            usage
            exit 0
            ;;
        *)
            die "Unknown option: $1"
            ;;
    esac
done

# Determine install prefix
if [[ -z "$PREFIX" ]]; then
    if [[ $EUID -eq 0 ]]; then
        PREFIX="/usr/local/bin"
    else
        PREFIX="$HOME/.local/bin"
    fi
fi

# Expand tilde and strip trailing slash
PREFIX="${PREFIX/#\~/$HOME}"
while [[ "$PREFIX" != "/" && "$PREFIX" == */ ]]; do
    PREFIX="${PREFIX%/}"
done

log_info "Installing Ra v$VERSION to $PREFIX"

# Source directory (where this script lives)
SRC_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RA_BIN="$SRC_DIR/bin/ra"
CONFIG_EXAMPLE="$SRC_DIR/ra.conf.example"
OVERLAY_CRATE="$SRC_DIR/ra-overlay-rs"
OVERLAY_LIBRARY="$OVERLAY_CRATE/target/release/libra_overlay.so"
if [[ "$PREFIX" == "/usr/local/bin" ]]; then
    OVERLAY_DATA_DIR="/usr/local/share/vulkan/explicit_layer.d"
elif [[ "$PREFIX" == "/usr/bin" ]]; then
    OVERLAY_DATA_DIR="/usr/share/vulkan/explicit_layer.d"
else
    OVERLAY_DATA_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/vulkan/explicit_layer.d"
fi
DEST_BIN="$PREFIX/ra"

[[ -f "$RA_BIN" ]] || die "Source binary not found: $RA_BIN"
[[ -f "$CONFIG_EXAMPLE" ]] || die "Example config not found: $CONFIG_EXAMPLE"
assert_overwrite_allowed "$DEST_BIN"

if $DRY_RUN; then
    log_info "DRY-RUN: Would build and install Ra's native Vulkan overlay to $OVERLAY_DATA_DIR"
elif [[ -d "$OVERLAY_CRATE" ]]; then
    CARGO_BIN="${CARGO:-}"
    if [[ -z "$CARGO_BIN" ]] && command -v cargo >/dev/null 2>&1; then
        CARGO_BIN="$(command -v cargo)"
    elif [[ -z "$CARGO_BIN" && -x "$HOME/.cargo/bin/cargo" ]]; then
        CARGO_BIN="$HOME/.cargo/bin/cargo"
    fi
    if [[ -n "$CARGO_BIN" ]]; then
        assert_overwrite_allowed "$OVERLAY_DATA_DIR/libra_overlay.so"
        assert_overwrite_allowed "$OVERLAY_DATA_DIR/VkLayer_ra_overlay.json"
        if [[ $EUID -eq 0 && -n "${SUDO_USER:-}" ]]; then
            build_home=$(getent passwd "$SUDO_USER" | cut -d: -f6)
            user_cargo="$CARGO_BIN"
            if [[ "$CARGO_BIN" == "$HOME/.cargo/bin/cargo" && -x "$build_home/.cargo/bin/cargo" ]]; then
                user_cargo="$build_home/.cargo/bin/cargo"
            fi
            if command -v runuser >/dev/null 2>&1; then
                runuser -u "$SUDO_USER" -- env HOME="$build_home" "$user_cargo" build --release \
                    --manifest-path "$OVERLAY_CRATE/Cargo.toml" || die "Failed to build Ra's native Vulkan overlay as $SUDO_USER"
            elif command -v sudo >/dev/null 2>&1; then
                sudo -u "$SUDO_USER" env HOME="$build_home" "$user_cargo" build --release \
                    --manifest-path "$OVERLAY_CRATE/Cargo.toml" || die "Failed to build Ra's native Vulkan overlay as $SUDO_USER"
            else
                die "Cannot build overlay as $SUDO_USER: neither runuser nor sudo is available"
            fi
        else
            "$CARGO_BIN" build --release --manifest-path "$OVERLAY_CRATE/Cargo.toml" \
                || die "Failed to build Ra's native Vulkan overlay"
        fi
        [[ -f "$OVERLAY_LIBRARY" ]] || die "Rust build did not produce $OVERLAY_LIBRARY"
        mkdir -p "$OVERLAY_DATA_DIR" || die "Failed to create $OVERLAY_DATA_DIR"
        install_file "$OVERLAY_LIBRARY" "$OVERLAY_DATA_DIR/libra_overlay.so" 755
        local_manifest_tmp=$(mktemp "$OVERLAY_DATA_DIR/VkLayer_ra_overlay.json.XXXXXX") \
            || die "Failed to create temporary Vulkan layer manifest"
        if ! sed 's|"library_path": "./target/release/libra_overlay.so"|"library_path": "./libra_overlay.so"|' \
            "$OVERLAY_CRATE/VkLayer_ra_overlay.json" > "$local_manifest_tmp"; then
            rm -f "$local_manifest_tmp"
            die "Failed to generate Ra's Vulkan layer manifest"
        fi
        grep -q '"./libra_overlay.so"' "$local_manifest_tmp" \
            || { rm -f "$local_manifest_tmp"; die "Installed Vulkan layer manifest has unexpected library_path"; }
        chmod 644 "$local_manifest_tmp" \
            || { rm -f "$local_manifest_tmp"; die "Failed to chmod Vulkan layer manifest"; }
        mv -f "$local_manifest_tmp" "$OVERLAY_DATA_DIR/VkLayer_ra_overlay.json" \
            || { rm -f "$local_manifest_tmp"; die "Failed to install Ra's Vulkan layer manifest"; }
        log_info "Installed Ra's native Vulkan HUD to $OVERLAY_DATA_DIR"
    else
        log_warn "Rust Cargo was not found; native overlay will use the DXVK-only fallback"
    fi
fi

# Create install directory
if $DRY_RUN; then
    log_info "DRY-RUN: Would create directory: $PREFIX"
else
    mkdir -p "$PREFIX" || die "Failed to create $PREFIX"
fi

# Install main binary
if $DRY_RUN; then
    log_info "DRY-RUN: Would install $RA_BIN -> $DEST_BIN"
else
    install_file "$RA_BIN" "$DEST_BIN" 755
    log_info "Installed: $DEST_BIN"
fi

# Create alias symlinks if requested
if $CREATE_ALIASES; then
    # Determine config to read aliases from
    CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/ra"
    CONFIG_FILE="$CONFIG_DIR/ra.conf"
    ALIAS_SOURCE=""

    LEGACY_HELIOS_CONFIG_FILE="${XDG_CONFIG_HOME:-$HOME/.config}/helios/helios.conf"
    if [[ -f "$CONFIG_FILE" ]]; then
        ALIAS_SOURCE="$CONFIG_FILE"
        log_info "Reading aliases from user config: $CONFIG_FILE"
    elif [[ -f "$LEGACY_HELIOS_CONFIG_FILE" ]]; then
        ALIAS_SOURCE="$LEGACY_HELIOS_CONFIG_FILE"
        log_info "Reading aliases from legacy Helios config: $LEGACY_HELIOS_CONFIG_FILE"
    else
        ALIAS_SOURCE="$CONFIG_EXAMPLE"
        log_info "No user config found, reading aliases from example: $CONFIG_EXAMPLE"
    fi

    # Parse aliases from config (RA_ALIAS_<name>)
    while IFS= read -r line; do
        line="${line#"${line%%[![:space:]]*}"}"
        line="${line%"${line##*[![:space:]]}"}"
        [[ -z "$line" ]] && continue
        [[ "${line:0:1}" == "#" ]] && continue

        if [[ "$line" =~ ^(RA|HELIOS)_ALIAS_([A-Za-z0-9_-]+)=(.*)$ ]]; then
            alias_name="${BASH_REMATCH[2]}"
            alias_profiles="${BASH_REMATCH[3]}"
            alias_profiles="${alias_profiles%%#*}"
            alias_profiles="${alias_profiles%"${alias_profiles##*[![:space:]]}"}"
            # Strip quotes
            alias_profiles="${alias_profiles#\"}"
            alias_profiles="${alias_profiles%\"}"
            alias_profiles="${alias_profiles#\'}"
            alias_profiles="${alias_profiles%\'}"

            for prefix in "ra-"; do
                link_path="$PREFIX/${prefix}${alias_name}"
                if [[ -L "$link_path" ]]; then
                    canon_cur=$(readlink -f "$link_path" 2>/dev/null || readlink "$link_path")
                    canon_dest=$(readlink -f "$DEST_BIN" 2>/dev/null || echo "$DEST_BIN")
                    if [[ "$canon_cur" != "$canon_dest" ]]; then
                        if $FORCE; then
                            if $DRY_RUN; then
                                log_info "DRY-RUN: Would replace $link_path"
                            else
                                rm -f "$link_path"
                                if ln -s "$DEST_BIN" "$link_path"; then
                                    log_info "Created alias symlink: $link_path"
                                else
                                    log_warn "Failed to create $link_path"
                                fi
                            fi
                        else
                            log_warn "Alias symlink $link_path exists with different target (skipped)"
                        fi
                    fi
                elif [[ -e "$link_path" ]]; then
                    if $FORCE; then
                        if $DRY_RUN; then
                            log_info "DRY-RUN: Would replace $link_path"
                        else
                            rm -f "$link_path"
                            if ln -s "$DEST_BIN" "$link_path"; then
                                log_info "Created alias symlink (replaced): $link_path"
                            else
                                log_warn "Failed to create $link_path"
                            fi
                        fi
                    else
                        log_warn "$link_path exists and is not a symlink (skipped)"
                    fi
                else
                    if $DRY_RUN; then
                        log_info "DRY-RUN: Would create $link_path"
                    else
                        if ln -s "$DEST_BIN" "$link_path"; then
                            log_info "Created alias symlink: $link_path"
                        else
                            log_warn "Failed to create $link_path"
                        fi
                    fi
                fi
            done
        fi
    done < "$ALIAS_SOURCE"
fi

# Copy example config if no user config exists
USER_CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/ra"
USER_CONFIG_FILE="$USER_CONFIG_DIR/ra.conf"
LEGACY_HELIOS_CONFIG_FILE="${XDG_CONFIG_HOME:-$HOME/.config}/helios/helios.conf"
LEGACY_USER_CONFIG_FILE=""
if [[ -f "$LEGACY_HELIOS_CONFIG_FILE" ]]; then
    LEGACY_USER_CONFIG_FILE="$LEGACY_HELIOS_CONFIG_FILE"
fi
if [[ -n "$LEGACY_USER_CONFIG_FILE" && ! -f "$USER_CONFIG_FILE" ]]; then
    log_info "Legacy Helios config found at $LEGACY_USER_CONFIG_FILE; run 'ra migrate' to create $USER_CONFIG_FILE"
elif [[ ! -f "$USER_CONFIG_FILE" ]]; then
    if $DRY_RUN; then
        log_info "DRY-RUN: Would copy example config to $USER_CONFIG_FILE"
    else
        mkdir -p "$USER_CONFIG_DIR"
        cp "$CONFIG_EXAMPLE" "$USER_CONFIG_FILE" || log_warn "Failed to copy example config"
        log_info "Copied example config to $USER_CONFIG_FILE"
    fi
else
    log_info "User config already exists: $USER_CONFIG_FILE (not overwritten)"
fi

# PATH is changed only with --add-path. Otherwise print the line to add.
if [[ ":$PATH:" != *":$PREFIX:"* ]]; then
    path_line="export PATH=\"$PREFIX:\$PATH\""
    if ! $ADD_PATH; then
        log_info "$PREFIX is not in PATH. Add this line to your shell config:"
        log_info "    $path_line"
        log_info "Or rerun with --add-path to let the installer add it (a backup is made first)."
    else
        for rc_file in "$HOME/.bashrc" "$HOME/.zshrc"; do
            [[ -f "$rc_file" ]] || continue
            grep -Eq "^[[:space:]]*export[[:space:]]+PATH=" "$rc_file" \
                && grep -F "$PREFIX" "$rc_file" >/dev/null 2>&1 && continue
            if $DRY_RUN; then
                log_info "DRY-RUN: Would back up $rc_file and add $PREFIX to PATH"
                continue
            fi
            cp -p "$rc_file" "${rc_file}.ra-bak.$(date +%Y%m%d_%H%M%S)" || { log_error "Backup of $rc_file failed"; exit 1; }
            printf '\n# Added by ra installer\n%s\n' "$path_line" >> "$rc_file"
            log_info "Added $PREFIX to PATH in $rc_file"
        done
    fi
fi

log_info "Installation complete!"
log_info "Run 'ra --help' to get started"