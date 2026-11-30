#!/usr/bin/env bash
# SPDX-License-Identifier: MIT

# Input validators for the OpenGrep composite action.
#
# Each function returns 0 on success and 1 on failure (never exits) so the
# same code path is exercised by bats unit tests and by action.yml's
# composite steps. Call sites in action.yml convert a nonzero return into
# `exit 1` to abort the step.
#
# Keep error message prefixes stable; the security test suite and downstream
# consumers may match on them.

# Reject path traversal, overlong paths, and ASCII control characters.
validate_path() {
  local path="$1"
  local max_length=500

  # Length check
  if [ ${#path} -gt $max_length ]; then
    printf 'Error: Path too long (max %s chars)\n' "$max_length"
    return 1
  fi

  # Traversal protection: reject any ".." segment or percent-encoded variants
  if [[ "$path" =~ (^|/)\.\.(/|$) ]] \
     || [[ "${path,,}" == *%2e%2e* ]] \
     || [[ "${path,,}" == *..%2f* ]] \
     || [[ "${path,,}" == *%2e.* ]] \
     || [[ "${path,,}" == *.%2e* ]]; then
    printf 'Error: Path traversal detected in: %s\n' "$path"
    return 1
  fi

  # Bash variables cannot contain NUL bytes; reject the other ASCII control
  # bytes under a byte-oriented locale so UTF-8 input is not split with printf.
  local LC_ALL=C
  if [[ "$path" == *[[:cntrl:]]* ]]; then
    printf 'Error: Invalid characters in path: %s\n' "$path"
    return 1
  fi

  return 0
}

# Include pattern validator: length cap, control-char rejection, charset allowlist.
validate_include_pattern() {
  local p="$1"
  local max_length=500

  # Length cap (same defense-in-depth cap as path-like inputs)
  if [ ${#p} -gt $max_length ]; then
    printf 'Error: include pattern too long (>%s chars): %s\n' "$max_length" "$p" >&2
    return 1
  fi

  # Bash variables cannot contain NUL bytes; reject the other ASCII control
  # bytes under a byte-oriented locale.
  local LC_ALL=C
  if [[ "$p" == *[[:cntrl:]]* ]]; then
    printf 'Error: include pattern contains control characters: %s\n' "$p" >&2
    return 1
  fi

  # Whitelist allowed characters (common glob/pattern set)
  # Character class order matters in bash regex: ] must come first to be
  # literal, [ is literal inside a class, - must be last to avoid being a
  # range. Escaping with \] breaks the class entirely (rejects everything).
  if ! [[ "$p" =~ ^[]A-Za-z0-9._*/+?={}:,@%^~[-]+$ ]]; then
    printf 'Error: include pattern has invalid characters: %s\n' "$p" >&2
    return 1
  fi
  return 0
}

# Numeric validator with per-input upper bounds. Empty values are treated
# as "input not provided" and accepted (matches prior behaviour where the
# outer `if [ -n ... ]` gated the check).
validate_numeric() {
  local name="$1"
  local value="$2"

  [ -n "$value" ] || return 0

  if ! [[ "$value" =~ ^[0-9]+$ ]]; then
    printf 'Error: %s must be a positive integer\n' "$name"
    return 1
  fi

  case "$name" in
    "max-target-bytes")
      if [ "$value" -gt 1073741824 ]; then  # 1GB limit
        printf 'Error: max-target-bytes too large (max 1GB)\n'
        return 1
      fi
      ;;
    "timeout")
      if [ "$value" -gt 3600 ]; then  # 1 hour limit
        printf 'Error: timeout too large (max 3600 seconds)\n'
        return 1
      fi
      ;;
    "jobs")
      if [ "$value" -gt 16 ]; then  # Reasonable limit
        printf 'Error: jobs too large (max 16)\n'
        return 1
      fi
      ;;
    "interfile-timeout")
      if [ "$value" -gt 10800 ]; then  # 3 hours; 0 means no limit
        printf 'Error: interfile-timeout too large (max 10800 seconds)\n'
        return 1
      fi
      ;;
  esac

  return 0
}

