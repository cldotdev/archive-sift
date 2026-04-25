## Context

After the `harden-input-validation-and-timeouts` change, the extraction pipeline validates environment variables, enforces cumulative timeouts, and rejects colon-containing paths. Three gaps remain:

- `match_sizes` (used for cap checks at `sift.sh:264-269`) only contains sizes of suspicious-pattern matches. Nested archive entries are appended to `extract_paths` but their sizes are not tracked, so a 2 GB `inner.zip` with no suspicious files bypasses all size caps.
- `zip -q "$OUTPUT"` at `sift.sh:452` does not use `--` to terminate options. While the container's `$OUTPUT` is always an absolute path under `/data/output/`, the `--` guard costs nothing and prevents edge cases.
- `7z x ... > /dev/null 2>&1` at `sift.sh:309` and `sift.sh:325` discards all 7z output. When extraction fails, the logged "Warning: failed to extract" gives no diagnostic.

## Goals / Non-Goals

**Goals:**

- Include nested archive entry sizes in cap enforcement so oversized nested archives are rejected before extraction.
- Add `--` to commands that accept user-influenced path arguments.
- Capture 7z stderr and surface it on failure.

**Non-Goals:**

- Capping the total listing output size from `7z l` (a separate concern about memory usage).
- Adding verbose logging for successful extractions.
- Restructuring the cap enforcement into a separate function.

## Decisions

### Decision 1: Track Nested Archive Sizes Alongside Match Sizes

Build a parallel `nested_sizes` array alongside `nested_paths`. During cap calculation, iterate both `match_sizes` and `nested_sizes` to compute `max_size` and `level_total`. This ensures a 2 GB nested archive entry triggers `MAX_FILE_BYTES` or `MAX_TOTAL_BYTES` before extraction begins.

**Alternatives considered:**

- Only check nested archive sizes against `MAX_FILE_BYTES` (skip total): insufficient, as many small nested archives could still exhaust tmpfs.
- Check nested archive sizes in a separate pass: adds complexity without benefit; integrating into the existing loop is simpler.

### Decision 2: Capture 7z stderr to Tempfile

Redirect 7z stderr to a tempfile instead of `/dev/null`. On success, discard the tempfile silently. On failure, log its contents (truncated to a reasonable limit) alongside the "failed to extract" warning. This preserves diagnostic information without adding noise to successful runs.

**Alternatives considered:**

- Capture stderr into a variable: problematic because `timeout` executes the command in a subprocess, so a shell variable assigned inside that subprocess is not visible to the calling shell.
- Always log stderr: too noisy for batch processing with thousands of files.

### Decision 3: Add `--` to Commands Accepting Path Arguments

Add `--` to `zip` and `cp --parents` invocations where user-influenced variables appear as positional arguments. This is a zero-cost defense-in-depth measure.

## Risks / Trade-offs

- [Nested archive cap] Rejecting a large nested archive means its contents are not scanned. This is intentional: if the nested archive exceeds size caps, the outer archive fails as a whole, consistent with existing cap behavior.
- [Stderr tempfile] Each extraction creates and deletes a tempfile. The cost is negligible compared to the 7z invocation itself, and tempfiles live on tmpfs.
- [Truncated stderr] Large 7z error output is truncated to avoid flooding logs. The truncation limit should be generous enough to capture the relevant diagnostic (e.g., first 50 lines).
