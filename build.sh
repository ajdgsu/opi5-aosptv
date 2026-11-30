#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
source "$ROOT/lib/profile.sh"
source "$ROOT/lib/board.sh"
source "$ROOT/lib/release-signing.sh"
source "$ROOT/lib/build-output.sh"
opi5_resolve_profile "$ROOT" "$@"
opi5_resolve_board "$ROOT"
opi5_require_adb_key "$ROOT"

# 26 is the reference-machine setting; lower it on hosts where the concurrent
# compilers and Kotlin daemons do not fit in RAM.
OPI5_JOBS=${OPI5_JOBS:-26}
[[ $OPI5_JOBS =~ ^[1-9][0-9]*$ ]] || { echo "OPI5_JOBS must be a positive integer" >&2; exit 2; }
export OPI5_JOBS

SOURCE_SLOT=$(opi5_source_slot)
SOURCE="$ROOT/sources/$SOURCE_SLOT"
[[ -d "$SOURCE/.repo" ]] || { echo "Run ./bootstrap.sh first" >&2; exit 2; }
if [[ -n $OPI5_DEVICE_TARGET && ! -d $SOURCE/$OPI5_DEVICE_TARGET ]]; then
  echo "Run ./bootstrap.sh --board $OPI5_BOARD first to stage $OPI5_DEVICE_TARGET" >&2
  exit 2
fi
ADB_KEY_SOURCE="$ROOT/config/adb/adbkey.pub"
ADB_KEY_STAGE="$SOURCE/.opi5-config/adbkey.pub"
mkdir -p "$(dirname "$ADB_KEY_STAGE")"
install -m 0644 "$ADB_KEY_SOURCE" "$ADB_KEY_STAGE"
if [[ $OPI5_PROFILE == custom ]]; then
  [[ -f "$SOURCE/vendor/gapps_tv/arm64/arm64-vendor.mk" ]] || {
    echo "Custom profile requires a valid GApps checkout" >&2; exit 2;
  }
  [[ -x "$SOURCE/vendor/gapps_tv/verify-tv-packages.sh" ]] || {
    echo "Custom profile requires GApps package verification metadata" >&2; exit 2;
  }
  ANDROID_BUILD_TOP="$SOURCE" "$SOURCE/vendor/gapps_tv/verify-tv-packages.sh"
fi
if [[ $OPI5_WIDEVINE == enabled ]]; then
  [[ -f "$SOURCE/vendor/opi/widevine_local/widevine-vendor.mk" ]] || {
    echo "Widevine enabled but its bundle is unavailable" >&2; exit 2;
  }
fi
if [[ $OPI5_VARIANT == user ]]; then
  opi5_ensure_release_keys "$ROOT"
  opi5_require_release_keys "$ROOT" "$SOURCE"
  opi5_require_clean_release_sources "$ROOT" "$SOURCE"
fi

opi5_configure_output_tree "$SOURCE" "$OPI5_VARIANT"
export TMPDIR="$OPI5_ANDROID_OUT/opi5/tmp"
export TMP="$TMPDIR" TEMP="$TMPDIR" GOCACHE="$OPI5_ANDROID_OUT/opi5/go-cache"
KERNEL_ROOT="$SOURCE/kernel/opi/rk3588"
KERNEL_OUT="$OPI5_ANDROID_OUT/kernel/opi5"
KERNEL_PACKAGE="$OPI5_ANDROID_OUT/opi5/kernel-package$OPI5_KERNEL_PACKAGE_SUFFIX"
STATIC_KERNEL="$SOURCE/device/opi/opi5_pro-kernel"
mkdir -p "$TMPDIR" "$GOCACHE" "$KERNEL_OUT" "$KERNEL_PACKAGE"

# Board patches are committed locally so the source project stays clean for the
# release verifier. A fixed identity and date keep the resulting build ID stable.
for patch in $OPI5_KERNEL_PATCH; do
  if git -C "$KERNEL_ROOT" apply --check "$patch" 2>/dev/null; then
    git -C "$KERNEL_ROOT" apply "$patch"
    mapfile -t patched < <(sed -n 's|^+++ b/||p' "$patch")
    GIT_AUTHOR_NAME=opi5 GIT_AUTHOR_EMAIL=opi5@builder \
    GIT_COMMITTER_NAME=opi5 GIT_COMMITTER_EMAIL=opi5@builder \
    GIT_AUTHOR_DATE="2026-01-01T00:00:00Z" GIT_COMMITTER_DATE="2026-01-01T00:00:00Z" \
      git -C "$KERNEL_ROOT" commit -q -m "opi5: $(basename "$patch" .patch)" \
      -- "${patched[@]}"
  elif ! git -C "$KERNEL_ROOT" apply --check --reverse "$patch" 2>/dev/null; then
    echo "Kernel patch does not apply: $patch" >&2
    exit 2
  fi
