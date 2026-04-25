## Context

`scripts/sift.sh` filters archive entries by name only. The default regex `\.(exe|dll|...|jar)(;1)?$` is anchored to the end of the path, so a double-extension trick like `Setup.exe.txt` is never matched. The path validator (`validate_entry`) rejects bytes 0x00..=0x1F and 0x7F, but does not reject Unicode bidirectional override characters (U+202A..U+202E, U+2066..U+2069), zero-width characters (U+200B, ZWNBSP/BOM), or names ending in whitespace, all of which are common spoofing patterns.

The tool processes only the top-level archive and never recurses into nested archives. A pirated game ISO often packs the crack inside a separate `Crack.rar` inside the ISO; under the current design that crack is silently ignored unless the analyst manually re-runs the tool against the inner archive.

The manifest has three columns (`<sha256>\t<size>\t<path>`), giving the analyst no way to spot a `.dll` whose actual content is not a PE.

## Goals and Non-Goals

**Goals:**

- Extend extension matching to catch double-extension disguise without abandoning the existing list-based regex.
- Reject Unicode-disguise tricks (bidi controls, zero-width characters, trailing whitespace) at path validation time.
- Recurse into nested archives up to a bounded depth, sharing existing resource caps so an attacker cannot bypass them by nesting.
- Add a libmagic-derived `detected_type` column to the manifest so the analyst can see extension/content mismatches.

**Non-Goals:**

- Content-based scanning of every archive entry (deep scan). Only entries whose names match the suspicious or archive-extension lists are extracted.
- ClamAV or other signature-based AV integration.
- Recursion based on magic bytes. Recursion is gated on file-name extension only.
- Streaming extraction without disk staging.
- New CLI flags. All knobs are environment variables.

## Decisions

### Any-Position Regex via Dot or End Anchor

Replace the trailing-anchor pattern with `\.(exe|dll|...|jar)(;1)?(\.|$)`. The trailing alternation `(\.|$)` requires that a recognized suspicious extension be followed either by a literal `.` (start of another extension, i.e., a double extension) or by end-of-path (current behavior). The `(;1)?` group keeps ISO9660 version-suffix support.

Test cases:

| Path | Old regex | New regex |
|---|---|---|
| `setup.exe` | match | match |
| `setup.exe;1` | match | match |
| `setup.exe.txt` | miss | match |
| `setup.txt.exe` | match | match |
| `myexe.txt` | miss | miss (no leading `.`) |
| `setup.exemy.txt` | miss | miss (`.exe` not followed by `.` or `$`) |

**Alternative considered**: a second regex run only against double-extension patterns, OR-combined with the existing match. Rejected as more code and more configuration surface for the same effect.

### Reject Unicode Disguise in `validate_entry`

Three new checks are appended after the existing 0x00..=0x1F and 0x7F filter:

1. Reject any byte sequence representing one of: U+202A LRE, U+202B RLE, U+202C PDF, U+202D LRO, U+202E RLO, U+2066 LRI, U+2067 RLI, U+2068 FSI, U+2069 PDI, U+200B ZWSP, U+200C ZWNJ, U+200D ZWJ, U+FEFF ZWNBSP/BOM.
2. Reject any path whose last byte is 0x20 (ASCII space) or 0x09 (tab) before the implicit end. This catches a path like `Setup.exe<space>` whose Windows Explorer rendering is identical to `Setup.exe` but which would slip past a literal `\.exe$` match.
3. Reject any path whose individual segment (between `/` separators) ends in a 0x20 or 0x09 byte. This catches `dir /payload.exe` style paths where the directory component is the disguise.

The check uses `[[ "$path" == *"$c"* ]]` substring tests against an array of literal UTF-8 byte sequences for the disguise code points. The container's bash is 5.2.37 (Alpine).

**Alternative considered**: regex with character class `[[:cntrl:]]` extended via locale. Rejected because `[[:cntrl:]]` does not include U+200B etc., and locale-dependent classes are fragile across environments.

### Recursion via Depth-Counted Re-Entry

`extract_archive` gains a `depth` parameter (default `0`). During listing, entries are classified into `match_paths` (suspicious) and `nested_paths` (archive extensions); an entry can appear in both (e.g., `.jar`). Both lists are deduplicated into a single `extract_paths` list via an associative array and extracted in one `7z x` invocation. After extraction, nested archive paths are iterated:

1. If `depth + 1 >= MAX_NEST_DEPTH`, the inner archive is logged as skipped.
2. Otherwise, `extract_archive` is called recursively with `dest_prefix=<current dest_prefix>/<inner archive path>` and `depth + 1`. If the recursive call fails (cap exceeded or any extraction error), the failure propagates to the top-level archive.
3. After recursion (or skipping), the inner archive file is removed from the staging area unless its name matches the suspicious-extension pattern.

