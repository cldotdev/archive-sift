## Why

VirusTotal imposes a 3 MB size limit on ZIP archives uploaded through its web interface, preventing VT from auto-extracting and analyzing the contents. The tool currently always produces a ZIP, which frequently exceeds this limit for game archives with many suspicious files. Users need the option to output extracted files as a directory so they can upload individual files to VT, and they need a manifest to prioritize which files to check.

## What Changes

- **BREAKING**: `--output` behavior now depends on the path suffix. If it ends with `.zip`, the tool produces a ZIP archive (current behavior). Otherwise, it treats the path as a directory and writes extracted files there without compression.
- Add manifest generation: both output modes produce a `manifest.txt` file listing each extracted file's SHA-256 hash, size in bytes, and relative path.
- Summary output updated to reflect the chosen output mode and manifest location.

## Capabilities

### New Capabilities

- `manifest-generation`: Generate a manifest file listing all extracted files with SHA-256 hash, size, and path.

### Modified Capabilities

- `archive-extraction`: Output destination can now be a directory (no ZIP) or a ZIP, determined by the `--output` path suffix.
- `cli-wrapper`: `--output` argument accepts both ZIP paths and directory paths. Host-side staging and result handling adapted for both modes.

## Impact

- `scripts/repack.sh`: Output logic changes from always ZIP to conditional ZIP/directory. Manifest generation added after extraction.
- `bin/repack`: Host-side staging and volume mount logic updated to handle directory output mode. Post-container result handling differs per mode.
- `README.md`: Usage examples and options table updated to document both output modes and the manifest.
- No new dependencies: `sha256sum` is available in the Alpine base image.
