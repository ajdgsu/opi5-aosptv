#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
mkdir -p "$ROOT/.state"
TEST_ROOT=$(mktemp -d "$ROOT/.state/release-verifier-test.XXXXXX")
trap 'rm -rf -- "$TEST_ROOT"' EXIT

SOURCE="$TEST_ROOT/source"
PRODUCT_OUT="$SOURCE/out/target/product/opi5_pro"
OSS_SOURCE="$TEST_ROOT/oss-source"
OSS_PRODUCT_OUT="$OSS_SOURCE/out/target/product/opi5_pro"
KERNEL_OUT="$TEST_ROOT/kernel-out"
PACKAGE_DIR="$TEST_ROOT/kernel-package"
MOCK_BIN="$TEST_ROOT/bin"
mkdir -p "$PRODUCT_OUT" "$OSS_PRODUCT_OUT" \
  "$KERNEL_OUT/arch/arm64/boot/dts/rockchip" "$PACKAGE_DIR" "$MOCK_BIN" \
  "$SOURCE/.repo/repo" "$SOURCE/vendor/gapps_tv/arm64" "$OSS_SOURCE/.repo/repo"

printf 'kernel\n' > "$KERNEL_OUT/arch/arm64/boot/Image"
cp "$KERNEL_OUT/arch/arm64/boot/Image" "$PACKAGE_DIR/Image"
printf 'dtb\n' > "$KERNEL_OUT/arch/arm64/boot/dts/rockchip/rk3588s-orangepi-5.dtb"
cp "$KERNEL_OUT/arch/arm64/boot/dts/rockchip/rk3588s-orangepi-5.dtb" \
  "$PACKAGE_DIR/rk3588s-orangepi-5.dtb"
printf 'fdtfile=rk3588s-orangepi-5.dtb\n' > "$PACKAGE_DIR/config.txt"
touch "$PRODUCT_OUT/boot.img" "$PRODUCT_OUT/system.img" "$PRODUCT_OUT/vendor.img" \
  "$OSS_PRODUCT_OUT/boot.img" "$OSS_PRODUCT_OUT/system.img" "$OSS_PRODUCT_OUT/vendor.img"
touch "$SOURCE/vendor/gapps_tv/arm64/arm64-vendor.mk"

cat >"$TEST_ROOT/boot.cmd" <<'EOF'
if test "${recovery}" = "true"; then
    setenv recovery_bootargs "androidboot.boot_device=${boot_device}"
else
    setenv recovery_bootargs ""
fi;
setenv bootargs "${recovery_bootargs} androidboot.hardware=opi5 androidboot.selinux=permissive"
booti ${kernel_addr_r} ${ramdisk_addr_r} ${fdt_addr_r}
EOF
python3 "$ROOT/tools/render-boot-script.py" --input "$TEST_ROOT/boot.cmd" \
  --output "$TEST_ROOT/user.scr" --variant user
python3 "$ROOT/tools/render-boot-script.py" --input "$TEST_ROOT/boot.cmd" \
  --output "$TEST_ROOT/userdebug.scr" --variant userdebug
cp "$TEST_ROOT/user.scr" "$PRODUCT_OUT/boot.img"
cp "$TEST_ROOT/user.scr" "$OSS_PRODUCT_OUT/boot.img"