# Boolean validator: accept only the literal strings "true" and "false".
# Empty input is accepted (treated as not provided), matching the
# original `if [ -n "$input_value" ]` gating in action.yml.
validate_boolean() {
  local name="$1"
  local value="$2"

  [ -n "$value" ] || return 0

  case "$value" in
    "true"|"false") return 0 ;;
    *)
      printf 'Error: %s must be '\''true'\'' or '\''false'\''\n' "$name"
      return 1
      ;;
  esac
}

# OpenGrep version validator. Accepts "latest" as an explicit opt-in or a
# release tag in the form 1.2.3 / v1.2.3, with optional prerelease suffixes.
validate_opengrep_version() {
  local value="$1"

  [ -n "$value" ] || return 0

  if [ "$value" = "latest" ]; then
    return 0
  fi

  if [[ "$value" =~ ^v?[0-9]+[.][0-9]+[.][0-9]+([-][A-Za-z0-9][A-Za-z0-9.-]*)?$ ]]; then
    return 0
  fi

  printf 'Error: Invalid OpenGrep version\n'
  return 1
}

# Map a runner platform, and the OpenGrep version to install, to the release
# asset to download.
#
# Prints the asset name on stdout and returns 0 for a supported platform;
# prints an explicit error to stderr and returns 1 otherwise. The action
# calls this during input validation so an unsupported runner fails with a
# clear message instead of a curl 404 halfway through the install step.
#
# The Linux x86 CLI asset was renamed in OpenGrep 2.0.0:
#
#   1.x   opengrep_manylinux_x86
#   2.x+  opengrep_linux_x86
#
# The version is optional. Without one (input validation, before the version
# is known) the 1.x name is printed: the platform check is what matters
# there. "latest" is refused, because the name depends on which release that
# turns out to be; resolve it to a tag first.
#
# Adding a platform is one case arm plus the matching checksum wiring:
# upstream publishes aarch64, macOS and Windows assets alongside the Linux
# x86 one used here. Only Linux x86 is exercised by CI today, so the others
# stay unsupported rather than untested.
#
# Usage: resolve_opengrep_asset <runner-os> <runner-arch> [<opengrep-version>]
resolve_opengrep_asset() {
  local runner_os="$1"
  local runner_arch="$2"
  local version="${3:-}"
  local major=1

  if [ -n "$version" ]; then
    version="${version#v}"
    if ! [[ "$version" =~ ^([0-9]+)[.][0-9]+[.][0-9]+([-][A-Za-z0-9][A-Za-z0-9.-]*)?$ ]]; then
      printf 'Error: Cannot choose a release asset for OpenGrep version: %s\n' "$version" >&2
      return 1
    fi
    major=$((10#${BASH_REMATCH[1]}))
  fi

  case "${runner_os}/${runner_arch}" in
    "Linux/X64")
      if [ "$major" -ge 2 ]; then
        printf 'opengrep_linux_x86\n'
      else
        printf 'opengrep_manylinux_x86\n'
      fi
      return 0
      ;;
  esac

  printf 'Error: Unsupported runner platform: %s/%s. ' \
    "${runner_os:-unknown}" "${runner_arch:-unknown}" >&2
  printf 'This action supports Linux/X64 runners only.\n' >&2
  return 1
}

# Print the Sigstore certificate identity, as an anchored regular expression,
# that the release asset of an OpenGrep version must be signed with.
#
# Upstream signs every release from its rolling-release workflow. Up to
# 1.30.0 that workflow ran on main; 1.30.1 to 1.33.1 ran it on a branch named
# for the release (release-v1.33.1), and 2.0.0 and 2.1.0 on main again. The expression admits exactly those two refs for the version being
# installed: a certificate from another branch, another workflow, another
# repository, or the branch of another release is refused. Dots are escaped
# so that they match only a dot.
#
# Usage: opengrep_signing_identity_regexp <opengrep-version>
opengrep_signing_identity_regexp() {
  local version="${1:-}"
  version="${version#v}"

  if ! [[ "$version" =~ ^[0-9]+[.][0-9]+[.][0-9]+([-][A-Za-z0-9][A-Za-z0-9.-]*)?$ ]]; then
    printf 'Error: Cannot derive a signing identity for OpenGrep version: %s\n' "${version:-<empty>}" >&2
    return 1
  fi

  local escaped="${version//./\\.}"
  printf '^https://github[.]com/opengrep/opengrep/[.]github/workflows/rolling-release[.]yml@refs/heads/(main|release-v%s)$\n' "$escaped"
}

# Succeed when an OpenGrep version can run cross-file taint analysis.
#
# --enable-interfile arrived in OpenGrep 2.0.0. 1.x refuses it as an unknown
# option, which would fail the scan with a confusing usage error, so the
# action checks first and says why.
#
# Usage: opengrep_supports_interfile <opengrep-version>
opengrep_supports_interfile() {
  local version="${1:-}"
  version="${version#v}"

  if ! [[ "$version" =~ ^([0-9]+)[.][0-9]+[.][0-9]+([-][A-Za-z0-9][A-Za-z0-9.-]*)?$ ]]; then
    printf 'Error: Cannot tell whether OpenGrep version %s supports enable-interfile\n' "${version:-<empty>}" >&2
    return 1
  fi

  if [ "$((10#${BASH_REMATCH[1]}))" -lt 2 ]; then
    printf 'Error: enable-interfile needs OpenGrep 2.0.0 or later, but %s is installed\n' "$version" >&2
    return 1
  fi
}

# Fetch helpers for the install step.
#
# GitHub's release hosts fail now and then for a few seconds: an anonymous
# API call refused with 403 when the runner's IP has spent its rate limit, or
# a release asset answered with a nonstandard status such as 618. Retrying
# cannot change what gets installed, because every asset is checked against a
# SHA256 checksum and, by default, a Sigstore signature afterwards.
#
# curl's plain --retry only retries timeouts and 408/429/5xx, so
# --retry-all-errors is what covers the cases above. The cost is that a real
# 404 (a version that does not exist) fails after about 7 seconds of backoff
# instead of at once.
OPENGREP_CURL_RETRY=(--retry 3 --retry-all-errors)

# Download a release file, retrying transient failures.
#
# Usage: opengrep_download <output-file> <url>
opengrep_download() {
  curl "${OPENGREP_CURL_RETRY[@]}" -fsSL -o "$1" "$2"
}

# GET a GitHub REST API URL into a file.
#
# When OPENGREP_API_TOKEN is set it is sent as a bearer token, so the call
# draws on the job's rate limit instead of the 60-an-hour anonymous limit that
# every job behind the runner's IP shares. The header is handed to curl
# through a file descriptor, so the token never appears in curl's argv.
# Extra arguments are passed to curl as they are (for example a timeout, or
# "${OPENGREP_CURL_RETRY[@]}").
#
# Usage: opengrep_api_get <output-file> <url> [<curl option>...]
opengrep_api_get() {
  local out="$1"
  local url="$2"
  shift 2

  if [ -n "${OPENGREP_API_TOKEN:-}" ]; then
    curl -fsSL "$@" \
      -H "Accept: application/vnd.github+json" \
      -H @<(printf 'Authorization: Bearer %s\n' "$OPENGREP_API_TOKEN") \
      -o "$out" "$url"
  else
    curl -fsSL "$@" \
      -H "Accept: application/vnd.github+json" \
      -o "$out" "$url"
  fi
}

# SHA256 validator for user-supplied OpenGrep release checksums.
validate_sha256() {
  local name="$1"
  local value="$2"

  [ -n "$value" ] || return 0

  if [[ "$value" =~ ^[A-Fa-f0-9]{64}$ ]]; then
    return 0
  fi

  printf 'Error: %s must be a 64-character SHA256 checksum\n' "$name"
  return 1
}

# Enum validator. Usage: validate_enum <name> <value> <allowed...>
# Error messages are preserved verbatim for the two call sites in
# action.yml (output-format, severity) and fall back to a generic message
# for any future caller.
validate_enum() {
  local name="$1"
  local value="$2"
  shift 2
  local allowed
  for allowed in "$@"; do
    if [ "$value" = "$allowed" ]; then
      return 0
    fi
  done
  case "$name" in
    "output-format") printf 'Error: Invalid output format\n' ;;
    "severity") printf 'Error: Invalid severity level\n' ;;
    *) printf 'Error: Invalid %s\n' "$name" ;;
  esac
  return 1
}
