# Building

## Host requirements

Install the Android `repo` launcher and the normal Android build prerequisites,
plus `git`, `python3`, `rsync`, `sfdisk`, `sgdisk`, `mtools`, `e2fsprogs`, and
`jq`.  The Orange Pi 5 Plus path additionally needs `aarch64-linux-gnu-gcc`,
`patch`, and the `libusb` development files.  The checkout and all output
remain below this RAID-backed repository.

Configure the ignored repository-local ADB public key first.  Then bootstrap
and build one of the supported profiles.  Parallelism is fixed at `-j26`.
Source sync defaults to eight concurrent network fetches to avoid public-server
rate limits and can be overridden with `OPI5_SYNC_JOBS`.

```bash
./configure-adb-key --from "$HOME/.android/adbkey.pub"
./bootstrap.sh --profile oss
./build.sh --profile oss
```

## Build variants

Content profiles and Android build variants are independent. ADB is enabled in
every variant. `user` builds set `ro.adb.secure=1` and accept only a host whose
public key is the packaged one; `userdebug` leaves it unset, so adbd accepts any
host key. The Orange Pi 5 keeps all external USB connectors in host mode and
therefore serves ADB over Ethernet; the Orange Pi 5 Plus serves it over a USB
gadget on its USB-C port and opens no TCP listener. On `userdebug` the Plus also
starts adbd as root (`service.adb.root=1`), so `adb shell` is a root shell
without an `adb root` step; `user` builds still drop to `shell` because
`ro.debuggable=0`. `userdebug` is the default and also keeps persistent
kernel-log capture for development:

```bash
./build.sh --profile oss --variant userdebug
```

The `user` variant is non-debuggable, keeps ADB authentication enforced, does
not start persistent kernel logging, enables Android debugfs restrictions, and
removes the board's permissive SELinux boot argument. On the first `user`
build, the controller generates an ignored local release-signing identity
before compilation:

```bash
./build.sh --profile oss --variant user
```

Back up the generated `local/signing` directory securely and reuse it for all
future releases. You can generate it ahead of time or customize its public
certificate subject with `./configure-release-signing`; see
[`local/README.md`](../local/README.md). The build creates target-files, signs
source-built APK containers using the standard Android key mappings while
preserving explicitly presigned external artifacts, replaces every APEX payload
key with the configured APEX release key, regenerates partition images, and
only then assembles the Orange Pi disk image. This is application and APEX
release signing; this board does not currently implement AVB or rollback
protection.

Every build uses a deterministic `OPI5.<hash>` build number derived from the
selected profile, variant, and checked-out project revisions. It also uses the
neutral builder identity `opi5@builder`, so release properties do not disclose
the workstation account or hostname.

The build validates the ignored controller-repository copy and stages only that
public key under the selected Android source tree. Soong requires source inputs
to reside below the source root. The staged `.opi5-config/adbkey.pub` is local
build state and is never part of a Git project; ADB private keys are rejected.

The three isolated source slots are `sources/oss`, `sources/custom-gapps`, and
`sources/custom-widevine`. Within each source slot, builds use separate output
trees: `out/userdebug` and `out/user`. Each retains its own Android and kernel
intermediates, host signing tools, temporary files, and partition images. Images
are under `out/<variant>/target/product/opi5_pro`, while final image names
identify Orange Pi 5. Switching variants does not overwrite the other variant's
images or invalidate its compilation cache; the first build of each tree is
cold. The wrapper still reinstalls the selected variant's product staging tree
to ensure consistent partition build identities, but keeps compiled intermediates.

For manual `m` invocations from a source checkout, first export
`OUT_DIR=out/userdebug` (or `out/user`) and use that variant's kernel paths, as
the wrapper does. Existing legacy `out/target/product/opi5_pro` artifacts and
their release metadata are left untouched; no automatic migration is performed.

`bootstrap.sh` accepts `OPI5_PUBLIC_GIT_BASE` and defaults to the anonymous
public GitHub namespace `https://github.com/mrworf/`. Override it with a URL
prefix ending in `/` when validating another mirror.

The controller itself lives at `https://github.com/ajdgsu/opi5-aosptv`.

The kernel package `device/opi/opi5_pro-kernel` carries controller commits (the
boot script among them), so `bootstrap.sh` does not fetch it at all:
`tools/stage-kernel-package.sh` publishes the `kernel-package/` tree as a local
bare repository under `remotes/` and points a local manifest at it, the same
way the Plus product target is staged. A sync therefore always lands on the
tree this checkout carries and never on a fork that lags behind it. Edit
`kernel-package/`, not the staged copy under `sources/`. The remaining
components come from the pinned public manifest.

