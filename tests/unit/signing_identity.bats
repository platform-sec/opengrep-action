#!/usr/bin/env bats
# SPDX-License-Identifier: MIT

# opengrep_signing_identity_regexp coverage.
#
# The install step hands this expression to `cosign verify-blob
# --certificate-identity-regexp`. It must admit the identities upstream
# actually signs with, rolling-release.yml on main or on the branch of the
# release being installed, and nothing else. cosign evaluates it with Go's
# RE2; bash's ERE agrees with RE2 on everything this expression uses.

bats_require_minimum_version 1.5.0

load helpers

WORKFLOW="https://github.com/opengrep/opengrep/.github/workflows/rolling-release.yml"

# assert_identity_matches <version> <identity>
assert_identity_matches() {
  local re
  re="$(opengrep_signing_identity_regexp "$1")"
  if ! [[ "$2" =~ $re ]]; then
    printf 'expected %s to match %s\n' "$2" "$re" >&2
    return 1
  fi
}

# assert_identity_refused <version> <identity>
assert_identity_refused() {
  local re
  re="$(opengrep_signing_identity_regexp "$1")"
  if [[ "$2" =~ $re ]]; then
    printf 'expected %s not to match %s\n' "$2" "$re" >&2
    return 1
  fi
}

# -----------------------------------------------------------------------------
# admits what upstream signs with
# -----------------------------------------------------------------------------

@test "identity: admits main (up to 1.30.0, and 2.x)" {
  assert_identity_matches "1.29.0" "${WORKFLOW}@refs/heads/main"
  assert_identity_matches "2.1.0" "${WORKFLOW}@refs/heads/main"
}

@test "identity: admits the branch of the release being installed (1.30.1 to 1.33.1)" {
  assert_identity_matches "1.33.1" "${WORKFLOW}@refs/heads/release-v1.33.1"
}

@test "identity: accepts a v prefix on the version" {
  assert_identity_matches "v1.33.1" "${WORKFLOW}@refs/heads/release-v1.33.1"
}

@test "identity: admits the branch of a prerelease" {
  assert_identity_matches "2.0.0-nopython.alpha.1" \
    "${WORKFLOW}@refs/heads/release-v2.0.0-nopython.alpha.1"
}

# -----------------------------------------------------------------------------
# refuses everything else
# -----------------------------------------------------------------------------

@test "identity: refuses the branch of another release" {
  assert_identity_refused "1.33.1" "${WORKFLOW}@refs/heads/release-v1.33.0"
}

@test "identity: refuses a release branch that only starts with the version" {
  assert_identity_refused "1.33.1" "${WORKFLOW}@refs/heads/release-v1.33.10"
  assert_identity_refused "1.33.1" "${WORKFLOW}@refs/heads/release-v1.33.1-evil"
}

@test "identity: refuses a dot matched by another character" {
  assert_identity_refused "1.33.1" "${WORKFLOW}@refs/heads/release-v1x33x1"
  assert_identity_refused "1.33.1" \
    "https://githubXcom/opengrep/opengrep/.github/workflows/rolling-release.yml@refs/heads/main"
}

@test "identity: refuses another branch" {
  assert_identity_refused "1.33.1" "${WORKFLOW}@refs/heads/feature"
  assert_identity_refused "1.33.1" "${WORKFLOW}@refs/heads/main-evil"
}

@test "identity: refuses a tag ref" {
  assert_identity_refused "1.33.1" "${WORKFLOW}@refs/tags/v1.33.1"
}

@test "identity: refuses another workflow" {
  assert_identity_refused "1.33.1" \
    "https://github.com/opengrep/opengrep/.github/workflows/other.yml@refs/heads/main"
}

@test "identity: refuses another repository" {
  assert_identity_refused "1.33.1" \
    "https://github.com/evil/opengrep/.github/workflows/rolling-release.yml@refs/heads/main"
}

@test "identity: refuses a prefix or a suffix around the identity" {
  assert_identity_refused "1.33.1" "https://evil.example/${WORKFLOW}@refs/heads/main"
  assert_identity_refused "1.33.1" "${WORKFLOW}@refs/heads/main/x"
}

# -----------------------------------------------------------------------------
# refuses a version it cannot derive an identity for
# -----------------------------------------------------------------------------

@test "identity: refuses latest, which must be resolved first" {
  assert_rejects opengrep_signing_identity_regexp "latest" -- "Cannot derive a signing identity"
}

@test "identity: refuses an empty version" {
  assert_rejects opengrep_signing_identity_regexp "" -- "Cannot derive a signing identity"
}

@test "identity: refuses a version carrying regex syntax" {
  assert_rejects opengrep_signing_identity_regexp "1.33.1|.*" -- "Cannot derive a signing identity"
  assert_rejects opengrep_signing_identity_regexp "1.33.*" -- "Cannot derive a signing identity"
}

@test "identity: writes nothing to stdout on rejection" {
  run --separate-stderr opengrep_signing_identity_regexp "latest"
  [ "$status" -ne 0 ]
  [ -z "$output" ]
}
