## ADDED Requirements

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
