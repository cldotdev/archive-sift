## ADDED Requirements

### Requirement: Validate Resource-Limit Environment Variables as Integers on Host

The CLI wrapper SHALL validate that the values of `ARCHIVE_SIFT_MAX_FILES`, `ARCHIVE_SIFT_MAX_FILE_BYTES`, `ARCHIVE_SIFT_MAX_TOTAL_BYTES`, `ARCHIVE_SIFT_TIMEOUT`, and `ARCHIVE_SIFT_MAX_NEST_DEPTH`, when set, are non-negative integers (matching `^[0-9]+$`). When a value is not a valid non-negative integer, the CLI SHALL print an error message to stderr naming the variable and the invalid value, and SHALL exit with a non-zero code before building the Docker image or launching the container.

#### Scenario: Non-Integer Variable on Host

- **WHEN** the user runs `ARCHIVE_SIFT_MAX_FILES=abc bin/archive-sift --input foo.zip --output out.zip`
- **THEN** the CLI prints an error message containing "ARCHIVE_SIFT_MAX_FILES" and "abc" to stderr and exits with a non-zero code without launching Docker

#### Scenario: Valid Variables on Host

- **WHEN** all set resource-limit environment variables contain valid non-negative integers
- **THEN** the CLI proceeds normally and forwards them to the container

#### Scenario: Unset Variables on Host

- **WHEN** none of the resource-limit environment variables are set
- **THEN** the CLI proceeds normally without validation errors (the container uses its own defaults)

### Requirement: Reject Input Paths Containing Colons

The CLI wrapper SHALL reject input paths whose resolved absolute path contains a colon character (`:`). When a colon is detected, the CLI SHALL print an error message to stderr explaining that the path contains a colon, which is incompatible with Docker volume mount syntax, and SHALL exit with a non-zero code. This check SHALL apply to both file and directory inputs.

#### Scenario: Filename with Colon

- **WHEN** the user runs `bin/archive-sift --input "/path/to/file:name.iso" --output out.zip`
- **THEN** the CLI prints an error message mentioning the colon and exits with a non-zero code

#### Scenario: Parent Directory with Colon

- **WHEN** the user runs `bin/archive-sift --input "/path/to:dir/game.iso" --output out.zip`
- **THEN** the CLI prints an error message mentioning the colon and exits with a non-zero code

#### Scenario: Directory Input with Colon

- **WHEN** the user runs `bin/archive-sift --input "/path/to/dir:name/" --output out.zip` and the path is a directory
- **THEN** the CLI prints an error message mentioning the colon and exits with a non-zero code

#### Scenario: Path without Colon

- **WHEN** the user runs `bin/archive-sift --input "/path/to/normal-file.iso" --output out.zip`
- **THEN** the CLI proceeds normally
