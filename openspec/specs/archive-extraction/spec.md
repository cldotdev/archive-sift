## Purpose

Extract suspicious files from archives using 7z inside a Docker container, producing a sanitized ZIP or directory suitable for forwarding to a malware analysis workflow (VirusTotal, other online services, or an internal sandbox).

## Requirements

### Requirement: Extract Suspicious Files from Archives

The system SHALL extract files matching suspicious extensions from input archives using 7z. The default suspicious extensions SHALL be: `.exe`, `.dll`, `.sys`, `.scr`, `.com`, `.drv`, `.ocx`, `.cpl`, `.msi`, `.msix`, `.bat`, `.cmd`, `.ps1`, `.vbs`, `.vbe`, `.wsf`, `.hta`, `.lnk`, `.inf`, `.reg`, `.jar`. Extension matching SHALL be case-insensitive. A path SHALL match if any of the listed extensions appears immediately before either the end of the path, the optional ISO9660 version suffix `;1` followed by end of path, or another `.` character (so a double-extension path like `Setup.exe.txt` matches). Candidate entries SHALL be determined from the output of `7z l -slt` parsed as `Path = ...` records separated by blank lines.

#### Scenario: Single Archive with Mixed File Types

- **WHEN** the user provides an archive containing `setup.exe`, `game.dll`, `data/textures.pak`, `readme.txt`, and `bin/config.ini`
- **THEN** the system extracts only `setup.exe` and `game.dll`

#### Scenario: No Suspicious Files Found

- **WHEN** the user provides an archive containing only `.pak`, `.dat`, and `.txt` files
- **THEN** the system reports that no suspicious files were found and produces no output

#### Scenario: Double-Extension Match

- **WHEN** an archive contains `Setup.exe.txt` and `readme.txt.exe`
- **THEN** both files are matched and extracted; the trailing `.txt` does not exclude the first, and the trailing `.exe` matches the second as before

#### Scenario: Substring That Is Not a Real Extension

- **WHEN** an archive contains a file named `myexe.txt` (no leading dot before `exe`) or `setup.exemy.txt` (the `.exe` substring is followed by another letter, not `.` or end)
- **THEN** the file is not matched and is not extracted

#### Scenario: ISO9660 Version Suffix Preserved

- **WHEN** an ISO archive contains an entry `Setup.exe;1`
- **THEN** the entry is matched and extracted as before

### Requirement: Reject Unsafe Archive Entry Paths

