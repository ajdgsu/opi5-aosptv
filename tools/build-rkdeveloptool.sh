#!/usr/bin/env bash
set -euo pipefail

# Build rkdeveloptool from its pinned source. The distribution has no package,
# so the tool is compiled into the ignored output tree and reused.

ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
source "$ROOT/lib/mirrors.sh"
source "$ROOT/lib/download-guard.sh"

URL=$(opi5_github_url https://github.com/rockchip-linux/rkdeveloptool)
REV=304f073752fd25c854e1bcf05d8e7f925b1f4e14
SRC="$ROOT/remotes/rkdeveloptool"
OUT="$ROOT/out/opi5/host-tools/rkdeveloptool"

for tool in autoconf automake libtool pkg-config g++ make; do
  command -v "$tool" >/dev/null || { echo "Missing host tool: $tool" >&2; exit 2; }
done
pkg-config --exists libusb-1.0 || { echo "Missing libusb-1.0 development files" >&2; exit 2; }

if [[ -x $OUT/bin/rkdeveloptool ]]; then
  printf '%s\n' "$OUT/bin/rkdeveloptool"
  exit 0
fi

opi5_clone_pinned "$URL" "$SRC" "$REV"
# Keep stdout clean: the caller captures the installed binary path from it.
(
  cd "$SRC"
  ./autogen.sh
  ./configure --prefix="$OUT"
  make -j"$(nproc)"
  make install
) >&2
[[ -x $OUT/bin/rkdeveloptool ]] || { echo "rkdeveloptool build produced no binary" >&2; exit 2; }
printf '%s\n' "$OUT/bin/rkdeveloptool"
