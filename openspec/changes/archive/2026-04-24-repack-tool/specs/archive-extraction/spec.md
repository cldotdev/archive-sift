## ADDED Requirements

### Requirement: Extract Suspicious Files from Archives

The system SHALL extract files matching suspicious extensions from input archives using 7z. The default suspicious extensions SHALL be: `.exe`, `.dll`, `.sys`, `.scr`, `.com`, `.drv`, `.ocx`, `.cpl`, `.msi`, `.msix`, `.bat`, `.cmd`, `.ps1`, `.vbs`, `.vbe`, `.wsf`, `.hta`, `.lnk`, `.inf`, `.reg`, `.jar`. Extension matching SHALL be case-insensitive.

#### Scenario: Single Archive with Mixed File Types

- **WHEN** the user provides a game ISO containing `setup.exe`, `game.dll`, `data/textures.pak`, `readme.txt`, and `bin/config.ini`
- **THEN** the system extracts only `setup.exe` and `game.dll`

#### Scenario: No Suspicious Files Found

- **WHEN** the user provides an archive containing only `.pak`, `.dat`, and `.txt` files
- **THEN** the system exits with a message indicating no suspicious files were found and produces no output ZIP

### Requirement: Preserve Original Directory Structure

The system SHALL preserve the original directory paths of extracted files in the output ZIP. File paths in the output ZIP SHALL match their paths within the source archive.

#### Scenario: Files in Nested Directories

- **WHEN** an archive contains `bin/game.exe`, `lib/core.dll`, and `redist/vc_redist.exe`
- **THEN** the output ZIP contains the same paths: `bin/game.exe`, `lib/core.dll`, `redist/vc_redist.exe`

### Requirement: Repack into a Single ZIP

The system SHALL package all extracted suspicious files into a single ZIP archive at the user-specified output path.

#### Scenario: Successful Repack

- **WHEN** suspicious files are extracted from one or more archives
- **THEN** the system produces a single ZIP file at the specified output path containing all extracted files

### Requirement: Process Multiple Archives from Directory Input

When the input is a directory, the system SHALL scan for all archive files within the directory (non-recursive) and process each one. Archive files are identified by extension: `.zip`, `.iso`, `.7z`, `.rar`, `.cab`, `.wim`, `.tar`, `.gz`, `.bz2`, `.xz`. Extracted files from multiple archives SHALL be merged into the output ZIP. When files from different archives share the same path, the system SHALL prefix each file's path with the source archive filename (including extension) to avoid collisions.

#### Scenario: Directory with Multiple Archives

- **WHEN** the user provides a directory containing `game1.iso` and `game2.zip`
- **THEN** the system extracts suspicious files from both, with paths prefixed as `game1.iso/...` and `game2.zip/...` in the output ZIP

#### Scenario: Directory with No Archive Files

- **WHEN** the user provides a directory containing only non-archive files
- **THEN** the system exits with an error indicating no archive files were found

### Requirement: Custom Extension Pattern

The system SHALL accept an optional `--pattern` argument to override the default suspicious extension list. The pattern SHALL be a case-insensitive extended regex applied to file paths.

#### Scenario: Custom Pattern to Extract Only Executables

- **WHEN** the user provides `--pattern '\.(exe|dll)$'`
- **THEN** the system extracts only `.exe` and `.dll` files, ignoring other default suspicious extensions

### Requirement: Run Inside Docker for Isolation

All archive extraction and file handling SHALL occur inside a Docker container with the following security constraints: `--network=none` (no network access), `--read-only` (read-only root filesystem), `--cap-drop=ALL` (no Linux capabilities), `--security-opt=no-new-privileges`. The input SHALL be mounted read-only. Extraction SHALL use tmpfs for temporary storage.

#### Scenario: Container Isolation

- **WHEN** the repack tool processes an archive
- **THEN** the container has no network access, cannot modify the input files, and writes temporary files only to tmpfs

### Requirement: Detect Archive Listing Failures

The system SHALL distinguish between "no suspicious files found" and "archive listing failed." When `7z l` fails (corrupted, unsupported, or password-protected archive), the system SHALL report the error and return a non-zero exit from `extract_archive`, rather than silently treating it as an empty archive.

#### Scenario: Corrupted Archive

- **WHEN** the user provides a corrupted archive that 7z cannot list
- **THEN** the system reports an error with the 7z output and counts the archive as failed

### Requirement: Detect Complete Extraction Failure

When suspicious files are found but all individual extractions fail, the system SHALL return a non-zero exit from `extract_archive` rather than reporting success with zero files.

#### Scenario: All Extractions Fail

- **WHEN** an archive lists 5 suspicious files but all 5 fail to extract
- **THEN** the system reports an extraction failure and counts the archive as failed

### Requirement: Remove Non-Regular Files Before Repacking

Before creating the output ZIP, the system SHALL remove all non-regular files (symlinks, FIFOs, device nodes, sockets) from the extraction directory. Only regular files SHALL be included in the output ZIP.

#### Scenario: Archive Contains Symlinks

- **WHEN** an archive contains a symlink alongside regular executable files
- **THEN** the symlink is removed and only regular files are included in the output ZIP

### Requirement: Error Handling for Individual Archives

When processing multiple archives, the system SHALL log errors for archives that fail to extract and continue processing remaining archives. The exit code SHALL be non-zero only if no archives were successfully processed.

#### Scenario: One Archive Fails in a Batch

- **WHEN** a directory contains three archives and one is corrupted
- **THEN** the system logs an error for the corrupted archive, processes the other two, and exits successfully
