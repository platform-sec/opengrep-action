#!/usr/bin/env bats
# SPDX-License-Identifier: MIT

# opengrep_download and opengrep_api_get coverage, against a local HTTP
# server (fetch_test_server.py) so the tests need no network.

bats_require_minimum_version 1.5.0

load helpers

setup_file() {
  local port_file="$BATS_FILE_TMPDIR/port"
  python3 "$BATS_TEST_DIRNAME/fetch_test_server.py" "$port_file" 3>&- &
  echo "$!" > "$BATS_FILE_TMPDIR/server.pid"

  for _ in $(seq 50); do
    [ -s "$port_file" ] && break
    sleep 0.1
  done
  [ -s "$port_file" ]
  BASE_URL="http://127.0.0.1:$(cat "$port_file")"
  export BASE_URL
}

teardown_file() {
  kill "$(cat "$BATS_FILE_TMPDIR/server.pid")" 2>/dev/null || true
}

setup() {
  cd "$BATS_TEST_TMPDIR" || return 1
  unset OPENGREP_API_TOKEN
}

# -----------------------------------------------------------------------------
# opengrep_download
# -----------------------------------------------------------------------------

@test "download: retries past a nonstandard 618 and keeps the second answer" {
  run opengrep_download out "$BASE_URL/flaky/download"
  [ "$status" -eq 0 ]
  [ "$(cat out)" = "asset" ]
}

@test "download: still fails when the file does not exist" {
  run opengrep_download out "$BASE_URL/missing"
  [ "$status" -ne 0 ]
}

# -----------------------------------------------------------------------------
# opengrep_api_get
# -----------------------------------------------------------------------------

@test "api: sends the token as a bearer token" {
  export OPENGREP_API_TOKEN="test-token-value"
  run opengrep_api_get out "$BASE_URL/auth"
  [ "$status" -eq 0 ]
  [ "$(cat out)" = "Bearer test-token-value" ]
}

@test "api: sends no Authorization header without a token" {
  run opengrep_api_get out "$BASE_URL/auth"
  [ "$status" -eq 0 ]
  [ "$(cat out)" = "none" ]
}

@test "api: treats an empty token as no token" {
  export OPENGREP_API_TOKEN=""
  run opengrep_api_get out "$BASE_URL/auth"
  [ "$status" -eq 0 ]
  [ "$(cat out)" = "none" ]
}

@test "api: keeps the token out of curl's argv" {
  export OPENGREP_API_TOKEN="test-token-value"
  curl() {
    printf '%s\n' "$@" > argv
    command curl "$@"
  }
  run opengrep_api_get out "$BASE_URL/auth"
  [ "$status" -eq 0 ]
  [ "$(cat out)" = "Bearer test-token-value" ]
  run ! grep -q "test-token-value" argv
}

@test "api: retries when given the retry options" {
  run opengrep_api_get out "$BASE_URL/flaky/api" "${OPENGREP_CURL_RETRY[@]}"
  [ "$status" -eq 0 ]
  [ "$(cat out)" = "asset" ]
}

@test "api: does not retry unless asked to" {
  run opengrep_api_get out "$BASE_URL/flaky/api-once"
  [ "$status" -ne 0 ]
}
