## Why

Environment variable inputs and Docker mount paths lack defensive validation. Non-integer environment variables crash the script with an unhelpful bash arithmetic error. Filenames containing colons break Docker `-v` mount syntax. The fallback extraction loop applies per-file timeouts without a cumulative cap, allowing a worst-case wall-clock time of `MAX_FILES * SIFT_TIMEOUT`.

## What Changes

- Validate that `ARCHIVE_SIFT_MAX_FILES`, `ARCHIVE_SIFT_MAX_FILE_BYTES`, `ARCHIVE_SIFT_MAX_TOTAL_BYTES`, `ARCHIVE_SIFT_TIMEOUT`, and `ARCHIVE_SIFT_MAX_NEST_DEPTH` are non-negative integers before use, with a clear error message on failure.
- Reject input paths whose resolved absolute path contains a colon, which breaks Docker `-v` host:container:options syntax.
- Track cumulative elapsed time across the fallback per-file extraction loop and abort when `SIFT_TIMEOUT` is exceeded.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `archive-extraction`: Add cumulative timeout enforcement on the fallback extraction loop and integer validation for resource-limit environment variables.
- `cli-wrapper`: Add colon-in-filename rejection for input paths and integer validation for resource-limit environment variables on the host side.

## Impact

- `scripts/sift.sh`: Add a `validate_uint` helper; call it for all five environment variables; add cumulative elapsed-time tracking in the fallback extraction loop with remaining-time-per-file; treat exit code 137 as timeout; replace `cp -a` with `cp -rL` for defense-in-depth.
- `bin/archive-sift`: Add colon check on full resolved `$INPUT` path (both file and directory inputs); add `validate_uint` calls for environment variables before forwarding to the container.
- `README.md`: Update `ARCHIVE_SIFT_TIMEOUT` description to reflect per-archive cap semantics.
