## Changes in v3.0.0

This release moves the default scanner to OpenGrep 2.1.0 and narrows
`additional-safe-flags` to what that release accepts, so it is a major
version. `v2` stays at v2.0.1.

### Upgrading from v2

- **The default OpenGrep is 2.1.0** (was 1.26.0). On this repository's own
  rules the default target gives the same findings, in the same order, with
  the same `extra.fingerprint`. To stay on 1.x, set `opengrep-version`, for
  example `'1.26.0'` (the old default) or `'1.33.1'` (the last 1.x). CI covers
  both.
- **`additional-safe-flags` no longer accepts `--legacy`, `--beta`,
  `--enable-metrics` or `--disable-metrics`.** OpenGrep 2.1.0 refuses all
  four, and the last three never worked on 1.x either. A workflow that passes
  one now fails at input validation, even with a 1.x `opengrep-version`.
  Remove the flag.
- **A `target` inside a directory OpenGrep ignores by default is now
  scanned.** 1.26.0 scanned a target under `tests/`, for example, as zero
  files without saying so. 2.1.0 scans it, so such a workflow can start
  reporting findings.
- **`disable-version-check` no longer reaches OpenGrep.** OpenGrep has never
  had a version check, and 2.x warns that the flag does nothing. The input
  still suppresses the action's own "pinned version trails upstream" notice.

### New Features

- `enable-interfile` turns on cross-file taint analysis for rules that opt
  into it, and `interfile-timeout` (600 seconds by default, `0` for no limit)
  bounds it. Needs OpenGrep 2.0.0 or later. See "Cross-File Analysis" in the
  README.
- Any OpenGrep release from 1.30.0 on can be installed, including 2.x. Before,
  nothing after 1.30.0 could be: 1.30.1 to 1.33.1 are signed from release
  branches, and 2.0.0 renamed the Linux asset.
- `enable-experimental`, `exclude-minified-files` and
  `--output-enclosing-context` work on the default version. On 1.26.0 they
  failed or were refused.

### Bug Fixes

- Downloads from GitHub retry up to three times, and calls to `api.github.com`
  send the job's `GITHUB_TOKEN` (on github.com only), so a rate limit shared by
  every job on the runner's IP no longer fails the install.
- `--disable-version-check` is no longer passed to OpenGrep (see above).

### Other Changes

- The weekly OpenGrep bump workflow follows the asset rename and the new
  signing identity. It had been stuck since 1.30.1.
- CI covers OpenGrep 1.26.0 and 1.33.1 alongside the default, lints YAML with
  the repository's own config, and clears its expected warnings.
- Dependency updates: `sigstore/cosign-installer` 4.1.4,
  `step-security/harden-runner` 2.23.0, `astral-sh/setup-uv` 10.4.0,
  `actions/upload-artifact` 7.0.2, `actions/download-artifact` 8.0.2,
  `softprops/action-gh-release` 3.0.4 and `pytest` 9.2.0.

**Full Changelog**: https://github.com/platform-sec/opengrep-action/compare/v2.0.1...v3.0.0
