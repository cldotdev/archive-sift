## 1. Docker Image

- [x] 1.1 Rewrite Dockerfile: Alpine base, install 7zip + zip + tini, create scanner user, no vt-cli
- [x] 1.2 Copy container-side script as entrypoint

## 2. Container-Side Script

- [x] 2.1 Implement `scripts/repack.sh`: argument parsing (input path, output path, optional pattern)
- [x] 2.2 Implement archive listing and suspicious file filtering with default extension regex
- [x] 2.3 Implement single-archive extraction preserving directory structure
- [x] 2.4 Implement directory-input mode: find archives, extract each with archive-name prefix, handle errors per archive
- [x] 2.5 Implement ZIP repacking of extracted files to output path
- [x] 2.6 Print summary: file count, output size

## 3. Host-Side CLI Wrapper

- [x] 3.1 Implement `bin/repack`: argument parsing (`--input`, `--output`, `--pattern`)
- [x] 3.2 Implement auto-build of Docker image if not present
- [x] 3.3 Implement `docker run` invocation with security flags and volume mounts
- [x] 3.4 Print result summary after the container exits

## 4. Security Hardening

- [x] 4.1 Add `.dockerignore` to exclude non-essential files from build context
- [x] 4.2 Use output staging directory to isolate container from user's output directory
- [x] 4.3 Remove symlinks and non-regular files before repacking
- [x] 4.4 Remove stale output file when no suspicious files are found
- [x] 4.5 Add flag argument validation (`--input` without value)
- [x] 4.6 Detect 7z listing failures and distinguish from empty results
- [x] 4.7 Detect complete extraction failure (all files fail to extract)

## 5. Performance

- [x] 5.1 Batch 7z extraction with `-i@listfile` instead of per-file invocation
- [x] 5.2 Use full archive filename (with extension) as prefix to avoid same-basename collisions
- [x] 5.3 Extract archive extensions to array for maintainability

## 6. Documentation

- [x] 6.1 Write README.md: overview, prerequisites, usage examples, supported formats, security model
