## ADDED Requirements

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

## MODIFIED Requirements

### Requirement: Enforce Wall-Clock Timeout on Extraction

The system SHALL wrap each `7z l` and `7z x` invocation with a wall-clock timeout whose default is 1800 seconds and which SHALL be overridable by the environment variable `ARCHIVE_SIFT_TIMEOUT`. When the timeout fires (indicated by exit code 124 from `timeout` or exit code 137 from SIGKILL), the process SHALL be terminated and the archive SHALL be counted as failed. When bulk extraction times out, the system SHALL NOT fall back to per-file extraction. When bulk extraction fails for non-timeout reasons and the system falls back to per-file extraction, the system SHALL track cumulative elapsed wall-clock time across all per-file extraction attempts. Each per-file extraction SHALL be given the remaining time (total timeout minus elapsed time) rather than the full timeout. When the cumulative elapsed time exceeds `SIFT_TIMEOUT`, the system SHALL abort the fallback loop, log a timeout message to stderr, and return a non-zero exit from `extract_archive`.

#### Scenario: Extraction Exceeds Timeout

- **WHEN** `ARCHIVE_SIFT_TIMEOUT=1` and `7z x` does not complete within one second
- **THEN** the extraction process is terminated and the archive is reported as a timeout failure

#### Scenario: Fallback Loop Exceeds Cumulative Timeout

- **WHEN** bulk extraction fails for a non-timeout reason and the system falls back to per-file extraction, and the cumulative wall-clock time of per-file extractions exceeds `SIFT_TIMEOUT`
- **THEN** the system aborts the fallback loop, logs a timeout message to stderr, and treats the archive as failed
