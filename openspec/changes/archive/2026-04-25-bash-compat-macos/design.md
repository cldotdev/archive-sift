## Context

`bin/archive-sift` is the host-side CLI wrapper. It parses arguments, manages Docker lifecycle, and stages output. It currently uses Bash 4.0+ features and GNU-specific utilities, making it incompatible with macOS, which ships with Bash 3.2.57 and BSD utilities.

The container-side script (`scripts/sift.sh`) is unaffected because the Docker image controls its own Bash version.

## Goals and Non-Goals

**Goals:**

- Make `bin/archive-sift` run correctly on macOS with the system-provided Bash 3.2.57
- Replace GNU-specific utility calls with portable alternatives
- Preserve identical external behavior (arguments, output format, exit codes)

**Non-Goals:**

- Modifying `scripts/sift.sh` (container-controlled environment)
- Supporting shells other than Bash (sh, dash, zsh)
- Supporting pre-macOS systems or exotic Unix variants

## Decisions

### Decision: Replace `;;&` with Pre-Case Validation

The current argument parser uses `;;&` (Bash 4.0 fall-through) to validate that `--input`, `--output`, and `--pattern` have a following value, then dispatches to the matching branch. Replace with two separate `case` statements: the first validates that value-requiring flags have a following argument, the second dispatches to the matching branch.

**Alternative considered**: Duplicate the `[[ $# -ge 2 ]]` check in each branch. Rejected because it violates DRY for no benefit.

### Decision: Replace `${var,,}` with Case Pattern Match

The lowercase expansion `${OUTPUT,,}` is used solely to check if the output path ends with `.zip`. Replace with `case "$OUTPUT" in *.[zZ][iI][pP])` which handles case-insensitive matching directly without lowering the entire string.

**Alternative considered**: `echo "$OUTPUT" | tr '[:upper:]' '[:lower:]'`. Rejected because `case` pattern match avoids the subshell and is more idiomatic for this use case.

### Decision: Portable `realpath` Replacement

Implement a `portable_realpath` function using `cd "$(dirname "$path")" && pwd`. For `realpath -m` (resolve nonexistent paths), resolve as much of the path as exists and append the remaining components.

**Alternative considered**: Detect `grealpath` (Homebrew coreutils) and fall back. Rejected because it adds an optional dependency; a pure-shell solution has zero dependencies.

### Decision: Replace `stat -c` with `wc -c`

`stat -c '%s'` (GNU) vs `stat -f '%z'` (BSD) for file size. Use `wc -c < "$file"` which is portable across all platforms.

**Alternative considered**: Platform detection with `case "$(uname -s)"`. Rejected because `wc -c` is simpler and universally available.

### Decision: Replace `numfmt` with Shell Function

Implement a `human_bytes` function that converts bytes to human-readable format (KiB, MiB, GiB) using arithmetic. Bash 3.2 supports `$(( ))` arithmetic which is sufficient for this.

**Alternative considered**: `awk` one-liner. Viable but a shell function keeps the logic self-contained and avoids spawning a process.

## Risks and Trade-Offs

- **Minimal behavioral difference in `wc -c` output**: `wc -c` may include leading whitespace on some platforms; trim with parameter expansion.
- **Portable `realpath` edge cases with symlinks**: The function resolves the directory component via `cd && pwd -P`, which follows symlinks. This matches the behavior of `realpath` for our use case (we need canonical paths for Docker volume mounts).
- **`human_bytes` precision**: Integer-only arithmetic means sizes are truncated rather than rounded. Acceptable for a display-only value.