done

CLANG_BIN="$SOURCE/prebuilts/clang/host/linux-x86/clang-r596125/bin"
export PATH="$CLANG_BIN:$PATH"
make -C "$KERNEL_ROOT" O="$KERNEL_OUT" ARCH=arm64 LLVM=1 LLVM_IAS=1 android_orangepi5_defconfig
if [[ -n $OPI5_KERNEL_FRAGMENT ]]; then
  # -m keeps merge_config from running make in the caller's directory; the
  # olddefconfig below runs in the kernel tree instead.
  "$KERNEL_ROOT/scripts/kconfig/merge_config.sh" -m -O "$KERNEL_OUT" \
    "$KERNEL_OUT/.config" "$OPI5_KERNEL_FRAGMENT"
  make -C "$KERNEL_ROOT" O="$KERNEL_OUT" ARCH=arm64 LLVM=1 LLVM_IAS=1 olddefconfig
  for symbol in $OPI5_KERNEL_REQUIRED_SYMBOLS; do
    grep -qx "$symbol=y" "$KERNEL_OUT/.config" || {
      echo "Kernel fragment did not enable $symbol for $OPI5_BOARD" >&2; exit 2;
    }
  done
fi
"$ROOT/tools/trim-kernel-modules.sh" "$KERNEL_ROOT" "$KERNEL_OUT"
make -C "$KERNEL_ROOT" O="$KERNEL_OUT" ARCH=arm64 LLVM=1 LLVM_IAS=1 -j"$OPI5_JOBS" Image dtbs modules
"$ROOT/tools/write-kernel-module-list.sh" "$KERNEL_OUT"
rsync -a --delete --exclude=.git/ "$STATIC_KERNEL/" "$KERNEL_PACKAGE/"
install -m 0644 "$KERNEL_OUT/arch/arm64/boot/Image" "$KERNEL_PACKAGE/Image"
install -m 0644 "$KERNEL_OUT/arch/arm64/boot/dts/rockchip/$OPI5_DTB" "$KERNEL_PACKAGE/$OPI5_DTB"
case "${OPI5_UBOOT_SOURCE:-}" in
  '') ;;
  mainline) "$ROOT/tools/build-uboot.sh" --output "$KERNEL_PACKAGE/u-boot-rockchip.bin" ;;
  vendor) "$ROOT/tools/build-uboot-vendor.sh" --output "$KERNEL_PACKAGE/u-boot-rockchip.bin" ;;
  reference) "$ROOT/tools/fetch-uboot-plus.sh" --output "$KERNEL_PACKAGE/u-boot-rockchip.bin" ;;
  *) echo "Unknown OPI5_UBOOT_SOURCE: $OPI5_UBOOT_SOURCE" >&2; exit 2 ;;
esac
# The board boots from SPI NOR, so the same blob also goes to the boot flash.
if [[ -f $KERNEL_PACKAGE/u-boot-rockchip.bin ]]; then
  printf 'SpiLoader: %s\n' "$KERNEL_PACKAGE/u-boot-rockchip.bin"
fi
opi5_write_boot_config "$KERNEL_PACKAGE"
python3 "$ROOT/tools/render-boot-script.py" \
  --input "$KERNEL_PACKAGE/boot.cmd" \
  --output "$KERNEL_PACKAGE/boot.scr" \
  --variant "$OPI5_VARIANT"

PROFILE_MK="$OPI5_ANDROID_OUT/opi5/opi5-profile.mk"
export OPI5_BUILD_PROFILE="$OPI5_PROFILE"
export OPI5_BUILD_VARIANT="$OPI5_VARIANT"
if [[ $OPI5_WIDEVINE == enabled ]]; then
  export OPI5_ENABLE_WIDEVINE=true
else
  export OPI5_ENABLE_WIDEVINE=false
