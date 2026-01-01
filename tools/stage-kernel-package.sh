#!/usr/bin/env bash
set -euo pipefail

# Publish the kernel package as a local Git project and add it to the source
# checkout through a local manifest.
#
# The package carries controller commits (the boot script among them) that the
# pinned public manifest cannot reach, and pulling a fork from GitHub would
# drop them again on the next sync. Staging from the tree keeps the whole
# checkout local, so a sync always lands on what this controller carries.

ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
TEMPLATE="$ROOT/kernel-package"
PROJECT_PATH=device/opi/opi5_pro-kernel
PROJECT_NAME=opi5_pro-kernel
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
WORK=$(mktemp -d "$ROOT/.state/kernel-package.XXXXXX")
trap 'rm -rf -- "$WORK"' EXIT

# Fixed identity and timestamps make the commit hash depend only on content.
export GIT_AUTHOR_NAME=opi5 GIT_AUTHOR_EMAIL=opi5@builder
export GIT_COMMITTER_NAME=opi5 GIT_COMMITTER_EMAIL=opi5@builder
export GIT_AUTHOR_DATE="2026-01-01T00:00:00Z" GIT_COMMITTER_DATE="2026-01-01T00:00:00Z"

cp -a "$TEMPLATE/." "$WORK/"
# repo keeps the project's git dir under .repo and leaves a symlink here; the
# staged copy must start without one.
rm -rf "$WORK/.git"
(
  cd "$WORK"
  git init -q -b main
  git add -A
  git commit -q -m "kernel-package: Orange Pi 5 boot package"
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
cat > "$MANIFEST_DIR/opi5_kernel.xml" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<manifest>
  <remote name="opi5-local" fetch="file://$REMOTES" />
  <project path="$PROJECT_PATH" name="$PROJECT_NAME" remote="opi5-local" revision="$REVISION" />
</manifest>
EOF

# The staged tree is authoritative: a checkout that drifted from it (or still
# sits on the public revision) is overwritten rather than blocking the sync.
(cd "$SOURCE" && .repo/repo/repo sync -c -j1 --force-sync "$PROJECT_PATH")
printf 'Staged %s at %s\n' "$PROJECT_PATH" "$REVISION"
