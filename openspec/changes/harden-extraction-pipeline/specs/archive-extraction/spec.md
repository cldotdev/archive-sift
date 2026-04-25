## ADDED Requirements

### Requirement: Exclude Directory Records from Match Candidates

The listing parser SHALL parse the `Folder = +` field from `7z l -slt` output for each record. Records where `Folder` is `+` SHALL be excluded from the set of match candidates. Only regular file records SHALL be eligible for extension matching, size validation, and extraction.

#### Scenario: Directory Named Like an Executable

- **WHEN** an archive contains a directory entry named `payload.exe` alongside a regular file `setup.exe`
- **THEN** only `setup.exe` is treated as a match candidate; the `payload.exe` directory is silently skipped

#### Scenario: Directory with No Folder Field

- **WHEN** an archive lists a record with no `Folder =` line and the path matches the suspicious pattern
- **THEN** the record is treated as a regular file (folder defaults to false)

### Requirement: Reject Size Values That Overflow Signed 64-Bit Integer

The system SHALL reject any archive entry whose `Size` value exceeds the maximum signed 64-bit integer (9223372036854775807). Entries with overflowing size values SHALL be treated as malformed records: they SHALL NOT be passed to the extractor, SHALL NOT appear in the manifest, and SHALL be logged to stderr with a rejection reason.

#### Scenario: Size Value at Unsigned 64-Bit Maximum

- **WHEN** an archive lists an entry with `Size = 18446744073709551615`
- **THEN** the entry is rejected as malformed and logged, rather than wrapping to a negative value and bypassing caps

#### Scenario: Size Value Just Below Signed 64-Bit Maximum

- **WHEN** an archive lists an entry with `Size = 9223372036854775807`
- **THEN** the entry is accepted as valid and proceeds to cap checks normally

#### Scenario: Size Value Just Above Signed 64-Bit Maximum

- **WHEN** an archive lists an entry with `Size = 9223372036854775808`
- **THEN** the entry is rejected as malformed

### Requirement: Isolate Per-Archive Extraction to Prevent Partial-File Leaks

Each archive's extraction SHALL occur in an isolated temporary directory. On successful extraction, the contents SHALL be moved to the final extraction directory. On any failure (timeout, extraction error, cap violation), the temporary directory and all its contents SHALL be removed. Partial files from a failed archive SHALL NOT be present in the final extraction directory and SHALL NOT appear in any subsequent output or manifest.

#### Scenario: Timeout During Batch Extraction

- **WHEN** a directory contains archives A and B, archive A times out during extraction, and archive B succeeds
- **THEN** the final output contains only files from archive B; no partial files from archive A are present

#### Scenario: Extraction Failure in Batch Mode

- **WHEN** a directory contains archives A and B, all extractions from archive A fail, and archive B succeeds
- **THEN** the final output contains only files from archive B

## MODIFIED Requirements

### Requirement: Reject Unsafe Archive Entry Paths

Before extraction, the system SHALL validate every candidate archive entry path and reject entries whose path contains any byte in the range 0x00..=0x1F or equal to 0x7F, contains a backslash (`\`), is empty, contains a `..` segment after splitting on `/`, begins with `/`, or exceeds 4096 bytes in length. Entries whose `Size` field in the `7z l -slt` output is non-numeric or exceeds the maximum signed 64-bit integer (9223372036854775807) SHALL also be rejected as malformed. Rejected entries SHALL NOT be passed to the extractor and SHALL NOT appear in the manifest. Each rejection SHALL be logged to stderr with a human-readable reason. The system SHALL emit a summary count of rejected entries.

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

#### Scenario: Entry with Size Exceeding Signed 64-Bit Max

- **WHEN** an archive lists an entry whose `Size` field is `18446744073709551615`
- **THEN** the entry is rejected as malformed (size overflow) and is logged
