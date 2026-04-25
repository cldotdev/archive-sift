## Context

`scripts/sift.sh` and `bin/archive-sift` accept five environment variables (`ARCHIVE_SIFT_MAX_FILES`, `ARCHIVE_SIFT_MAX_FILE_BYTES`, `ARCHIVE_SIFT_MAX_TOTAL_BYTES`, `ARCHIVE_SIFT_TIMEOUT`, `ARCHIVE_SIFT_MAX_NEST_DEPTH`) that feed directly into bash `(( ... ))` arithmetic comparisons without validation. Non-integer values cause a bash arithmetic error under `set -e`, crashing the script with an unhelpful message.

Docker `-v` mount syntax (`host:container:options`) splits on colons. When the resolved `$INPUT` path contains a colon anywhere (parent directory or filename), the mount is misinterpreted. This is rare on Linux and impossible on macOS, but constitutes a latent bug.

The fallback per-file extraction loop (`sift.sh:307-313`) wraps each `7z x` invocation with `timeout "$SIFT_TIMEOUT"` independently, allowing worst-case wall-clock time of `N * SIFT_TIMEOUT` seconds.

## Goals / Non-Goals

**Goals:**

- Validate all five environment variables as non-negative integers at startup with clear error messages.
- Reject input paths containing colons before Docker mount construction.
- Enforce a cumulative wall-clock cap on the fallback extraction loop.

**Non-Goals:**

- Switching Docker mount syntax from `-v` to `--mount` to structurally avoid the colon issue.
- Adding a separate `ARCHIVE_SIFT_FALLBACK_TIMEOUT` variable.

## Decisions

### Decision 1: Shared `validate_uint` Helper

Add a `validate_uint <label> <value>` function that checks `[[ "$value" =~ ^[0-9]+$ ]]` and exits with a descriptive error on failure. Call it for all five variables in both scripts.

**Alternatives considered:**

- Inline validation per variable: repetitive, harder to maintain.
- Validate only on the host side: the container script can run independently (e.g., debugging), so it should self-validate.

### Decision 2: Validate in Both Scripts

Both `bin/archive-sift` (host side, before forwarding via `-e`) and `scripts/sift.sh` (container side, after assignment) validate the environment variables. This ensures correct behavior whether the container is invoked via the wrapper or directly.

### Decision 3: Colon Check on Full Resolved Path (Host Side Only)

Check the entire resolved `$INPUT` path (not just basename) for colons in `bin/archive-sift`, since Docker `-v` parses colons anywhere in the source path. Applies to both file and directory inputs. `scripts/sift.sh` inside the container never constructs mount paths, so no container-side check is needed.

### Decision 4: Cumulative Timeout via `$SECONDS`

Record `$SECONDS` before the bulk extraction attempt. In the fallback loop, compute remaining time as `SIFT_TIMEOUT - (SECONDS - extract_start)` and pass it to each per-file `timeout` call. This ensures the cumulative extraction time (bulk attempt + fallback) is bounded by a single `SIFT_TIMEOUT`. Also treat exit code 137 (SIGKILL from `timeout -k`) as a timeout alongside exit code 124, preventing fallback after a killed bulk extraction.

**Alternatives considered:**

- Wrapping the entire `extract_batch` function in a `timeout` subshell: cleaner semantically but requires restructuring the function as a subshell, complicating variable propagation (`CUMULATIVE_FILE_COUNT`, `CUMULATIVE_TOTAL_BYTES`).
- Separate `SIFT_FALLBACK_TIMEOUT` variable: unnecessary complexity; the user's expectation is a single overall time bound.

### Decision 5: Replace `cp -a` with `cp -rL` in Stage Copy

Changed the stage-to-destination copy from `cp -a` (preserves symlinks) to `cp -rL` (dereferences symlinks at copy time). This adds defense-in-depth against symlinks planted by crafted nested archives, consistent with the host wrapper's use of `cp -rL` at line 219.

## Risks / Trade-offs

- [Dual validation] Both scripts validate the same variables, meaning a format change requires updating two places. Mitigated by using the same `validate_uint` function name and pattern in both, and the variables rarely change.
- [`$SECONDS` granularity] `$SECONDS` has 1-second resolution and does not account for time spent in the bash process itself (only wall-clock). This is sufficient for a timeout measured in hundreds or thousands of seconds.
- [Colon rejection is strict] A filename with a colon that could theoretically work (e.g., via `--mount` syntax) is rejected outright. This is acceptable because colon-in-filename is an extreme edge case and the error message explains the limitation.