When this repository is nested below an existing Android checkout, bootstrap
seeds a separate repo tool installation from the parent and still creates an
independent shallow client. It never reuses or syncs the parent checkout.

## Kernel modules

`build.sh` limits modular drivers to the board hardware, USB Wi-Fi families
covered by the bundled firmware, UVC webcams, Bluetooth support, USB audio,
and USB keyboard, mouse, and gamepad drivers. Standard USB audio, generic HID,
USB Bluetooth HCI, and several common gamepad drivers are built into the kernel.
The build packages only modules listed by the current kernel `modules.order`;
old `.ko` files in an incremental output directory cannot enter `vendor.img`.
Because the kernel uses `CONFIG_MODVERSIONS`, always deploy its matching
`boot.img` and `vendor.img` together.

## Orange Pi 5 Plus

`--board opi5-plus` selects the Orange Pi 5 Plus. The product keeps
`PRODUCT_DEVICE=opi5_pro` so it shares the output tree, `system.img` and
`vendor.img` with the Orange Pi 5; only `boot.img` and the U-Boot are rebuilt.
`--target` selects the boot medium (`emmc`, `sdcard`, `nvme`, `usb`) and
defaults to `emmc` for this board.

The image is a small eMMC installer: the default `OPI5_IMAGE_SIZE_MIB=6144`
leaves about 2.5 GiB of userdata, and the maskrom writer grows userdata to the
real flash capacity afterwards. Override the variable for a different size; the
image must stay above the fixed partition layout.

The board boots from its SPI NOR flash. U-Boot is written there at sector 64
and the eMMC only holds the system, so `build-plus-emmc.sh` passes the blob to
`tools/emmc-maskrom.sh` as `--spi-loader` and that write is verified by
readback. Writing only the eMMC leaves the old boot loader in place.

U-Boot comes from the vendor tree `orangepi-xunlong/u-boot-orangepi` branch
`v2017.09-rk3588` with `orangepi_5_plus_defconfig`, packed with the
`RK3588MINIALL.ini` and blobs of `rockchip-linux/rkbin`.
`OPI5_UBOOT_SOURCE=reference` instead extracts the boot sectors of the
Ubuntu-Rockchip 2.4.0 image with `tools/fetch-uboot-plus.sh`; that blob also
boots this board and is a fallback if the vendor build regresses. Mainline
`u-boot` v2026.10 builds as well but hung before USB with no console: its
`drivers/video` has no rk3588 code, so the failure is invisible on screen.

Both builders produce a single blob with the loader first and `uboot.img` at
the sector the SPL falls back to (`0x4000`); the image has no `uboot`
partition, so that fixed offset is what places the payload.
`tools/verify-uboot.py` rejects an image without the Plus device tree or one
that would overlap the boot partition.

The vendor tree predates GCC 16 and Python 3, so the script passes
`KCFLAGS=-Wno-error`, ports the FIT generator through
`config/uboot-vendor/patches`, and puts a `python2` shim in front of
`python3`. The same patch set enables the legacy image format (without it the
`boot.scr` header runs as text), the `sleep` and `led` commands, and adds the
blue LED node the boot script blinks. U-Boot is compiled with
`aarch64-linux-gnu-gcc`, which must be installed.

The kernel additionally merges `config/kernel/opi5-plus.fragment` so the two
RTL8125 ports get `CONFIG_R8169`, and applies
`config/kernel/opi5-plus-opp-24ghz.patch`. That patch enables the 2.4 GHz A76
operating point on both big clusters at the 1.05 V regulator ceiling, the same
values as Armbian's `rockchip-rk3588-opp-oc-24ghz` overlay; it is not an
overclock beyond the RK3588 rating. The patch is committed into the kernel
checkout so the release verifier still sees a clean tree.

The fragment also retains the drivers for the rest of the on-board hardware,
which the shared defconfig only offers as modules that
`tools/trim-kernel-modules.sh` would otherwise drop: `iwlwifi`/`iwlmvm` and
`rfkill-gpio` for the Intel AX200 in the M.2 slot, `rc-core` with
`ir-gpio-cir` for the 40-pin header IR receiver, `sensors-pwm-fan` for the fan,
and the `rocket` NPU driver. `device/opi5_plus/firmware/pcie_wifi` ships the
AX200 Wi-Fi and Bluetooth images and the RTL8125 MCU image, with their
licences, because none of them are in the USB-Wi-Fi bundle.

