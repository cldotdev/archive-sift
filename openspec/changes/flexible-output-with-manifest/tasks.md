## 1. Output Mode Detection

- [x] 1.1 Add output mode detection in `scripts/repack.sh`: check if `$OUTPUT` ends with `.zip` (case-insensitive) to set `OUTPUT_MODE` variable to `zip` or `dir`

## 2. Directory Output Mode

- [x] 2.1 In `scripts/repack.sh`, when `OUTPUT_MODE=dir`, copy extracted files from `$EXTRACT_DIR` to `$OUTPUT` directory instead of creating a ZIP
- [x] 2.2 Remove execute permissions (`chmod -x`) from all extracted files in both output modes

## 3. Manifest Generation

- [x] 3.1 Add `generate_manifest` function in `scripts/repack.sh` that computes SHA-256 hash and size for each extracted file, outputs tab-separated `<sha256>\t<size>\t<path>` sorted by path
- [x] 3.2 In ZIP mode, write manifest to `<stem>.manifest.txt` alongside the ZIP
- [x] 3.3 In directory mode, write manifest to `manifest.txt` inside the output directory

## 4. Host Wrapper Updates

- [x] 4.1 Update `bin/repack` to detect output mode and adjust staging directory mount and post-container handling for directory output
- [x] 4.2 Update summary output to include manifest path and adapt messaging for both ZIP and directory modes

## 5. Documentation

- [x] 5.1 Update `README.md` usage examples, options table, and "How It Works" section to document both output modes and the manifest file