cat > "$MOCK_BIN/debugfs" <<'EOF'
#!/usr/bin/env bash
request=${2:-}
present=0
case "$request" in
  *_sepolicy.cil*)
    if [[ ${MOCK_MEMFD_CLASS_POLICY:-good} == good ]]; then
      echo '(policycap memfd_class)'
    fi
    if [[ ${MOCK_AUDIO_FMQ_POLICY:-good} == good ]]; then
      echo '(allow hal_audio_default tmpfs_202604 (file (read write map)))'
      echo '(allow audioserver tmpfs_202604 (file (read write map)))'
      echo '(allow system_server audioserver_tmpfs_202604 (file (read write map)))'
      echo '(allow hal_power_default hal_power_default_tmpfs (file (read write getattr map)))'
      echo '(allow system_server_202604 hal_power_default_tmpfs (file (read write getattr map)))'
    else
      echo '(allow hal_audio_default tmpfs_202604 (file (write map)))'
      echo '(allow audioserver tmpfs_202604 (file (read write map)))'
      echo '(allow system_server audioserver_tmpfs_202604 (file (read write map)))'
    fi
    case ${MOCK_FFS_POLICY:-good} in
      good) echo '(allow init fs_type (filesystem (mount remount)))' ;;
      # User builds exclude debugfs_type; checkpolicy emits an anonymous
      # attribute for that negated set.
      user) echo '(allow init base_typeattr_820 (filesystem (mount remount)))' ;;
      # Only remount/unmount: must not satisfy a mount check.
      remount) echo '(allow init fs_type (filesystem (remount unmount)))' ;;
    esac
    exit 0
    ;;
  *'/system/build.prop'*)
    printf 'ro.build.version.incremental=%s\n' "${MOCK_SYSTEM_BUILD_ID:-OPI5.test-build}"
    printf 'service.adb.root=%s\n' "${MOCK_ADB_ROOT:-1}"
    printf 'persist.sys.usb.config=%s\n' "${MOCK_USB_CONFIG-adb}"
    exit 0
    ;;
  *'/etc/init/hw/init.opi5.usb.rc'*)
    if [[ $request == *stat* ]]; then
      if [[ ${MOCK_USB_SCRIPT:-gadget} == missing ]]; then
        echo 'cat: File not found by ext2_lookup'
      else
        echo 'Inode: 43   Type: regular'
      fi
      exit 0
    fi
    case ${MOCK_USB_SCRIPT:-gadget} in
      gadget)
        # The real script, including its header comment, so a verifier that
        # matches the property name in prose is caught here.
        cat "$MOCK_USB_SCRIPT_FILE"
        ;;
      tcp)
        printf 'on boot\n    setprop sys.usb.controller fc000000.usb\n'
        printf '    setprop service.adb.tcp.port 5555\n'
        ;;
      ethernet)
        # The real shared script: no sys.usb.controller, so the controller
        # check is the discriminator here.
        printf 'on boot\n    setprop service.adb.tcp.port 5555\n'
        printf '    setprop sys.usb.configfs 2\n'
        ;;
      missing)
        printf 'cat: File not found by ext2_lookup\n'
        ;;
    esac
    exit 0
    ;;
  *'cat /product/etc/build.prop'*)
    printf 'ro.build.characteristics=%s\n' "${MOCK_BUILD_CHARACTERISTICS:-tv}"
    exit 0
    ;;
  *'cat /build.prop'*)
    printf 'ro.vendor.build.version.incremental=%s\n' "${MOCK_VENDOR_BUILD_ID:-OPI5.test-build}"
    printf 'ro.opengles.version=%s\n' "${MOCK_GLES_VERSION:-196609}"
    exit 0
    ;;
  *com.google.android.widevine*) present=${MOCK_WIDEVINE_PRESENT:-0} ;;
  *Flicky*) present=${MOCK_FLICKY_PRESENT:-1} ;;
  *YouTubeTV*) present=${MOCK_YOUTUBE_PRESENT:-1} ;;
  *Tubesky*) present=${MOCK_TUBESKY_PRESENT:-1} ;;
  *PrebuiltGmsCorePano/split_*) present=${MOCK_GMSCORE_SPLITS_PRESENT:-1} ;;
  *PrebuiltGmsCorePano*) present=${MOCK_GMSCORE_PRESENT:-1} ;;
  *opi5_tv_excluded_hardware*) present=${MOCK_TV_EXCLUSIONS_PRESENT:-1} ;;
  *tv_core_hardware*) present=${MOCK_TV_CORE_PRESENT:-1} ;;
  *handheld_core_hardware*) present=${MOCK_HANDHELD_CORE_PRESENT:-0} ;;
  *tablet_core_hardware*) present=${MOCK_TABLET_CORE_PRESENT:-0} ;;
  *android.hardware.camera.external*) present=${MOCK_CAMERA_FEATURE_PRESENT:-1} ;;
  *external_camera_config*) present=${MOCK_CAMERA_CONFIG_PRESENT:-1} ;;
  *camera.provider-V1-external-service*) present=${MOCK_CAMERA_PROVIDER_PRESENT:-1} ;;
  *GooglePhotos*) present=${MOCK_PHOTOS_PRESENT:-0} ;;
  *AndroidMediaShell*) present=${MOCK_MEDIASHELL_PRESENT:-0} ;;
  *Backdrop*) present=${MOCK_BACKDROP_PRESENT:-0} ;;
  *TvProvision*) present=${MOCK_TVPROVISION_PRESENT:-0} ;;
  *adb_keys*) present=${MOCK_ADB_KEYS_PRESENT:-0} ;;
  *logcatd*) present=${MOCK_LOGCATD_PRESENT:-0} ;;
