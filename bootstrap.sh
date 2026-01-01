#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
source "$ROOT/lib/profile.sh"
source "$ROOT/lib/board.sh"
source "$ROOT/lib/mirrors.sh"
source "$ROOT/lib/download-guard.sh"
opi5_resolve_profile "$ROOT" "$@"
opi5_resolve_board "$ROOT"
opi5_require_adb_key "$ROOT"

if ! command -v repo >/dev/null; then
  echo "Android repo launcher is required; install it from $OPI5_REPO_URL" >&2
  exit 2
fi
# repo self-updates inside the checkout; prefer that copy over a stale system
# launcher once it exists.
REPO=$(command -v repo)
PUBLIC_BASE=${OPI5_PUBLIC_GIT_BASE:-$(opi5_github_url https://github.com/mrworf/)}
UPSTREAM_BASE=${OPI5_UPSTREAM_GIT_BASE:-$(opi5_github_url https://github.com/dvab-sarma/)}
# Projects this controller has forked and carries its own commits in.
AJDGSU_BASE=${OPI5_AJDGSU_GIT_BASE:-$(opi5_github_url https://github.com/ajdgsu/)}
SOURCE_SLOT=$(opi5_source_slot)
SOURCE="$ROOT/sources/$SOURCE_SLOT"
MANIFEST_DIR="$SOURCE/.repo/local_manifests"
mkdir -p "$SOURCE" "$ROOT/.state/manifests"

if [[ -x $SOURCE/.repo/repo/repo ]]; then
  REPO=$SOURCE/.repo/repo/repo
fi
if [[ ! -f "$SOURCE/.repo/repo/main.py" ]]; then
  probe=$(dirname "$SOURCE")
  outer_repo=
  while [[ $probe != / ]]; do
    if [[ -f $probe/.repo/repo/main.py ]]; then
      outer_repo=$probe
      break
    fi
    probe=$(dirname "$probe")
  done
  if [[ -n $outer_repo ]]; then
    mkdir -p "$SOURCE/.repo"
    git clone --quiet --shared "$outer_repo/.repo/repo" "$SOURCE/.repo/repo"
  fi
  repo_init=("$REPO" init --depth=1 --no-clone-bundle --repo-url "$OPI5_REPO_URL")
  # Newer repo launchers dropped these two options; keep them when supported.
  repo_help=$("$REPO" init --help 2>/dev/null || true)
  grep -q -- '--no-outer-manifest' <<<"$repo_help" && repo_init+=(--no-outer-manifest)
  grep -q -- '--this-manifest-only' <<<"$repo_help" && repo_init+=(--this-manifest-only)
  repo_init+=(-u "$OPI5_AOSP_MANIFEST_URL" -b android-17.0.0_r1)
  (cd "$SOURCE" && REPO_URL="$OPI5_REPO_URL" "${repo_init[@]}")
fi
mkdir -p "$MANIFEST_DIR"
sed -e "s|@PUBLIC_GIT_BASE@|$PUBLIC_BASE|g" -e "s|@UPSTREAM_GIT_BASE@|$UPSTREAM_BASE|g" \
  -e "s|@AJDGSU_GIT_BASE@|$AJDGSU_BASE|g" \
  "$ROOT/manifests/opi5-public.xml.in" > "$MANIFEST_DIR/opi5-public.xml"

if [[ $OPI5_PROFILE == custom ]]; then
  customization="$ROOT/local/customization"
  gapps="$customization/gapps.xml"
  [[ -f "$gapps" ]] || { echo "Custom profile requires $gapps" >&2; exit 2; }
  install -m 0644 "$gapps" "$MANIFEST_DIR/gapps.xml"
  if [[ $OPI5_WIDEVINE == enabled ]]; then
    widevine="$customization/widevine.xml"
    [[ -f "$widevine" ]] || { echo "Widevine enabled but $widevine is missing" >&2; exit 2; }
    install -m 0644 "$widevine" "$MANIFEST_DIR/widevine.xml"
  else
    rm -f "$MANIFEST_DIR/widevine.xml"
  fi
else
  rm -f "$MANIFEST_DIR/gapps.xml" "$MANIFEST_DIR/widevine.xml"
fi

# The kernel package carries controller commits, so it is staged locally for
# both boards instead of being fetched from GitHub.
"$ROOT/tools/stage-kernel-package.sh" --source "$SOURCE" --remotes "$ROOT/remotes"

# Stage the board's local project before the sync so the sync fetches it.
if [[ -n $OPI5_DEVICE_TARGET ]]; then
  "$ROOT/tools/stage-device-target.sh" --source "$SOURCE" --remotes "$ROOT/remotes"
else
  # Do not leave another board's local project in the manifest: it would keep
  # syncing and would leak into the build ID.
  rm -f "$MANIFEST_DIR/opi5_plus.xml"
fi

SYNC_JOBS=${OPI5_SYNC_JOBS:-8}
[[ $SYNC_JOBS =~ ^[1-9][0-9]*$ ]] || { echo "OPI5_SYNC_JOBS must be a positive integer" >&2; exit 2; }
opi5_git_guard_env
opi5_run_guarded "" bash -c 'cd "$1" && exec "$3" sync -c -j"$2" --retry-fetches=3' \
  _ "$SOURCE" "$SYNC_JOBS" "$REPO"
printf 'Bootstrapped %s (Widevine %s, board %s) at %s\n' \
  "$OPI5_PROFILE" "$OPI5_WIDEVINE" "$OPI5_BOARD" "$SOURCE"
