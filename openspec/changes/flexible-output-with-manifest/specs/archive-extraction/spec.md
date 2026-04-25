## MODIFIED Requirements

### Requirement: Repack into a Single ZIP

When the `--output` path ends with `.zip` (case-insensitive), the system SHALL package all extracted suspicious files into a single ZIP archive at the user-specified output path. When the `--output` path does not end with `.zip`, the system SHALL copy all extracted suspicious files into the specified directory, preserving the original directory structure. In both modes, the system SHALL remove execute permissions from all extracted files.

#### Scenario: ZIP Output Mode

- **WHEN** the user specifies `--output suspicious.zip`
- **THEN** the system produces a ZIP archive at `suspicious.zip` containing all extracted files

#### Scenario: Directory Output Mode

- **WHEN** the user specifies `--output /tmp/extracted`
- **THEN** the system creates the directory `/tmp/extracted` and writes all extracted files into it with their original directory structure preserved

#### Scenario: Execute Permissions Removed

- **WHEN** the system writes extracted files to either ZIP or directory output
- **THEN** all files have their execute permission removed
