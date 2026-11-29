#!/usr/bin/env bash

# Download endpoints. The AOSP manifest and the repo launcher default to a
# domestic mirror; GitHub stays direct unless a prefix is configured.

OPI5_AOSP_MANIFEST_URL=${OPI5_AOSP_MANIFEST_URL:-https://mirrors.tuna.tsinghua.edu.cn/git/AOSP/platform/manifest}
OPI5_REPO_URL=${OPI5_REPO_URL:-https://mirrors.tuna.tsinghua.edu.cn/git/git-repo}
OPI5_GITHUB_PREFIX=${OPI5_GITHUB_PREFIX:-}

# A transfer below OPI5_DL_SLOW_BYTES for OPI5_DL_SLOW_SECONDS is treated as
# stalled so the caller can report the URL and pause instead of hanging.
OPI5_DL_SLOW_BYTES=${OPI5_DL_SLOW_BYTES:-51200}
OPI5_DL_SLOW_SECONDS=${OPI5_DL_SLOW_SECONDS:-120}
OPI5_DL_RETRIES=${OPI5_DL_RETRIES:-3}

[[ $OPI5_DL_SLOW_BYTES =~ ^[1-9][0-9]*$ ]] || {
  echo "OPI5_DL_SLOW_BYTES must be a positive integer" >&2; return 2 2>/dev/null || exit 2;
}
[[ $OPI5_DL_SLOW_SECONDS =~ ^[1-9][0-9]*$ ]] || {
  echo "OPI5_DL_SLOW_SECONDS must be a positive integer" >&2; return 2 2>/dev/null || exit 2;
}
[[ $OPI5_DL_RETRIES =~ ^[1-9][0-9]*$ ]] || {
  echo "OPI5_DL_RETRIES must be a positive integer" >&2; return 2 2>/dev/null || exit 2;
}

export OPI5_AOSP_MANIFEST_URL OPI5_REPO_URL OPI5_GITHUB_PREFIX
export OPI5_DL_SLOW_BYTES OPI5_DL_SLOW_SECONDS OPI5_DL_RETRIES

# Abort a stalled transfer instead of waiting forever. Exported as git config
# so it reaches every git process the callers start.
opi5_git_guard_env() {
  GIT_CONFIG_COUNT=2
  GIT_CONFIG_KEY_0=http.lowSpeedLimit GIT_CONFIG_VALUE_0=$OPI5_DL_SLOW_BYTES
  GIT_CONFIG_KEY_1=http.lowSpeedTime GIT_CONFIG_VALUE_1=$OPI5_DL_SLOW_SECONDS
  export GIT_CONFIG_COUNT GIT_CONFIG_KEY_0 GIT_CONFIG_VALUE_0 GIT_CONFIG_KEY_1 GIT_CONFIG_VALUE_1
}

opi5_github_url() {
  local url=$1
  [[ -n $OPI5_GITHUB_PREFIX ]] || { printf '%s' "$url"; return; }
  printf '%s%s' "${OPI5_GITHUB_PREFIX%/}/" "$url"
}
