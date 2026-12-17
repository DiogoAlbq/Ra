#!/usr/bin/env bash
# Automated test suite for ra (runs in isolated temp dirs with mocked tools)

set -euo pipefail

readonly REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
readonly SRC_RA_BIN="$REPO_ROOT/bin/ra"
readonly INSTALL_SH="$REPO_ROOT/install.sh"

if [[ -t 1 && -z "${NO_COLOR:-}" ]]; then
    readonly PASS_COLOR=$'\033[32m'
    readonly FAIL_COLOR=$'\033[31m'
    readonly INFO_COLOR=$'\033[34m'
    readonly RESET_COLOR=$'\033[0m'
else
    readonly PASS_COLOR="" FAIL_COLOR="" INFO_COLOR="" RESET_COLOR=""
fi

TESTS_RUN=0
TESTS_PASSED=0
TESTS_FAILED=0

TEST_ROOT=""
MOCK_BIN_DIR=""
RA_BIN=""

setup_test_env() {
    local var
    while IFS= read -r var; do
        [[ "$var" == RA_* || "$var" == RA_* || "$var" == HELIOS_* ]] && unset "$var"
    done < <(compgen -e)
    unset SteamAppId STEAM_APP_ID STEAM_COMPAT_DATA_PATH
    unset VK_LAYER_PATH VK_INSTANCE_LAYERS RA_OVERLAY_LAYER_DIR XDG_DATA_HOME
    unset MANGOHUD_CONFIG WAYLAND_DISPLAY DISPLAY XDG_SESSION_TYPE

    local test_tmp="$REPO_ROOT/.test-tmp"
    mkdir -p "$test_tmp"
    TEST_ROOT=$(mktemp -d "$test_tmp/ra_test.XXXXXX")
    MOCK_BIN_DIR="$TEST_ROOT/mock_bin"
    local bin_dir="$TEST_ROOT/bin"
    mkdir -p "$MOCK_BIN_DIR" "$bin_dir"

    cp "$SRC_RA_BIN" "$bin_dir/ra"
    chmod +x "$bin_dir/ra"
    RA_BIN="$bin_dir/ra"

    export PATH="$MOCK_BIN_DIR:/usr/local/bin:/usr/bin:/bin"
    export XDG_CONFIG_HOME="$TEST_ROOT/config"
    export XDG_CACHE_HOME="$TEST_ROOT/cache"
    export HOME="$TEST_ROOT/home"
    export RA_NVIDIA_PROC_DIR="$TEST_ROOT/no-nvidia"
    export RA_PCI_DEVICES_DIR="$TEST_ROOT/no-pci"
    export RA_POWER_SUPPLY_DIR="$TEST_ROOT/no-power"
    export RA_VULKAN_SYSTEM_DIRS=""
    mkdir -p "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME" "$HOME"

}

teardown_test_env() {
    unset SteamAppId STEAM_APP_ID STEAM_COMPAT_DATA_PATH || true
    [[ -n "$TEST_ROOT" && -d "$TEST_ROOT" ]] && rm -rf "$TEST_ROOT"
    TEST_ROOT=""
}

run_test() {
    local name="$1"
    local func="$2"
    TESTS_RUN=$((TESTS_RUN + 1))
    printf '%s[RUN]%s %s\n' "$INFO_COLOR" "$RESET_COLOR" "$name"
    local rc=0
    set +e
    ( set -euo pipefail; trap teardown_test_env EXIT; "$func" )
    rc=$?
    set -e
    if [[ $rc -eq 0 ]]; then
        printf '%s[PASS]%s %s\n' "$PASS_COLOR" "$RESET_COLOR" "$name"
        TESTS_PASSED=$((TESTS_PASSED + 1))
    else
        printf '%s[FAIL]%s %s\n' "$FAIL_COLOR" "$RESET_COLOR" "$name"
        TESTS_FAILED=$((TESTS_FAILED + 1))
    fi
}

assert_eq() {
    local expected="$1" actual="$2" msg="${3:-}"
    [[ "$expected" == "$actual" ]] || {
        echo "  Expected: '$expected'" >&2
        echo "  Actual:   '$actual'" >&2
        [[ -n "$msg" ]] && echo "  $msg" >&2
        return 1
    }
}

assert_contains() {
    local haystack="$1" needle="$2" msg="${3:-}"
    [[ "$haystack" == *"$needle"* ]] || {
        echo "  Expected to contain: '$needle'" >&2
        echo "  In: '$haystack'" >&2
        [[ -n "$msg" ]] && echo "  $msg" >&2
        return 1
    }
}

assert_not_contains() {
    local haystack="$1" needle="$2" msg="${3:-}"
    [[ "$haystack" != *"$needle"* ]] || {
        echo "  Expected NOT to contain: '$needle'" >&2
        echo "  In: '$haystack'" >&2
        [[ -n "$msg" ]] && echo "  $msg" >&2
        return 1
    }
}

create_mock_nvidia_smi() {
    local gpu_name="$1"
    cat > "$MOCK_BIN_DIR/nvidia-smi" <<EOF
#!/usr/bin/env bash
case "\$1" in
    --query-gpu=name) echo "$gpu_name" ;;
    --query-gpu=driver_version) echo "550.00" ;;
    *) exit 1 ;;
esac
EOF
    chmod +x "$MOCK_BIN_DIR/nvidia-smi"
}

remove_mock_nvidia_smi() {
    rm -f "$MOCK_BIN_DIR/nvidia-smi"
}

create_mock_sha256sum() {
    cat > "$MOCK_BIN_DIR/sha256sum" <<'EOF'
#!/usr/bin/env bash
echo "abcdef1234567890abcdef1234567890abcdef1234567890abcdef1234567890  $1"
EOF
    chmod +x "$MOCK_BIN_DIR/sha256sum"
}

create_fake_steam_lib() {
    local base="$1"
    local appid="$2"
    local installdir="$3"
    shift 3
    local -a dlls=("$@")

    local steamapps="$base/steamapps"
    mkdir -p "$steamapps/common/$installdir"

    cat > "$steamapps/libraryfolders.vdf" <<EOF
"libraryfolders"
{
	"0"
	{
		"path"	"$base"
	}
	"1"
	{
		"path"	"$base/extra_lib"
	}
}
EOF

    cat > "$steamapps/appmanifest_${appid}.acf" <<EOF
"AppState"
{
	"appid"		"$appid"
	"installdir"	"$installdir"
}
EOF

    local dll
    for dll in "${dlls[@]}"; do
        echo "fake dll content" > "$steamapps/common/$installdir/$dll"
    done

    mkdir -p "$base/extra_lib/steamapps"
}

# Syntax

test_syntax_check() {
    bash -n "$SRC_RA_BIN" || return 1
    bash -n "$INSTALL_SH" || return 1
    bash -n "${BASH_SOURCE[0]}" || return 1
}

# Subcommands

test_scan() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 4080"
    local output
    output=$("$RA_BIN" scan 2>&1) || return 1
    assert_contains "$output" "ra v0.1.0"
    assert_contains "$output" "RTX 4080"
    assert_contains "$output" "ada"
    teardown_test_env
}

test_installer_reads_current_ra_aliases() {
    setup_test_env
    mkdir -p "$XDG_CONFIG_HOME/ra"
    printf '%s\n' 'RA_ALIAS_test="performance"' > "$XDG_CONFIG_HOME/ra/ra.conf"
    local prefix="$TEST_ROOT/prefix" output
    output=$(bash "$INSTALL_SH" --prefix "$prefix" --create-aliases --dry-run 2>&1) || return 1
    assert_contains "$output" "Reading aliases from user config"
    assert_contains "$output" "Would create $prefix/ra-test"
    teardown_test_env
}

test_doctor_alias() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 3070"
    local output
    output=$("$RA_BIN" doctor 2>&1) || return 1
    assert_contains "$output" "ampere"
    teardown_test_env
}

test_modes() {
    setup_test_env
    local output
    output=$("$RA_BIN" modes 2>&1) || return 1
    assert_contains "$output" "BASE PROFILES:"
    assert_contains "$output" "META-PROFILES:"
    assert_contains "$output" "PROFILE COMPOSITION:"
    assert_contains "$output" "PRIORITY ORDER:"
    teardown_test_env
}

test_profiles_alias() {
    setup_test_env
    local output
    output=$("$RA_BIN" profiles 2>&1) || return 1
    assert_contains "$output" "BASE PROFILES:"
    teardown_test_env
}

test_version() {
    setup_test_env
    local output
    output=$("$RA_BIN" version 2>&1) || return 1
    assert_eq "ra v0.1.0" "$output"
    teardown_test_env
}

test_version_flags() {
    setup_test_env
    local flag output
    for flag in --version -V; do
        output=$("$RA_BIN" "$flag" 2>&1) || return 1
        assert_eq "ra v0.1.0" "$output"
    done
    teardown_test_env
}

test_help() {
    setup_test_env
    local output
    output=$("$RA_BIN" help 2>&1) || return 1
    assert_contains "$output" "USAGE:"
    assert_contains "$output" "PROFILE FLAGS:"
    assert_contains "$output" "GAMESCOPE OPTIONS (used with --mouse-fix)"
    assert_contains "$output" "--gamescope-fps=N"
    assert_not_contains "$output" "--mouse-fix-fps"
    assert_contains "$output" "SUBCOMMANDS:"
    assert_contains "$output" "SHADER CACHE:"
    assert_contains "$output" "10 GiB"
    assert_contains "$output" "VKD3D_SHADER_CACHE_PATH"
    assert_contains "$output" "AMD/Intel"
    assert_contains "$output" "ra --profile=ultra,-rt,-dlss"
    teardown_test_env
}

test_help_flags() {
    setup_test_env
    local flag output
    for flag in --help -h; do
        output=$("$RA_BIN" "$flag" 2>&1) || return 1
        assert_contains "$output" "USAGE:"
    done
    teardown_test_env
}

# Wrapper mode & execution

test_wrapper_basic() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 4080"
    local output
    output=$("$RA_BIN" --auto --full --dry-run -- echo "test game" 2>&1) || return 1
    assert_contains "$output" "DRY-RUN"
    assert_contains "$output" "VKD3D_CONFIG=dxr"
    assert_contains "$output" "PROTON_ENABLE_NVAPI=1"
    assert_contains "$output" "PROTON_NO_FSYNC=0"
    assert_contains "$output" "echo"
    assert_contains "$output" "test\\ game"
    teardown_test_env
}

test_wrapper_no_separator() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 4080"
    local output
    output=$("$RA_BIN" --auto --dry-run echo "test game" 2>&1) || return 1
    assert_contains "$output" "echo"
    assert_contains "$output" "test\\ game"
    teardown_test_env
}

test_wrapper_no_separator_keeps_game_options() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 4080"
    local output
    output=$("$RA_BIN" --auto --dry-run echo --config game.cfg --overlay=invalid -v 2>&1) || return 1
    assert_contains "$output" "echo --config game.cfg --overlay=invalid -v"
    assert_not_contains "$output" "Invalid --overlay"
    teardown_test_env
}

test_wrapper_preserves_internal_dashdash() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 4080"
    local output
    output=$("$RA_BIN" --auto --dry-run -- reaper arg1 -- game_arg1 game_arg2 2>&1) || return 1
    assert_contains "$output" "reaper arg1 -- game_arg1 game_arg2"
    teardown_test_env
}

test_wrapper_direct_flags_auto_no_rt() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 4080"
    local output
    output=$("$RA_BIN" --auto --no-rt --dry-run -- echo test 2>&1) || return 1
    assert_contains "$output" "PROTON_NO_FSYNC=0"
    assert_not_contains "$output" "PROTON_ENABLE_NVAPI"
    assert_not_contains "$output" "VKD3D_CONFIG=dxr"
    assert_contains "$output" "__GL_SHADER_DISK_CACHE=1"
    teardown_test_env
}

