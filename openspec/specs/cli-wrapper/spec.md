## Purpose

Host-side CLI script that manages Docker container lifecycle, volume mounts, and argument handling for the archive-sift tool.

## Requirements

### Requirement: Accept Input Path Argument

The CLI SHALL accept a `--input` argument specifying either a single archive file or a directory containing archive files. The argument is required.

#### Scenario: Single File Input

- **WHEN** the user runs `bin/archive-sift --input /path/to/game.iso --output out.zip`
- **THEN** the tool processes the single archive file

#### Scenario: Directory Input

- **WHEN** the user runs `bin/archive-sift --input /path/to/games/ --output out.zip`
- **THEN** the tool processes all archive files found in the directory

#### Scenario: Missing Input Argument

- **WHEN** the user runs `bin/archive-sift --output out.zip` without `--input`
- **THEN** the tool prints a usage message and exits with a non-zero code

#### Scenario: Nonexistent Input Path

- **WHEN** the user provides an `--input` path that does not exist
- **THEN** the tool prints an error message and exits with a non-zero code

### Requirement: Accept Output Path Argument

The CLI SHALL accept a `--output` argument specifying the output destination. If the path ends with `.zip` (case-insensitive), the tool produces a ZIP archive. Otherwise, the path is treated as a directory and extracted files are written there without compression. The argument is required.

#### Scenario: ZIP Output Path

- **WHEN** the user runs `bin/archive-sift --input game.iso --output /tmp/suspicious.zip`
- **THEN** the output ZIP is written to `/tmp/suspicious.zip` and the manifest is written to `/tmp/suspicious.manifest.txt`

#### Scenario: Directory Output Path

- **WHEN** the user runs `bin/archive-sift --input game.iso --output /tmp/extracted`
- **THEN** extracted files are written to `/tmp/extracted/` and the manifest is written to `/tmp/extracted/manifest.txt`

#### Scenario: Missing Output Argument

- **WHEN** the user runs `bin/archive-sift --input game.iso` without `--output`
- **THEN** the tool prints a usage message and exits with a non-zero code

### Requirement: Accept Optional Pattern Override

The CLI SHALL accept an optional `--pattern` argument to override the default suspicious file extension regex.

#### Scenario: Custom Pattern Passed Through

- **WHEN** the user runs `bin/archive-sift --input game.iso --output out.zip --pattern '\.(exe|dll)$'`
- **THEN** the pattern is passed to the container and only `.exe` and `.dll` files are extracted

### Requirement: Build Docker Image Automatically

The CLI SHALL build the Docker image if it does not already exist. The image SHALL be tagged as `local/archive-sift:latest`. The CLI SHALL NOT pull the image from any registry; the image is self-built from the project `Dockerfile`.

#### Scenario: First Run Without Image

- **WHEN** the user runs `bin/archive-sift` for the first time and the `local/archive-sift:latest` image does not exist
- **THEN** the tool builds the image from the project `Dockerfile` before proceeding

#### Scenario: Image Already Exists

- **WHEN** the user runs `bin/archive-sift` and the `local/archive-sift:latest` image already exists
- **THEN** the tool skips the build step and proceeds directly

### Requirement: Mount Volumes with Correct Permissions

The CLI SHALL mount the input path as read-only. The output SHALL use a dedicated temporary staging directory. In directory output mode, the staging directory SHALL be created under the same parent directory as the requested `--output` path. The staging directory SHALL be restricted to owner-only access (`chmod 700`) immediately after creation. After the container exits, the result is copied from staging to the final output path. When the input is a single file, it SHALL be mounted at `/data/input/<filename>`. When the input is a directory, it SHALL be mounted at `/data/input`.

#### Scenario: File Input Volume Mount

- **WHEN** input is `/downloads/game.iso`
- **THEN** it is mounted as `-v /downloads/game.iso:/data/input/game.iso:ro`

#### Scenario: Directory Input Volume Mount

- **WHEN** input is `/downloads/games/`
- **THEN** it is mounted as `-v /downloads/games:/data/input:ro`

#### Scenario: Directory Output Staging Uses the Output Parent Directory

- **WHEN** the user runs `bin/archive-sift --input game.iso --output /share/ZFS2_DATA/extracted`
- **THEN** the CLI creates the directory-mode staging area under `/share/ZFS2_DATA/` instead of the host default temp location
- **AND THEN** the staging directory remains hidden from the final `/share/ZFS2_DATA/extracted` output path until materialization succeeds

### Requirement: Apply Docker Security Constraints

The CLI SHALL invoke `docker run` with the following flags: `--network=none`, `--read-only`, `--cap-drop=ALL`, `--security-opt=no-new-privileges`, `--tmpfs /tmp:size=2g,mode=1777`, `--memory=4g`, `--memory-swap=4g`, `--cpus=2`, `--pids-limit=256`, and `--security-opt seccomp=<path>`, where `<path>` defaults to `docker/seccomp.json` inside the project directory and is overridable by the environment variable `ARCHIVE_SIFT_SECCOMP_PATH`. When `ARCHIVE_SIFT_SECCOMP_PATH=unconfined`, the CLI SHALL pass `--security-opt seccomp=unconfined` instead.

