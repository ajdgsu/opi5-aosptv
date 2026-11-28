#!/usr/bin/env bash
set -euo pipefail
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
source "$ROOT/lib/disk-layout.sh"
mkdir -p "$ROOT/.state"
TEST_ROOT=$(mktemp -d "$ROOT/.state/maskrom-test.XXXXXX")
trap 'rm -rf -- "$TEST_ROOT"' EXIT

FAKE="$TEST_ROOT/rkdeveloptool"
CALLS="$TEST_ROOT/calls"
STATE="$TEST_ROOT/state"
mkdir -p "$STATE"
cat > "$FAKE" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
calls=$FAKE_CALLS state=$FAKE_STATE
printf '%s\n' "$*" >> "$calls"
case "$1" in
  ld) printf 'DevNo=1\tVid=0x2207,Pid=0x350b,LocationID=1\tMaskrom\n' ;;
  rci) printf 'Chip Info: 35880000 00000000\r\n' ;;
  rfi) printf 'Flash Info:\r\n\tFlash Size: 40000000 Sectors\r\n' ;;
  db) : ;;
  wl) printf '%s\n' "$3" > "$state/$2" ;;
  rl) dd if="$(cat "$state/$2")" of="$4" bs=512 count="$3" status=none ;;
  rd) : ;;
  *) exit 2 ;;
esac
EOF
chmod +x "$FAKE"

IMAGE="$TEST_ROOT/image.img"
dd if=/dev/urandom of="$IMAGE" bs=4096 count=1 status=none
LOADER="$TEST_ROOT/loader.bin"
: > "$LOADER"

run() {
  FAKE_CALLS="$CALLS" FAKE_STATE="$STATE" \
    OPI5_MASKROM_ALLOW_NONROOT=true OPI5_MASKROM_ASSUME_YES=true \
    "$ROOT/tools/emmc-maskrom.sh" --image "$IMAGE" --loader "$LOADER" --tool "$FAKE"
}

run >/dev/null
mapfile -t calls < "$CALLS"
[[ ${calls[0]} == ld ]]
[[ ${calls[1]} == rci ]]
[[ ${calls[2]} == db\ "$LOADER" ]]
[[ ${calls[3]} == rfi ]]
[[ ${calls[4]} == wl\ 0\ "$IMAGE" ]]
[[ ${calls[5]} == wl\ 0\ * ]]
[[ ${calls[6]} == wl\ "$(( 40000000 - 33 ))"\ * ]]
[[ ${calls[7]} == wl\ "$OPI5_USERDATA_START"\ * ]]
[[ ${calls[8]} == rl\ 0\ 34\ * ]]
[[ ${calls[9]} == rl\ "$(( 40000000 - 33 ))"\ 33\ * ]]
[[ ${calls[10]} == rd ]]

# Wrong chip is rejected before anything is written.
cat > "$FAKE" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$FAKE_CALLS"
case "$1" in
  ld) printf 'DevNo=1\tVid=0x2207,Pid=0x350b,LocationID=1\tMaskrom\n' ;;
  rci) printf 'Chip Info: 35660000 00000000\r\n' ;;
esac
EOF
chmod +x "$FAKE"
: > "$CALLS"
if run >/dev/null 2>&1; then
  echo "Wrong chip was accepted" >&2; exit 1
fi
[[ $(wc -l < "$CALLS") -eq 2 ]]

# Two devices are ambiguous.
cat > "$FAKE" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$FAKE_CALLS"
case "$1" in
  ld) printf 'DevNo=1\tVid=0x2207,Pid=0x350b,LocationID=1\tMaskrom\nDevNo=2\tVid=0x2207,Pid=0x350b,LocationID=2\tMaskrom\n' ;;
  rci) printf 'Chip Info: 35880000 00000000\r\n' ;;
esac
EOF
chmod +x "$FAKE"
: > "$CALLS"
if run >/dev/null 2>&1; then
  echo "Two devices were accepted" >&2; exit 1
fi
[[ $(wc -l < "$CALLS") -eq 1 ]]

echo "maskrom tests passed"
