#!/usr/bin/env bash
set -euo pipefail

# The trim step decides which modular options survive into the built kernel.
# Dropping one is silent: the defconfig keeps it, the build succeeds, and the
# hardware simply never binds a driver.  Run the embedded awk stage against a
# synthetic config so the board hardware stays on the keep list without needing
# a kernel tree.

ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
TRIM="$ROOT/tools/trim-kernel-modules.sh"
WORK=$(mktemp -d "$ROOT/.state/kernel-retention-test.XXXXXX")
trap 'rm -rf -- "$WORK"' EXIT

sed -n "/^awk '/,/^' \"\$CONFIG\" >/p" "$TRIM" | sed '1d;$d' > "$WORK/stage.awk"

cat > "$WORK/.config" <<'EOF'
CONFIG_IWLWIFI=m
CONFIG_IWLMVM=m
CONFIG_IWLDVM=m
CONFIG_RC_CORE=m
CONFIG_RC_MAP=m
CONFIG_IR_NEC_DECODER=m
CONFIG_IR_SONY_DECODER=m
CONFIG_IR_RC6_DECODER=m
CONFIG_IR_RC5_DECODER=m
CONFIG_IR_GPIO_CIR=m
CONFIG_IR_GPIO_TX=m
CONFIG_SENSORS_PWM_FAN=m
CONFIG_RFKILL_GPIO=m
CONFIG_DRM_ACCEL_ROCKET=m
CONFIG_ATH9K_HTC=m
CONFIG_UNRELATED_DRIVER=m
CONFIG_BUILTIN=y
EOF

awk -f "$WORK/stage.awk" "$WORK/.config" > "$WORK/out"

for symbol in IWLWIFI IWLMVM IWLDVM RC_CORE RC_MAP IR_NEC_DECODER IR_SONY_DECODER \
    IR_RC6_DECODER IR_RC5_DECODER IR_GPIO_CIR IR_GPIO_TX SENSORS_PWM_FAN RFKILL_GPIO \
    DRM_ACCEL_ROCKET ATH9K_HTC; do
  grep -qx "CONFIG_$symbol=m" "$WORK/out" || {
    echo "Retention dropped CONFIG_$symbol" >&2
    exit 1
  }
done

grep -qx 'CONFIG_UNRELATED_DRIVER=m' "$WORK/out" && {
  echo "Retention kept an unrelated driver" >&2
  exit 1
}
grep -qx 'CONFIG_BUILTIN=y' "$WORK/out" || {
  echo "Retention rewrote a built-in option" >&2
  exit 1
}

# The board fragment must actually request them, or the whitelist is moot.
for symbol in IWLWIFI IWLMVM RFKILL_GPIO RC_CORE IR_GPIO_CIR IR_SONY_DECODER \
    IR_RC6_DECODER SENSORS_PWM_FAN DRM_ACCEL_ROCKET; do
  grep -qx "CONFIG_$symbol=m" "$ROOT/config/kernel/opi5-plus.fragment" || {
    echo "The Plus fragment does not request CONFIG_$symbol" >&2
    exit 1
  }
done
# Bool menus that hide the drivers above; a fragment using "=m" there is
# silently dropped by olddefconfig.
for symbol in RC_DEVICES RC_DECODERS DRM_ACCEL; do
  grep -qx "CONFIG_$symbol=y" "$ROOT/config/kernel/opi5-plus.fragment" || {
    echo "The Plus fragment does not enable CONFIG_$symbol" >&2
    exit 1
  }
done

echo "kernel module retention tests passed"
