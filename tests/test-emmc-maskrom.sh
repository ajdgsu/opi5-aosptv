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
  rci)
    if [[ -f "$state/loader" ]]; then
      printf 'Chip Info:  38 38 35 33 0 8 0 20 1 0 0 0 40 40 4 0\r\n'
    else
      printf 'Read Chip Info failed!\n' >&2
      exit 1
    fi ;;
  rfi)
    if [[ $(cat "$state/storage" 2>/dev/null || echo 1) == 9 ]]; then
      printf 'Flash Info:\r\n\tFlash Size: 8000 Sectors\r\n'
    else
      printf 'Flash Info:\r\n\tFlash Size: 40000000 Sectors\r\n'
    fi ;;
  cs) printf '%s\n' "$2" > "$state/storage" ;;
  db) : > "$state/loader" ;;
  wl)
    # The real loader stamps a storage tag over the idblock padding at 0x30.
    if [[ $2 == 64 ]]; then
      cp "$3" "$state/spi"
      printf 'SNOR' | dd of="$state/spi" bs=1 seek=48 conv=notrunc status=none
      printf '%s\n' "$state/spi" > "$state/64"
    else
      printf '%s\n' "$3" > "$state/$2"
    fi ;;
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
    "$ROOT/tools/emmc-maskrom.sh" --image "$IMAGE" --loader "$LOADER" --tool "$FAKE" "$@"
}

run >/dev/null
mapfile -t calls < "$CALLS"
[[ ${calls[0]} == ld ]]
# A cold maskrom cannot answer the chip query, so the loader is downloaded and
# the query repeated; nothing is written before both succeed.
[[ ${calls[1]} == rci ]]
[[ ${calls[2]} == db\ "$LOADER" ]]
[[ ${calls[3]} == rci ]]
[[ ${calls[4]} == 'cs 1' ]]
[[ ${calls[5]} == rfi ]]
[[ ${calls[6]} == wl\ 0\ "$IMAGE" ]]
[[ ${calls[7]} == wl\ 0\ * ]]
[[ ${calls[8]} == wl\ "$(( 40000000 - 33 ))"\ * ]]
[[ ${calls[9]} == wl\ "$OPI5_USERDATA_START"\ * ]]
[[ ${calls[10]} == rl\ 0\ 34\ * ]]
[[ ${calls[11]} == rl\ "$(( 40000000 - 33 ))"\ 33\ * ]]
[[ ${calls[12]} == rd ]]

# The SPI boot flash is written and read back before the eMMC is touched, and
# the storage is switched back so the eMMC capacity is the one that sizes
# userdata.
SPI="$TEST_ROOT/uboot.img"
{ printf 'RKNS'; head -c 2044 /dev/urandom; } > "$SPI"
echo 1 > "$STATE/storage"
: > "$CALLS"
run --spi-loader "$SPI" >/dev/null
mapfile -t calls < "$CALLS"
[[ ${calls[2]} == 'cs 9' ]]
[[ ${calls[3]} == rfi ]]
[[ ${calls[4]} == wl\ 64\ "$SPI" ]]
[[ ${calls[5]} == rl\ 64\ 4\ * ]]
[[ ${calls[6]} == 'cs 1' ]]
[[ ${calls[7]} == rfi ]]
[[ ${calls[8]} == wl\ 0\ "$IMAGE" ]]
# The eMMC was still sized from the eMMC flash, not the SPI one.
[[ ${calls[10]} == wl\ "$(( 40000000 - 33 ))"\ * ]]

# A blob without the RKNS idblock is rejected before any write.
printf 'LDR ' > "$SPI"
: > "$CALLS"
if run --spi-loader "$SPI" >/dev/null 2>&1; then
  echo "A loader without an RKNS header was accepted" >&2; exit 1
fi
! grep -q '^wl' "$CALLS"
# A blob that overruns the SPI flash is rejected as well.
{ printf 'RKNS'; head -c $(( 8000 * 512 )) /dev/urandom; } > "$SPI"
: > "$CALLS"
if run --spi-loader "$SPI" >/dev/null 2>&1; then
  echo "An oversized SPI loader was accepted" >&2; exit 1
fi
! grep -q '^wl' "$CALLS"
rm -f "$SPI"
echo 1 > "$STATE/storage"

# A loader left running by an interrupted run is reused, not re-downloaded
# over: that hangs.
: > "$STATE/loader"
: > "$CALLS"
run >/dev/null
mapfile -t calls < "$CALLS"
[[ ${calls[1]} == rci ]]
[[ ${calls[2]} == 'cs 1' ]]
[[ ${calls[3]} == rfi ]]
if grep -qx db\ "$LOADER" "$CALLS"; then
  echo "A live loader was downloaded over" >&2; exit 1
fi
rm -f "$STATE/loader"

# Wrong chip is rejected before anything is written to the flash.
cat > "$FAKE" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$FAKE_CALLS"
case "$1" in
  ld) printf 'DevNo=1\tVid=0x2207,Pid=0x350b,LocationID=1\tMaskrom\n' ;;
  rci)
    if [[ -f "$FAKE_STATE/loader" ]]; then
      printf 'Chip Info:  36 36 35 33 0 6 0 20 1 0 0 0 40 40 4 0\r\n'
    else
      exit 1
    fi ;;
  db) : > "$FAKE_STATE/loader" ;;
esac
EOF
chmod +x "$FAKE"
: > "$CALLS"
if run >/dev/null 2>&1; then
  echo "Wrong chip was accepted" >&2; exit 1
fi
[[ $(wc -l < "$CALLS") -eq 4 ]]

# A chip query that answers nothing is reported, not silently skipped.
cat > "$FAKE" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$FAKE_CALLS"
case "$1" in
  ld) printf 'DevNo=1\tVid=0x2207,Pid=0x350b,LocationID=1\tMaskrom\n' ;;
  db) : > "$FAKE_STATE/loader" ;;
  rci) exit 1 ;;
esac
EOF
chmod +x "$FAKE"
: > "$CALLS"
if run >/dev/null 2>&1; then
  echo "Empty chip info was accepted" >&2; exit 1
fi
[[ $(wc -l < "$CALLS") -eq 4 ]]

# Two devices are ambiguous.
cat > "$FAKE" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$FAKE_CALLS"
case "$1" in
  ld) printf 'DevNo=1\tVid=0x2207,Pid=0x350b,LocationID=1\tMaskrom\nDevNo=2\tVid=0x2207,Pid=0x350b,LocationID=2\tMaskrom\n' ;;
  rci) printf 'Chip Info:  38 38 35 33 0 8 0 20 1 0 0 0 40 40 4 0\r\n' ;;
esac
EOF
chmod +x "$FAKE"
: > "$CALLS"
if run >/dev/null 2>&1; then
  echo "Two devices were accepted" >&2; exit 1
fi
[[ $(wc -l < "$CALLS") -eq 1 ]]

echo "maskrom tests passed"