fi
{
  printf 'OPI5_BUILD_PROFILE := %s\n' "$OPI5_BUILD_PROFILE"
  printf 'OPI5_ENABLE_WIDEVINE := %s\n' "$OPI5_ENABLE_WIDEVINE"
  printf 'OPI5_BUILD_VARIANT := %s\n' "$OPI5_BUILD_VARIANT"
} > "$PROFILE_MK"
export OPI5_PRODUCT_PROFILE_MK="$PROFILE_MK"
export OPI5_ADB_KEYS=".opi5-config/adbkey.pub"
export OPI5_KERNEL_BUILD_OUT="$KERNEL_OUT"
export OPI5_KERNEL_PACKAGE_DIR="$KERNEL_PACKAGE"
OPI5_SOURCE_ID=$("$ROOT/tools/source-build-id.sh" "$SOURCE" "$OPI5_PROFILE" "$OPI5_WIDEVINE" "$OPI5_VARIANT" "$OPI5_BOARD")
export BUILD_NUMBER="OPI5.$OPI5_SOURCE_ID"
export BUILD_USERNAME=opi5
export BUILD_HOSTNAME=builder

cd "$SOURCE"
source build/envsetup.sh
lunch "aosp_opi5_tv_${OPI5_PROFILE}${OPI5_PRODUCT_SUFFIX}-cp2a-$OPI5_VARIANT"
# BUILD_NUMBER is not a complete Ninja dependency for every partition's
# build.prop. Reinstall the product tree for both variants so incremental
# builds cannot mix system and vendor identities from different releases.
m -j"$OPI5_JOBS" installclean
# boot.img is the only product of this build that differs between boards, and
# both boards share one output tree. Its dependencies (the kernel package)
# change path, so make cannot see the difference by timestamp alone.
rm -f "$OPI5_PRODUCT_OUT/boot.img"
if [[ $OPI5_VARIANT == user ]]; then
  m -j"$OPI5_JOBS" target-files-package sign_target_files_apks img_from_target_files
  "$ROOT/tools/sign-release-images.sh" \
    --source "$SOURCE" --android-out "$OPI5_ANDROID_OUT" --product-out "$OPI5_PRODUCT_OUT" \
    --key-dir "$OPI5_SIGNING_DIR" \
    --output-dir "$OPI5_ANDROID_OUT/opi5/signed/$OPI5_SOURCE_ID"
else
  m -j"$OPI5_JOBS" bootimage systemimage vendorimage
fi
RELEASE_STAMP=$(date -u +%Y%m%dT%H%M%SZ)
IMAGE_PATH="$OPI5_PRODUCT_OUT/${OPI5_IMAGE_PREFIX}-Android17-TV-${OPI5_PROFILE}-${OPI5_VARIANT}-widevine-${OPI5_ENABLE_WIDEVINE}-${OPI5_TARGET}-${RELEASE_STAMP}.img"
OPI5_IMAGE_PATH="$IMAGE_PATH" \
  "$ROOT/tools/assemble-image.sh" --product-out "$OPI5_PRODUCT_OUT"
"$ROOT/tools/verify-release.sh" \
  --profile "$OPI5_PROFILE" --widevine "$OPI5_WIDEVINE" --variant "$OPI5_VARIANT" \
  --build-id "$OPI5_SOURCE_ID" --source "$SOURCE" --android-out "$OPI5_ANDROID_OUT" --kernel-out "$KERNEL_OUT" \
  --dtb "$OPI5_DTB" --product "$OPI5_PRODUCT_LABEL" --usb-gadget "${OPI5_USB_GADGET:-}"
"$ROOT/tools/write-release-metadata.sh" \
  --profile "$OPI5_PROFILE" --widevine "$OPI5_WIDEVINE" --variant "$OPI5_VARIANT" \
  --build-id "$OPI5_SOURCE_ID" \
  --source "$SOURCE" --android-out "$OPI5_ANDROID_OUT" --image "$IMAGE_PATH" \
  --dtb "$OPI5_DTB" --product "$OPI5_PRODUCT_LABEL" --target "$OPI5_TARGET" \
  --output-dir "$ROOT/releases/${OPI5_BOARD}-${OPI5_PROFILE}-${OPI5_VARIANT}-widevine-${OPI5_ENABLE_WIDEVINE}-${RELEASE_STAMP}"
# opiboot is recreated from scratch by every bootimage build and is never an
# input of a later build; the tmp tree is pure scratch.
rm -rf "$OPI5_PRODUCT_OUT/opiboot"
find "$TMPDIR" -mindepth 1 -maxdepth 1 -exec rm -rf -- {} + 2>/dev/null || true
printf 'Image: %s\n' "$IMAGE_PATH"
