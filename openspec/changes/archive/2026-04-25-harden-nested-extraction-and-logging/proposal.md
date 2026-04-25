## Why

Three defensive gaps remain in the extraction pipeline:

1. Resource caps (`MAX_FILE_BYTES`, `MAX_TOTAL_BYTES`) only account for suspicious-file sizes. Nested archive entries are extracted to tmpfs without size checks, allowing a single large nested archive to fill the 2 GB tmpfs and cause subsequent extractions to fail.
2. The `zip` command that packages output uses `zip -q "$OUTPUT"` without `--`, so a `$OUTPUT` value starting with `-` would be interpreted as a flag. The container's output path is currently always `/data/output/...`, but the defense is missing.
3. All `7z x` invocations redirect stderr to `/dev/null`, silently discarding security-relevant warnings (headers errors, data-after-payload, decompression anomalies). Failed extractions log only "Warning: failed to extract" without the underlying 7z diagnostic.

## What Changes

- Include nested archive entry sizes in the per-file and total byte cap calculations before extraction.
- Add `--` to `zip` and other commands that accept user-influenced paths to prevent option injection.
- Capture `7z x` stderr and log it on failure instead of discarding it unconditionally.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `archive-extraction`: Include nested archive sizes in resource cap enforcement; capture and log 7z stderr on extraction failure; add `--` to zip command.

## Impact

- `scripts/sift.sh`: Cap calculation loop, extraction invocations, and zip packaging all change. No new dependencies or configuration.