Staging contents are merged into `$dest` via `cp -a` (not `mv`) because recursive calls may have already populated child directories under `$dest`, and `mv` cannot merge directories.

The archive-extension list is defined once as an `ARCHIVE_EXTS` array at the top of the script. The regex `ARCHIVE_EXT_REGEX` is derived from this array, and the same array is reused for directory-input scanning, ensuring a single source of truth.

**Alternative considered**: stream the inner archive to 7z directly without staging. Rejected because 7z's CLI requires a file path for many formats and tmpfs writes are cheap inside the container.

**Alternative considered**: detect nested archives by libmagic instead of extension. Rejected because game data containers (`.pak`, `.unity3d`, `.bnk`) are sometimes detected by libmagic as compressed formats, and recursing into them is expensive and almost never what the analyst wants.

### Cumulative Resource Caps Across Recursion

`MAX_FILES`, `MAX_FILE_BYTES`, and `MAX_TOTAL_BYTES` are checked against the running cumulative count and total for the entire top-level archive, not per recursion level. The cumulative counters (`CUMULATIVE_FILE_COUNT`, `CUMULATIVE_TOTAL_BYTES`) are global variables reset at `depth == 0`. Cap checks use a tentative-update pattern: new totals are computed before extraction, checked against limits, and committed to the globals only if all checks pass. This ensures counter state remains consistent if a check fails. Exceeding a cap at any recursion level fails the entire top-level archive.

This prevents an attacker from bypassing caps by packing 11 nested archives that each individually fit under `MAX_FILES = 10000`.

**Alternative considered**: per-level caps. Rejected because it weakens the guarantee that the resource caps offer.

### Manifest Gains `detected_type` Column at Position 3

New manifest line format: `<sha256>\t<size>\t<detected_type>\t<path>`. The `detected_type` value comes from `file --brief --mime-type "$f"`, e.g., `application/x-dosexec` for a PE, `text/plain` for an ASCII text file, `application/zip` for a ZIP container.

This is a breaking change to the manifest format. Existing parsers that split on tab and read three fields will see the type in the path slot. Mitigation: there are no known external consumers, and the change is announced in `proposal.md`.

**Alternative considered**: append `detected_type` as the fourth column, leaving `<path>` at position 3. Rejected because grouping all metadata to the left of the path makes the manifest easier to scan visually for extension/content mismatches.

**Alternative considered**: use `file --brief` (descriptive output) instead of `--mime-type`. Rejected because the descriptive output is verbose, locale-sensitive, and contains spaces that confuse tab parsing only when carelessly redirected; the MIME form is short, machine-grade, and unambiguous.

### Bash 3.2 vs Bash 5 Split

The host wrapper `bin/archive-sift` is constrained to bash 3.2 (per `cli-wrapper` spec for macOS compatibility). The new environment variable forwarding uses the same `-e` pattern as existing environment variables; no bash 5 syntax is required there.

The container script `scripts/sift.sh` already runs under Alpine bash 5.2.37 and freely uses bash 5 features. Pattern matching uses bash-native `[[ =~ ]]` with lowercased paths (`${path,,}`) instead of forking `printf | grep` per entry, eliminating process-fork overhead on large archives.

## Risks and Trade-Offs

- **Manifest format break for downstream parsers** → No known external consumers; the change is documented in `proposal.md` and `README.md`. Existing in-repo tests will be updated.
- **Recursion time on hostile input** → Bounded by `ARCHIVE_SIFT_MAX_NEST_DEPTH` (default 3) and the existing 7z `ARCHIVE_SIFT_TIMEOUT` per invocation. Cumulative byte caps still apply.
- **libmagic adds dependency** → `file` is ~1 MB on Alpine and has no network needs. Pinned in Dockerfile alongside other packages.
- **`file` runs once per extracted file** → Negligible overhead; libmagic only reads file headers.
- **Bidi/ZWSP rejection may trip on legitimate filenames** → Extremely rare in practice; legitimate use of these characters in filenames is essentially nonexistent in archive distributions. Rejected entries are logged like other validation failures, so the analyst sees them.
- **Nested archive extracted to staging is malware** → Same risk model as the top-level: staging is tmpfs inside a `--network=none --read-only --cap-drop=ALL` container. Inner archives are deleted from staging after recursion completes.
- **Recursion + per-archive isolation interaction** → The harden-extraction-pipeline change introduces per-archive temporary directories. Recursion happens inside a single top-level call, so the per-archive temporary directory naturally encloses all recursion. The two changes compose cleanly; recursion does not need a separate temporary directory at each level.
