## Purpose

Extract suspicious files from archives using 7z inside a Docker container, producing a sanitized ZIP or directory suitable for forwarding to a malware analysis workflow (VirusTotal, other online services, or an internal sandbox).

## MODIFIED Requirements

### Requirement: Extract Suspicious Files from Archives

The system SHALL extract files matching suspicious extensions from input archives using 7z. The default suspicious extensions SHALL be: `.exe`, `.dll`, `.sys`, `.scr`, `.com`, `.drv`, `.ocx`, `.cpl`, `.msi`, `.msix`, `.bat`, `.cmd`, `.ps1`, `.vbs`, `.vbe`, `.wsf`, `.hta`, `.lnk`, `.inf`, `.reg`, `.jar`. Extension matching SHALL be case-insensitive. Candidate entries SHALL be determined from the output of `7z l -slt` parsed as `Path = ...` records separated by blank lines.

#### Scenario: Single Archive with Mixed File Types

- **WHEN** the user provides an archive containing `setup.exe`, `game.dll`, `data/textures.pak`, `readme.txt`, and `bin/config.ini`
- **THEN** the system extracts only `setup.exe` and `game.dll`

#### Scenario: No Suspicious Files Found

- **WHEN** the user provides an archive containing only `.pak`, `.dat`, and `.txt` files
- **THEN** the system reports that no suspicious files were found and produces no output

## ADDED Requirements

### Requirement: Reject Unsafe Archive Entry Paths

Before extraction, the system SHALL validate every candidate archive entry path and reject entries whose path contains any byte in the range 0x00..=0x1F or equal to 0x7F, contains a backslash (`\`), is empty, contains a `..` segment after splitting on `/`, begins with `/`, or exceeds 4096 bytes in length. Entries whose `Size` field in the `7z l -slt` output is non-numeric SHALL also be rejected as malformed. Rejected entries SHALL NOT be passed to the extractor and SHALL NOT appear in the manifest. Each rejection SHALL be logged to stderr with a human-readable reason. The system SHALL emit a summary count of rejected entries.

#### Scenario: Entry with Path Traversal

- **WHEN** an archive lists an entry at `../outside.exe` matching the suspicious pattern
- **THEN** the entry is not extracted, a rejection line is logged to stderr, and the rejection count is incremented

#### Scenario: Entry with Absolute Path

- **WHEN** an archive lists an entry at `/etc/cron.d/rogue.exe` matching the suspicious pattern
- **THEN** the entry is not extracted and is logged as rejected

#### Scenario: Entry with Control Character in Name

- **WHEN** an archive lists an entry whose path contains a newline (0x0A) or NUL (0x00)
- **THEN** the entry is not extracted and is logged as rejected

#### Scenario: Entry with Backslash in Path

- **WHEN** an archive lists an entry at `subdir\setup.exe` matching the suspicious pattern
- **THEN** the entry is not extracted and is logged as rejected with reason "contains backslash"

#### Scenario: Entry with Non-Numeric Size

- **WHEN** an archive lists an entry whose `Size` field in the `7z l -slt` output is non-numeric
- **THEN** the entry is rejected as malformed and is logged

#### Scenario: Entry Coexists with Safe Entries

- **WHEN** an archive contains both `../evil.exe` and `safe/good.exe`, both matching the pattern
- **THEN** `safe/good.exe` is extracted and appears in the manifest; `../evil.exe` is rejected; the archive as a whole is not marked failed

### Requirement: Enforce Per-Archive Resource Caps

Before extraction, the system SHALL compute from the parsed listing: the count of entries matching the suspicious pattern, the maximum uncompressed byte size across those entries, and the sum of uncompressed byte sizes across those entries. The system SHALL reject the archive with a non-zero return from the per-archive extraction function when any of the following caps are exceeded: file count cap (default 10000, overridable by `ARCHIVE_SIFT_MAX_FILES`); per-file uncompressed byte cap (default 1073741824, overridable by `ARCHIVE_SIFT_MAX_FILE_BYTES`); total uncompressed byte cap (default 4294967296, overridable by `ARCHIVE_SIFT_MAX_TOTAL_BYTES`). Caps SHALL be enforced even when the `--pattern` option is used.

#### Scenario: File Count Cap Exceeded

- **WHEN** `ARCHIVE_SIFT_MAX_FILES=1` and an archive has two matching entries
- **THEN** the archive is skipped with a clear error message naming the cap and the observed count

#### Scenario: Per-File Size Cap Exceeded

- **WHEN** `ARCHIVE_SIFT_MAX_FILE_BYTES=1048576` and one matching entry has uncompressed size 2000000
- **THEN** the archive is skipped with a clear error message naming the cap and the offending file

#### Scenario: Total Size Cap Exceeded

- **WHEN** the sum of matching entries' sizes exceeds `ARCHIVE_SIFT_MAX_TOTAL_BYTES`
- **THEN** the archive is skipped with a clear error message naming the cap and the observed total

### Requirement: Enforce Wall-Clock Timeout on Extraction

The system SHALL wrap each `7z l` and `7z x` invocation with a wall-clock timeout whose default is 1800 seconds and which SHALL be overridable by the environment variable `ARCHIVE_SIFT_TIMEOUT`. When the timeout fires, the process SHALL be terminated and the archive SHALL be counted as failed. When bulk extraction times out, the system SHALL NOT fall back to per-file extraction.

#### Scenario: Extraction Exceeds Timeout

- **WHEN** `ARCHIVE_SIFT_TIMEOUT=1` and `7z x` does not complete within one second
- **THEN** the extraction process is terminated and the archive is reported as a timeout failure

### Requirement: Prevent Symlink Extraction

The system SHALL disable symlink extraction during `7z x` (via the `-snl` flag) and SHALL remove any symlinks from the extraction directory after each archive is processed. This prevents crafted archives from creating symlinks that could be followed during subsequent file operations.
