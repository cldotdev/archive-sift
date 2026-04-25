## 1. Integer Validation

- [x] 1.1 Add `validate_uint` helper to `scripts/sift.sh` and call it for all five environment variables after default assignment
- [x] 1.2 Add `validate_uint` helper to `bin/archive-sift` and call it for each set resource-limit environment variable before Docker image build

## 2. Colon-in-Filename Rejection

- [x] 2.1 Add a colon check on the full resolved `$INPUT` path in `bin/archive-sift` for both file and directory inputs before Docker mount construction

## 3. Cumulative Fallback Timeout

- [x] 3.1 Track cumulative elapsed time (including bulk extraction attempt) in the fallback per-file extraction loop in `scripts/sift.sh` using `$SECONDS` and pass remaining time to each per-file `timeout` call
- [x] 3.2 Treat exit code 137 (SIGKILL) as a timeout alongside exit code 124 to prevent fallback after a killed bulk extraction

## 4. Defense-in-Depth Fixes

- [x] 4.1 Replace `cp -a` with `cp -rL` in `scripts/sift.sh` stage copy to dereference symlinks at copy time
