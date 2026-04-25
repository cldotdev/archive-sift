## Why

Directory output currently stages through a temporary directory created with the host default `mktemp` location, which commonly resolves to `/tmp`. On systems with a small `/tmp` mount, directory-mode runs can fail with `ENOSPC` even when the final output filesystem has plenty of space. We need directory output to stage next to the requested output path so large extractions use the same storage pool as the destination.

## What Changes

- **MODIFIED** directory-mode output staging so the temporary staging directory is created under the same parent directory as the requested `--output <dir>` path instead of the host default temp location.
- Preserve the existing ZIP-mode behavior.
- Preserve the existing safety model: staging remains private, hidden from the final output path, and cleaned up on success or failure.
- Preserve the existing no-touch behavior for empty or failed runs.
- Add clearer failure behavior when the output parent cannot host staging because of permissions, path conflicts, or insufficient space.

## Capabilities

### New Capabilities

- None.

### Modified Capabilities

- `cli-wrapper`: The host-side staging and materialization behavior for directory output changes so staging is created adjacent to the requested output directory, not in the host default temp location.

## Impact

- `bin/archive-sift`: host-side staging directory creation, cleanup, and directory-output materialization.
- `openspec/specs/cli-wrapper/spec.md`: directory-output staging requirements need a delta spec update.
- Runtime behavior on systems with small `/tmp` mounts, including NAS environments and containerized hosts.
- Existing user workflows remain the same at the CLI level, but directory-output runs may now fail earlier and more clearly if the chosen output filesystem cannot support staging.
