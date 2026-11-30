# Component repositories and upstreams

Every modified Android component is published under the `mrworf` account with
an `opi5-aosptv-` prefix. GitHub records a fork relationship where the source
project is hosted on GitHub. Components sourced from Android Git repositories
that GitHub cannot represent as forks are standalone mirrors with their
upstream recorded here.

| Component suffix | Publication kind | Upstream |
| --- | --- | --- |
| `android_build` | GitHub fork | `https://github.com/dvab-sarma/android_build` |
| `android_build_release` | standalone mirror | `https://android.googlesource.com/platform/build/release` |
| `android_device_google_atv` | standalone mirror | `https://android.googlesource.com/device/google/atv` |
| `android_device_opi_opi5_pro` | GitHub fork | `https://github.com/dvab-sarma/android_device_opi_opi5_pro` |
| `android_device_opi_opi5_pro-kernel` | GitHub fork | `https://github.com/dvab-sarma/android_device_opi_opi5_pro-kernel` |
| `android_external_drm_hwcomposer` | GitHub fork | `https://github.com/dvab-sarma/android_external_drm_hwcomposer` |
| `android_external_ffmpeg` | GitHub fork | `https://github.com/dvab-sarma/android_external_ffmpeg` |
| `android_external_ffmpeg_codec2` | GitHub fork | `https://github.com/dvab-sarma/android_external_ffmpeg_codec2` |
| `android_external_libudev-zero` | GitHub fork | `https://github.com/dvab-sarma/android_external_libudev-zero` |
| `android_external_minigbm` | GitHub fork | `https://github.com/dvab-sarma/android_external_minigbm` |
| `android_frameworks_av` | standalone mirror | `https://android.googlesource.com/platform/frameworks/av` |
| `android_frameworks_base` | GitHub fork | `https://github.com/aosp-mirror/platform_frameworks_base` |
| `android_frameworks_native` | standalone mirror | `https://android.googlesource.com/platform/frameworks/native` |
| `android_hardware_rockchip_librga` | standalone mirror | `https://github.com/yisding/librga` |
| `android_kernel_rk_opi` | GitHub fork | `https://github.com/dvab-sarma/android_kernel_rk_opi` |
| `android_packages_apps_TvSettings` | standalone mirror | `https://android.googlesource.com/platform/packages/apps/TvSettings` |
| `android_packages_modules_Bluetooth` | standalone mirror | `https://android.googlesource.com/platform/packages/modules/Bluetooth` |
| `android_packages_modules_Permission` | standalone mirror | `https://android.googlesource.com/platform/packages/modules/Permission` |
| `android_packages_modules_Wifi` | standalone mirror | `https://android.googlesource.com/platform/packages/modules/Wifi` |
| `android_system_core` | GitHub fork | `https://github.com/aosp-mirror/platform_system_core` |
| `android_system_memory_libmeminfo` | standalone mirror | `https://android.googlesource.com/platform/system/memory/libmeminfo` |
| `android_system_sepolicy` | standalone mirror | `https://android.googlesource.com/platform/system/sepolicy` |
| `proprietary_vendor_opi` | GitHub fork with OSS-only publication history | `https://github.com/dvab-sarma/proprietary_vendor_opi` |

Unmodified projects referenced directly by the manifest remain pinned to their
original upstream repositories and do not get redundant project forks.

Host-only sources are cloned under `remotes/` and pinned by commit or tag
instead of being manifest projects:

| Tool | Upstream | Pin |
| --- | --- | --- |
| Orange Pi 5 Plus U-Boot (vendor) | `https://github.com/orangepi-xunlong/u-boot-orangepi` | `5e34a2115e1dd9128892b828d869f74677361a78` |
| RK3588 loader inis and blobs (vendor) | `https://github.com/rockchip-linux/rkbin` | `3e288fe814e059dd06833495f845cab04ac20a5c` |
| Orange Pi 5 Plus U-Boot (mainline) | `https://github.com/u-boot/u-boot` | tag `v2026.10` |
| RK3588 BL31/DDR blobs (mainline) | `https://github.com/armbian/rkbin` | `98f106532c684c1741c10d027566bfd3662a4698` |
| `rkdeveloptool` | `https://github.com/rockchip-linux/rkdeveloptool` | `304f073752fd25c854e1bcf05d8e7f925b1f4e14` |

The Plus builds its U-Boot from the vendor tree. As a fallback,
`OPI5_UBOOT_SOURCE=reference` takes the same U-Boot from the Ubuntu-Rockchip
2.4.0 image (`https://github.com/Joshua-Riek/ubuntu-rockchip`, release
`v2.4.0`, `ubuntu-24.04-preinstalled-server-arm64-orangepi-5-plus.img.xz`)
with `tools/fetch-uboot-plus.sh`, which extracts sectors 64-24639 and checks
the result. Mainline v2026.10 hangs before USB and carries no rk3588 display
driver. The mainline recipe and its
two RK3588 cold-boot patches in `config/uboot/patches` stay in the tree for a
retest once a console is available; those patches are copied from
`https://github.com/armbian/build` at
`dff8ebe2f9bda19fe3f042f8d7563350602968cd`.