esac
if [[ $present == 1 ]]; then
  echo 'Inode: 42   Type: regular'
else
  echo "$request: File not found by ext2_lookup"
fi
exit 0
EOF
chmod +x "$MOCK_BIN/debugfs"

cat > "$MOCK_BIN/mtype" <<'EOF'
#!/usr/bin/env bash
[[ ${1:-} == -i && -f ${2:-} ]] || exit 1
cat "$2"
EOF
chmod +x "$MOCK_BIN/mtype"

cat > "$SOURCE/.repo/repo/repo" <<'EOF'
#!/usr/bin/env bash
[[ ${MOCK_REPO_FAIL:-0} != 1 ]] || exit 1
[[ ${MOCK_REPO_DIRTY:-0} != 1 ]] || printf ' M dirty-file\n'
EOF
chmod +x "$SOURCE/.repo/repo/repo"
cp "$SOURCE/.repo/repo/repo" "$OSS_SOURCE/.repo/repo/repo"

run_verifier() {
  local profile=$1 widevine=$2 variant=${3:-user} source=$SOURCE
  [[ $profile != oss ]] || source=$OSS_SOURCE
  env PATH="$MOCK_BIN:$PATH" OPI5_KERNEL_PACKAGE_DIR="$PACKAGE_DIR" \
    MOCK_USB_SCRIPT_FILE="$ROOT/device/opi5_plus/init.opi5.usb.rc" \
    "$ROOT/tools/verify-release.sh" --profile "$profile" --widevine "$widevine" --variant "$variant" \
    --build-id test-build --source "$source" --kernel-out "$KERNEL_OUT" \
    --usb-gadget "${USB_GADGET_ARG:-}"
}

# Hardened builds must not request permissive SELinux, while development builds
# retain the board's explicit diagnostic mode.
cp "$TEST_ROOT/userdebug.scr" "$PRODUCT_OUT/boot.img"
if run_verifier custom disabled user >/dev/null 2>&1; then
  echo "Permissive user image was accepted" >&2
  exit 1
fi
MOCK_ADB_KEYS_PRESENT=1 MOCK_LOGCATD_PRESENT=1 \
  run_verifier custom disabled userdebug >/dev/null
cp "$TEST_ROOT/user.scr" "$PRODUCT_OUT/boot.img"

if MOCK_ADB_KEYS_PRESENT=0 run_verifier custom disabled user >/dev/null 2>&1; then
  echo "User image without the pre-authorized ADB public key was accepted" >&2
  exit 1
fi
export MOCK_ADB_KEYS_PRESENT=1
if MOCK_VENDOR_BUILD_ID=OPI5.stale-build run_verifier custom disabled >/dev/null 2>&1; then
  echo "Stale vendor build identity was accepted" >&2
  exit 1
fi
if MOCK_GLES_VERSION=0 run_verifier custom disabled >/dev/null 2>&1; then
  echo "Image with an incorrect GLES capability was accepted" >&2
  exit 1
fi
if MOCK_BUILD_CHARACTERISTICS=tablet run_verifier custom disabled >/dev/null 2>&1; then
  echo "Image with non-TV build characteristics was accepted" >&2
  exit 1
fi
if MOCK_AUDIO_FMQ_POLICY=bad run_verifier custom disabled >/dev/null 2>&1; then
  echo "Audio HAL policy without FMQ read access was accepted" >&2
  exit 1
fi
if MOCK_MEMFD_CLASS_POLICY=bad run_verifier custom disabled >/dev/null 2>&1; then
  echo "Vendor policy without the memfd_class capability was accepted" >&2
  exit 1
fi
if MOCK_ADB_KEYS_PRESENT=1 MOCK_LOGCATD_PRESENT=1 \
    run_verifier custom disabled user >/dev/null 2>&1; then
  echo "User image containing persistent logcatd was accepted" >&2
  exit 1
fi

# USB gadget builds must ship the gadget script, open no TCP listener and run
# adbd as root.
USB_GADGET_ARG=1 MOCK_ADB_KEYS_PRESENT=1 run_verifier custom disabled >/dev/null
if USB_GADGET_ARG=1 MOCK_USB_SCRIPT=ethernet \
    run_verifier custom disabled >/dev/null 2>&1; then
  echo "USB gadget build that shipped the Ethernet ADB script was accepted" >&2
  exit 1
