## MODIFIED Requirements

### Requirement: Pass Resource-Limit Environment Variables into Container

The CLI SHALL forward the environment variables `ARCHIVE_SIFT_MAX_FILES`, `ARCHIVE_SIFT_MAX_FILE_BYTES`, `ARCHIVE_SIFT_MAX_TOTAL_BYTES`, `ARCHIVE_SIFT_TIMEOUT`, and `ARCHIVE_SIFT_MAX_NEST_DEPTH` into the container via `-e` flags when they are set on the host. Unset variables SHALL NOT be forwarded; the container SHALL use its own defaults.

#### Scenario: Env Var Set on Host

- **WHEN** the user runs `ARCHIVE_SIFT_MAX_FILES=5 bin/archive-sift --input foo.zip --output out.zip`
- **THEN** the Docker command includes `-e ARCHIVE_SIFT_MAX_FILES=5`

#### Scenario: Nest Depth Env Var Set on Host

- **WHEN** the user runs `ARCHIVE_SIFT_MAX_NEST_DEPTH=2 bin/archive-sift --input foo.zip --output out.zip`
- **THEN** the Docker command includes `-e ARCHIVE_SIFT_MAX_NEST_DEPTH=2`

#### Scenario: Env Var Unset on Host

- **WHEN** the user runs `bin/archive-sift --input foo.zip --output out.zip` without setting any of the resource-limit environment variables
- **THEN** the Docker command does not include `-e ARCHIVE_SIFT_MAX_FILES`, `-e ARCHIVE_SIFT_MAX_FILE_BYTES`, `-e ARCHIVE_SIFT_MAX_TOTAL_BYTES`, `-e ARCHIVE_SIFT_TIMEOUT`, or `-e ARCHIVE_SIFT_MAX_NEST_DEPTH` flags
