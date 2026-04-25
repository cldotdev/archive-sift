## Context

Game archives (ISO, ZIP, 7z, RAR) can be tens of gigabytes, exceeding VirusTotal's upload limits. Users need to extract only the potentially malicious files and repack them for analysis. The extraction process itself is risky since archives may contain exploit payloads, so the tool runs inside a locked-down Docker container with no network access.

This change replaces the initial example scaffolding files entirely.

## Goals and Non-Goals

**Goals:**

- Extract suspicious files from large game archives and produce a single ZIP for VT upload
- Isolate all archive handling inside a hardened Docker container
- Support common archive formats via 7z (ZIP, ISO, 7z, RAR, CAB, WIM, TAR, GZ, BZ2, XZ)
- Provide a simple CLI interface (`bin/repack --input <path> --output <path>`)
- Handle both single-file and directory inputs

**Non-Goals:**

- VirusTotal API integration (upload, scan, query)
- Recursive extraction of nested archives (archives within archives)
- Custom file-type detection beyond extension matching
- Real-time or watch-mode scanning
- GUI or web interface

## Decisions

### Use 7z for Both Listing and Extraction

7z supports the widest range of archive formats (ZIP, ISO, 7z, RAR, CAB, WIM, TAR, GZ, BZ2, XZ, VHD) with a single binary. Alternative: separate tools per format (unzip, isoinfo, unrar). 7z covers all cases with one dependency.

### Extension-Based Filtering Only

Match files by extension rather than magic bytes or entropy analysis. This is simple, fast, and sufficient for the use case. The target extensions cover the vast majority of malware vectors in game distributions. Users can override the pattern via `--pattern` if needed.

### Alpine-Based Image

Minimal attack surface and image size. Alpine + 7zip + zip + tini keeps the image under 20 MB.

### Flat Container Invocation (No Docker Compose)

Single `docker run` command. No orchestration needed for a one-shot tool. The host wrapper script handles volume mounts and security flags.

### Extract to tmpfs, Then Zip

Files are extracted to `/tmp` (tmpfs in the container), then zipped to the temporary output volume. This avoids writing extracted files to persistent storage on the host.

### Directory Input Scans for Archives

When `--input` is a directory, the tool finds all archive files within it (by extension) and processes each one, merging results into a single output ZIP. Archive files are identified by extension: `.zip`, `.iso`, `.7z`, `.rar`, `.cab`, `.wim`, `.tar`, `.gz`, `.bz2`, `.xz`.

### Batch Extraction with List File

Instead of invoking `7z x` per file, all matching paths are written to a temporary list file and extracted in a single `7z x -i@listfile` call. This avoids re-parsing the archive index for each file, which is critical for solid archives. If the batch call fails, the tool falls back to per-file extraction for granular error reporting.

### Output Staging Directory

The host wrapper mounts a temporary staging directory (not the user's output directory) into the container for output. After the container exits, the ZIP is moved to the final path. This prevents the container from reading or modifying any files in the user's output directory.

### Symlink and Non-Regular File Removal

Before repacking, the tool removes all non-regular files (symlinks, FIFOs, device nodes) from the extraction directory. This prevents malicious archives from using symlinks to include files outside the extraction scope (e.g., pointing back into the mounted input).

### Stale Output Cleanup

When no suspicious files are found, the host wrapper removes any pre-existing file at the output path. This prevents a stale result from a previous run being mistaken for the current run's output.

## Risks and Trade-Offs

- **Large number of extracted files**: A game archive might contain thousands of DLLs. The output ZIP could still be large. Mitigation: log the count and total size; the user can adjust `--pattern` to narrow scope.
- **Extension spoofing**: Malware could use non-standard extensions. Mitigation: acceptable trade-off for this tool's scope; users can use `--pattern` for custom matching.
- **tmpfs size limits**: Default Docker tmpfs may be too small for large extractions. Mitigation: allocate 2 GB tmpfs; make configurable.
- **7z extraction failures**: Corrupted or password-protected archives will fail. Mitigation: log errors per file and continue with remaining files.