Before extraction, the system SHALL validate every candidate archive entry path and reject entries whose path contains any byte in the range 0x00..=0x1F or equal to 0x7F, contains a backslash (`\`), is empty, contains a `..` segment after splitting on `/`, begins with `/`, or exceeds 4096 bytes in length. Entries whose path contains any of the Unicode bidirectional override or isolate characters U+202A, U+202B, U+202C, U+202D, U+202E, U+2066, U+2067, U+2068, U+2069, or any of the zero-width characters U+200B, U+200C, U+200D, or U+FEFF SHALL also be rejected. Entries whose path or any of its `/`-separated segments ends in an ASCII space (0x20) or tab (0x09) byte SHALL also be rejected. Entries whose `Size` field in the `7z l -slt` output is non-numeric SHALL also be rejected as malformed. Rejected entries SHALL NOT be passed to the extractor and SHALL NOT appear in the manifest. Each rejection SHALL be logged to stderr with a human-readable reason. The system SHALL emit a summary count of rejected entries.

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

#### Scenario: Entry with Bidi Override Character

- **WHEN** an archive lists an entry whose path contains U+202E (right-to-left override), e.g. `invoice<U+202E>txt.exe`
- **THEN** the entry is not extracted and is logged as rejected with reason indicating an invisible Unicode character

#### Scenario: Entry with Zero-Width Space

- **WHEN** an archive lists an entry whose path contains U+200B (zero-width space), e.g. `setup<U+200B>.exe`
- **THEN** the entry is not extracted and is logged as rejected with reason indicating an invisible Unicode character

#### Scenario: Entry with Trailing Whitespace in Filename

- **WHEN** an archive lists an entry whose path ends with `Setup.exe` followed by an ASCII space byte (0x20)
- **THEN** the entry is not extracted and is logged as rejected with reason indicating trailing whitespace

#### Scenario: Entry with Trailing Whitespace in Directory Segment

- **WHEN** an archive lists an entry whose path is `bin<space>/payload.exe` where `<space>` is an ASCII space byte (0x20) trailing the directory segment `bin`
- **THEN** the entry is not extracted and is logged as rejected with reason indicating trailing whitespace in a path segment

#### Scenario: Entry with Non-Numeric Size

- **WHEN** an archive lists an entry whose `Size` field in the `7z l -slt` output is non-numeric
- **THEN** the entry is rejected as malformed and is logged

#### Scenario: Entry Coexists with Safe Entries

- **WHEN** an archive contains both `../evil.exe` and `safe/good.exe`, both matching the pattern
- **THEN** `safe/good.exe` is extracted and appears in the manifest; `../evil.exe` is rejected; the archive as a whole is not marked failed

### Requirement: Recurse into Nested Archives

When the system extracts files from an archive, it SHALL also identify entries whose paths match the archive-extension list (`.zip`, `.iso`, `.7z`, `.rar`, `.cab`, `.wim`, `.tar`, `.gz`, `.bz2`, `.xz`, case-insensitive) and SHALL recursively re-list and re-extract suspicious files from those nested archives. Recursion depth SHALL be bounded by the environment variable `ARCHIVE_SIFT_MAX_NEST_DEPTH` (default `3`). When the depth limit is reached, the inner archive SHALL be logged as skipped and SHALL NOT be recursed into. After successful recursion, the inner archive file SHALL be removed from the staging area before the final output is produced, unless the inner archive's name independently matches the suspicious-extension pattern.

#### Scenario: Crack Hidden in Nested RAR

- **WHEN** an outer ISO contains `Crack.rar`, and `Crack.rar` contains `keygen.exe`
- **THEN** the system extracts `keygen.exe` from the inner RAR with output path `<outer>/Crack.rar/keygen.exe`, and `Crack.rar` itself does not appear in the final output

#### Scenario: Recursion Bounded by Depth Limit

- **WHEN** `ARCHIVE_SIFT_MAX_NEST_DEPTH=1` and an archive contains a nested archive that contains another nested archive
- **THEN** the first-level nested archive is recursed into and the second level is logged as skipped without recursion

#### Scenario: Nested Archive That Is Itself a Suspicious Match

- **WHEN** the suspicious pattern includes `.jar` (a Java archive) and an entry's path is `bundle.jar`
- **THEN** the entry is extracted as a suspicious file (current behavior) and is also recursed into so that any executables inside it are extracted; the `.jar` file remains in the final output because its own name matches the suspicious pattern

### Requirement: Cumulative Resource Caps Across Recursion

The file count, per-file uncompressed byte, and total uncompressed byte caps (`ARCHIVE_SIFT_MAX_FILES`, `ARCHIVE_SIFT_MAX_FILE_BYTES`, `ARCHIVE_SIFT_MAX_TOTAL_BYTES`) SHALL be enforced cumulatively across all recursion levels for a single top-level archive. Exceeding any cap at any depth SHALL fail the entire top-level archive with the existing non-zero return from `extract_archive`.

#### Scenario: Cumulative File Count Exceeds Cap

- **WHEN** `ARCHIVE_SIFT_MAX_FILES=10` and an outer archive contains 6 matching files plus an inner archive containing 8 more matching files
- **THEN** the cumulative count of 14 exceeds 10 and the entire top-level archive is rejected with an error message naming the cap and the cumulative count

#### Scenario: Cumulative Total Size Exceeds Cap

- **WHEN** `ARCHIVE_SIFT_MAX_TOTAL_BYTES=1000000` and the sum of matching uncompressed sizes across the outer archive plus all reachable nested archives exceeds 1000000
- **THEN** the entire top-level archive is rejected with an error message naming the cap and the cumulative observed total

### Requirement: Enforce Per-Archive Resource Caps

Before extraction, the system SHALL compute from the parsed listing: the count of entries matching the suspicious pattern, the maximum uncompressed byte size across those entries, and the sum of uncompressed byte sizes across those entries. The system SHALL also include nested archive entries (entries matching the archive-extension list) in the per-file and total byte size calculations, since these entries are extracted to tmpfs regardless of whether they contain suspicious files. The system SHALL reject the archive with a non-zero return from the per-archive extraction function when any of the following caps are exceeded: file count cap (default 10000, overridable by `ARCHIVE_SIFT_MAX_FILES`); per-file uncompressed byte cap (default 1073741824, overridable by `ARCHIVE_SIFT_MAX_FILE_BYTES`); total uncompressed byte cap (default 4294967296, overridable by `ARCHIVE_SIFT_MAX_TOTAL_BYTES`). Caps SHALL be enforced even when the `--pattern` option is used.

#### Scenario: File Count Cap Exceeded

- **WHEN** `ARCHIVE_SIFT_MAX_FILES=1` and an archive has two matching entries
- **THEN** the archive is skipped with a clear error message naming the cap and the observed count

#### Scenario: Per-File Size Cap Exceeded

- **WHEN** `ARCHIVE_SIFT_MAX_FILE_BYTES=1048576` and one matching entry has uncompressed size 2000000
- **THEN** the archive is skipped with a clear error message naming the cap and the offending file

#### Scenario: Total Size Cap Exceeded

- **WHEN** the sum of matching entries' sizes exceeds `ARCHIVE_SIFT_MAX_TOTAL_BYTES`
- **THEN** the archive is skipped with a clear error message naming the cap and the observed total

#### Scenario: Large Nested Archive Exceeds Per-File Cap

- **WHEN** `ARCHIVE_SIFT_MAX_FILE_BYTES=1048576` and a nested archive entry has uncompressed size 2000000 but contains no suspicious files
- **THEN** the archive is skipped with a clear error message naming the per-file cap and the nested archive entry

#### Scenario: Nested Archives Contribute to Total Size

- **WHEN** `ARCHIVE_SIFT_MAX_TOTAL_BYTES=1000000` and the sum of suspicious file sizes is 500000 but including nested archive entry sizes brings the total to 1500000
- **THEN** the archive is skipped with a clear error message naming the total size cap

### Requirement: Validate Resource-Limit Environment Variables as Integers

The container script SHALL validate that the values of `ARCHIVE_SIFT_MAX_FILES`, `ARCHIVE_SIFT_MAX_FILE_BYTES`, `ARCHIVE_SIFT_MAX_TOTAL_BYTES`, `ARCHIVE_SIFT_TIMEOUT`, and `ARCHIVE_SIFT_MAX_NEST_DEPTH` are non-negative integers (matching `^[0-9]+$`) after applying defaults. When a value is not a valid non-negative integer, the script SHALL print an error message to stderr naming the variable and the invalid value, and SHALL exit with a non-zero code before any archive processing begins.

#### Scenario: Non-Integer MAX_FILES

- **WHEN** `ARCHIVE_SIFT_MAX_FILES=abc` is set
- **THEN** the script prints an error message containing "ARCHIVE_SIFT_MAX_FILES" and "abc" to stderr and exits with a non-zero code

#### Scenario: Non-Integer TIMEOUT

- **WHEN** `ARCHIVE_SIFT_TIMEOUT=30m` is set
- **THEN** the script prints an error message containing "ARCHIVE_SIFT_TIMEOUT" and "30m" to stderr and exits with a non-zero code

#### Scenario: Empty String

- **WHEN** `ARCHIVE_SIFT_MAX_FILE_BYTES=` is set (empty string)
- **THEN** the script prints an error message to stderr and exits with a non-zero code

#### Scenario: Valid Integer Values

- **WHEN** all five environment variables are set to valid non-negative integers (or are unset and use defaults)
- **THEN** the script proceeds normally without validation errors

#### Scenario: Negative Value

- **WHEN** `ARCHIVE_SIFT_MAX_FILES=-1` is set
- **THEN** the script prints an error message to stderr and exits with a non-zero code

### Requirement: Enforce Wall-Clock Timeout on Extraction

The system SHALL wrap each `7z l` and `7z x` invocation with a wall-clock timeout whose default is 1800 seconds and which SHALL be overridable by the environment variable `ARCHIVE_SIFT_TIMEOUT`. When the timeout fires (indicated by exit code 124 from `timeout` or exit code 137 from SIGKILL), the process SHALL be terminated and the archive SHALL be counted as failed. When bulk extraction times out, the system SHALL NOT fall back to per-file extraction. When bulk extraction fails for non-timeout reasons and the system falls back to per-file extraction, the system SHALL track cumulative elapsed wall-clock time across all per-file extraction attempts. Each per-file extraction SHALL be given the remaining time (total timeout minus elapsed time) rather than the full timeout. When the cumulative elapsed time exceeds `SIFT_TIMEOUT`, the system SHALL abort the fallback loop, log a timeout message to stderr, and return a non-zero exit from `extract_archive`.

#### Scenario: Extraction Exceeds Timeout

- **WHEN** `ARCHIVE_SIFT_TIMEOUT=1` and `7z x` does not complete within one second
- **THEN** the extraction process is terminated and the archive is reported as a timeout failure

#### Scenario: Fallback Loop Exceeds Cumulative Timeout

- **WHEN** bulk extraction fails for a non-timeout reason and the system falls back to per-file extraction, and the cumulative wall-clock time of per-file extractions exceeds `SIFT_TIMEOUT`
- **THEN** the system aborts the fallback loop, logs a timeout message to stderr, and treats the archive as failed

### Requirement: Prevent Symlink Extraction

The system SHALL disable symlink extraction during `7z x` (via the `-snl` flag) and SHALL remove any symlinks from the extraction directory after each archive is processed. This prevents crafted archives from creating symlinks that could be followed during subsequent file operations.

#### Scenario: Archive Contains Symlink Entry

- **WHEN** an archive contains a symlink entry alongside regular executable files
- **THEN** the symlink is not included in the final output

### Requirement: Preserve Original Directory Structure

The system SHALL preserve the original directory paths of extracted files in the output. File paths in the output SHALL match their paths within the source archive.

#### Scenario: Files in Nested Directories

- **WHEN** an archive contains `bin/game.exe`, `lib/core.dll`, and `redist/vc_redist.exe`
- **THEN** the output contains the same paths: `bin/game.exe`, `lib/core.dll`, `redist/vc_redist.exe`

### Requirement: Write Extracted Files to Output

When the `--output` path ends with `.zip` (case-insensitive), the system SHALL package all extracted suspicious files into a single ZIP archive at the user-specified output path. When the `--output` path does not end with `.zip`, the system SHALL copy all extracted suspicious files into the specified directory, preserving the original directory structure. In both modes, the system SHALL remove execute permissions from all extracted files.

#### Scenario: ZIP Output Mode

- **WHEN** the user specifies `--output suspicious.zip`
- **THEN** the system produces a ZIP archive at `suspicious.zip` containing all extracted files

#### Scenario: Directory Output Mode

- **WHEN** the user specifies `--output /tmp/extracted`
- **THEN** the system creates the directory `/tmp/extracted` and writes all extracted files into it with their original directory structure preserved

#### Scenario: Execute Permissions Removed

- **WHEN** the system writes extracted files to either ZIP or directory output
- **THEN** all files have their execute permission removed

### Requirement: Process Multiple Archives from Directory Input

When the input is a directory, the system SHALL scan for all archive files within the directory (non-recursive) and process each one. Archive files are identified by extension: `.zip`, `.iso`, `.7z`, `.rar`, `.cab`, `.wim`, `.tar`, `.gz`, `.bz2`, `.xz`. Extracted files from multiple archives SHALL be merged into the output. When files from different archives share the same path, the system SHALL prefix each file's path with the source archive filename (including extension) to avoid collisions.

#### Scenario: Directory with Multiple Archives

- **WHEN** the user provides a directory containing `game1.iso` and `game2.zip`
- **THEN** the system extracts suspicious files from both, with paths prefixed as `game1.iso/...` and `game2.zip/...` in the output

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

- **WHEN** the tool processes an archive
- **THEN** the container has no network access, cannot modify the input files, and writes temporary files only to tmpfs

### Requirement: Detect Archive Listing Failures

The system SHALL distinguish between "no suspicious files found" and "archive listing failed." When `7z l` fails (corrupted, unsupported, or password-protected archive), the system SHALL report the error and return a non-zero exit from `extract_archive`, rather than silently treating it as an empty archive.

#### Scenario: Corrupted Archive

- **WHEN** the user provides a corrupted archive that 7z cannot list
- **THEN** the system reports an error with the 7z output and counts the archive as failed

### Requirement: Detect Complete Extraction Failure

When suspicious files are found but all individual extractions fail, the system SHALL return a non-zero exit from `extract_archive` rather than reporting success with zero files. The system SHALL log the 7z stderr output (truncated to 50 lines) for each failed extraction to aid diagnosis.

#### Scenario: All Extractions Fail

- **WHEN** an archive lists 5 suspicious files but all 5 fail to extract
- **THEN** the system reports an extraction failure, logs 7z diagnostic output for each failure, and counts the archive as failed

#### Scenario: Some Extractions Fail

- **WHEN** an archive lists 5 suspicious files and 2 fail to extract
- **THEN** the system logs 7z diagnostic output for the 2 failures, continues with the 3 successful extractions, and reports success

### Requirement: Terminate Options Before User-Influenced Path Arguments

The system SHALL use `--` to terminate option parsing before any positional argument derived from user input in calls to `zip`, `cp`, and similar commands. This prevents path values that start with `-` from being interpreted as command flags.

#### Scenario: Output Path Cannot Inject Options into Zip

- **WHEN** the container output path is passed to `zip` as a positional argument
- **THEN** the `zip` invocation uses `--` before the path argument

### Requirement: Remove Non-Regular Files Before Output

Before writing the final output, the system SHALL remove all non-regular files (symlinks, FIFOs, device nodes, sockets) from the extraction directory. Only regular files SHALL be included in the output.

#### Scenario: Archive Contains Symlinks

- **WHEN** an archive contains a symlink alongside regular executable files
- **THEN** the symlink is removed and only regular files are included in the output

### Requirement: Error Handling for Individual Archives

When processing multiple archives, the system SHALL log errors for archives that fail to extract and continue processing remaining archives. The exit code SHALL be non-zero only if no archives were successfully processed.

#### Scenario: One Archive Fails in a Batch

- **WHEN** a directory contains three archives and one is corrupted
- **THEN** the system logs an error for the corrupted archive, processes the other two, and exits successfully
