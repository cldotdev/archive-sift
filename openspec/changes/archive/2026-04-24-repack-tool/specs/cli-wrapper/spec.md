## ADDED Requirements

### Requirement: Accept Input Path Argument

The CLI SHALL accept a `--input` argument specifying either a single archive file or a directory containing archive files. The argument is required.

#### Scenario: Single File Input

- **WHEN** the user runs `bin/repack --input /path/to/game.iso --output out.zip`
- **THEN** the tool processes the single archive file

#### Scenario: Directory Input

- **WHEN** the user runs `bin/repack --input /path/to/games/ --output out.zip`
- **THEN** the tool processes all archive files found in the directory

#### Scenario: Missing Input Argument

- **WHEN** the user runs `bin/repack --output out.zip` without `--input`
- **THEN** the tool prints a usage message and exits with a non-zero code

#### Scenario: Nonexistent Input Path

- **WHEN** the user provides an `--input` path that does not exist
- **THEN** the tool prints an error message and exits with a non-zero code

### Requirement: Accept Output Path Argument

The CLI SHALL accept a `--output` argument specifying the path for the output ZIP file. The argument is required.

#### Scenario: Output Path Specified

- **WHEN** the user runs `bin/repack --input game.iso --output /tmp/suspicious.zip`
- **THEN** the output ZIP is written to `/tmp/suspicious.zip`

#### Scenario: Missing Output Argument

- **WHEN** the user runs `bin/repack --input game.iso` without `--output`
- **THEN** the tool prints a usage message and exits with a non-zero code

### Requirement: Accept Optional Pattern Override

The CLI SHALL accept an optional `--pattern` argument to override the default suspicious file extension regex.

#### Scenario: Custom Pattern Passed Through

- **WHEN** the user runs `bin/repack --input game.iso --output out.zip --pattern '\.(exe|dll)$'`
- **THEN** the pattern is passed to the container and only `.exe` and `.dll` files are extracted

### Requirement: Build Docker Image Automatically

The CLI SHALL build the Docker image if it does not already exist. The image SHALL be tagged as `vt-repack:latest`.

#### Scenario: First Run Without Image

- **WHEN** the user runs `bin/repack` for the first time and the `vt-repack:latest` image does not exist
- **THEN** the tool builds the image from the project Dockerfile before proceeding

#### Scenario: Image Already Exists

- **WHEN** the user runs `bin/repack` and the `vt-repack:latest` image already exists
- **THEN** the tool skips the build step and proceeds directly

### Requirement: Mount Volumes with Correct Permissions

The CLI SHALL mount the input path as read-only. The output SHALL use a dedicated temporary staging directory mounted into the container, not the user's output directory. After the container exits, the result is moved from staging to the final output path. When the input is a single file, it SHALL be mounted at `/data/input/<filename>`. When the input is a directory, it SHALL be mounted at `/data/input`.

#### Scenario: File Input Volume Mount

- **WHEN** input is `/downloads/game.iso`
- **THEN** it is mounted as `-v /downloads/game.iso:/data/input/game.iso:ro`

#### Scenario: Directory Input Volume Mount

- **WHEN** input is `/downloads/games/`
- **THEN** it is mounted as `-v /downloads/games:/data/input:ro`

### Requirement: Apply Docker Security Constraints

The CLI SHALL invoke `docker run` with the following flags: `--network=none`, `--read-only`, `--cap-drop=ALL`, `--security-opt=no-new-privileges`, `--tmpfs /tmp:size=2g,mode=1777`, `--memory=4g`, `--memory-swap=4g`, `--cpus=2`, `--pids-limit=256`.

#### Scenario: Security Flags Applied

- **WHEN** the tool invokes the Docker container
- **THEN** all security constraint flags are present in the `docker run` command

### Requirement: Report Results to User

The CLI SHALL print a summary after completion, including the number of files extracted and the output ZIP path and size.

#### Scenario: Successful Repack Summary

- **WHEN** the container finishes processing and produces an output ZIP
- **THEN** the CLI prints the count of extracted files, the output path, and the file size

#### Scenario: No Suspicious Files Found with Stale Output

- **WHEN** the container finds no suspicious files and a previous output ZIP exists at the output path
- **THEN** the CLI removes the stale output file and prints a message indicating no output was produced

### Requirement: Validate Flag Arguments

The CLI SHALL validate that flags requiring values (`--input`, `--output`, `--pattern`) are followed by a value. If a flag is provided without a value, the CLI SHALL print an error message and exit with a non-zero code.

#### Scenario: Flag Without Value

- **WHEN** the user runs `bin/repack --input`
- **THEN** the tool prints "Error: --input requires a value" and exits with a non-zero code