test_wrapper_profile_flag() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 4080"
    local output
    output=$("$RA_BIN" --profile=auto,-rt --dry-run -- echo test 2>&1) || return 1
    assert_contains "$output" "PROTON_NO_FSYNC=0"
    assert_not_contains "$output" "PROTON_ENABLE_NVAPI"
    assert_not_contains "$output" "VKD3D_CONFIG=dxr"
    assert_contains "$output" "__GL_SHADER_DISK_CACHE=1"
    teardown_test_env
}

test_wrapper_repeated_profile_flags_combine() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 4080"
    local output
    output=$("$RA_BIN" --profile=full --profile=-rt --dry-run -- echo test 2>&1) || return 1
    assert_contains "$output" "PROTON_ENABLE_NVAPI=1"
    assert_not_contains "$output" "VKD3D_CONFIG=dxr"
    teardown_test_env
}

test_wrapper_unknown_flag_errors() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 4080"
    local output
    output=$("$RA_BIN" --unknown-flag --dry-run -- echo test 2>&1) && return 1
    assert_contains "$output" "Unknown flag"
    teardown_test_env
}

test_wrapper_missing_command_errors() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 4080"
    local output
    output=$("$RA_BIN" --auto 2>&1) && return 1
    assert_contains "$output" "No game command"
    teardown_test_env
}

test_wrapper_verbose_output() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 4080"
    local output
    output=$("$RA_BIN" --auto --verbose --dry-run -- echo test 2>&1) || return 1
    assert_contains "$output" "Resolved profiles"
    assert_contains "$output" "GPU tier"
    assert_contains "$output" "Expanded base profiles"
    assert_contains "$output" "Environment variables"
    teardown_test_env
}

test_profile_vars_separate_env_args() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 4080"
    local output
    output=$("$RA_BIN" --rt -- sh -c 'printf "VKD3D=%s|HIDE=%s\n" "$VKD3D_CONFIG" "$PROTON_HIDE_NVIDIA_GPU"' 2>&1) || return 1
    assert_eq "VKD3D=dxr|HIDE=0" "$output"
    teardown_test_env
}

test_custom_profile_multiple_vars() {
    setup_test_env
    local config_file="$XDG_CONFIG_HOME/ra/ra.conf"
    mkdir -p "$(dirname "$config_file")"
    cat > "$config_file" <<'EOF'
RA_PROFILE_mycustom="FOO_TEST=alpha with spaces BAR_TEST=beta"
EOF
    local output
    output=$("$RA_BIN" --profile=mycustom -- sh -c 'printf "%s:%s\n" "$FOO_TEST" "$BAR_TEST"' 2>&1) || return 1
    assert_eq "alpha with spaces:beta" "$output"
    teardown_test_env
}

# GPU tier detection

test_gpu_tier_blackwell() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 5090"
    local output
    output=$("$RA_BIN" --auto --verbose --dry-run -- echo test 2>&1) || return 1
    assert_contains "$output" "blackwell"
    teardown_test_env
}

test_gpu_tier_ada() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 4080"
    local output
    output=$("$RA_BIN" --auto --verbose --dry-run -- echo test 2>&1) || return 1
    assert_contains "$output" "ada"
    teardown_test_env
}

test_gpu_tier_ampere() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 3070"
    local output
    output=$("$RA_BIN" --auto --verbose --dry-run -- echo test 2>&1) || return 1
    assert_contains "$output" "ampere"
    teardown_test_env
}

test_gpu_tier_turing() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 2060"
    local output
    output=$("$RA_BIN" --auto --verbose --dry-run -- echo test 2>&1) || return 1
    assert_contains "$output" "turing"
    teardown_test_env
}

test_gpu_tier_pre_rtx() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce GTX 1080 Ti"
    local output
    output=$("$RA_BIN" --auto --verbose --dry-run -- echo test 2>&1) || return 1
    assert_contains "$output" "pre_rtx"
    assert_contains "$output" "__GL_SHADER_DISK_CACHE=1"
    assert_not_contains "$output" "PROTON_ENABLE_NVAPI"
    assert_not_contains "$output" "VKD3D_CONFIG"
    teardown_test_env
}

test_gpu_tier_none() {
    setup_test_env
    printf '#!/usr/bin/env bash\nexit 1\n' > "$MOCK_BIN_DIR/nvidia-smi"
    chmod +x "$MOCK_BIN_DIR/nvidia-smi"
    mkdir -p "$RA_NVIDIA_PROC_DIR/gpus/gpu0"
    printf 'Model: NVIDIA GeForce RTX 5070\n' > "$RA_NVIDIA_PROC_DIR/gpus/gpu0/information"
    local output
    output=$("$RA_BIN" --quality --verbose --dry-run -- echo test 2>&1) || return 1
    assert_contains "$output" "Detected GPU: NVIDIA GeForce RTX 5070"
    assert_contains "$output" "VKD3D_CONFIG=dxr"
    teardown_test_env
}

test_gpu_tier_workstation_ampere() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA RTX A6000"
    local output
    output=$("$RA_BIN" --auto --verbose --dry-run -- echo test 2>&1) || return 1
    assert_contains "$output" "GPU tier: ampere"
    teardown_test_env
}

tier_of() {
    local name="$1" expected="$2" output
    create_mock_nvidia_smi "$name"
    output=$("$RA_BIN" --auto --verbose --dry-run -- echo test 2>&1) || return 1
    assert_contains "$output" "GPU tier: $expected"
}

test_gpu_tier_table() {
    setup_test_env
    tier_of "Quadro RTX 5000" turing || return 1
    tier_of "NVIDIA RTX 4000 Ada Generation" ada || return 1
    tier_of "Quadro RTX 4000" turing || return 1
    tier_of "NVIDIA GeForce RTX 3050" ampere || return 1
    tier_of "NVIDIA GeForce RTX 4060 Laptop GPU" ada || return 1
    tier_of "NVIDIA GeForce RTX 2060" turing || return 1
    tier_of "NVIDIA GeForce RTX 5070" blackwell || return 1
    tier_of "NVIDIA GeForce RTX" rtx_generic || return 1
    tier_of "NVIDIA GeForce GTX 1650" pre_rtx || return 1
    teardown_test_env
}

test_gpu_vendor_profiles_amd_and_intel() {
    setup_test_env
    mkdir -p "$XDG_CONFIG_HOME/ra"
    printf 'RA_GPU_VENDOR="amd"\n' > "$XDG_CONFIG_HOME/ra/ra.conf"

    local amd_output
    amd_output=$("$RA_BIN" --quality --verbose --dry-run -- echo test 2>&1) || return 1
    assert_contains "$amd_output" "GPU tier: amd"
    assert_contains "$amd_output" "VKD3D_CONFIG=dxr"
    assert_contains "$amd_output" "DXVK_GPLASYNC=1"
    assert_contains "$amd_output" "VKD3D_SHADER_CACHE_PATH="
    assert_not_contains "$amd_output" "NVAPI"
    assert_not_contains "$amd_output" "__GL_SHADER_DISK_CACHE"
    assert_not_contains "$amd_output" "__GL_MaxFramesAllowed"

    mkdir -p "$TEST_ROOT/layer"
    : > "$TEST_ROOT/layer/libra_overlay.so"
    : > "$TEST_ROOT/layer/VkLayer_ra_overlay.json"
    local overlay_output
    overlay_output=$(RA_OVERLAY_LAYER_DIR="$TEST_ROOT/layer" \
        "$RA_BIN" --quality --overlay=native --dry-run -- echo test 2>&1) || return 1
    assert_contains "$overlay_output" "VK_INSTANCE_LAYERS=VK_LAYER_RA_overlay"
    assert_not_contains "$overlay_output" "PROTON_DLSS_INDICATOR"

    printf 'RA_GPU_VENDOR="amd"\nRA_DLSS_PRESET="preset_k"\n' > "$XDG_CONFIG_HOME/ra/ra.conf"
    local dlss_output
    dlss_output=$("$RA_BIN" --dlss --dry-run -- echo test 2>&1) || return 1
    assert_contains "$dlss_output" "DLSS/NGX profiles require an NVIDIA GPU"
    assert_not_contains "$dlss_output" "PROTON_ENABLE_NVAPI"
    assert_not_contains "$dlss_output" "DXVK_NVAPI_DRS_SETTINGS"
    assert_not_contains "$dlss_output" "_nvngx.dll"

    printf 'RA_GPU_VENDOR="intel"\n' > "$XDG_CONFIG_HOME/ra/ra.conf"
    local intel_output
    intel_output=$("$RA_BIN" --quality --verbose --dry-run -- echo test 2>&1) || return 1
    assert_contains "$intel_output" "GPU tier: intel"
    assert_contains "$intel_output" "VKD3D_CONFIG=dxr"
    assert_not_contains "$intel_output" "PROTON_ENABLE_NVAPI"
    assert_not_contains "$intel_output" "PROTON_ENABLE_NGX_UPDATER"

    local info_output
    info_output=$("$RA_BIN" info 2>&1) || return 1
    assert_contains "$info_output" "GPU vendor"
    assert_contains "$info_output" "intel"
    assert_contains "$info_output" "Available"
    assert_contains "$info_output" "Unsupported"
    assert_contains "$info_output" "NVAPI/NGX profiles require an NVIDIA GPU"
    teardown_test_env
}

test_battery_profile_applies_on_amd_gpu() {
    setup_test_env
    mkdir -p "$XDG_CONFIG_HOME/ra" "$RA_POWER_SUPPLY_DIR/BAT0"
    cat > "$XDG_CONFIG_HOME/ra/ra.conf" <<'EOF'
RA_GPU_VENDOR="amd"
RA_DEFAULT_PROFILES="auto"
RA_BATTERY_PROFILE="rt"
EOF
    printf 'Battery\n' > "$RA_POWER_SUPPLY_DIR/BAT0/type"
    printf 'Discharging\n' > "$RA_POWER_SUPPLY_DIR/BAT0/status"
    local output
    output=$("$RA_BIN" --dry-run -- echo test 2>&1) || return 1
    assert_contains "$output" "Battery discharging"
    assert_contains "$output" "VKD3D_CONFIG=dxr"
    teardown_test_env
}

test_invalid_gpu_vendor_override_fails() {
    setup_test_env
    mkdir -p "$XDG_CONFIG_HOME/ra"
    printf 'RA_GPU_VENDOR="qualcomm"\n' > "$XDG_CONFIG_HOME/ra/ra.conf"
    local output
    if output=$("$RA_BIN" --help 2>&1); then
        teardown_test_env
        return 1
    fi
    assert_contains "$output" "RA_GPU_VENDOR must be auto, nvidia, amd, or intel"
    teardown_test_env
}

test_games_is_deprecated_alias() {
    setup_test_env
    local output
    output=$("$RA_BIN" games 2>&1) || return 1
    assert_contains "$output" "'games' is deprecated"
    assert_contains "$output" "ra overrides"
    teardown_test_env
}

test_installer_does_not_touch_rc_without_flag() {
    setup_test_env
    local home="$TEST_ROOT/home"
    mkdir -p "$home"
    printf 'export FOO=1\n' > "$home/.bashrc"
    local before
    before=$(cat "$home/.bashrc")
    HOME="$home" PREFIX="$TEST_ROOT/bin" bash "$REPO_ROOT/install.sh" >/dev/null 2>&1 || return 1
    [[ "$(cat "$home/.bashrc")" == "$before" ]] || return 1
    teardown_test_env
}

