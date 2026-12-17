#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# Horus remains an explicit prototype opt-in until its Vulkan dispatch chain is complete.
grep -q 'RA_ENABLE_HORUS_PROTOTYPE=1' "$ROOT/install.sh"
if grep -qE 'RA_ENABLE_HORUS_PROTOTYPE=1.*(export|default|true)' "$ROOT/install.sh"; then
  echo "Horus prototype must not be enabled by default" >&2
  exit 1
fi

# Ra is read-only with respect to GPU controls. Keep this test deliberately
# textual so it also protects future Bash/Rust additions before hardware tests.
PATTERN='nvidia-settings.*(-ac|/GPUTarget|/GPUMemoryTransferRate|/GPUFanControlState)|nvmlDeviceSet( gpu|memory|power|fan)|nvidia-smi.*--(power-limit|lock-gpu-clocks|lock-memory-clocks)|nvmlDeviceSetApplicationsClocks|nvmlDeviceSetPowerManagementLimit|nvmlDeviceSetFanSpeed'
if command -v rg >/dev/null 2>&1; then
  scan_cmd=(rg -n -i --glob '!overlay/target/**' --glob '!tests/test_safety.sh' "$PATTERN" "$ROOT/bin" "$ROOT/overlay/src")
else
  scan_cmd=(grep -RniE "$PATTERN" "$ROOT/bin" "$ROOT/overlay/src")
fi
if "${scan_cmd[@]}"; then
    echo "forbidden GPU control setter or control surface found" >&2
    exit 1
fi

echo "safety checks passed"
