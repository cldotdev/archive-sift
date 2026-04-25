## Why

Current detection is name-only with an end-anchored regex on file extensions. For the primary use case (game ISO/RAR archives that may bundle cracks, keygens, or trainers), this misses three common payload-hiding patterns: double extensions (`Setup.exe.txt`, `readme.txt.exe`), Unicode disguise tricks (RLO/LRO override, zero-width space, trailing whitespace), and payloads inside nested archives (`Crack.rar` packed inside `game.iso`). The manifest also has no content-type field, so the analyst cannot spot a `.dll` whose magic bytes are not actually a PE.

## What Changes

- **BREAKING**: The default suspicious-extension regex matches any position in the filename, not just the trailing extension. A file named `payload.exe.txt` is now extracted; previously it was skipped.
- Reject archive entries whose paths contain bidirectional control characters (U+202A..U+202E, U+2066..U+2069), the zero-width space (U+200B), or trailing whitespace before the path component boundary. Rejection is logged in a way consistent with existing `validate_entry` behavior.
- Recurse into nested archives. When an archive entry's path matches the archive-extension list (`.zip`, `.iso`, `.7z`, `.rar`, `.cab`, `.wim`, `.tar`, `.gz`, `.bz2`, `.xz`), the entry is extracted to a temporary location and its contents are re-listed and re-filtered against the same suspicious pattern. Recursion is bounded by depth and the existing per-archive resource caps account for cumulative work.
- Manifest gains a fourth tab-separated column `detected_type` populated from `file --brief --mime-type`. Existing columns (`<sha256>`, `<size>`, `<path>`) are unchanged.
- New environment variable `ARCHIVE_SIFT_MAX_NEST_DEPTH` (default `3`) bounds the recursion. The host wrapper forwards it like the other resource-limit environment variables.
- Dockerfile installs the `file` package so libmagic is available inside the container.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `archive-extraction`: Default extension matching becomes any-position; entry path validation rejects bidi/ZWSP/trailing-whitespace disguises; nested archives are recursively listed and filtered up to a bounded depth, sharing the existing file-count, per-file-byte, and total-byte caps.
- `manifest-generation`: Manifest line format adds a fourth column `detected_type` from libmagic.
- `cli-wrapper`: Forward `ARCHIVE_SIFT_MAX_NEST_DEPTH` to the container alongside other resource-limit environment variables.

## Impact

- `scripts/sift.sh`: Default regex, `validate_entry`, the listing/extract loop (now recursive), and `generate_manifest` all change.
- `bin/archive-sift`: Forward the new environment variable.
- `Dockerfile`: Install `file` (Alpine `file=5.46-r0` or pinned current).
- `README.md`: Document the new environment variable, the manifest column, the recursion behavior, and the broader regex semantics.
- No new CLI flags. No change to `--input`, `--output`, `--pattern`. Existing manifests gain a new column; downstream consumers that parse exactly three TSV columns will need to be updated (none currently exist outside this repo).
