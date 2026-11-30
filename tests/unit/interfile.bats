#!/usr/bin/env bats
# SPDX-License-Identifier: MIT

# opengrep_supports_interfile coverage. --enable-interfile arrived in
# OpenGrep 2.0.0, and 1.x refuses it as an unknown option.

bats_require_minimum_version 1.5.0

load helpers

@test "interfile: 2.0.0 supports it" {
  run opengrep_supports_interfile "2.0.0"
  [ "$status" -eq 0 ]
}

@test "interfile: 2.1.0 supports it" {
  run opengrep_supports_interfile "2.1.0"
  [ "$status" -eq 0 ]
}

@test "interfile: a v-prefixed tag is read the same way" {
  run opengrep_supports_interfile "v2.1.0"
  [ "$status" -eq 0 ]
}

@test "interfile: a later major supports it" {
  run opengrep_supports_interfile "10.0.0"
  [ "$status" -eq 0 ]
}

@test "interfile: a 2.x prerelease supports it" {
  run opengrep_supports_interfile "2.2.0-rc.1"
  [ "$status" -eq 0 ]
}

@test "interfile: 1.33.1 is refused with the version named" {
  run opengrep_supports_interfile "1.33.1"
  [ "$status" -ne 0 ]
  [[ "$output" == *"needs OpenGrep 2.0.0 or later, but 1.33.1 is installed"* ]]
}

@test "interfile: 1.26.0 is refused" {
  run opengrep_supports_interfile "1.26.0"
  [ "$status" -ne 0 ]
}

@test "interfile: an empty version is refused" {
  run opengrep_supports_interfile ""
  [ "$status" -ne 0 ]
  [[ "$output" == *"<empty>"* ]]
}

@test "interfile: latest is refused (resolve it first)" {
  run opengrep_supports_interfile "latest"
  [ "$status" -ne 0 ]
}

@test "interfile: a version with trailing text is refused" {
  run opengrep_supports_interfile "2.1.0; echo hi"
  [ "$status" -ne 0 ]
}
