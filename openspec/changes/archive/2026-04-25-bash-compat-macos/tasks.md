## 1. Portable Helper Functions

- [x] 1.1 Add `portable_realpath` function that resolves paths using `cd` and `pwd -P`, handling both existing paths and nonexistent targets (for `realpath -m` replacement)
- [x] 1.2 Add `human_bytes` function that converts byte counts to human-readable format using Bash arithmetic

## 2. Bash 4.0+ Syntax Removal

- [x] 2.1 Replace `;;&` fall-through case with a separate `if` check for argument value validation before the `case` dispatch
- [x] 2.2 Replace `${OUTPUT,,}` lowercase expansion with `case "$OUTPUT" in *.[zZ][iI][pP])` pattern match

## 3. GNU Coreutils Replacement

- [x] 3.1 Replace `realpath "$INPUT"` and `realpath -m "$OUTPUT"` calls with `portable_realpath`
- [x] 3.2 Replace `stat -c '%s'` with `wc -c` (trimming leading whitespace)
- [x] 3.3 Replace `numfmt --to=iec --suffix=B` with `human_bytes` function call

## 4. Verification

- [x] 4.1 Run `bash -n bin/archive-sift` to confirm no syntax errors
- [x] 4.2 Grep for remaining Bash 4+ features and GNU-only commands to confirm none remain
