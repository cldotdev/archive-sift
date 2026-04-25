## ADDED Requirements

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

## MODIFIED Requirements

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
