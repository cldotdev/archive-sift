## 1. Nested Archive Size Caps

- [x] 1.1 Build a `nested_sizes` array alongside `nested_paths` during listing parse in `scripts/sift.sh`
- [x] 1.2 Include `nested_sizes` in the `max_size` and `level_total` cap calculations before extraction

## 2. 7z Stderr Capture

- [x] 2.1 Redirect 7z stderr to a tempfile instead of `/dev/null` in bulk and per-file extraction
- [x] 2.2 On extraction failure, log the tempfile contents (truncated to 50 lines) alongside the warning message
- [x] 2.3 Clean up stderr tempfiles after each extraction attempt

## 3. Option Termination

- [x] 3.1 Add `--` before `$OUTPUT` in `zip -q` invocation at `sift.sh:452`
- [x] 3.2 Add `--` after `-t "$OUTPUT"` in `cp --parents` invocation at `sift.sh:468`
