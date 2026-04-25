## Why

A Codex adversarial review surfaced four security and portability issues in the extraction pipeline. Three are high severity: partial files from failed extractions leak into batch output, directory records bypass file filtering and size caps, and large `Size` values can overflow Bash signed-integer arithmetic to defeat resource limits. One is medium severity: the staging directory assumes the host UID matches the container's fixed UID 1000, breaking non-1000 environments.

## What Changes

- Extract each archive to an isolated temporary directory and promote to `EXTRACT_DIR` only on success, preventing partial-file contamination across archives in batch mode.
- Parse the `Folder =` field from `7z l -slt` output and exclude directory records from match candidates, closing the directory-as-file bypass.
- Validate `Size` values against the maximum safe Bash integer (2^63-1) using string comparison before entering `$(( ))` arithmetic, rejecting values that would overflow.
- Run the Docker container with `--user "$(id -u):$(id -g)"` so the bind-mounted staging directory is writable regardless of the host user's UID.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `archive-extraction`: Add directory-record filtering, integer-overflow guard on size values, and per-archive isolation during extraction to prevent partial-file leaks.
- `cli-wrapper`: Run container as the host user's UID/GID instead of the hardcoded scanner UID 1000.

## Impact

- `scripts/sift.sh`: Listing parser, size validation, and extraction flow all change.
- `bin/archive-sift`: Docker run command gains `--user` flag.
- No new dependencies. No API or configuration changes. Existing environment variables are unaffected.
