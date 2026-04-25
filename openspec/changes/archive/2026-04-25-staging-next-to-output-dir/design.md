## Context

The host wrapper currently creates a staging directory with `mktemp -d` and does not control where that temporary directory lands. On many systems this means `/tmp`, which can be much smaller than the filesystem that holds the requested output directory. Directory-mode runs can therefore fail with `ENOSPC` even when the destination volume has ample space.

The requested change is directory-mode specific. ZIP mode already materializes a single artifact and should keep its current behavior unchanged.

## Goals / Non-Goals

**Goals:**

- Create directory-mode staging on the same filesystem as the requested output directory.
- Keep the staging area hidden from the final output path until materialization succeeds.
- Preserve current cleanup semantics for success, empty runs, and failures.
- Leave ZIP mode behavior unchanged.

**Non-Goals:**

- No changes to archive parsing, extraction, manifests, or Docker security flags.
- No new CLI flags or environment variables.
- No attempt to redesign directory materialization into a new output format or streaming pipeline.

## Decisions

### 1. Create Directory-Mode Staging Under the Output Parent

For directory output, the wrapper will derive a staging parent from `dirname "$OUTPUT"` and create a hidden temporary directory there with `mktemp -d`. The staging directory will remain a sibling of the final output path rather than living under the host default temp directory.

**Why this choice:** It keeps staging on the same filesystem as the destination, which is the actual requirement behind the request. It also keeps the temporary directory hidden and easy to clean up with the existing trap-based lifecycle.

**Alternatives considered:**

- Use `TMPDIR` and let `mktemp` resolve the location implicitly. Rejected because it depends on inherited environment state and makes the placement less explicit.
- Place staging inside the final output directory itself. Rejected because it risks polluting the user-visible output tree with temp files and complicates empty-run semantics.

### 2. Keep ZIP Mode Unchanged

ZIP output will continue to use the existing staging flow.

**Why this choice:** The problem statement is specific to directory output on small `/tmp` mounts. Expanding the change to ZIP mode would create unnecessary surface area without solving an observed issue.

**Alternatives considered:**

- Apply the same parent-directory staging rule to ZIP mode. Rejected because it is not needed for the requested fix and would couple ZIP behavior to destination layout unnecessarily.

### 3. Preserve Copy-Based Directory Materialization

After the container exits successfully, the wrapper will continue to clear any existing destination directory contents and copy the staged tree into the final output path.

**Why this choice:** It preserves the current overwrite contract, keeps the final output path as the only user-visible destination, and avoids introducing a new rename-based flow with different edge cases for pre-existing directories.

**Alternatives considered:**

- Rename or move the staging tree into place. Rejected because directory-mode output may need to overwrite an existing directory while preserving the current empty-run behavior, and a rename-only flow complicates that contract.
- Move files individually out of staging to reduce peak space. Rejected because it increases implementation complexity without changing the user-visible outcome.

## Risks / Trade-offs

- The destination filesystem still needs enough free space for both the staged tree and the final copied tree during materialization. The new staging location removes `/tmp` as the bottleneck, but it does not eliminate the inherent copy-time space requirement.
- A hidden sibling staging directory can still be left behind by abrupt process termination such as `SIGKILL`. Existing trap-based cleanup handles normal exits, but not hard kills.
- If the output parent is unwritable or quota-limited, staging will fail earlier and more explicitly. This is desirable, but it changes where the first failure is observed.

## Migration Plan

1. Update `bin/archive-sift` so directory-mode staging is created under the output parent directory.
2. Keep ZIP mode staging logic unchanged.
3. Verify that empty runs still do not touch the final output path.
4. Add or update tests to assert the new staging location and preserve the existing overwrite and cleanup behavior.
5. Roll back by restoring the current temp-directory staging path if the new placement exposes an environment-specific regression.

## Open Questions

- Should ZIP mode eventually adopt the same parent-directory staging rule for consistency, or should it remain on the existing temp-directory flow permanently?