`iwlwifi` loads its op mode with `request_module()`, which does not work out of
the box here: system `init.rc` writes an empty `/proc/sys/kernel/modprobe` and
Android's `modprobe` only scans `/lib/modules`, a path this read-only rootfs
does not have. `init.opi5.usb.rc` therefore restores the path and `insmod`s
both `iwlwifi` and `iwlmvm` during `early-init`, before the PCI bus
enumerates. Everything else autoloads through `ueventd` as usual.

`config/kernel/opi5-plus-supply-nodes.patch` adds the missing `VCC-supply`
properties: 5 V for the speaker amplifier, 3.3 V for the headphone amplifier,
and 3.3 V for the SPI NOR. Without them the audio amplifiers sit on a dummy
regulator and DAPM cannot power-gate them, and both SPI and audio log a supply
warning on every boot.

`config/kernel/opi5-plus-supply-nodes.patch` adds the missing `VCC-supply`
properties: 5 V for the speaker amplifier, 3.3 V for the headphone amplifier,
and 3.3 V for the SPI NOR. Without them the audio amplifiers sit on a dummy
regulator and DAPM cannot power-gate them, and both SPI and audio log a supply
warning on every boot.

The IR receiver needs two more patches. `opi5-plus-ir-pullup.patch` puts a
pull-up on its open-drain input, which upstream leaves floating.
`opi5-plus-ir-keymap.patch` adds the `rc-opi5-plus` table (NEC, address 0x90),
names it from the node, and marks the node as a wakeup source so the power key
can wake the box. `device/opi5_plus/keylayout/gpio_ir_recv.kl` maps the
resulting Linux key codes to Android key codes, because `Generic.kl` has no
entry for the D-pad centre, TV, TV input, VOD or setup keys. The NEC, Sony,
RC-5 and RC-6 decoders are all retained, since the same remote sends SIRC for a
few keys.

The remote's TV and VOD buttons are declared as framework global keys by the
static overlay `device/opi5_plus/overlay-app`, and the `Opi5Keys` app starts the
TV app or the default player from them, so they work from any screen. The map
has to be an overlay package: the ATV framework overlay ships its own
`global_keys.xml` and beats a plain product overlay. SETUP is mapped straight to
`KEYCODE_SETTINGS` and needs no handler.

Audio routing, CEC and Bluetooth settings are still inherited from the Orange
Pi 5 Pro product and are not yet retargeted.

```bash
./bootstrap.sh --profile oss --board opi5-plus
./build-plus-emmc.sh --profile oss --variant userdebug
```

## Downloads

AOSP is fetched from the Tsinghua mirror by default; GitHub is used directly.
Override with `OPI5_AOSP_MANIFEST_URL`, `OPI5_REPO_URL`, or
`OPI5_GITHUB_PREFIX` (a proxy prefix such as `https://ghfast.top/`). A transfer
slower than `OPI5_DL_SLOW_BYTES` for `OPI5_DL_SLOW_SECONDS` aborts; the failing
URL is printed and the script waits for you to route that domain before
retrying, up to `OPI5_DL_RETRIES` attempts.

## Controller checks

Run the fast controller-level checks before a long build:

```bash
bash tests/test-profiles.sh
bash tests/test-adb-key.sh
bash tests/test-build-identity.sh
bash tests/test-build-output.sh
bash tests/test-release-signing.sh
bash tests/test-release-verifier.sh
bash tests/test-release-metadata.sh
bash tests/test-flash-command.sh
bash tests/test-flicky-install-access.sh
bash tests/test-kernel-module-selection.sh
bash tests/test-kernel-module-retention.sh
bash tests/test-board.sh
bash tests/test-emmc-maskrom.sh
bash tests/test-documentation.sh
```

`build.sh` also invokes the release verifier after image assembly. It rejects
dirty source projects, a missing Orange Pi 5 DTB, a kernel/package mismatch,
and payloads that do not match the selected profile. Every image must contain
the pinned, maintainer-signed Flicky build and must not contain Google Photos.
An OSS image containing YouTube is rejected, while a custom image missing
YouTube is rejected.

Each successful build also creates an ignored record under `releases/` with a
`release.json` file and an exact-revision `source-manifest.xml`. The record
identifies the selected profile, Orange Pi 5 DTB, and SHA-256 hashes for the
full-disk, boot, system, and vendor images. It also records the variant,
source-derived build ID, and whether development or release signing was used.
Keep it with any image you retain;
it intentionally is not committed to the controller repository.
