## 1. Default Regex (scripts/sift.sh)

- [x] 1.1 Replace the trailing-anchor in `DEFAULT_PATTERN` with `\.(exe|dll|sys|scr|com|drv|ocx|cpl|msi|msix|bat|cmd|ps1|vbs|vbe|wsf|hta|lnk|inf|reg|jar)(;1)?(\.|$)` so double-extension paths match
- [x] 1.2 Verify the pattern still matches single-extension and ISO9660 `;1` cases via shell-level regex tests

## 2. Path Validation Hardening (scripts/sift.sh)

- [x] 2.1 In `validate_entry`, declare an array of disguise-character literals using bash 5 `$'\uNNNN'` escapes for U+202A..U+202E, U+2066..U+2069, U+200B..U+200D, and U+FEFF
- [x] 2.2 Add a substring loop that rejects any path containing a disguise character with reason "contains invisible Unicode character"
- [x] 2.3 Add a check for the last byte of the full path being 0x20 or 0x09; reject with reason "ends with whitespace"
- [x] 2.4 In the existing per-segment loop, also reject any segment ending in 0x20 or 0x09 with reason "segment ends with whitespace"

## 3. Nested Archive Recursion (scripts/sift.sh)

- [x] 3.1 Read `ARCHIVE_SIFT_MAX_NEST_DEPTH` environment variable (default `3`) at the top of the script alongside the other resource-limit environment variables
- [x] 3.2 Refactor `extract_archive` to take an explicit `depth` argument (default `0` for the entry point); guard recursion against `depth >= MAX_NEST_DEPTH`
- [x] 3.3 During listing parse, classify entries as `match` (suspicious) or `nested` (matches archive-extension list) or `skip`; collect both lists separately
- [x] 3.4 Extract both matching and nested entries to the staging area in the same `7z x -i@<listfile>` invocation
- [x] 3.5 After extraction, iterate nested archive paths and recursively call `extract_archive` with `dest_prefix=<current dest_prefix>/<nested rel path>` and `depth+1`
- [x] 3.6 After the recursive call returns, remove the nested archive file from the staging area unless its name independently matches the suspicious pattern
- [x] 3.7 When `depth >= MAX_NEST_DEPTH`, log the inner archive as skipped and do not recurse

## 4. Cumulative Resource Caps (scripts/sift.sh)

- [x] 4.1 Promote `MAX_FILES`/`MAX_FILE_BYTES`/`MAX_TOTAL_BYTES` accounting from per-call to cumulative across one top-level archive
- [x] 4.2 Reset cumulative counters at the start of each top-level (depth `0`) `extract_archive` call
- [x] 4.3 Update cap-check error messages to report the cumulative observed value when a cap is exceeded mid-recursion

## 5. Manifest libmagic Column (scripts/sift.sh)

- [x] 5.1 Update `generate_manifest` to invoke `file --brief --mime-type "$f"` for each extracted file
- [x] 5.2 Emit lines as `<sha256>\t<size>\t<mime-type>\t<rel>` (MIME type before path)
- [x] 5.3 Confirm sort order remains by relative path (last column)

## 6. Container Image (Dockerfile)

- [x] 6.1 Add `file=<pinned-version>` to the `apk add` line; confirm the pinned version is available on Alpine 3.21 via `apk search file`
- [x] 6.2 Verify `file --brief --mime-type` is on `PATH` for the `scanner` user

## 7. Host Wrapper (bin/archive-sift)

- [x] 7.1 Forward `ARCHIVE_SIFT_MAX_NEST_DEPTH` via `-e` flag using the same pattern as the existing resource-limit environment variables
- [x] 7.2 Confirm bash 3.2 syntax compatibility (no `;;&`, no `${var,,}`, no `mapfile`)

## 8. Documentation (README.md)

- [x] 8.1 Document the broader regex semantics (double-extension matching) in the "What Gets Extracted" section
- [x] 8.2 Add `ARCHIVE_SIFT_MAX_NEST_DEPTH` to the resource-limits table with default and description
- [x] 8.3 Document the manifest's new four-column format and explain the value of the `detected_type` column for the analyst
- [x] 8.4 Add a short "Nested Archives" subsection under "How It Works" describing the recursion behavior and depth bound

## 9. Verification

- [x] 9.1 Construct a fixture archive containing `setup.exe`, `setup.exe.txt`, a file named with a U+202E code point, a file named `setup.exe ` (trailing space), and a `Crack.rar` containing `keygen.exe`; run the tool and confirm: both `setup.exe` and `setup.exe.txt` are extracted, the U+202E file and trailing-space file are rejected with logged reasons, `keygen.exe` is extracted under `Crack.rar/keygen.exe`, and the manifest shows correct MIME types
- [x] 9.2 Construct a fixture archive that nests four archives deep (`a.zip > b.zip > c.zip > d.zip > inner.exe`) and confirm with default `MAX_NEST_DEPTH=3` that `inner.exe` is not extracted and the third-level archive is logged as depth-skipped
- [x] 9.3 Construct a fixture where cumulative file count or total byte size exceeds the cap only after recursion; confirm the top-level archive is rejected with the cumulative value reported
- [x] 9.4 Run existing test suite (if any) and confirm no regressions in single-extension matching, ISO9660 `;1` handling, or directory-input batch mode