#### Scenario: Security Flags Applied

- **WHEN** the tool invokes the Docker container without environment variable overrides
- **THEN** all security constraint flags are present, including `--security-opt seccomp=<project>/docker/seccomp.json`

#### Scenario: Seccomp Override

- **WHEN** `ARCHIVE_SIFT_SECCOMP_PATH=/custom/profile.json` is set
- **THEN** the tool passes `--security-opt seccomp=/custom/profile.json`

#### Scenario: Seccomp Opt-Out

- **WHEN** `ARCHIVE_SIFT_SECCOMP_PATH=unconfined` is set
- **THEN** the tool passes `--security-opt seccomp=unconfined`

### Requirement: Preserve Existing Output Path on Empty or Failed Runs

The CLI SHALL NOT create, modify, or delete the path at `--output` when the container produces no output (no suspicious files found, archive rejected, cap exceeded, or container failure). The CLI SHALL materialize `--output` only after the container exits successfully and the staging directory contains at least one file. Materialization SHALL move staged artifacts from the host staging directory to `--output`. The CLI SHALL NOT call `rm -rf` on any user-supplied path.

#### Scenario: Empty Result with Pre-Existing Directory at Output Path

- **WHEN** `--output /home/user/existing_dir` is an existing directory with arbitrary contents, and the input archive produces no suspicious files
- **THEN** `/home/user/existing_dir` remains untouched, with all its pre-existing contents intact; the CLI reports that no output was produced and exits with code 0

#### Scenario: Empty Result with Pre-Existing File at Output Path

- **WHEN** `--output /home/user/old.zip` is an existing file, and the input archive produces no suspicious files
- **THEN** `/home/user/old.zip` remains untouched; the CLI reports that no output was produced and exits with code 0

#### Scenario: Successful Result with Pre-Existing Content at Output Path

- **WHEN** `--output /home/user/dest.zip` is an existing file, and the input archive produces suspicious files
- **THEN** `/home/user/dest.zip` is replaced by the newly produced ZIP (overwrite-on-success is allowed); the sibling manifest is written

#### Scenario: Successful Directory Result with Pre-Existing Directory at Output Path

- **WHEN** `--output /home/user/existing_dir` is an existing directory with old contents, and the input archive produces suspicious files for directory-mode output
- **THEN** the old contents of `/home/user/existing_dir` are cleared before the new output is copied in; the manifest reflects only the current run's files

#### Scenario: Successful Directory Result with Pre-Existing Non-Directory at Output Path

- **WHEN** `--output /home/user/dest` is an existing regular file (not a directory), and the input archive produces suspicious files for directory-mode output
- **THEN** the CLI fails with a clear error naming the conflict; no destructive action is taken on the existing file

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

### Requirement: Bash 3.2 Compatibility

The CLI wrapper (`bin/archive-sift`) SHALL use only syntax and features available in GNU Bash 3.2.57. The script SHALL NOT use: `;;&` case fall-through, `${var,,}` or `${var^^}` case modification, `mapfile` / `readarray`, associative arrays (`declare -A`), or `coproc`.

#### Scenario: Script Parses Without Error on Bash 3.2

- **WHEN** `bash --version` reports GNU Bash 3.2.57
- **THEN** `bash -n bin/archive-sift` exits with code 0 (no syntax errors)

### Requirement: macOS Utility Compatibility

The CLI wrapper SHALL NOT depend on GNU coreutils commands that are absent from a default macOS installation. Specifically, it SHALL NOT call `realpath`, `numfmt`, or `stat -c`. File sizes SHALL be obtained using `wc -c`. Human-readable byte formatting SHALL be implemented as a shell function. Path canonicalization SHALL be implemented as a shell function using `cd` and `pwd`.

#### Scenario: No GNU Coreutils Required

- **WHEN** the host system is macOS with default BSD userland (no Homebrew coreutils)
- **THEN** `bin/archive-sift` executes without "command not found" errors for `realpath`, `numfmt`, or `stat`

#### Scenario: File Size Measurement

- **WHEN** the tool reports the output ZIP file size
- **THEN** the size is obtained using `wc -c` and displayed in human-readable format (e.g., "1.2MiB")

### Requirement: Validate Flag Arguments

The CLI SHALL validate that flags requiring values (`--input`, `--output`, `--pattern`) are followed by a value. If a flag is provided without a value, the CLI SHALL print an error message and exit with a non-zero code.

#### Scenario: Flag Without Value

- **WHEN** the user runs `bin/archive-sift --input`
- **THEN** the tool prints "Error: --input requires a value" and exits with a non-zero code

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