test_installer_requires_force_to_replace_binary() {
    setup_test_env
    local source="$TEST_ROOT/source" prefix="$TEST_ROOT/prefix"
    mkdir -p "$source/bin" "$prefix"
    cp "$INSTALL_SH" "$source/install.sh"
    cp "$SRC_RA_BIN" "$source/bin/ra"
    cp "$REPO_ROOT/ra.conf.example" "$source/ra.conf.example"
    printf 'existing binary\n' > "$prefix/ra"

    local output
    if output=$(HOME="$HOME" bash "$source/install.sh" --prefix "$prefix" 2>&1); then
        teardown_test_env
        return 1
    fi
    assert_contains "$output" "use --force to overwrite"
    assert_eq "existing binary" "$(cat "$prefix/ra")"

    HOME="$HOME" bash "$source/install.sh" --prefix "$prefix" --force >/dev/null 2>&1 || return 1
    cmp -s "$SRC_RA_BIN" "$prefix/ra" || return 1

    printf 'external target\n' > "$TEST_ROOT/external-ra"
    ln -sf "$TEST_ROOT/external-ra" "$prefix/ra"
    HOME="$HOME" bash "$source/install.sh" --prefix "$prefix" --force >/dev/null 2>&1 || return 1
    cmp -s "$SRC_RA_BIN" "$prefix/ra" || return 1
    assert_eq "external target" "$(cat "$TEST_ROOT/external-ra")"
    teardown_test_env
}

test_migrate_reports_steam_helios_options() {
    setup_test_env
    local vdf_dir="$HOME/.local/share/Steam/userdata/1234/config"
    mkdir -p "$vdf_dir"
    printf '%s\n' '"LaunchOptions"  "helios --auto -- %command%"' > "$vdf_dir/localconfig.vdf"
    local output
    output=$("$RA_BIN" migrate --dry-run 2>&1) || return 1
    assert_contains "$output" "still reference 'helios'"
    teardown_test_env
}

# Profile composition & anticheat filter

test_profile_composition_ultra_minus_latency_rt() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 4080"
    local output
    output=$("$RA_BIN" --profile=ultra,-latency,-rt --verbose --dry-run -- echo test 2>&1) || return 1
    assert_contains "$output" "PROTON_ENABLE_NVAPI=1"
    assert_not_contains "$output" "VKD3D_CONFIG=dxr"
    assert_not_contains "$output" "__GL_MaxFramesAllowed=1"
    teardown_test_env
}

test_profile_composition_unknown_token_warns() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 4080"
    local output
    output=$("$RA_BIN" --profile=auto,invalid_token --dry-run -- echo test 2>&1) || return 1
    assert_contains "$output" "Unknown profile token"
    assert_contains "$output" "invalid_token"
    teardown_test_env
}

test_anticheat_filters_meta_profiles() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 4080"
    export SteamAppId=730
    local output
    output=$("$RA_BIN" --ultra --verbose --dry-run -- echo test 2>&1) || return 1
    assert_contains "$output" "Competitive game detected"
    assert_not_contains "$output" "VKD3D_CONFIG=dxr"
    assert_not_contains "$output" "PROTON_ENABLE_NVAPI"
    assert_not_contains "$output" "DXVK_GPLASYNC"
    assert_contains "$output" "__GL_SHADER_DISK_CACHE=1"
    assert_contains "$output" "PROTON_NO_FSYNC=0"
    teardown_test_env
}

test_unsafe_flag_bypasses_anticheat() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 4080"
    export SteamAppId=730
    local output
    output=$("$RA_BIN" --unsafe --ultra --dry-run -- echo test 2>&1) || return 1
    assert_not_contains "$output" "Competitive game detected"
    assert_contains "$output" "VKD3D_CONFIG=dxr"
    assert_contains "$output" "PROTON_ENABLE_NVAPI=1"
    teardown_test_env
}

# Config parser security

test_config_rejects_command_substitution() {
    setup_test_env
    local config_file="$XDG_CONFIG_HOME/ra/ra.conf"
    mkdir -p "$(dirname "$config_file")"
    cat > "$config_file" <<'EOF'
RA_DEFAULT_PROFILES="$(touch /tmp/hacked)"
EOF
    local output
    output=$("$RA_BIN" --auto --dry-run -- echo test 2>&1) || return 1
    assert_contains "$output" "rejected value with shell metacharacters"
    teardown_test_env
}

test_config_rejects_backticks() {
    setup_test_env
    local config_file="$XDG_CONFIG_HOME/ra/ra.conf"
    mkdir -p "$(dirname "$config_file")"
    cat > "$config_file" <<'EOF'
RA_DEFAULT_PROFILES="`touch /tmp/hacked`"
EOF
    local output
    output=$("$RA_BIN" --auto --dry-run -- echo test 2>&1) || return 1
    assert_contains "$output" "rejected value with shell metacharacters"
    teardown_test_env
}

test_config_rejects_semicolon_and_pipe() {
    setup_test_env
    local config_file="$XDG_CONFIG_HOME/ra/ra.conf"
    mkdir -p "$(dirname "$config_file")"
    cat > "$config_file" <<'EOF'
RA_DEFAULT_PROFILES="auto; rm -rf /"
RA_APP_123="auto | cat /etc/passwd"
EOF
    local output
    output=$("$RA_BIN" --auto --dry-run -- echo test 2>&1) || return 1
    assert_contains "$output" "rejected value with shell metacharacters"
    teardown_test_env
}

test_config_ignores_malformed_lines() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 4080"
    local config_file="$XDG_CONFIG_HOME/ra/ra.conf"
    mkdir -p "$(dirname "$config_file")"
    cat > "$config_file" <<'EOF'
INVALID LINE
RA_DEFAULT_PROFILES="perf"
=NO_KEY
KEY_NO_EQUALS
EOF
    local output
    output=$("$RA_BIN" --verbose --dry-run -- echo test 2>&1) || return 1
    assert_contains "$output" "__GL_SHADER_DISK_CACHE=1"
    teardown_test_env
}

test_config_rejects_invalid_keys_and_quoted_values() {
    setup_test_env
    local config_file="$XDG_CONFIG_HOME/ra/ra.conf" output
    mkdir -p "$(dirname "$config_file")"
    cat > "$config_file" <<'EOF'
RA_DEFAULT_PROFILES="auto"
RA_PROFILE_bad[$(id)]="rt"
RA_PROFILE_quote='CUSTOM_VALUE=a"b'
RA_PROFILE_unbalanced="rt
EOF
    output=$("$RA_BIN" --dry-run -- echo test 2>&1) || return 1
    assert_contains "$output" "rejected invalid key"
    assert_contains "$output" "rejected value"
    assert_contains "$output" "unbalanced quotes"
    assert_contains "$output" "PROTON_NO_FSYNC=0"
    teardown_test_env
}

test_missing_config_fails_and_dry_run_creates_no_lock() {
    setup_test_env
    local output
    output=$("$RA_BIN" --config "$TEST_ROOT/missing.conf" info 2>&1) && return 1
    assert_contains "$output" "Config file not found"
    "$RA_BIN" --dry-run set 123 auto >/dev/null 2>&1 || return 1
    [[ ! -e "$XDG_CONFIG_HOME/ra/ra.conf.lock" ]] || return 1
    mkdir -p "$XDG_CONFIG_HOME/ra"
    printf 'RA_DEFAULT_PROFILES="auto"\n' > "$XDG_CONFIG_HOME/ra/ra.conf"
    "$RA_BIN" info >/dev/null 2>&1 || return 1
    [[ ! -e "$XDG_CONFIG_HOME/ra/ra.conf.lock" ]] || return 1
    teardown_test_env
}

test_dry_run_has_no_export_dll_or_cache_side_effects() {
    setup_test_env
    local export_file="$TEST_ROOT/export.conf" dll_file="$TEST_ROOT/game.dll"
    "$RA_BIN" --dry-run export "$export_file" >/dev/null 2>&1 || return 1
    [[ ! -e "$export_file" ]] || return 1
    printf 'original\n' > "$dll_file"
    "$RA_BIN" --dry-run dll backup "$dll_file" >/dev/null 2>&1 || return 1
    compgen -G "$dll_file.bak.*" >/dev/null && return 1
    "$RA_BIN" --auto --dry-run -- echo test >/dev/null 2>&1 || return 1
    [[ ! -e "$XDG_CACHE_HOME/ra" ]] || return 1
    teardown_test_env
}
# Priority order & symlinks

test_priority_cli_over_alias() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 4080"
    local bin_dir
    bin_dir=$(dirname "$RA_BIN")
    ln -sf "$RA_BIN" "$bin_dir/ra-testalias"

    local config_file="$XDG_CONFIG_HOME/ra/ra.conf"
    mkdir -p "$(dirname "$config_file")"
    cat > "$config_file" <<'EOF'
RA_ALIAS_testalias="perf"
EOF

    local output
    output=$("$bin_dir/ra-testalias" --auto --dry-run -- echo test 2>&1) || return 1
    assert_contains "$output" "PROTON_NO_FSYNC=0"
    assert_not_contains "$output" "PROTON_ENABLE_NVAPI"
    assert_not_contains "$output" "VKD3D_CONFIG=dxr"
    teardown_test_env
}

test_hx_and_alias_symlinks() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 4080"
    local bin_dir
    bin_dir=$(dirname "$RA_BIN")
    ln -sf "$RA_BIN" "$bin_dir/hx-fast"
    ln -sf "$RA_BIN" "$bin_dir/helios_alias_fast"

    local config_file="$XDG_CONFIG_HOME/ra/ra.conf"
    mkdir -p "$(dirname "$config_file")"
    cat > "$config_file" <<'EOF'
RA_ALIAS_fast="latency"
EOF

    local out1 out2
    out1=$("$bin_dir/hx-fast" --dry-run -- echo test 2>&1) || return 1
    out2=$("$bin_dir/helios_alias_fast" --dry-run -- echo test 2>&1) || return 1
    assert_contains "$out1" "__GL_MaxFramesAllowed=1"
    assert_contains "$out2" "__GL_MaxFramesAllowed=1"
    teardown_test_env
}

test_priority_alias_over_appid() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 4080"
    local bin_dir
    bin_dir=$(dirname "$RA_BIN")
    ln -sf "$RA_BIN" "$bin_dir/ra-aliaswin"

    local config_file="$XDG_CONFIG_HOME/ra/ra.conf"
    mkdir -p "$(dirname "$config_file")"
    cat > "$config_file" <<'EOF'
RA_ALIAS_aliaswin="dlss,perf"
RA_APP_12345="rt,perf"
EOF

    export SteamAppId=12345
    local output
    output=$("$bin_dir/ra-aliaswin" --dry-run -- echo test 2>&1) || return 1
    assert_contains "$output" "PROTON_ENABLE_NVAPI=1"
    assert_not_contains "$output" "VKD3D_CONFIG=dxr"
    teardown_test_env
}

test_priority_appid_over_default() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 4080"
    local config_file="$XDG_CONFIG_HOME/ra/ra.conf"
    mkdir -p "$(dirname "$config_file")"
    cat > "$config_file" <<'EOF'
RA_DEFAULT_PROFILES="perf"
RA_APP_12345="dlss,rt"
EOF

    export SteamAppId=12345
    local output
    output=$("$RA_BIN" --dry-run -- echo test 2>&1) || return 1
    assert_contains "$output" "PROTON_ENABLE_NVAPI=1"
    assert_contains "$output" "VKD3D_CONFIG=dxr"
    assert_not_contains "$output" "DXVK_ASYNC=1"
    teardown_test_env
}

test_priority_default_over_auto() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 4080"
    local config_file="$XDG_CONFIG_HOME/ra/ra.conf"
    mkdir -p "$(dirname "$config_file")"
    cat > "$config_file" <<'EOF'
RA_DEFAULT_PROFILES="perf,latency"
EOF

    local output
    output=$("$RA_BIN" --dry-run -- echo test 2>&1) || return 1
    assert_contains "$output" "__GL_SHADER_DISK_CACHE=1"
    assert_contains "$output" "__GL_MaxFramesAllowed=1"
    assert_not_contains "$output" "PROTON_ENABLE_NVAPI"
    teardown_test_env
}

test_priority_steam_compat_data_path() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 4080"
    local config_file="$XDG_CONFIG_HOME/ra/ra.conf"
    mkdir -p "$(dirname "$config_file")"
    cat > "$config_file" <<'EOF'
RA_APP_999999="latency"
EOF

    export STEAM_COMPAT_DATA_PATH="/home/user/.steam/steam/steamapps/compatdata/999999"
    local output
    output=$("$RA_BIN" --dry-run -- echo test 2>&1) || return 1
    assert_contains "$output" "__GL_MaxFramesAllowed=1"
    teardown_test_env
}

