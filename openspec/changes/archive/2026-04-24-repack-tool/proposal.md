## Why

Large game archives (ISO, ZIP, 7z) often exceed VirusTotal's upload limit, making it impossible to scan them directly. Users need a way to extract only the suspicious files (executables, scripts, installers) and repack them into a smaller ZIP that can be uploaded to VT's web interface for analysis.

## What Changes

- Add a Docker-based repack tool that extracts suspicious files from large game archives and repacks them into a single ZIP
- Container runs fully isolated (`--network=none`, `--read-only`, `--cap-drop=ALL`) to safely handle untrusted archives
- Provide a host-side CLI wrapper (`bin/repack`) accepting `--input` (file or directory), `--output` (ZIP path), and optional `--pattern`
- Include a container-side extraction script (`scripts/repack.sh`) using 7z for archive handling
- Extract files matching known suspicious extensions: PE executables (`.exe`, `.dll`, `.sys`, `.scr`, `.com`, `.drv`, `.ocx`, `.cpl`), installers (`.msi`, `.msix`), scripts (`.bat`, `.cmd`, `.ps1`, `.vbs`, `.vbe`, `.wsf`, `.hta`), shortcuts and config files (`.lnk`, `.inf`, `.reg`), and Java archives (`.jar`)
- Preserve original directory structure in the output ZIP
- When input is a directory, scan all archives within it and merge extracted files into one output ZIP

## Capabilities

### New Capabilities

- `archive-extraction`: Extract and filter suspicious files from game archives using 7z inside a Docker container
- `cli-wrapper`: Host-side CLI script that manages Docker container lifecycle, volume mounts, and argument handling

### Modified Capabilities

(none)

## Impact

- **Files**: `Dockerfile`, `scripts/repack.sh`, `bin/repack`, `README.md` (all new or rewritten from example scaffolding)
- **Dependencies**: Alpine Linux, 7zip, zip, tini (all inside Docker image)
- **Systems**: Requires Docker on the host machine
