## Context

The extraction pipeline (`scripts/sift.sh`) parses `7z l -slt` output to identify suspicious files, validates paths, enforces resource caps, and extracts matches. The host wrapper (`bin/archive-sift`) manages Docker lifecycle and staging. A Codex adversarial review found three high-severity security bypasses in the container-side script and one medium-severity portability issue in the host wrapper.

## Goals and Non-Goals

**Goals:**

- Prevent partial files from failed archives from leaking into batch output.
- Prevent directory records from bypassing extension filtering and size caps.
- Prevent integer overflow from defeating resource-limit checks.
- Allow the tool to run under any host UID, not just UID 1000.

**Non-Goals:**

- Rewriting the parser beyond what is needed to fix these issues.
- Adding new features or changing the CLI interface.
- Changing the container's base image or security profile.

## Decisions

### Per-Archive Isolation via Temp Directory

Each `extract_archive` call will extract into a dedicated `mktemp -d` directory. On success (return 0), the contents are moved into `$EXTRACT_DIR/$dest_prefix`. On any failure path, the temporary directory is removed. This replaces the current approach of writing directly into `$EXTRACT_DIR`.

**Alternative considered**: Clean up `$dest` on each failure path. Rejected because the function has multiple return paths (timeout, bulk failure, all-extractions-failed), and forgetting to clean up on any one path reintroduces the bug.

### Directory Record Filtering via `Folder =` Field

The listing parser will track a `current_folder` flag, set when `Folder = +` is encountered in a record. `process_record` will skip records where the folder flag is set. This prevents directory entries (which report `Size = 0` or omit Size) from being treated as 0-byte file matches.

**Alternative considered**: Filter by checking `Size = 0` specifically. Rejected because legitimate 0-byte files exist (e.g., empty `.lnk` files), and the `Folder` field is the semantically correct discriminator.

### Integer Overflow Guard via String-Length Comparison

Before entering `$(( ))` arithmetic, each size value will be checked against the maximum safe Bash integer (`9223372036854775807`, which is 19 digits). The guard rejects values with more than 18 digits, or values with exactly 19 digits that are lexicographically greater than `"9223372036854775807"`. Values that fail this check are treated as malformed records.

**Alternative considered**: Switch to `awk` or `bc` for arbitrary-precision arithmetic. Rejected as over-engineering; the guard only needs to ensure values fit in signed 64-bit, and string comparison achieves this with no new dependencies.

### Host UID Passthrough via `--user`

The `docker run` command will include `--user "$(id -u):$(id -g)"`. This makes the container process run as the host user, so the bind-mounted staging directory is always writable. The Dockerfile's `USER scanner` directive is effectively overridden at runtime.

**Alternative considered**: `chmod 777` on the staging directory. Rejected because it weakens isolation, even though the directory is temporary-directory-scoped and trap-cleaned.

## Risks and Trade-Offs

- [Per-archive temporary directory adds one extra `mv` per archive] → Negligible cost; `mv` within the same filesystem is a rename.
- [`--user` overrides Dockerfile USER] → The container already runs with `--cap-drop=ALL`, `--read-only`, `--no-new-privileges`, and seccomp. The `USER` directive adds no additional protection when `--user` is specified.
- [String comparison for integer bounds is brittle if thresholds change] → The threshold is a fixed constant (max signed 64-bit). It will not change.