# Set/Unset/Games/Alias/Link

test_set_unset_games() {
    setup_test_env
    local config_file="$XDG_CONFIG_HOME/ra/ra.conf"
    mkdir -p "$(dirname "$config_file")"

    "$RA_BIN" set 12345 "ultra" 2>&1 || return 1
    grep -q 'RA_APP_12345="ultra"' "$config_file" || return 1

    local output
    output=$("$RA_BIN" games 2>&1) || return 1
    assert_contains "$output" "12345"
    assert_contains "$output" "ultra"

    "$RA_BIN" unset 12345 2>&1 || return 1
    ! grep -q 'RA_APP_12345' "$config_file" || return 1

    output=$("$RA_BIN" games 2>&1) || return 1
    assert_contains "$output" "No game overrides"
    teardown_test_env
}

test_alias_set_list_unset() {
    setup_test_env
    local config_file="$XDG_CONFIG_HOME/ra/ra.conf"
    mkdir -p "$(dirname "$config_file")"

    "$RA_BIN" alias set my-alias "dlss,perf" 2>&1 || return 1
    grep -q 'RA_ALIAS_my-alias="dlss,perf"' "$config_file" || return 1

    local output
    output=$("$RA_BIN" alias list 2>&1) || return 1
    assert_contains "$output" "my-alias"
    assert_contains "$output" "dlss,perf"

    "$RA_BIN" alias unset my-alias 2>&1 || return 1
    ! grep -q 'RA_ALIAS_my-alias' "$config_file" || return 1
    teardown_test_env
}

test_alias_name_validation() {
    setup_test_env
    local output
    output=$("$RA_BIN" alias set "invalid name" "perf" 2>&1) && return 1
    assert_contains "$output" "must match"
    teardown_test_env
}

test_link_unlink_links() {
    setup_test_env
    local bin_dir
    bin_dir=$(dirname "$RA_BIN")
    local link_path="$bin_dir/ra-mylink"

    "$RA_BIN" link mylink "perf,latency" 2>&1 || return 1
    [[ -L "$link_path" ]] || return 1
    [[ "$(readlink "$link_path")" == "$RA_BIN" ]] || return 1

    local list_out
    list_out=$("$RA_BIN" links 2>&1) || return 1
    assert_contains "$list_out" "mylink"

    local config_file="$XDG_CONFIG_HOME/ra/ra.conf"
    grep -q 'RA_ALIAS_mylink="perf,latency"' "$config_file" || return 1

    "$RA_BIN" unlink mylink --purge 2>&1 || return 1
    [[ ! -L "$link_path" ]] || return 1
    ! grep -q 'RA_ALIAS_mylink' "$config_file" || return 1

    # Refuse overwrite of non-symlink regular file
    echo "regular" > "$bin_dir/ra-existing"
    local err_out
    err_out=$("$RA_BIN" link existing 2>&1) && return 1
    assert_contains "$err_out" "not a symlink"
    teardown_test_env
}

test_link_commands_use_invoked_prefix_for_symlinks() {
    setup_test_env
    local prefix="$TEST_ROOT/prefix" link
    mkdir -p "$prefix"
    ln -s "$RA_BIN" "$prefix/ra"
    link="$prefix/ra-custom"
    "$prefix/ra" link custom >/dev/null 2>&1 || return 1
    [[ -L "$link" ]] || return 1
    local output
    output=$("$prefix/ra" links 2>&1) || return 1
    assert_contains "$output" "custom"
    "$prefix/ra" unlink --purge custom >/dev/null 2>&1 || return 1
    [[ ! -e "$link" && ! -L "$link" ]] || return 1
    teardown_test_env
}

# Diff, Export, Import

test_diff_shows_differences() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 4080"
    local output
    output=$("$RA_BIN" diff auto ultra 2>&1) || return 1
    assert_contains "$output" "Diff:"
    assert_contains "$output" "VKD3D_CONFIG"
    teardown_test_env
}

test_export_and_import() {
    setup_test_env
    local config_file="$XDG_CONFIG_HOME/ra/ra.conf"
    mkdir -p "$(dirname "$config_file")"
    cat > "$config_file" <<'EOF'
RA_DEFAULT_PROFILES="auto"
RA_APP_111="old"
EOF

    local out
    out=$("$RA_BIN" export 2>&1) || return 1
    assert_contains "$out" 'RA_APP_111="old"'

    local import_file="$TEST_ROOT/import.conf"
    cat > "$import_file" <<'EOF'
RA_APP_111="updated"
RA_APP_222="new"
INVALID_KEY="value"
RA_APP_123="bad;command"
EOF

    "$RA_BIN" import "$import_file" --merge 2>&1 || return 1
    grep -q 'RA_DEFAULT_PROFILES="auto"' "$config_file" || return 1
    grep -q 'RA_APP_111="updated"' "$config_file" || return 1
    grep -q 'RA_APP_222="new"' "$config_file" || return 1
    ! grep -q 'RA_APP_111="old"' "$config_file" || return 1
    ! grep -q 'INVALID_KEY' "$config_file" || return 1
    ! grep -q 'RA_APP_123' "$config_file" || return 1

    "$RA_BIN" import "$import_file" --replace 2>&1 || return 1
    ! grep -q 'RA_DEFAULT_PROFILES' "$config_file" || return 1
    grep -q 'RA_APP_222="new"' "$config_file" || return 1
    teardown_test_env
}

# DLL management

test_dll_list_backup_swap_restore() {
    setup_test_env
    create_mock_sha256sum

    local dll_dir="$TEST_ROOT/dlls"
    mkdir -p "$dll_dir/subdir"
    printf 'MZoriginal' > "$dll_dir/nvngx_dlss.dll"
    printf 'streamline' > "$dll_dir/sl.dlss.dll"
    printf 'uppercase' > "$dll_dir/NVNGX_DLSS_v2.DLL"
    python3 -c '
data = bytearray(128)
data[0:2] = b"MZ"
data[60:64] = (64).to_bytes(4, "little")
data[64:68] = b"PE\x00\x00"
data[68:70] = (0x8664).to_bytes(2, "little")
data[86:88] = (0x2000).to_bytes(2, "little")
open("'"$TEST_ROOT"'/new.dll", "wb").write(data)
'
    printf 'NOT_PE' > "$TEST_ROOT/bad.dll"
    python3 -c '
data = bytearray(128)
data[0:2] = b"MZ"
data[60:64] = (64).to_bytes(4, "little")
data[64:68] = b"PE\x00\x00"
data[68:70] = (0x8664).to_bytes(2, "little")
open("'"$TEST_ROOT"'/not_dll.dll", "wb").write(data)
'

    local list_out
    list_out=$("$RA_BIN" dll list "$dll_dir" 2>&1) || return 1
    assert_contains "$list_out" "nvngx_dlss.dll"
    assert_contains "$list_out" "sl.dlss.dll"
    assert_contains "$list_out" "NVNGX_DLSS_v2.DLL"
    assert_contains "$list_out" "abcdef1234567890"

    local bad_out
    bad_out=$("$RA_BIN" dll swap "$dll_dir/nvngx_dlss.dll" "$TEST_ROOT/bad.dll" 2>&1) && return 1
    assert_contains "$bad_out" "missing MZ magic"
    bad_out=$("$RA_BIN" dll swap "$dll_dir/nvngx_dlss.dll" "$TEST_ROOT/not_dll.dll" 2>&1) && return 1
    assert_contains "$bad_out" "IMAGE_FILE_DLL flag missing"

    "$RA_BIN" dll swap "$dll_dir/nvngx_dlss.dll" "$TEST_ROOT/new.dll" 2>&1 || return 1
    [[ $(stat -c%s "$dll_dir/nvngx_dlss.dll") -eq 128 ]] || return 1

    "$RA_BIN" dll restore "$dll_dir/nvngx_dlss.dll" 2>&1 || return 1
    [[ "$(cat "$dll_dir/nvngx_dlss.dll")" == "MZoriginal" ]] || return 1
    teardown_test_env
}

# Autotune

test_autotune_cases() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 4080"
    local steam_base="$HOME/.local/share/Steam"
    create_fake_steam_lib "$steam_base" 12345 "GameDir" "nvngx_dlss.dll" "d3d12.dll"

    local output
    output=$("$RA_BIN" autotune 12345 --yes 2>&1) || return 1
    assert_contains "$output" "DLSS=true"
    assert_contains "$output" "DX12=true"
    grep -q 'RA_APP_12345="dlss,rt,perf"' "$XDG_CONFIG_HOME/ra/ra.conf" || return 1

    local dlss_only="$TEST_ROOT/dlss_only"
    mkdir -p "$dlss_only"
    touch "$dlss_only/nvngx_dlss.dll"
    output=$("$RA_BIN" autotune 999 --dir "$dlss_only" 2>&1) || return 1
    assert_contains "$output" "Recommendation: dlss,perf"

    local dx12_only="$TEST_ROOT/dx12_only"
    mkdir -p "$dx12_only"
    touch "$dx12_only/d3d12.dll"
    output=$("$RA_BIN" autotune 999 --dir "$dx12_only" 2>&1) || return 1
    assert_contains "$output" "Recommendation: perf"
    teardown_test_env
}

# Fail-open guarantees & run subcommand

test_failopen_cases() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 4080"
    local bin_dir
    bin_dir=$(dirname "$RA_BIN")
    ln -sf "$RA_BIN" "$bin_dir/ra-missingalias"

    local out
    out=$("$bin_dir/ra-missingalias" --dry-run -- echo test 2>&1) || return 1
    assert_contains "$out" "not found in config"
    assert_contains "$out" "PROTON_NO_FSYNC=0"

    out=$("$RA_BIN" --profile=invalid_token --dry-run -- echo test 2>&1) || return 1
    assert_contains "$out" "Unknown profile token"

    out=$("$RA_BIN" run --auto --dry-run -- echo test 2>&1) || return 1
    assert_contains "$out" "PROTON_NO_FSYNC=0"

    # Verify child process keeps default space/tab/newline IFS
    out=$("$RA_BIN" --auto -- sh -c 'printf "%s" "$IFS" | od -An -tx1 | tr -d " \n"' 2>/dev/null) || return 1
    assert_eq "20090a" "$out"

    teardown_test_env
}

test_global_flags_before_subcommand() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 4080"
    local custom_config="$TEST_ROOT/custom.conf"
    echo 'RA_DEFAULT_PROFILES="perf,latency"' > "$custom_config"

    local output
    output=$("$RA_BIN" --verbose scan 2>&1) || return 1
    assert_contains "$output" "ra v0.1.0"

    output=$("$RA_BIN" --config "$custom_config" --dry-run -- echo test 2>&1) || return 1
    assert_contains "$output" "__GL_SHADER_DISK_CACHE=1"
    assert_contains "$output" "__GL_MaxFramesAllowed=1"
    assert_not_contains "$output" "PROTON_ENABLE_NVAPI"
    teardown_test_env
}

