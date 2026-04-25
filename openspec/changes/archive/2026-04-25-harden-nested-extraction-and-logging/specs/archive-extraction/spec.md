## MODIFIED Requirements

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

### Requirement: Detect Complete Extraction Failure

When suspicious files are found but all individual extractions fail, the system SHALL return a non-zero exit from `extract_archive` rather than reporting success with zero files. The system SHALL log the 7z stderr output (truncated to 50 lines) for each failed extraction to aid diagnosis.

#### Scenario: All Extractions Fail

- **WHEN** an archive lists 5 suspicious files but all 5 fail to extract
- **THEN** the system reports an extraction failure, logs 7z diagnostic output for each failure, and counts the archive as failed

#### Scenario: Some Extractions Fail

- **WHEN** an archive lists 5 suspicious files and 2 fail to extract
- **THEN** the system logs 7z diagnostic output for the 2 failures, continues with the 3 successful extractions, and reports success

## ADDED Requirements

### Requirement: Terminate Options Before User-Influenced Path Arguments

The system SHALL use `--` to terminate option parsing before any positional argument derived from user input in calls to `zip`, `cp`, and similar commands. This prevents path values that start with `-` from being interpreted as command flags.

#### Scenario: Output Path Cannot Inject Options into Zip

- **WHEN** the container output path is passed to `zip` as a positional argument
- **THEN** the `zip` invocation uses `--` before the path argument
