#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
cd "$ROOT"

prohibited=(
  "opi5-aosptv-""private-"
  "private/""integration"
  "PRIVATE_""INTEGRATION_URL"
  "PRIVATE_""GIT_BASE"
  "private_git_""base"
  "authorized to"" use"
  "private"" integration"
  "private"" repositories"
  "private"" repo"
  "private"" plug-in"
  "workstation-""private"
  "private"" profile"
  "private"" source"
)

for phrase in "${prohibited[@]}"; do
  if git grep -I -i -F -- "$phrase" -- ':!tests/test-documentation.sh'; then
    echo "Prohibited publication wording found: $phrase" >&2
    exit 1
  fi
done

grep -Fq 'This repository builds an open-source Android 17 AOSP TV image for the Orange' README.md
grep -Fq 'Pi 5 v1.2.' README.md
grep -Fq 'Flicky as its TV-friendly F-Droid store client' README.md
grep -Fq '`userdebug` is the default' README.md
grep -Fq 'This is application and APEX' docs/BUILDING.md
grep -Fq 'this board does not currently implement AVB' docs/BUILDING.md
grep -Fq './configure-release-signing' docs/BUILDING.md
grep -Fq 'first build automatically creates local signing' README.md
grep -Fq 'may wake the device without a remote key being pressed' README.md
grep -Fq 'Hardware-accelerated 4K60 video playback' README.md
# The incremental loop is the default workflow; a full build is the exception.
grep -Fq 'docs/DEV-LOOP.md' AGENTS.md
grep -Fq 'adb remount' docs/DEV-LOOP.md
grep -Fq 'against a different kernel build' docs/DEV-LOOP.md
grep -Fq 'Required whenever the build graph changes' docs/DEV-LOOP.md
grep -Fq 'AV1 playback at 3840 x 2160 and 60 fps has been validated' README.md
grep -Fq 'synchronized visual' README.md
grep -Fq 'Auto, Relative,' README.md
grep -Fq 'Persistent selection of built-in, HDMI/eARC, USB, A2DP, or LE Audio output' README.md
grep -Fq 'five-band system-wide equalizer' README.md
grep -Fq 'A global right-side quick menu' README.md
grep -Fq 'Genuine suspend-to-RAM deep sleep' README.md
grep -Fq "stateless V4L2-request hardware wherever the codec and stream are" README.md
grep -Fq 'https://github.com/mlm-games/flicky' README.md
grep -Fq 'https://github.com/mlm-games/flicky/releases/tag/4.5.2' README.md
grep -Fq 'GNU GPL v3.0 only' README.md
grep -Fq 'initially grants Flicky the “Install unknown apps” special access' README.md
grep -Fq "disabling Flicky's special" README.md
grep -Fq '740a3e026decde4788ab0020c78b71d45d2b75f817275b72c39da3dd059387db' README.md
grep -Fq '4aed2f691df64a7b0fea25a6b8c80183c6dc520e049dac0178defa1d6472228f' README.md
grep -Fq 'local/customization/gapps.xml' docs/CUSTOMIZATION.md
grep -Fq 'local/customization/widevine.xml' docs/CUSTOMIZATION.md
grep -Fq './build-plus-emmc.sh --profile oss --variant userdebug' README.md
grep -Fq 'Orange Pi 5 Plus' docs/BUILDING.md
grep -Fq 'OPI5_IMAGE_SIZE_MIB=6144' docs/BUILDING.md
grep -Fq 'OPI5_GITHUB_PREFIX' docs/BUILDING.md
grep -Fq 'opi5-plus-opp-24ghz.patch' docs/BUILDING.md
grep -Fq 'overclock beyond the RK3588 rating' docs/BUILDING.md
grep -Fq 'hold the MASKROM button' docs/FLASHING.md
grep -Fq 'https://github.com/armbian/rkbin' docs/UPSTREAMS.md
grep -Fq 'https://github.com/orangepi-xunlong/u-boot-orangepi' docs/UPSTREAMS.md
grep -Fq 'has no rk3588 code' docs/BUILDING.md
grep -Fq 'config/uboot-vendor/patches' docs/BUILDING.md
grep -Fq 'orangepi_5_plus_defconfig' docs/BUILDING.md
grep -Fq 'https://github.com/rockchip-linux/rkdeveloptool' docs/UPSTREAMS.md
grep -Fq 'opi5-plus-supply-nodes.patch' docs/BUILDING.md
grep -Fq 'device/opi5_plus/firmware/pcie_wifi' docs/BUILDING.md
grep -Fq 'ir-gpio-cir' docs/BUILDING.md
grep -Fq 'opi5-plus-ir-keymap.patch' docs/BUILDING.md
grep -Fq 'rc-opi5-plus' docs/BUILDING.md
[[ -f $ROOT/device/opi5_plus/keylayout/gpio_ir_recv.kl ]]
grep -Fq 'PROG_BLUE' $ROOT/device/opi5_plus/keylayout/gpio_ir_recv.kl
[[ -f $ROOT/device/opi5_plus/overlay-app/res/xml/global_keys.xml ]]
[[ -f $ROOT/device/opi5_plus/overlay-app/Android.bp ]]
[[ -f $ROOT/device/opi5_plus/keys/Android.bp ]]
grep -Fq 'sensors-pwm-fan' docs/BUILDING.md
[[ -f $ROOT/device/opi5_plus/firmware/pcie_wifi/pcie_wifi_firmware.mk ]]
[[ -f $ROOT/device/opi5_plus/firmware/pcie_wifi/files/iwlwifi-cc-a0-77.ucode ]]

vendor_repo="$ROOT/sources/oss/vendor/opi"
device_repo="$ROOT/sources/oss/device/opi/opi5_pro"
if [[ -d $vendor_repo/.git || -f $vendor_repo/.git ]]; then
  actual_apk_hash=$(git -C "$vendor_repo" show HEAD:flicky/Flicky-4.5.2-arm64-v8a.apk | sha256sum)
  [[ ${actual_apk_hash%% *} == 740a3e026decde4788ab0020c78b71d45d2b75f817275b72c39da3dd059387db ]]
  git -C "$vendor_repo" show HEAD:flicky/Android.bp | grep -Fq 'SPDX-license-identifier-GPL-3.0-only'
  git -C "$vendor_repo" show HEAD:flicky/Android.bp | grep -Fq 'presigned: true'
  git -C "$vendor_repo" show HEAD:flicky/README.md | grep -Fq 'Version: `4.5.2` (`970`)'
fi
if [[ -d $device_repo/.git || -f $device_repo/.git ]]; then
  git -C "$device_repo" show HEAD:device.mk | grep -Eq '^[[:space:]]*Flicky([[:space:]]*\\)?$'
fi

echo "documentation tests passed"

# The controller is published from the ajdgsu account. The kernel package
# carries controller commits, so bootstrap stages it from the tree instead of
# fetching it from GitHub, and the pinned manifest must not also list it.
grep -q 'git clone https://github.com/ajdgsu/opi5-aosptv.git' "$ROOT/README.md"
if grep -q 'path="device/opi/opi5_pro-kernel"' "$ROOT/manifests/opi5-public.xml.in"; then
  echo "The public manifest still pins the kernel package" >&2; exit 1
fi
grep -q 'tools/stage-kernel-package.sh' "$ROOT/bootstrap.sh"
[[ -f $ROOT/kernel-package/boot.cmd ]]
[[ -f $ROOT/tools/stage-kernel-package.sh ]]