fi
if USB_GADGET_ARG=1 MOCK_USB_SCRIPT=tcp run_verifier custom disabled >/dev/null 2>&1; then
  echo "USB gadget build that kept TCP adb enabled was accepted" >&2
  exit 1
fi
# debugfs exits 0 for a missing path, so absence must be judged by output and
# reported as absence rather than as the wrong script shipping.
if missing_out=$(USB_GADGET_ARG=1 MOCK_USB_SCRIPT=missing \
    run_verifier custom disabled 2>&1); then
  echo "USB gadget build without the USB init script was accepted" >&2
  exit 1
fi
grep -qF 'is missing /etc/init/hw/init.opi5.usb.rc' <<<"$missing_out" || {
  echo "Missing USB init script reported with the wrong cause: $missing_out" >&2
  exit 1
}
if USB_GADGET_ARG=1 MOCK_ADB_ROOT=0 run_verifier custom disabled >/dev/null 2>&1; then
  echo "USB gadget build without root adbd was accepted" >&2
  exit 1
fi
if USB_GADGET_ARG=1 MOCK_USB_CONFIG= run_verifier custom disabled >/dev/null 2>&1; then
  echo "USB gadget build without persist.sys.usb.config=adb was accepted" >&2
  exit 1
fi
if USB_GADGET_ARG=1 MOCK_FFS_POLICY=bad run_verifier custom disabled >/dev/null 2>&1; then
  echo "USB gadget build without the platform init functionfs mount rule was accepted" >&2
  exit 1
fi
if USB_GADGET_ARG=1 MOCK_FFS_POLICY=remount run_verifier custom disabled >/dev/null 2>&1; then
  echo "Policy granting only remount/unmount satisfied the mount check" >&2
  exit 1
fi
# User builds compile the rule against an anonymous attribute.
USB_GADGET_ARG=1 MOCK_ADB_KEYS_PRESENT=1 MOCK_FFS_POLICY=user \
  run_verifier custom disabled user >/dev/null
if USB_GADGET_ARG=2 run_verifier custom disabled >/dev/null 2>&1; then
  echo "Invalid --usb-gadget value was accepted" >&2
  exit 1
fi
# 0 is an explicit "off": the Ethernet script passes and the gadget checks skip.
MOCK_ADB_KEYS_PRESENT=1 MOCK_USB_SCRIPT=ethernet USB_GADGET_ARG=0 \
  run_verifier custom disabled >/dev/null
# A trailing --usb-gadget with no value must fail as usage, not as unbound.
set +e
env PATH="$MOCK_BIN:$PATH" OPI5_KERNEL_PACKAGE_DIR="$PACKAGE_DIR" \
  MOCK_USB_SCRIPT_FILE="$ROOT/device/opi5_plus/init.opi5.usb.rc" \
  "$ROOT/tools/verify-release.sh" --profile custom --widevine disabled --variant user \
  --build-id test-build --source "$SOURCE" --kernel-out "$KERNEL_OUT" --usb-gadget \
  >/dev/null 2>&1
usb_arg_rc=$?
set -e
[[ $usb_arg_rc == 2 ]] || {
  echo "--usb-gadget without a value exited $usb_arg_rc, expected 2" >&2
  exit 1
}
# The gadget contract is variant independent and must also hold on userdebug.
cp "$TEST_ROOT/userdebug.scr" "$PRODUCT_OUT/boot.img"
USB_GADGET_ARG=1 MOCK_ADB_KEYS_PRESENT=1 MOCK_LOGCATD_PRESENT=1 \
  run_verifier custom disabled userdebug >/dev/null
if USB_GADGET_ARG=1 MOCK_ADB_KEYS_PRESENT=1 MOCK_LOGCATD_PRESENT=1 MOCK_ADB_ROOT=0 \
    run_verifier custom disabled userdebug >/dev/null 2>&1; then
  echo "Userdebug USB gadget build without root adbd was accepted" >&2
  exit 1
fi
cp "$TEST_ROOT/user.scr" "$PRODUCT_OUT/boot.img"
# A board without a gadget port keeps the Ethernet script and must not be held
# to the gadget contract.
MOCK_ADB_KEYS_PRESENT=1 MOCK_USB_SCRIPT=ethernet MOCK_ADB_ROOT=0 MOCK_USB_CONFIG= \
  run_verifier custom disabled >/dev/null