main() {
    echo "Ra Test Suite"
    echo

    run_test "Syntax check (bash -n)" test_syntax_check
    run_test "Subcommand: scan" test_scan
    run_test "Subcommand: doctor alias" test_doctor_alias
    run_test "Subcommand: modes" test_modes
    run_test "Subcommand: profiles alias" test_profiles_alias
    run_test "Subcommand: version" test_version
    run_test "Subcommand: --version / -V" test_version_flags
    run_test "Subcommand: help" test_help
    run_test "Subcommand: --help / -h" test_help_flags
    run_test "Wrapper: basic with -- separator" test_wrapper_basic
    run_test "Wrapper: no separator" test_wrapper_no_separator
    run_test "Wrapper: no separator preserves wrapper-like game options" test_wrapper_no_separator_keeps_game_options
    run_test "Wrapper: preserves internal --" test_wrapper_preserves_internal_dashdash
    run_test "Wrapper: auto=performance with --no-rt" test_wrapper_direct_flags_auto_no_rt
    run_test "Wrapper: --profile=auto,-rt" test_wrapper_profile_flag
    run_test "Wrapper: repeated --profile flags combine" test_wrapper_repeated_profile_flags_combine
    run_test "Wrapper: unknown flag errors" test_wrapper_unknown_flag_errors
    run_test "Wrapper: missing command errors" test_wrapper_missing_command_errors
    run_test "Wrapper: verbose output" test_wrapper_verbose_output
    run_test "Exec: env vars passed as separate args" test_profile_vars_separate_env_args
    run_test "Exec: custom profile multiple vars" test_custom_profile_multiple_vars
    run_test "GPU: RTX 5090 -> blackwell" test_gpu_tier_blackwell
    run_test "GPU: RTX 4080 -> ada" test_gpu_tier_ada
    run_test "GPU: RTX 3070 -> ampere" test_gpu_tier_ampere
    run_test "GPU: RTX 2060 -> turing" test_gpu_tier_turing
    run_test "GPU: GTX 1080 Ti -> pre_rtx" test_gpu_tier_pre_rtx
    run_test "GPU: procfs fallback when nvidia-smi fails" test_gpu_tier_none
    run_test "GPU: workstation RTX A6000 -> ampere" test_gpu_tier_workstation_ampere
    run_test "GPU: tier table (Quadro, Ada, GeForce, laptop)" test_gpu_tier_table
    run_test "GPU vendors: AMD and Intel safe profiles" test_gpu_vendor_profiles_amd_and_intel
    run_test "Battery profile applies on AMD systems" test_battery_profile_applies_on_amd_gpu
    run_test "GPU vendor: invalid override errors" test_invalid_gpu_vendor_override_fails
    run_test "Deprecated: games alias warns" test_games_is_deprecated_alias
    run_test "Installer: rc files untouched without --add-path" test_installer_does_not_touch_rc_without_flag
    run_test "Installer: --force required to replace existing binary" test_installer_requires_force_to_replace_binary
    run_test "Installer: reads aliases from current Ra config" test_installer_reads_current_ra_aliases
    run_test "Migrate: reports old Steam launch options" test_migrate_reports_steam_helios_options
    run_test "Profile composition: ultra,-latency,-rt" test_profile_composition_ultra_minus_latency_rt
    run_test "Profile composition: unknown token warns" test_profile_composition_unknown_token_warns
    run_test "Anticheat: filters expanded meta-profiles" test_anticheat_filters_meta_profiles
    run_test "Anticheat: --unsafe bypasses filter" test_unsafe_flag_bypasses_anticheat
    run_test "Config: rejects command substitution" test_config_rejects_command_substitution
    run_test "Config: rejects backticks" test_config_rejects_backticks
    run_test "Config: rejects semicolon and pipe" test_config_rejects_semicolon_and_pipe
    run_test "Config: ignores malformed lines" test_config_ignores_malformed_lines
    run_test "Config: rejects invalid keys and quoted values" test_config_rejects_invalid_keys_and_quoted_values
    run_test "Config: missing override fails and dry-run creates no lock" test_missing_config_fails_and_dry_run_creates_no_lock
    run_test "Dry-run: export, DLL backup, and cache are side-effect-free" test_dry_run_has_no_export_dll_or_cache_side_effects
    run_test "Priority: CLI > alias" test_priority_cli_over_alias
    run_test "Priority: legacy hx-* and helios_alias_* symlinks" test_hx_and_alias_symlinks
    run_test "Priority: alias > AppID" test_priority_alias_over_appid
    run_test "Priority: AppID > default" test_priority_appid_over_default
    run_test "Priority: default > auto" test_priority_default_over_auto
    run_test "Priority: STEAM_COMPAT_DATA_PATH" test_priority_steam_compat_data_path
    run_test "Commands: set/unset/games" test_set_unset_games
    run_test "Commands: alias set/list/unset" test_alias_set_list_unset
    run_test "Commands: alias name validation" test_alias_name_validation
    run_test "Commands: link/links/unlink" test_link_unlink_links
    run_test "Links: use invoked prefix when ra is a symlink" test_link_commands_use_invoked_prefix_for_symlinks
    run_test "Commands: diff" test_diff_shows_differences
    run_test "Commands: export and import" test_export_and_import
    run_test "Commands: dll list/swap/restore" test_dll_list_backup_swap_restore
    run_test "Commands: autotune" test_autotune_cases
    run_test "Fail-open, run subcommand, IFS isolation" test_failopen_cases
    run_test "Global flags before subcommand" test_global_flags_before_subcommand

    run_test "Config: edits keep comments and unknown lines" test_set_preserves_comments_and_unknown_lines
    run_test "Config: unset removes only the target key" test_unset_removes_only_target_key
    run_test "Config: --dry-run set writes nothing" test_dry_run_set_writes_nothing
    run_test "Config: concurrent edits are serialized" test_concurrent_config_edits_are_serialized
    run_test "Config: invalid profile spec rejected, file kept" test_set_rejects_invalid_profile_and_keeps_file
    run_test "Legacy: helios.conf read when new config is missing" test_legacy_config_is_read_when_ra_conf_missing
    run_test "Legacy: Ra config takes precedence over Helios" test_ra_config_takes_precedence_over_helios
    run_test "Legacy: writes refused until migrate" test_set_refuses_while_only_legacy_config_exists
    run_test "Migrate: copies and renames keys, keeps legacy" test_migrate_copies_and_renames_keys
    run_test "Import: merge keeps unrelated lines" test_import_merge_keeps_unrelated_lines
    run_test "Import: replace makes a backup" test_import_replace_creates_backup

    run_test "Info: wayland session and desktop" test_info_session_wayland
    run_test "Info: unknown session is not a failure" test_info_session_unknown_is_not_failure
    run_test "Info: compat tool read from config.vdf" test_info_compat_tool_read_from_config_vdf
    run_test "Info: compat tool unset reports unable to determine" test_info_compat_tool_unset_is_unable_to_determine
    run_test "Info: libinput lists pointer devices only" test_info_libinput_lists_pointer_devices

    run_test "Mouse fix: wraps with gamescope cursor grab" test_mouse_fix_wraps_with_gamescope
    run_test "Mouse fix: windowed and borderless modes" test_mouse_fix_windowed_and_borderless_modes
    run_test "Mouse fix: scale and game resolution" test_mouse_fix_scale_and_game_resolution
    run_test "Mouse fix: refuses missing scale option" test_mouse_fix_refuses_missing_scale_option
    run_test "Mouse fix: rejects bad resolution" test_mouse_fix_rejects_bad_resolution
    run_test "Mouse fix: detects monitor with xrandr" test_mouse_fix_detects_monitor_with_xrandr
    run_test "Info: gamescope and monitor section" test_info_shows_gamescope_and_monitor_sections
    run_test "Mouse fix: blocked for competitive AppIDs" test_mouse_fix_blocked_for_competitive_appid
    run_test "Mouse fix: refuses gamescope without the flag" test_mouse_fix_refuses_gamescope_without_flag
    run_test "Mouse fix: off by default" test_mouse_fix_off_by_default
    run_test "Mouse fix: extra gamescope options and CLI overrides" test_mouse_fix_extra_options_and_cli_overrides
    run_test "Gamescope: CLI negations override config" test_gamescope_cli_negations_override_config
    run_test "Mouse fix: wayland mode sets PROTON_ENABLE_WAYLAND" test_mouse_fix_wayland_mode
    run_test "Mouse fix: rejects bad sensitivity and fps" test_mouse_fix_rejects_bad_sens_and_fps
    run_test "DLSS: quality includes NGX and DLSS preset sets DRS" test_dlss_quality_ngx_and_preset
    run_test "Autotune: detects Streamline sl.dlss.dll" test_autotune_streamline
    run_test "Autotune: accepts options before AppID and respects AMD" test_autotune_flags_before_appid_and_amd_recommendation
    run_test "Profiles: canonical presets and previous aliases" test_performance_profiles
    run_test "RE9: exact launch options enable DXR" test_re9_launch_options_enable_dxr
    run_test "Overlay: native uses Ra Vulkan layer when installed" test_native_overlay_uses_installed_vulkan_layer
    run_test "Overlay: native uses standard Vulkan layer directory" test_native_overlay_uses_standard_layer_directory
    run_test "Overlay: native finds home layer with custom XDG data" test_native_overlay_finds_home_layer_outside_custom_xdg_path
    run_test "Overlay: native mode sets DXVK_HUD and VKD3D_HUD" test_overlay_native
    run_test "Overlay: native Vulkan layer is scoped inside Gamescope" test_native_overlay_is_applied_inside_gamescope
    run_test "Overlay: auto MangoHud falls back without Gamescope --mangoapp" test_auto_mangohud_falls_back_when_gamescope_lacks_mangoapp
    run_test "Overlay: mangohud mode wraps command and sets MANGOHUD_CONFIG" test_overlay_mangohud
    run_test "Overlay: detailed preset includes resource graphs and controls" test_overlay_detailed_preset
    run_test "Info: config.vdf compat tool with spaces" test_config_vdf_with_spaces
    run_test "Wrapper: no separator preserves game flags" test_wrapper_no_separator_preserves_game_flags
    run_test "Profile composition: --no-rt preserves resolved base profile" test_no_rt_preserves_default_profile
    run_test "Installer: --help documents --add-path" test_installer_help_lists_add_path
    run_test "Installer: normalizes trailing prefix slashes" test_installer_normalizes_prefix_slashes

    echo
    echo "Results: $TESTS_PASSED passed, $TESTS_FAILED failed, $TESTS_RUN total"
    [[ $TESTS_FAILED -eq 0 ]] || exit 1
}

test_set_preserves_comments_and_unknown_lines() {
    setup_test_env
    local cfg="$XDG_CONFIG_HOME/ra/ra.conf"
    mkdir -p "$(dirname "$cfg")"
    printf '%s\n' '# my notes, keep this' 'RA_DEFAULT_PROFILES="auto"' 'MY_NOTE="unknown"' 'RA_APP_730="competitive"' > "$cfg"
    "$RA_BIN" set 1091500 ultra >/dev/null 2>&1 || return 1
    grep -qxF '# my notes, keep this' "$cfg" || return 1
    grep -qxF 'MY_NOTE="unknown"' "$cfg" || return 1
    grep -qxF 'RA_APP_730="competitive"' "$cfg" || return 1
    grep -qxF 'RA_APP_1091500="ultra"' "$cfg" || return 1
    teardown_test_env
}

test_unset_removes_only_target_key() {
    setup_test_env
    local cfg="$XDG_CONFIG_HOME/ra/ra.conf"
    mkdir -p "$(dirname "$cfg")"
    printf '%s\n' '# keep' 'RA_APP_730="competitive"' 'RA_APP_1091500="ultra"' 'NOTE="x"' > "$cfg"
    "$RA_BIN" unset 730 >/dev/null 2>&1 || return 1
    if grep -q 'RA_APP_730' "$cfg"; then return 1; fi
    grep -qxF '# keep' "$cfg" || return 1
    grep -qxF 'RA_APP_1091500="ultra"' "$cfg" || return 1
    grep -qxF 'NOTE="x"' "$cfg" || return 1
    teardown_test_env
}

test_dry_run_set_writes_nothing() {
    setup_test_env
    local cfg="$XDG_CONFIG_HOME/ra/ra.conf"
    mkdir -p "$(dirname "$cfg")"
    printf '%s\n' 'RA_APP_730="competitive"' > "$cfg"
    local before
    before=$(cat "$cfg")
    "$RA_BIN" --dry-run set 999 perf >/dev/null 2>&1 || return 1
    [[ "$(cat "$cfg")" == "$before" ]] || return 1
    teardown_test_env
}

