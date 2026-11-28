#!/usr/bin/env bash

# Retry wrapper for network operations. A stalled transfer aborts through the
# git low-speed options, the failing URL is reported, and the caller waits for
# the operator to route that domain through their accelerator before retrying.

opi5_download_state_dir() {
  local dir=${ROOT:-$PWD}/.state
  mkdir -p "$dir"
  printf '%s' "$dir"
}

# Extract the last URL the failing command reported. A repo sync names the
# project, which is resolved through the client manifest; a git clone carries
# the URL itself in its output.
opi5_download_failed_url() {
  local log=$1 project url
  project=$(sed -n 's/^Fetching: *[0-9]*% *(\([^)]*\)).*/\1/p' "$log" | tail -n1)
  if [[ -n $project && -n ${SOURCE:-} && -x $SOURCE/.repo/repo/repo ]]; then
    url=$(cd "$SOURCE" && .repo/repo/repo list -f 2>/dev/null |
      awk -F' : ' -v p="$project" '$1 == p { print $2; exit }')
    [[ -n $url ]] && { printf '%s' "$url"; return; }
  fi
  grep -oE 'https?://[^[:space:]]+' "$log" | tail -n1
}

opi5_download_pause() {
  local url=$1 attempt=$2
  printf '\nDownload stalled or failed (attempt %s): %s\n' "$attempt" "${url:-unknown}" >&2
  if [[ -r /dev/tty ]]; then
    printf 'Add the domain to the accelerator, then press Enter to retry (Ctrl-C aborts): ' >&2
    IFS= read -r _ </dev/tty || true
  else
    printf 'No terminal; retrying immediately.\n' >&2
  fi
}

# opi5_run_guarded URL COMMAND...
# URL may be empty when the command reports its own project names.
opi5_run_guarded() {
  local url=$1 attempt=1 log status
  shift
  log=$(mktemp "$(opi5_download_state_dir)/download.XXXXXX")
  while :; do
    status=0
    "$@" 2>&1 | tee "$log" || status=$?
    if (( status == 0 )); then
      rm -f "$log"
      return 0
    fi
    [[ -z $url ]] && url=$(opi5_download_failed_url "$log") || true
    if (( attempt >= OPI5_DL_RETRIES )); then
      printf 'Giving up after %s attempts: %s\n' "$attempt" "${url:-unknown}" >&2
      rm -f "$log"
      return "$status"
    fi
    opi5_download_pause "${url:-unknown}" "$attempt"
    : > "$log"
    attempt=$((attempt + 1))
  done
}

# Clone a pinned repository into a reusable cache directory. The checkout is
# forced because callers patch the cached tree and switch pins between runs.
opi5_clone_pinned() {
  local url=$1 dir=$2 revision=$3
  opi5_git_guard_env
  if [[ -d $dir/.git ]] && git -C "$dir" cat-file -e "$revision^{commit}" 2>/dev/null; then
    git -C "$dir" checkout -q -f --detach "$revision"
    return 0
  fi
  rm -rf -- "$dir"
  mkdir -p "$(dirname "$dir")"
  opi5_run_guarded "$url" git clone -q --no-checkout "$url" "$dir" || return
  git -C "$dir" checkout -q -f --detach "$revision"
}