# debugfs returns success even for a missing path; absence must be judged by output.
MOCK_ADB_KEYS_PRESENT=1 MOCK_WIDEVINE_PRESENT=0 run_verifier custom disabled >/dev/null
if MOCK_ADB_KEYS_PRESENT=1 MOCK_WIDEVINE_PRESENT=0 run_verifier custom enabled >/dev/null 2>&1; then
  echo "Missing Widevine APEX was accepted" >&2
  exit 1
fi
MOCK_ADB_KEYS_PRESENT=1 MOCK_WIDEVINE_PRESENT=1 run_verifier custom enabled >/dev/null
if MOCK_ADB_KEYS_PRESENT=1 MOCK_WIDEVINE_PRESENT=1 run_verifier custom disabled >/dev/null 2>&1; then
  echo "Unexpected Widevine APEX was accepted" >&2
  exit 1
fi

if MOCK_YOUTUBE_PRESENT=0 run_verifier custom disabled >/dev/null 2>&1; then
  echo "Custom image without YouTube was accepted" >&2
  exit 1
fi
if MOCK_TUBESKY_PRESENT=0 run_verifier custom disabled >/dev/null 2>&1; then
  echo "Custom image without the Android TV Play Store was accepted" >&2
  exit 1
fi
if MOCK_GMSCORE_PRESENT=0 run_verifier custom disabled >/dev/null 2>&1; then
  echo "Custom image without Android TV Play services was accepted" >&2
  exit 1
fi
if MOCK_GMSCORE_SPLITS_PRESENT=0 run_verifier custom disabled >/dev/null 2>&1; then
  echo "Custom image without the pinned Play services split set was accepted" >&2
  exit 1
fi
if MOCK_TV_EXCLUSIONS_PRESENT=0 run_verifier custom disabled >/dev/null 2>&1; then
  echo "Image without TV hardware exclusions was accepted" >&2
  exit 1
fi
if MOCK_TV_CORE_PRESENT=0 run_verifier custom disabled >/dev/null 2>&1; then
  echo "Image without Android TV core features was accepted" >&2
  exit 1
fi
if MOCK_HANDHELD_CORE_PRESENT=1 run_verifier custom disabled >/dev/null 2>&1; then
  echo "Image with handheld core features was accepted" >&2
  exit 1
fi
if MOCK_TABLET_CORE_PRESENT=1 run_verifier custom disabled >/dev/null 2>&1; then
  echo "Image with tablet core features was accepted" >&2
  exit 1
fi
if MOCK_CAMERA_FEATURE_PRESENT=0 run_verifier custom disabled >/dev/null 2>&1; then
  echo "Image without the USB camera feature declaration was accepted" >&2
  exit 1
fi
if MOCK_CAMERA_CONFIG_PRESENT=0 run_verifier custom disabled >/dev/null 2>&1; then
  echo "Image without the USB camera provider configuration was accepted" >&2
  exit 1
fi
if MOCK_CAMERA_PROVIDER_PRESENT=0 run_verifier custom disabled >/dev/null 2>&1; then
  echo "Image without the USB camera provider was accepted" >&2
  exit 1
fi
if MOCK_PHOTOS_PRESENT=1 run_verifier custom disabled >/dev/null 2>&1; then
  echo "Custom image containing Google Photos was accepted" >&2
  exit 1
fi
if MOCK_MEDIASHELL_PRESENT=1 run_verifier custom disabled >/dev/null 2>&1; then
  echo "Custom image containing the unprovisioned Cast receiver was accepted" >&2
  exit 1
fi
if MOCK_BACKDROP_PRESENT=1 run_verifier custom disabled >/dev/null 2>&1; then
  echo "Custom image containing the Cast-dependent Backdrop dream was accepted" >&2
  exit 1
fi
if MOCK_TVPROVISION_PRESENT=1 run_verifier custom disabled >/dev/null 2>&1; then
  echo "Custom image containing a second setup wizard was accepted" >&2
  exit 1
fi
MOCK_TVPROVISION_PRESENT=1 MOCK_YOUTUBE_PRESENT=0 MOCK_PHOTOS_PRESENT=0 \
  run_verifier oss disabled >/dev/null
if MOCK_TVPROVISION_PRESENT=0 MOCK_YOUTUBE_PRESENT=0 \
    run_verifier oss disabled >/dev/null 2>&1; then
  echo "OSS image without its setup wizard was accepted" >&2
  exit 1