test_concurrent_config_edits_are_serialized() {
    setup_test_env
    local appid
    for appid in 1001 1002 1003 1004 1005 1006; do
        "$RA_BIN" set "$appid" fsync >/dev/null 2>&1 &
    done
    wait
    for appid in 1001 1002 1003 1004 1005 1006; do
        grep -q "^RA_APP_${appid}=\"fsync\"$" "$XDG_CONFIG_HOME/ra/ra.conf" || return 1
    done
    teardown_test_env
}

test_set_rejects_invalid_profile_and_keeps_file() {
    setup_test_env
    local cfg="$XDG_CONFIG_HOME/ra/ra.conf"
    mkdir -p "$(dirname "$cfg")"
    printf '%s\n' 'RA_APP_730="competitive"' > "$cfg"
    local before
    before=$(cat "$cfg")
    if "$RA_BIN" set 5 'perf$(id)' >/dev/null 2>&1; then return 1; fi
    [[ "$(cat "$cfg")" == "$before" ]] || return 1
    teardown_test_env
}

test_legacy_config_is_read_when_ra_conf_missing() {
    setup_test_env
    mkdir -p "$XDG_CONFIG_HOME/helios"
    printf '%s\n' 'HELIOS_APP_730="ultra"' > "$XDG_CONFIG_HOME/helios/helios.conf"
    local out
    out=$("$RA_BIN" games 2>&1) || return 1
    [[ "$out" == *$'730\tultra'* ]] || return 1
    teardown_test_env
}

test_ra_config_takes_precedence_over_helios() {
    setup_test_env
    mkdir -p "$XDG_CONFIG_HOME/ra" "$XDG_CONFIG_HOME/helios"
    printf '%s\n' 'RA_APP_730="quality"' > "$XDG_CONFIG_HOME/ra/ra.conf"
    printf '%s\n' 'HELIOS_APP_730="performance"' > "$XDG_CONFIG_HOME/helios/helios.conf"
    local output
    output=$("$RA_BIN" games 2>&1) || return 1
    [[ "$output" == *$'730\tquality'* ]] || return 1
    teardown_test_env
}

test_set_refuses_while_only_legacy_config_exists() {
    setup_test_env
    mkdir -p "$XDG_CONFIG_HOME/helios"
    printf '%s\n' 'HELIOS_APP_730="ultra"' > "$XDG_CONFIG_HOME/helios/helios.conf"
    if "$RA_BIN" set 999 perf >/dev/null 2>&1; then return 1; fi
    [[ ! -f "$XDG_CONFIG_HOME/ra/ra.conf" ]] || return 1
    teardown_test_env
}

test_migrate_copies_and_renames_keys() {
    setup_test_env
    mkdir -p "$XDG_CONFIG_HOME/helios"
    local legacy="$XDG_CONFIG_HOME/helios/helios.conf"
    printf '%s\n' '# legacy note' 'HELIOS_APP_730="competitive"' 'HELIOS_PROFILE_custom="FOO_TEST=alpha"' 'NOTE="x"' > "$legacy"
    "$RA_BIN" migrate >/dev/null 2>&1 || return 1
    local new="$XDG_CONFIG_HOME/ra/ra.conf"
    grep -qxF '# legacy note' "$new" || return 1
    grep -qxF 'RA_APP_730="competitive"' "$new" || return 1
    grep -qxF 'RA_PROFILE_custom="FOO_TEST=alpha"' "$new" || return 1
    grep -qxF 'NOTE="x"' "$new" || return 1
    grep -qxF 'HELIOS_APP_730="competitive"' "$legacy" || return 1
    if "$RA_BIN" migrate >/dev/null 2>&1; then return 1; fi
    teardown_test_env
}

test_import_merge_keeps_unrelated_lines() {
    setup_test_env
    local cfg="$XDG_CONFIG_HOME/ra/ra.conf"
    mkdir -p "$(dirname "$cfg")"
    printf '%s\n' '# keep' 'RA_APP_730="competitive"' 'NOTE="x"' > "$cfg"
    local src="$TEST_ROOT/import.conf"
    printf '%s\n' 'RA_APP_1091500="ultra"' > "$src"
    "$RA_BIN" import "$src" --merge >/dev/null 2>&1 || return 1
    grep -qxF '# keep' "$cfg" || return 1
    grep -qxF 'NOTE="x"' "$cfg" || return 1
    grep -qxF 'RA_APP_730="competitive"' "$cfg" || return 1
    grep -qxF 'RA_APP_1091500="ultra"' "$cfg" || return 1
    teardown_test_env
}

test_import_replace_creates_backup() {
    setup_test_env
    local cfg="$XDG_CONFIG_HOME/ra/ra.conf"
    mkdir -p "$(dirname "$cfg")"
    printf '%s\n' 'RA_APP_730="competitive"' > "$cfg"
    local src="$TEST_ROOT/import.conf"
    printf '%s\n' 'RA_APP_1091500="ultra"' > "$src"
    "$RA_BIN" import "$src" --replace >/dev/null 2>&1 || return 1
    local backups
    backups=$(ls "$cfg".bak.* 2>/dev/null | wc -l)
    [[ "$backups" -ge 1 ]] || return 1
    teardown_test_env
}

write_compat_vdf() {
    local dir="$HOME/.local/share/Steam/config"
    mkdir -p "$dir"
    cat > "$dir/config.vdf" << 'VDF'
"InstallConfigStore"
{
    "Software"
    {
        "Valve"
        {
            "Steam"
            {
                "CompatToolMapping"
                {
                    "730"
                    {
                        "name"		"proton_experimental"
                        "config"		""
                    }
                }
            }
        }
    }
}
VDF
}

test_info_session_wayland() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 4070"
    local output
    output=$(WAYLAND_DISPLAY=wayland-0 XDG_SESSION_TYPE=wayland XDG_CURRENT_DESKTOP=KDE "$RA_BIN" info 2>&1) || return 1
    assert_contains "$output" "Session          Supported            wayland"
    assert_contains "$output" "Desktop          Supported            KDE"
    teardown_test_env
}

test_info_session_unknown_is_not_failure() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 4070"
    local output
    output=$(env -u WAYLAND_DISPLAY -u DISPLAY -u XDG_SESSION_TYPE -u XDG_CURRENT_DESKTOP "$RA_BIN" info 2>&1) || return 1
    assert_contains "$output" "Unable to determine"
    assert_not_contains "$output" "Unsupported"
    teardown_test_env
}

test_info_compat_tool_read_from_config_vdf() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 4070"
    write_compat_vdf
    local output
    output=$("$RA_BIN" info 2>&1) || return 1
    assert_contains "$output" "AppID 730"
    assert_contains "$output" "proton_experimental"
    teardown_test_env
}

test_info_compat_tool_unset_is_unable_to_determine() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 4070"
    mkdir -p "$HOME/.local/share/Steam/config"
    echo '"InstallConfigStore" { }' > "$HOME/.local/share/Steam/config/config.vdf"
    local output
    output=$("$RA_BIN" info 2>&1) || return 1
    assert_contains "$output" "Unable to determine"
    teardown_test_env
}

test_info_libinput_lists_pointer_devices() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 4070"
    local bin_dir="$TEST_ROOT/fakebin"
    mkdir -p "$bin_dir"
    cat > "$bin_dir/libinput" << 'SH'
#!/usr/bin/env bash
cat << 'OUT'
Device:           Logitech G502
Capabilities:     pointer

Device:           AT Keyboard
Capabilities:     keyboard
OUT
SH
    chmod +x "$bin_dir/libinput"
    local output
    output=$(PATH="$bin_dir:$PATH" "$RA_BIN" info 2>&1) || return 1
    assert_contains "$output" "Pointer devices  Available            Logitech G502"
    assert_not_contains "$output" "AT Keyboard"
    teardown_test_env
}

test_mouse_fix_refuses_gamescope_without_flag() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 4070"
    local bin_dir="$TEST_ROOT/fakebin"
    mkdir -p "$bin_dir"
    printf '%s\n' '#!/usr/bin/env bash' 'echo "  --fullscreen"' > "$bin_dir/gamescope"
    chmod +x "$bin_dir/gamescope"
    export SteamAppId=1091500
    if PATH="$bin_dir:$PATH" "$RA_BIN" --mouse-fix --dry-run -- echo test >/dev/null 2>&1; then
        unset SteamAppId; return 1
    fi
    unset SteamAppId
    teardown_test_env
}


test_mouse_fix_off_by_default() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 4070"
    local output
    output=$("$RA_BIN" --dry-run -- echo test 2>&1) || return 1
    assert_not_contains "$output" "gamescope"
    teardown_test_env
}

# Fake gamescope that lists every option the wrapper may use.
create_fake_gamescope() {
    local dir="$1" extra_help="${2:-}"
    mkdir -p "$dir"
    cat > "$dir/gamescope" << GS
#!/usr/bin/env bash
if [[ "\${1:-}" == "--help" ]]; then
cat << 'HELP'
usage: gamescope [options...] -- [command...]
  -w, --nested-width game width
  -h, --nested-height game height
  -W, --output-width output width
  -H, --output-height output height
  -S, --scaling integer | stretch
  -F, --filter fsr | nis
  -b, --borderless make the window borderless
  -f, --fullscreen make the window fullscreen
  -s, --mouse-sensitivity multiplier
  -r, --nested-refresh rate
  -o, --nested-unfocused-refresh rate
  --adaptive-sync enable VRR
  --hdr-enabled enable HDR
  --mangoapp enable mangohud
  --force-grab-cursor grab the cursor
$extra_help
HELP
fi
if [[ "\${1:-}" == "--version" ]]; then echo "gamescope 3.14 (fake)"; fi
GS
    chmod +x "$dir/gamescope"
}

test_mouse_fix_wraps_with_gamescope() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 4070"
    create_fake_gamescope "$TEST_ROOT/fakebin"
    mkdir -p "$XDG_CONFIG_HOME/ra"
    printf 'RA_GAMESCOPE_OUTPUT="2560x1440"\n' > "$XDG_CONFIG_HOME/ra/ra.conf"
    local output
    export SteamAppId=1091500
    output=$(env -u WAYLAND_DISPLAY -u DISPLAY PATH="$TEST_ROOT/fakebin:$PATH" "$RA_BIN" --mouse-fix --dry-run -- echo test 2>&1) || { unset SteamAppId; return 1; }
    assert_contains "$output" "gamescope -W 2560 -H 1440 -f --force-grab-cursor -- echo test"
    unset SteamAppId
    teardown_test_env
}

test_mouse_fix_blocked_for_competitive_appid() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 4070"
    create_fake_gamescope "$TEST_ROOT/fakebin"
    export SteamAppId=730
    if PATH="$TEST_ROOT/fakebin:$PATH" "$RA_BIN" --mouse-fix --dry-run -- echo test >/dev/null 2>&1; then
        unset SteamAppId; return 1
    fi
    local output
    output=$(env -u WAYLAND_DISPLAY -u DISPLAY PATH="$TEST_ROOT/fakebin:$PATH" "$RA_BIN" --mouse-fix --unsafe --dry-run -- echo test 2>&1) || { unset SteamAppId; return 1; }
    assert_contains "$output" "gamescope -f --force-grab-cursor -- echo test"
    unset SteamAppId
    teardown_test_env
}


test_mouse_fix_windowed_and_borderless_modes() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 4070"
    create_fake_gamescope "$TEST_ROOT/fakebin"
    mkdir -p "$XDG_CONFIG_HOME/ra"
    printf 'RA_GAMESCOPE_OUTPUT="1920x1080"\nRA_GAMESCOPE_MODE="borderless"\n' > "$XDG_CONFIG_HOME/ra/ra.conf"
    local output
    export SteamAppId=1091500
    output=$(env -u WAYLAND_DISPLAY -u DISPLAY PATH="$TEST_ROOT/fakebin:$PATH" "$RA_BIN" --mouse-fix --dry-run -- echo test 2>&1) || { unset SteamAppId; return 1; }
    assert_contains "$output" "gamescope -W 1920 -H 1080 -b --force-grab-cursor"
    printf 'RA_GAMESCOPE_OUTPUT="1920x1080"\nRA_GAMESCOPE_MODE="windowed"\n' > "$XDG_CONFIG_HOME/ra/ra.conf"
    output=$(env -u WAYLAND_DISPLAY -u DISPLAY PATH="$TEST_ROOT/fakebin:$PATH" "$RA_BIN" --mouse-fix --dry-run -- echo test 2>&1) || { unset SteamAppId; return 1; }
    assert_contains "$output" "gamescope -W 1920 -H 1080 --force-grab-cursor"
    assert_not_contains "$output" " -f "
    unset SteamAppId
    teardown_test_env
}


