## Purpose

Generate a manifest file listing all extracted suspicious files with their SHA-256 hash, size in bytes, detected MIME type, and relative path.

## Requirements

### Requirement: Generate Manifest File

After extracting suspicious files, the system SHALL generate a `manifest.txt` file containing one line per extracted file. Each line SHALL be tab-separated with four fields in this order: SHA-256 hash, size in bytes, detected MIME type, and relative file path. The detected MIME type SHALL be the output of `file --brief --mime-type` applied to the extracted file. Lines SHALL be sorted by relative path.

#### Scenario: Manifest for Extracted Files

- **WHEN** the system extracts `bin/setup.exe` (1024 bytes, SHA-256 `abc123...`, detected as `application/x-dosexec`) and `lib/core.dll` (2048 bytes, SHA-256 `def456...`, detected as `application/x-dosexec`)
- **THEN** the manifest contains two lines sorted by path, each with the format `<sha256>\t<size>\t<mime-type>\t<path>`

#### Scenario: Extension and Content Mismatch Visible

- **WHEN** the system extracts `readme.exe.txt` whose actual content is plain text
- **THEN** the manifest line for that file shows `text/plain` in the third column, allowing the analyst to spot that the file is not actually a PE despite the `.exe` substring in its name

#### Scenario: No Suspicious Files Found

- **WHEN** no suspicious files are extracted from the input
- **THEN** no manifest file is generated

### Requirement: Manifest Placement for Directory Output

In directory output mode, the manifest SHALL be written to `manifest.txt` inside the output directory.

#### Scenario: Directory Output Manifest Location

- **WHEN** the user specifies `--output /tmp/extracted`
- **THEN** the manifest is written to `/tmp/extracted/manifest.txt`

### Requirement: Manifest Placement for ZIP Output

In ZIP output mode, the manifest SHALL be written as a sibling file next to the ZIP, named `<stem>.manifest.txt` where `<stem>` is the ZIP filename without the `.zip` extension.

#### Scenario: ZIP Output Manifest Location

- **WHEN** the user specifies `--output /tmp/suspicious.zip`
- **THEN** the manifest is written to `/tmp/suspicious.manifest.txt`