fi
if MOCK_TVPROVISION_PRESENT=1 MOCK_YOUTUBE_PRESENT=1 MOCK_PHOTOS_PRESENT=0 \
    run_verifier oss disabled >/dev/null 2>&1; then
  echo "OSS image containing YouTube was accepted" >&2
  exit 1
fi
if MOCK_TVPROVISION_PRESENT=1 MOCK_YOUTUBE_PRESENT=0 MOCK_PHOTOS_PRESENT=1 \
    run_verifier oss disabled >/dev/null 2>&1; then
  echo "OSS image containing Google Photos was accepted" >&2
  exit 1
fi
if MOCK_FLICKY_PRESENT=0 run_verifier custom disabled >/dev/null 2>&1; then
  echo "Custom image without Flicky was accepted" >&2
  exit 1
fi
if MOCK_TVPROVISION_PRESENT=1 MOCK_FLICKY_PRESENT=0 MOCK_YOUTUBE_PRESENT=0 \
    run_verifier oss disabled >/dev/null 2>&1; then
  echo "OSS image without Flicky was accepted" >&2
  exit 1
fi

if MOCK_REPO_DIRTY=1 MOCK_WIDEVINE_PRESENT=0 run_verifier custom disabled >/dev/null 2>&1; then
  echo "Dirty source checkout was accepted" >&2
  exit 1
fi
if MOCK_REPO_FAIL=1 MOCK_WIDEVINE_PRESENT=0 run_verifier custom disabled >/dev/null 2>&1; then
  echo "Failed source-state inspection was accepted" >&2
  exit 1
fi

# Explicit variant output works without any images at the legacy location and
# must fail for a missing tree instead of falling back to another variant.
VARIANT_OUT="$SOURCE/out/user"
mkdir -p "$VARIANT_OUT/target/product"
mv "$PRODUCT_OUT" "$VARIANT_OUT/target/product/opi5_pro"
env PATH="$MOCK_BIN:$PATH" OPI5_KERNEL_PACKAGE_DIR="$PACKAGE_DIR" \
  "$ROOT/tools/verify-release.sh" --profile custom --widevine disabled --variant user \
  --build-id test-build --source "$SOURCE" --android-out "$VARIANT_OUT" \
  --kernel-out "$KERNEL_OUT" >/dev/null
if env PATH="$MOCK_BIN:$PATH" OPI5_KERNEL_PACKAGE_DIR="$PACKAGE_DIR" \
    "$ROOT/tools/verify-release.sh" --profile custom --widevine disabled --variant user \
    --build-id test-build --source "$SOURCE" --android-out "$SOURCE/out/userdebug" \
    --kernel-out "$KERNEL_OUT" >/dev/null 2>&1; then
  echo "Missing variant images were accepted" >&2
  exit 1
fi

# A board whose boot configuration names another device tree is rejected.
PLUS_DTB="$KERNEL_OUT/arch/arm64/boot/dts/rockchip/rk3588-orangepi-5-plus.dtb"
printf 'dtb\n' > "$PLUS_DTB"
cp "$PLUS_DTB" "$PACKAGE_DIR/rk3588-orangepi-5-plus.dtb"
printf 'fdtfile=rk3588-orangepi-5-plus.dtb\n' > "$PACKAGE_DIR/config.txt"
if env PATH="$MOCK_BIN:$PATH" OPI5_KERNEL_PACKAGE_DIR="$PACKAGE_DIR" \
    "$ROOT/tools/verify-release.sh" --profile custom --widevine disabled --variant user \
    --build-id test-build --source "$SOURCE" --android-out "$VARIANT_OUT" \
    --kernel-out "$KERNEL_OUT" >/dev/null 2>&1; then
  echo "Boot configuration with the wrong device tree was accepted" >&2
  exit 1
fi
env PATH="$MOCK_BIN:$PATH" OPI5_KERNEL_PACKAGE_DIR="$PACKAGE_DIR" \
  "$ROOT/tools/verify-release.sh" --profile custom --widevine disabled --variant user \
  --build-id test-build --source "$SOURCE" --android-out "$VARIANT_OUT" \
  --kernel-out "$KERNEL_OUT" --dtb rk3588-orangepi-5-plus.dtb \
  --product "Orange Pi 5 Plus" >/dev/null

echo "release verifier tests passed"