test_mouse_fix_scale_and_game_resolution() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 4070"
    create_fake_gamescope "$TEST_ROOT/fakebin"
    mkdir -p "$XDG_CONFIG_HOME/ra"
    printf 'RA_GAMESCOPE_OUTPUT="2560x1440"\nRA_GAMESCOPE_GAME="1920x1080"\nRA_GAMESCOPE_SCALE="integer"\n' > "$XDG_CONFIG_HOME/ra/ra.conf"
    local output
    export SteamAppId=1091500
    output=$(env -u WAYLAND_DISPLAY -u DISPLAY PATH="$TEST_ROOT/fakebin:$PATH" "$RA_BIN" --mouse-fix --dry-run -- echo test 2>&1) || { unset SteamAppId; return 1; }
    assert_contains "$output" "gamescope -W 2560 -H 1440 -w 1920 -h 1080 -S integer -f --force-grab-cursor"
    unset SteamAppId
    teardown_test_env
}


test_mouse_fix_refuses_missing_scale_option() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 4070"
    local bin_dir="$TEST_ROOT/fakebin"
    mkdir -p "$bin_dir"
    cat > "$bin_dir/gamescope" << 'GS'
#!/usr/bin/env bash
if [[ "${1:-}" == "--help" ]]; then
cat << 'HELP'
  -W, --output-width output width
  -H, --output-height output height
  -b, --borderless make the window borderless
  -f, --fullscreen make the window fullscreen
  -s, --mouse-sensitivity multiplier
  -r, --nested-refresh rate
  -o, --nested-unfocused-refresh rate
  --adaptive-sync enable VRR
  --hdr-enabled enable HDR
  --mangoapp enable mangohud
  --force-grab-cursor grab the cursor
HELP
fi
GS
    chmod +x "$bin_dir/gamescope"
    mkdir -p "$XDG_CONFIG_HOME/ra"
    printf 'RA_GAMESCOPE_OUTPUT="2560x1440"\nRA_GAMESCOPE_SCALE="fsr"\n' > "$XDG_CONFIG_HOME/ra/ra.conf"
    export SteamAppId=1091500
    local output
    if output=$(env -u WAYLAND_DISPLAY -u DISPLAY PATH="$bin_dir:$PATH" "$RA_BIN" --mouse-fix --dry-run -- echo test 2>&1); then
        unset SteamAppId; return 1
    fi
    assert_contains "$output" "no -F option"
    unset SteamAppId
    teardown_test_env
}


test_mouse_fix_rejects_bad_resolution() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 4070"
    create_fake_gamescope "$TEST_ROOT/fakebin"
    mkdir -p "$XDG_CONFIG_HOME/ra"
    printf 'RA_GAMESCOPE_OUTPUT="big"\n' > "$XDG_CONFIG_HOME/ra/ra.conf"
    export SteamAppId=1091500
    if env -u WAYLAND_DISPLAY -u DISPLAY PATH="$TEST_ROOT/fakebin:$PATH" "$RA_BIN" --mouse-fix --dry-run -- echo test >/dev/null 2>&1; then
        unset SteamAppId; return 1
    fi
    unset SteamAppId
    teardown_test_env
}


test_mouse_fix_detects_monitor_with_xrandr() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 4070"
    create_fake_gamescope "$TEST_ROOT/fakebin"
    cat > "$TEST_ROOT/fakebin/xrandr" << 'SH'
#!/usr/bin/env bash
cat << 'OUT'
Screen 0: minimum 8 x 8, current 1920 x 1080
DP-1 connected primary 1920x1080+0+0
   1920x1080     60.00*+  59.94
   1280x720      60.00
OUT
SH
    chmod +x "$TEST_ROOT/fakebin/xrandr"
    mkdir -p "$XDG_CONFIG_HOME/ra"
    rm -f "$XDG_CONFIG_HOME/ra/ra.conf"
    local output
    export SteamAppId=1091500
    output=$(env -u WAYLAND_DISPLAY DISPLAY=:0 PATH="$TEST_ROOT/fakebin:$PATH" "$RA_BIN" --mouse-fix --dry-run -- echo test 2>&1) || { unset SteamAppId; return 1; }
    assert_contains "$output" "gamescope -W 1920 -H 1080 -f --force-grab-cursor"
    unset SteamAppId
    teardown_test_env
}


test_info_shows_gamescope_and_monitor_sections() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 4070"
    create_fake_gamescope "$TEST_ROOT/fakebin"
    local output
    output=$(env -u WAYLAND_DISPLAY -u DISPLAY PATH="$TEST_ROOT/fakebin:$PATH" "$RA_BIN" info 2>&1) || return 1
    assert_contains "$output" "Gamescope and display:"
    assert_contains "$output" "Gamescope"
    assert_contains "$output" "Monitor"
    teardown_test_env
}

test_mouse_fix_extra_options_and_cli_overrides() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 4070"
    create_fake_gamescope "$TEST_ROOT/fakebin"
    mkdir -p "$XDG_CONFIG_HOME/ra"
    cat > "$XDG_CONFIG_HOME/ra/ra.conf" << 'CONF'
RA_GAMESCOPE_OUTPUT="2560x1440"
RA_GAMESCOPE_SENSITIVITY="1.5"
RA_GAMESCOPE_FPS="144"
RA_GAMESCOPE_UNFOCUSED_FPS="30"
RA_GAMESCOPE_ADAPTIVE_SYNC="1"
RA_GAMESCOPE_HDR="1"
RA_GAMESCOPE_MANGOHUD="1"
CONF
    local output
    export SteamAppId=1091500
    output=$(env -u WAYLAND_DISPLAY -u DISPLAY PATH="$TEST_ROOT/fakebin:$PATH" "$RA_BIN" --mouse-fix --dry-run -- echo test 2>&1) || { unset SteamAppId; return 1; }
    assert_contains "$output" "gamescope -W 2560 -H 1440 -s 1.5 -r 144 -o 30 --adaptive-sync --hdr-enabled --mangoapp -f --force-grab-cursor -- echo test"

    output=$(env -u WAYLAND_DISPLAY -u DISPLAY PATH="$TEST_ROOT/fakebin:$PATH" "$RA_BIN" --mouse-fix --gamescope-mode=borderless --gamescope-sens=0.8 --gamescope-fps=120 --dry-run -- echo test 2>&1) || { unset SteamAppId; return 1; }
    assert_contains "$output" "gamescope -W 2560 -H 1440 -s 0.8 -r 120 -o 30 --adaptive-sync --hdr-enabled --mangoapp -b --force-grab-cursor -- echo test"
    if env -u WAYLAND_DISPLAY -u DISPLAY PATH="$TEST_ROOT/fakebin:$PATH" "$RA_BIN" --mouse-fix --mouse-fix-fps=120 --dry-run -- echo test >/dev/null 2>&1; then
        unset SteamAppId; return 1
    fi
    unset SteamAppId
    teardown_test_env
}

test_gamescope_cli_negations_override_config() {
    setup_test_env
    create_fake_gamescope "$TEST_ROOT/fakebin"
    mkdir -p "$XDG_CONFIG_HOME/ra"
    cat > "$XDG_CONFIG_HOME/ra/ra.conf" <<'EOF'
RA_GAMESCOPE_ADAPTIVE_SYNC="1"
RA_GAMESCOPE_HDR="1"
RA_GAMESCOPE_MANGOHUD="1"
EOF
    local output
    output=$(PATH="$TEST_ROOT/fakebin:$PATH" "$RA_BIN" --mouse-fix --no-gamescope-vrr \
        --no-gamescope-hdr --no-gamescope-mangohud --dry-run -- echo test 2>&1) || return 1
    assert_not_contains "$output" "--adaptive-sync"
    assert_not_contains "$output" "--hdr-enabled"
    assert_not_contains "$output" "--mangoapp"
    teardown_test_env
}

test_mouse_fix_wayland_mode() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 4070"
    local output
    export SteamAppId=1091500
    output=$("$RA_BIN" --mouse-fix=wayland --dry-run -- echo test 2>&1) || { unset SteamAppId; return 1; }
    assert_contains "$output" "PROTON_ENABLE_WAYLAND=1"
    assert_contains "$output" "does not force cursor capture"
    assert_not_contains "$output" "--force-grab-cursor"
    unset SteamAppId
    teardown_test_env
}


test_mouse_fix_rejects_bad_sens_and_fps() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 4070"
    create_fake_gamescope "$TEST_ROOT/fakebin"
    export SteamAppId=1091500
    if env -u WAYLAND_DISPLAY -u DISPLAY PATH="$TEST_ROOT/fakebin:$PATH" "$RA_BIN" --mouse-fix --gamescope-sens=abc --dry-run -- echo test >/dev/null 2>&1; then
        unset SteamAppId; return 1
    fi
    if env -u WAYLAND_DISPLAY -u DISPLAY PATH="$TEST_ROOT/fakebin:$PATH" "$RA_BIN" --mouse-fix --gamescope-fps=0 --dry-run -- echo test >/dev/null 2>&1; then
        unset SteamAppId; return 1
    fi
    unset SteamAppId
    teardown_test_env
}


test_overlay_detailed_preset() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 4080"
    printf '#!/usr/bin/env bash\nexec "$@"\n' > "$MOCK_BIN_DIR/mangohud"
    chmod +x "$MOCK_BIN_DIR/mangohud"

    local output
    output=$(env -u MANGOHUD_CONFIG "$RA_BIN" --auto --overlay=mangohud --dry-run -- echo test 2>&1) || return 1
    assert_contains "$output" "cpu_stats"
    assert_contains "$output" "ram"
    assert_contains "$output" "vram"
    assert_contains "$output" "graphs=gpu_load,cpu_load,vram,ram,cpu_temp,gpu_temp"
    assert_contains "$output" "table_columns=2"
    assert_contains "$output" "toggle_hud=Shift_R+F12"
    assert_contains "$output" "toggle_hud_position=Shift_R+F11"

    teardown_test_env
}

test_re9_launch_options_enable_dxr() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 5070"
    export SteamAppId=3764200

    local output
    output=$("$RA_BIN" --ultra --ultra --overlay=native --dry-run -- %command% /WineDetectionEnabled:False 2>&1) || return 1
    assert_contains "$output" "VKD3D_CONFIG=dxr"
    assert_contains "$output" "VKD3D_FEATURE_LEVEL=12_2"
    assert_contains "$output" "PROTON_HIDE_NVIDIA_GPU=0"
    assert_contains "$output" "DXVK_HUD=fps,frametimes,gpuload,memory,api,compiler,version"
    assert_contains "$output" "/WineDetectionEnabled:False"
    teardown_test_env
}

test_native_overlay_uses_installed_vulkan_layer() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 4080"
    local layer_dir="$TEST_ROOT/overlay"
    mkdir -p "$layer_dir"
    : > "$layer_dir/libra_overlay.so"
    : > "$layer_dir/VkLayer_ra_overlay.json"

    local output
    output=$(RA_OVERLAY_LAYER_DIR="$layer_dir" \
        VK_LAYER_PATH="/existing/layers" \
        VK_INSTANCE_LAYERS="VK_LAYER_OTHER" \
        "$RA_BIN" --auto --overlay=native --dry-run -- echo test 2>&1) || return 1
    assert_contains "$output" "VK_LAYER_PATH=$layer_dir:/existing/layers"
    assert_contains "$output" "VK_INSTANCE_LAYERS=VK_LAYER_OTHER:VK_LAYER_RA_overlay"
    assert_contains "$output" "DXVK_HUD="
    assert_contains "$output" "VKD3D_HUD="
    assert_not_contains "$output" "VKD3D_HUD=fps,memory,api"
    teardown_test_env
}

