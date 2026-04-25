## Why

`bin/archive-sift` uses Bash 4.0+ syntax and GNU coreutils commands that are unavailable on macOS, which ships with Bash 3.2.57 and BSD userland. Users on macOS cannot run the host script without installing Homebrew replacements.

## What Changes

- Replace `;;&` case fall-through with a separate validation check before the case dispatch
- Replace `${OUTPUT,,}` lowercase expansion with a `case` pattern match
- Replace `realpath` and `realpath -m` with a portable shell function using `cd && pwd`
- Replace `stat -c '%s'` with `wc -c` for file size
- Replace `numfmt --to=iec` with a portable shell function for human-readable byte formatting

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `cli-wrapper`: The host script implementation changes to use only Bash 3.2 syntax and POSIX-compatible utilities, with no changes to external behavior or requirements.

## Impact

- `bin/archive-sift`: All changes are in this file
- No changes to `scripts/sift.sh` (runs inside Docker container with controlled Bash version)
- No changes to Docker configuration, container behavior, or output format
- No new dependencies introduced
