#!/usr/bin/env bash
set -euo pipefail

# Publish the Orange Pi 5 Plus product template as a local Git project and add
# it to the selected source checkout through a local manifest. The pinned
# public manifest cannot carry it because the repository is controller-local.

ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
TEMPLATE="$ROOT/device/opi5_plus"
PROJECT_PATH=device/opi/opi5_plus
PROJECT_NAME=opi5_plus-device
SOURCE= REMOTES=
while [[ $# -gt 0 ]]; do
  case "$1" in
    --source) SOURCE=${2:-}; shift 2 ;;
    --remotes) REMOTES=${2:-}; shift 2 ;;
    *) echo "Usage: $0 --source PATH --remotes PATH" >&2; exit 2 ;;
  esac
done
[[ -n $SOURCE && -n $REMOTES ]] || { echo "Missing --source or --remotes" >&2; exit 2; }
[[ -d "$SOURCE/.repo" ]] || { echo "Not an Android source checkout: $SOURCE" >&2; exit 2; }
[[ -d $TEMPLATE ]] || { echo "Missing template: $TEMPLATE" >&2; exit 2; }
command -v git >/dev/null || { echo "Missing host tool: git" >&2; exit 2; }

mkdir -p "$REMOTES" "$ROOT/.state"
REMOTES=$(cd "$REMOTES" && pwd)
BARE="$REMOTES/$PROJECT_NAME.git"
WORK=$(mktemp -d "$ROOT/.state/device-target.XXXXXX")
trap 'rm -rf -- "$WORK"' EXIT

# Fixed identity and timestamps make the commit hash depend only on content.
export GIT_AUTHOR_NAME=opi5 GIT_AUTHOR_EMAIL=opi5@builder
export GIT_COMMITTER_NAME=opi5 GIT_COMMITTER_EMAIL=opi5@builder
export GIT_AUTHOR_DATE="2026-01-01T00:00:00Z" GIT_COMMITTER_DATE="2026-01-01T00:00:00Z"

cp -a "$TEMPLATE/." "$WORK/"
(
  cd "$WORK"
  git init -q -b main
  git add -A
  git commit -q -m "device: add Orange Pi 5 Plus product target"
)
REVISION=$(git -C "$WORK" rev-parse HEAD)

if [[ ! -d $BARE ]]; then
  git clone -q --bare "$WORK" "$BARE"
  git -C "$BARE" remote remove origin >/dev/null 2>&1 || true
else
  git -C "$WORK" push -q --force "$BARE" main:main
fi

MANIFEST_DIR="$SOURCE/.repo/local_manifests"
mkdir -p "$MANIFEST_DIR"
cat > "$MANIFEST_DIR/opi5_plus.xml" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<manifest>
  <remote name="opi5-local" fetch="file://$REMOTES" />
  <project path="$PROJECT_PATH" name="$PROJECT_NAME" remote="opi5-local" revision="$REVISION" />
</manifest>
EOF

(cd "$SOURCE" && .repo/repo/repo sync -c -j1 "$PROJECT_PATH")
printf 'Staged %s at %s\n' "$PROJECT_PATH" "$REVISION"
