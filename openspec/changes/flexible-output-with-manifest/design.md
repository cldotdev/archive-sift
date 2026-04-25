## Context

The tool currently always outputs a single ZIP file. VirusTotal's web interface imposes a 3 MB limit on ZIP archives for auto-extraction, which makes the current approach impractical for game archives containing many suspicious files. Users need the flexibility to write extracted files to a directory so they can upload individual files to VT, and a manifest to help them prioritize which files to check first (or skip files already known to VT via hash lookup).

## Goals and Non-Goals

**Goals:**

- Allow `--output` to produce either a ZIP or a directory based on the path suffix
- Generate a `manifest.txt` with each file's SHA-256 hash, size, and relative path
- Maintain backward compatibility for `.zip` output paths
- Keep the manifest format simple and machine-parseable

**Non-Goals:**

- VirusTotal API integration (hash lookups, uploads)
- Automatic splitting of large ZIPs into chunks under 3 MB
- Adding new CLI flags for output mode selection (the path suffix is sufficient)

## Decisions

### Determine Output Mode from Path Suffix

If `--output` ends with `.zip` (case-insensitive), produce a ZIP archive (current behavior). Otherwise, treat the path as a directory and write extracted files directly. Alternative: a separate `--format` flag. Using the path suffix is simpler, requires no new flags, and matches user intent naturally.

### Manifest Format

Tab-separated values: `<sha256>\t<size>\t<path>`, one file per line, sorted by path. The SHA-256 comes first so the manifest can be used directly with `sha256sum --check`-style workflows. Alternative: JSON manifest. TSV is simpler, grep-friendly, and has no additional dependency. The manifest is written to `manifest.txt` inside the output directory (directory mode) or alongside the output ZIP (ZIP mode, at `<output-without-extension>.manifest.txt`).

### Manifest Placement

- Directory mode: `<output-dir>/manifest.txt` inside the output directory.
- ZIP mode: `<output-path-stem>.manifest.txt` as a sibling file next to the ZIP. Not inside the ZIP, so users can read it without extracting.

### SHA-256 Computation Inside Container

`sha256sum` is available in Alpine (part of coreutils). Hashes are computed after extraction and before repacking. This adds minimal overhead since the files are already in tmpfs.

### Directory Output Permissions

All extracted files have their execute permission removed (`chmod -x`) to reduce the risk of accidental execution on the host. This applies to both directory and ZIP output modes.

## Risks and Trade-Offs

- **Manifest filename collision**: In directory mode, if an extracted archive contains a file named `manifest.txt`, it would collide. Mitigation: the manifest is written last and overwrites any extracted file with the same name. Acceptable because `manifest.txt` is not a suspicious extension and would not be extracted by default.
- **Large directory output**: A game archive might extract thousands of DLLs into the output directory. Mitigation: the summary reports the file count and total size; users can narrow scope with `--pattern`.
- **Breaking change for scripts**: Existing scripts using `--output` with a non-`.zip` path will now get a directory instead of a ZIP. Mitigation: this is a new tool with no established downstream consumers.