test_native_overlay_uses_standard_layer_directory() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 4080"
    local layer_dir="$TEST_ROOT/data/vulkan/explicit_layer.d"
    mkdir -p "$layer_dir"
    : > "$layer_dir/libra_overlay.so"
    : > "$layer_dir/VkLayer_ra_overlay.json"

    local output
    output=$(XDG_DATA_HOME="$TEST_ROOT/data" \
        "$RA_BIN" --auto --overlay=native --dry-run -- echo test 2>&1) || return 1
    assert_contains "$output" "VK_INSTANCE_LAYERS=VK_LAYER_RA_overlay"
    assert_not_contains "$output" "VK_LAYER_PATH="
    assert_contains "$output" "DXVK_HUD="
    teardown_test_env
}

test_native_overlay_finds_home_layer_outside_custom_xdg_path() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 4080"
    local layer_dir="$HOME/.local/share/vulkan/explicit_layer.d"
    mkdir -p "$layer_dir"
    : > "$layer_dir/libra_overlay.so"
    : > "$layer_dir/VkLayer_ra_overlay.json"

    local output
    output=$(XDG_DATA_HOME="$TEST_ROOT/other-data" \
        "$RA_BIN" --auto --overlay=native --dry-run -- echo test 2>&1) || return 1
    assert_contains "$output" "VK_LAYER_PATH=$layer_dir"
    assert_contains "$output" "VK_INSTANCE_LAYERS=VK_LAYER_RA_overlay"
    assert_contains "$output" "DXVK_HUD="
    teardown_test_env
}

test_performance_profiles() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 5070"

    local min_output auto_output med_output full_output max_output ultra_output legacy_max_output legacy_engine_output engine_output
    min_output=$("$RA_BIN" --performance --verbose --dry-run -- echo test 2>&1) || return 1
    auto_output=$("$RA_BIN" --auto --verbose --dry-run -- echo test 2>&1) || return 1
    med_output=$("$RA_BIN" --balanced --verbose --dry-run -- echo test 2>&1) || return 1
    full_output=$("$RA_BIN" --full --verbose --dry-run -- echo test 2>&1) || return 1
    max_output=$("$RA_BIN" --quality --verbose --dry-run -- echo test 2>&1) || return 1
    ultra_output=$("$RA_BIN" --ultra --verbose --dry-run -- echo test 2>&1) || return 1
    legacy_max_output=$("$RA_BIN" --maxpf --verbose --dry-run -- echo test 2>&1) || return 1
    engine_output=$("$RA_BIN" --ray-tracing --verbose --dry-run -- echo test 2>&1) || return 1
    legacy_engine_output=$("$RA_BIN" --profile=re_engine --verbose --dry-run -- echo test 2>&1) || return 1

    assert_eq \
        "$(sed -n 's/.*Expanded base profiles: //p' <<< "$min_output")" \
        "$(sed -n 's/.*Expanded base profiles: //p' <<< "$auto_output")"
    assert_eq \
        "$(sed -n 's/.*Expanded base profiles: //p' <<< "$med_output")" \
        "$(sed -n 's/.*Expanded base profiles: //p' <<< "$full_output")"
    assert_eq \
        "$(sed -n 's/.*Expanded base profiles: //p' <<< "$max_output")" \
        "$(sed -n 's/.*Expanded base profiles: //p' <<< "$ultra_output")"
    assert_eq \
        "$(sed -n 's/.*Expanded base profiles: //p' <<< "$max_output")" \
        "$(sed -n 's/.*Expanded base profiles: //p' <<< "$legacy_max_output")"
    assert_eq \
        "$(sed -n 's/.*Expanded base profiles: //p' <<< "$engine_output")" \
        "$(sed -n 's/.*Expanded base profiles: //p' <<< "$legacy_engine_output")"

    assert_contains "$min_output" "__GL_SHADER_DISK_CACHE=1"
    assert_contains "$min_output" "PROTON_NO_FSYNC=0"
    assert_not_contains "$min_output" "DXVK_GPLASYNC=1"
    assert_not_contains "$min_output" "VKD3D_CONFIG=dxr"

    assert_contains "$med_output" "PROTON_ENABLE_NVAPI=1"
    assert_contains "$med_output" "VKD3D_CONFIG=dxr"
    assert_not_contains "$med_output" "DXVK_GPLASYNC=1"
    assert_not_contains "$med_output" "__GL_MaxFramesAllowed=1"

    assert_contains "$max_output" "DXVK_GPLASYNC=1"
    assert_contains "$max_output" "__GL_SHADER_DISK_CACHE_SIZE=10737418240"
    assert_contains "$max_output" "VKD3D_SWAPCHAIN_LATENCY_FRAMES=1"
    assert_contains "$max_output" "VKD3D_CONFIG=dxr"
    assert_contains "$max_output" "PROTON_ENABLE_NVAPI=1"

    teardown_test_env
}

test_dlss_quality_ngx_and_preset() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 4080"
    mkdir -p "$XDG_CONFIG_HOME/ra"
    printf 'RA_DLSS_PRESET="transformer"\n' > "$XDG_CONFIG_HOME/ra/ra.conf"
    local output
    output=$("$RA_BIN" --quality --dry-run -- echo test 2>&1) || return 1
    assert_contains "$output" "PROTON_ENABLE_NGX_UPDATER=1"
    assert_contains "$output" "DXVK_NVAPI_DRS_SETTINGS=NGX_DLSS_SR_OVERRIDE=on,NGX_DLSS_SR_OVERRIDE_RENDER_PRESET_SELECTION=render_preset_k"
    teardown_test_env
}

test_autotune_streamline() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 4080"
    local sl_dir="$TEST_ROOT/sl_game"
    mkdir -p "$sl_dir"
    touch "$sl_dir/sl.dlss.dll"
    local output
    output=$("$RA_BIN" autotune 999 --dir "$sl_dir" 2>&1) || return 1
    assert_contains "$output" "Recommendation: dlss,perf"
    teardown_test_env
}

test_autotune_flags_before_appid_and_amd_recommendation() {
    setup_test_env
    mkdir -p "$XDG_CONFIG_HOME/ra" "$TEST_ROOT/dx12"
    printf 'RA_GPU_VENDOR="amd"\n' > "$XDG_CONFIG_HOME/ra/ra.conf"
    touch "$TEST_ROOT/dx12/d3d12.dll"
    local output
    output=$("$RA_BIN" autotune --dir "$TEST_ROOT/dx12" 999 2>&1) || return 1
    assert_contains "$output" "Recommendation: rt,fsync"
    assert_not_contains "$output" "Recommendation: perf"
    teardown_test_env
}

test_native_overlay_is_applied_inside_gamescope() {
    setup_test_env
    create_fake_gamescope "$TEST_ROOT/fakebin"
    mkdir -p "$TEST_ROOT/layer"
    touch "$TEST_ROOT/layer/libra_overlay.so" "$TEST_ROOT/layer/VkLayer_ra_overlay.json"
    local output
    output=$(env VK_INSTANCE_LAYERS=VK_LAYER_RA_overlay RA_OVERLAY_LAYER_DIR="$TEST_ROOT/layer" PATH="$TEST_ROOT/fakebin:$PATH" \
        "$RA_BIN" --mouse-fix --overlay=native --dry-run -- echo test 2>&1) || return 1
    assert_contains "$output" "env -u VK_INSTANCE_LAYERS -u VK_LAYER_PATH gamescope -f --force-grab-cursor -- env -- VK_LAYER_PATH="
    assert_contains "$output" "VK_INSTANCE_LAYERS=VK_LAYER_RA_overlay"
    teardown_test_env
}

test_auto_mangohud_falls_back_when_gamescope_lacks_mangoapp() {
    setup_test_env
    local gamescope_dir="$TEST_ROOT/fakebin"
    mkdir -p "$gamescope_dir"
    cat > "$gamescope_dir/gamescope" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == "--help" ]]; then
    printf '%s\n' '-f --fullscreen' '--force-grab-cursor'
fi
EOF
    chmod +x "$gamescope_dir/gamescope"
    printf '#!/usr/bin/env bash\nexec "$@"\n' > "$MOCK_BIN_DIR/mangohud"
    chmod +x "$MOCK_BIN_DIR/mangohud"
    local output
    output=$(env -u MANGOHUD_CONFIG PATH="$gamescope_dir:$PATH" \
        "$RA_BIN" --mouse-fix --overlay=auto --dry-run -- echo test 2>&1) || return 1
    assert_contains "$output" "lacks --mangoapp"
    assert_contains "$output" "gamescope -f --force-grab-cursor -- mangohud echo test"
    teardown_test_env
}

test_overlay_native() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 4080"
    local output
    output=$("$RA_BIN" --auto --overlay=native --dry-run -- echo test 2>&1) || return 1
    assert_contains "$output" "DXVK_HUD=fps,frametimes,gpuload,memory,api,compiler,version"
    assert_contains "$output" "VKD3D_HUD=fps,memory,api"
    assert_contains "$output" "PROTON_DLSS_INDICATOR=1"
    teardown_test_env
}

test_overlay_mangohud() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 4080"
    printf '#!/usr/bin/env bash\nexec "$@"\n' > "$MOCK_BIN_DIR/mangohud"
    chmod +x "$MOCK_BIN_DIR/mangohud"
    local output
    output=$(env -u MANGOHUD_CONFIG "$RA_BIN" --auto --overlay=mangohud --dry-run -- echo test 2>&1) || return 1
    assert_contains "$output" "MANGOHUD_CONFIG=fps,fps_metrics=avg,0.01,frametime"
    assert_contains "$output" "custom_text=ra:"
    assert_contains "$output" "mangohud echo test"
    teardown_test_env
}

test_config_vdf_with_spaces() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 4080"
    local dir="$HOME/.local/share/Steam/config"
    mkdir -p "$dir"
    cat > "$dir/config.vdf" << 'VDF'
"InstallConfigStore"
{
    "Software"
    {
        "Valve"
        {
            "Steam"
            {
                "CompatToolMapping"
                {
                    "1091500"
                    {
                        "name"		"Proton Experimental"
                        "config"		""
                    }
                }
            }
        }
    }
}
VDF
    local output
    output=$("$RA_BIN" info 2>&1) || return 1
    assert_contains "$output" "Proton Experimental"
    teardown_test_env
}

test_wrapper_no_separator_preserves_game_flags() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 4080"
    local output
    output=$("$RA_BIN" --auto --dry-run echo --config /game/cfg -v 2>&1) || return 1
    assert_contains "$output" "echo --config /game/cfg -v"
    teardown_test_env
}

test_no_rt_preserves_default_profile() {
    setup_test_env
    create_mock_nvidia_smi "NVIDIA GeForce RTX 4080"
    mkdir -p "$XDG_CONFIG_HOME/ra"
    printf 'RA_DEFAULT_PROFILES="full"\n' > "$XDG_CONFIG_HOME/ra/ra.conf"
    local output
    output=$("$RA_BIN" --no-rt --dry-run -- echo test 2>&1) || return 1
    assert_contains "$output" "PROTON_ENABLE_NVAPI=1"
    assert_not_contains "$output" "VKD3D_CONFIG=dxr"
    teardown_test_env
}

test_installer_help_lists_add_path() {
    local output
    output=$(bash "$INSTALL_SH" --help 2>&1) || return 1
    assert_contains "$output" "--add-path"
}

test_installer_normalizes_prefix_slashes() {
    setup_test_env
    local prefix="$TEST_ROOT/custom/bin" output
    output=$(HOME="$HOME" bash "$INSTALL_SH" --prefix "$prefix///" --dry-run 2>&1) || return 1
    assert_contains "$output" "Installing Ra v0.1.0 to $prefix"
    assert_not_contains "$output" "$prefix//"
    teardown_test_env
}

main "$@"
