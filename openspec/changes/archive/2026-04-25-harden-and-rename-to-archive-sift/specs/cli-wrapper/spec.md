## Purpose

Host-side CLI script that manages Docker container lifecycle, volume mounts, and argument handling for the archive-sift tool.

## MODIFIED Requirements

### Requirement: Build Docker Image Automatically

The CLI SHALL build the Docker image if it does not already exist. The image SHALL be tagged as `local/archive-sift:latest`. The CLI SHALL NOT pull the image from any registry; the image is self-built from the project `Dockerfile`.

#### Scenario: First Run Without Image

- **WHEN** the user runs `bin/archive-sift` for the first time and the `local/archive-sift:latest` image does not exist
- **THEN** the tool builds the image from the project `Dockerfile` before proceeding

#### Scenario: Image Already Exists

- **WHEN** the user runs `bin/archive-sift` and the `local/archive-sift:latest` image already exists
- **THEN** the tool skips the build step and proceeds directly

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

The CLI SHALL forward the environment variables `ARCHIVE_SIFT_MAX_FILES`, `ARCHIVE_SIFT_MAX_FILE_BYTES`, `ARCHIVE_SIFT_MAX_TOTAL_BYTES`, and `ARCHIVE_SIFT_TIMEOUT` into the container via `-e` flags when they are set on the host. Unset variables SHALL NOT be forwarded; the container SHALL use its own defaults.

#### Scenario: Env Var Set on Host

- **WHEN** the user runs `ARCHIVE_SIFT_MAX_FILES=5 bin/archive-sift --input foo.zip --output out.zip`
- **THEN** the Docker command includes `-e ARCHIVE_SIFT_MAX_FILES=5`

#### Scenario: Env Var Unset on Host

- **WHEN** the user runs `bin/archive-sift --input foo.zip --output out.zip` without setting the environment variables
- **THEN** the Docker command does not include `-e ARCHIVE_SIFT_MAX_FILES` or the other resource-limit flags

## REMOVED Requirements

### Requirement: Report Results to User

**Reason**: Superseded by the new "Preserve Existing Output Path on Empty or Failed Runs" requirement combined with the existing ZIP and directory mode summary requirements in `manifest-generation`. The previous requirement's "No Suspicious Files Found with Stale Output" scenario described destructive behavior (`rm` on the output path) that is now disallowed; restating a replacement here would duplicate the guarantees already specified above.

**Migration**: The CLI still prints a summary (file count, output path, output size or manifest path) on success. On empty or failed runs, it prints a "no output produced" line and does not touch `$OUTPUT`. These behaviors are covered by the new "Preserve Existing Output Path on Empty or Failed Runs" requirement and by the existing scenarios on `Accept Output Path Argument`.
