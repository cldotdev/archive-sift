## MODIFIED Requirements

### Requirement: Accept Output Path Argument

The CLI SHALL accept a `--output` argument specifying the output destination. If the path ends with `.zip` (case-insensitive), the tool produces a ZIP archive. Otherwise, the path is treated as a directory and extracted files are written there without compression. The argument is required.

#### Scenario: ZIP Output Path

- **WHEN** the user runs `bin/repack --input game.iso --output /tmp/suspicious.zip`
- **THEN** the output ZIP is written to `/tmp/suspicious.zip` and the manifest is written to `/tmp/suspicious.manifest.txt`

#### Scenario: Directory Output Path

- **WHEN** the user runs `bin/repack --input game.iso --output /tmp/extracted`
- **THEN** extracted files are written to `/tmp/extracted/` and the manifest is written to `/tmp/extracted/manifest.txt`

#### Scenario: Missing Output Argument

- **WHEN** the user runs `bin/repack --input game.iso` without `--output`
- **THEN** the tool prints a usage message and exits with a non-zero code

### Requirement: Report Results to User

The CLI SHALL print a summary after completion, including the number of files extracted, the output path, and the manifest path. For ZIP mode, the summary SHALL also include the ZIP file size.

#### Scenario: ZIP Mode Summary

- **WHEN** the tool finishes processing and produces a ZIP output
- **THEN** the CLI prints the file count, ZIP path with size, and manifest path

#### Scenario: Directory Mode Summary

- **WHEN** the tool finishes processing and produces a directory output
- **THEN** the CLI prints the file count, directory path, and manifest path

### Requirement: Mount Volumes with Correct Permissions

The CLI SHALL mount the input path as read-only. For ZIP output mode, the output SHALL use a dedicated temporary staging directory mounted into the container. For directory output mode, the output SHALL also use a temporary staging directory; after the container exits, the contents are moved to the final directory path. When the input is a single file, it SHALL be mounted at `/data/input/<filename>`. When the input is a directory, it SHALL be mounted at `/data/input`.

#### Scenario: File Input Volume Mount

- **WHEN** input is `/downloads/game.iso`
- **THEN** it is mounted as `-v /downloads/game.iso:/data/input/game.iso:ro`

#### Scenario: Directory Input Volume Mount

- **WHEN** input is `/downloads/games/`
- **THEN** it is mounted as `-v /downloads/games:/data/input:ro`

#### Scenario: Staging Directory for Directory Output

- **WHEN** the user specifies `--output /tmp/extracted`
- **THEN** a temporary staging directory is mounted into the container, and after the container exits, its contents are moved to `/tmp/extracted/`
