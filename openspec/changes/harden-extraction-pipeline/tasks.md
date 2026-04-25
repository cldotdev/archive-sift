## 1. Listing Parser Hardening (scripts/sift.sh)

- [x] 1.1 Parse `Folder = +` field in the listing loop and set a `current_folder` flag; reset it on blank lines alongside other record state
- [x] 1.2 Skip directory records in `process_record` when `current_folder` is set
- [x] 1.3 Add integer overflow guard: reject `Size` values exceeding 9223372036854775807 via string comparison before entering `$(( ))` arithmetic; treat overflow as malformed

## 2. Per-Archive Extraction Isolation (scripts/sift.sh)

- [x] 2.1 Create a per-archive temporary directory with `mktemp -d` at the start of `extract_archive`, extract into it instead of directly into `$EXTRACT_DIR/$dest_prefix`
- [x] 2.2 On success, move the temporary directory contents to `$EXTRACT_DIR/$dest_prefix`; on any failure path, remove the temporary directory

## 3. Host UID Passthrough (bin/archive-sift)

- [x] 3.1 Add `--user "$(id -u):$(id -g)"` to the `DOCKER_ARGS` array
