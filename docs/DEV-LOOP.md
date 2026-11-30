# Fast development loop

Routine changes should not cost a full image build. On the reference host a
full build is dominated by the soong re-analysis (about 110 minutes at 30 GB
RAM), and that analysis only runs when the build graph changes. The loop below
never touches the graph.

Prerequisites, all true for the `userdebug` images built here:

- no AVB and no dm-verity (`BoardConfig.mk` declares neither), so `adb remount`
  works;
- adbd runs as root (`service.adb.root=1`);
- SELinux is permissive, so a wrong label does not fail at runtime.

Pick the lowest level that fits the change. Stop at the first one that works.

## 1. Userspace program or library

```bash
m <module>                     # build only the module, no install, no images
adb remount
adb push "$OUT/system/lib64/libfoo.so" /system/lib64/
adb reboot                     # a replaced .so stays mmap'd until restart
```

`/system` has only about 22 MiB free, so delete the old file first when the new
one is large. `m <module>` still runs soong analysis when an `Android.bp`
changed; a source-only edit does not.

## 2. Kernel module

```bash
make -C sources/oss/kernel/opi/rk3588 O=sources/oss/out/userdebug/kernel/opi5 \
  ARCH=arm64 LLVM=1 LLVM_IAS=1 M=drivers/<dir> modules
adb push <name>.ko /vendor/lib/modules/
adb shell insmod /vendor/lib/modules/<name>.ko
```

Modules are unsigned here, so no signing step is needed. `CONFIG_MODVERSIONS`
is on: build the module from the same tree and the same `.config`, never
against a different kernel build.

## 3. Boot script

`boot.scr` is a plain file on the boot partition, so a script change needs no
image build at all:

```bash
python3 tools/render-boot-script.py \
  --input sources/oss/device/opi/opi5_pro-kernel/boot.cmd \
  --output boot.scr --variant userdebug
adb push boot.scr /data/local/tmp/boot.scr
adb shell 'mkdir -p /mnt/bootpart && mount -t vfat /dev/block/by-name/boot /mnt/bootpart &&
  cp /data/local/tmp/boot.scr /mnt/bootpart/boot.scr && sync && umount /mnt/bootpart'
adb reboot
```

Use `--variant user` on a `user` image: the renderer strips
`androidboot.selinux=permissive` there and refuses the script otherwise.

## 4. Built-in kernel code

Rebuild the kernel and the boot image only, then write only the boot partition
(start sector 32768):

```bash
make -C sources/oss/kernel/opi/rk3588 O=sources/oss/out/userdebug/kernel/opi5 \
  ARCH=arm64 LLVM=1 LLVM_IAS=1 -j"$OPI5_JOBS" Image dtbs
# reinstall Image/DTB into the kernel package and re-render boot.scr as build.sh does
rkdeveloptool wl 32768 boot.img
```

`system` and `vendor` stay untouched. With `CONFIG_MODVERSIONS`, a rebuilt
kernel needs modules from the same build, so reflash `vendor` too if any module
changed.

## 5. Full build

Required whenever the build graph changes:

- product configuration: `device/` makefiles, properties, kernel fragment,
  `BoardConfig.mk`;
- any `Android.bp` or `Android.mk`;
- adding or removing a package, module or kernel module;
- switching board, variant, profile or Widevine;
- the first build of a tree.

`build.sh` also runs `installclean`, which is what drops files of removed
modules; a bypassed loop cannot see removals.

## What the loop does not give you

- `verify-release` and the release metadata are skipped, so the flashed device
  no longer matches the record under `releases/`;
- changes are lost on reflash;
- SELinux permissive hides label mistakes that a `user` build would reject.

Run a full build before cutting a release or before testing a `user` variant.
