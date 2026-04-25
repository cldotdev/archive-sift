## Context

The tool processes archives that may be intentionally malicious. The existing design relies almost entirely on Docker-level isolation (no network, read-only rootfs, dropped Linux capabilities, a non-root user, and cgroup limits). Isolation is necessary but not sufficient: it prevents an escaped payload from harming the host, but does not prevent the tool itself from producing incorrect output, destroying user data outside the container, or being delayed by a crafted archive. This change closes those gaps without rewriting the core extraction flow.

Separately, the name `vt-repack` and image `ghcr.io/cldotdev/vt-repack` pin the project to VirusTotal as a single destination. The flow (filter by pattern, strip execute bits, hash, manifest) is not VT-specific. Renaming unlocks generic malware triage workflows without behavior changes.

## Goals and Non-Goals

**Goals.**

- Eliminate the destructive handling of `--output` on empty or failed runs.
- Make the extraction path set deterministic and safe against adversarial filenames.
- Put hard ceilings on wall-clock time, file count, and uncompressed bytes.
- Verify the base image by digest.
- Add a second layer of syscall filtering via seccomp.
- Warn users that the output is live malware.
- Decouple the project identity from VirusTotal.

**Non-Goals.**

- Magic-byte or content-type-based filtering (still extension-based).
- Recursive extraction of nested archives.
- A generic sandbox runtime swap (gVisor or Kata), called out as future work and not included here.
- Signed manifests or supply chain attestation beyond base image digest.
- Rate limits, retries, or network-side protections (container has no network).
- Backward compatibility shims for the old `vt-repack` or `repack` names.

## Decisions

### Output Materialization Strategy

The wrapper no longer pre-creates `$OUTPUT` before running the container, and never calls `rm -rf` on `$OUTPUT`. The flow becomes:

1. Resolve `$OUTPUT` to an absolute path. Verify that its parent directory exists and is writable; do not create `$OUTPUT` itself.
2. Allocate a host-side staging directory under `mktemp -d`.
3. Mount the staging directory into the container as `/data/output` (read-write).
4. Run the container. Container writes into `/data/output` only when it has something to write.
5. After the container exits successfully:
   - ZIP mode: if `$STAGING/<name>.zip` exists, `mv` it to `$OUTPUT` (and the sibling manifest). Otherwise print "no output" and exit 0, **without touching `$OUTPUT`**.
   - Directory mode: if the staging directory has any non-hidden content, remove symlinks from staging, clear any pre-existing content in `$OUTPUT` (to prevent stale-file contamination), `mkdir -p "$OUTPUT"` (fails only if path exists as a non-directory), then `cp -rL` contents in (dereferencing any surviving symlinks). Otherwise print "no output" and exit 0, **without touching `$OUTPUT`**.
6. Staging directory is removed on EXIT trap.

**Alternative considered.** Have the container write directly to a bind-mounted `$OUTPUT`. Rejected: still requires the host to create the directory up front, and an adversarial path traversal out of the container tmpfs would write directly into user space.

**Alternative considered.** Pre-check whether `$OUTPUT` exists and refuse to run. Rejected: legitimate users re-run the tool expecting to overwrite previous output. The chosen design overwrites only when the new run actually produces something.

### Archive Entry Path Validation

After `7z l -slt` produces the entry list, each entry's `Path` is validated before being added to the extract list. An entry is rejected if any of the following hold:

- `Path` contains any byte in `0x00..=0x1F` or `0x7F`.
- `Path` contains a backslash (`\`), preventing Windows-style path traversal in downstream analysis environments.
- `Path` is empty.
- `Path`, when split on `/`, contains any `..` segment.
- `Path` starts with `/`.
- The length of `Path` exceeds 4096.
- `Size` field is non-numeric (entry treated as malformed).

Rejected entries are counted and reported: `[!] Rejected N unsafe entries (see log above)`. Per-entry rejection reasons are logged to stderr for forensic review. Rejection does not fail the archive; it just reduces the set of extracted paths.

**Alternative considered.** Normalize paths (e.g., strip `..`) rather than reject. Rejected: normalization is a common source of path traversal bypasses (`..%2F`, double-encoding, mixed separators). Rejection is easier to audit.

**Alternative considered.** Perform validation inside 7z via strict flags. Rejected: 7z flags are inconsistent across versions and format backends; a single validator in shell is easier to audit and covers all formats uniformly.

### Parsing 7z Listing

The current parsing is line-based text. Switch to reading the `-slt` output into records split on the empty-line delimiter that 7z uses between entries; extract `Path = ...`, `Size = ...`, `Attributes = ...` per record. If a record's `Path` value contains embedded newlines, the record is malformed as emitted by 7z, so reject the entry with a "malformed listing" reason.

**Alternative considered.** Switch to a different lister (python-libarchive, unar). Rejected: adds a heavy dependency for a marginal parsing benefit. Most hostile filenames are caught by the validator above; the residual edge cases are rare enough to log and reject.

### Resource Caps

Three caps, all computed from the pre-extraction listing:

| Cap | Env var | Default | Trigger |
|---|---|---|---|
| File count | `ARCHIVE_SIFT_MAX_FILES` | 10000 | Count of entries matching the pattern |
| Per-file bytes | `ARCHIVE_SIFT_MAX_FILE_BYTES` | `1073741824` (1 GiB) | Largest `Size =` field among matches |
| Total bytes | `ARCHIVE_SIFT_MAX_TOTAL_BYTES` | `4294967296` (4 GiB) | Sum of `Size =` fields among matches |

If any cap is exceeded, the archive is skipped with a clear error message. The wall-clock cap is enforced at the shell level:

| Cap | Env var | Default |
|---|---|---|
| Wall-clock per `7z x` | `ARCHIVE_SIFT_TIMEOUT` | `1800` (seconds) |

Implemented with `timeout -k 30 "$ARCHIVE_SIFT_TIMEOUT" 7z x ...`. The kill-after interval gives the process 30 s to clean up before `SIGKILL`.

**Alternative considered.** Enforce total bytes via tmpfs size. Already in place at 2 GiB, but 2 GiB is small for modern installer-heavy archives. The explicit total cap gives the user a higher ceiling they can opt into via an environment variable, independent of tmpfs.

### Base Image Digest Pinning

`Dockerfile` uses:

```dockerfile
FROM alpine:3.21@sha256:48b0309ca019d89d40f670aa1bc06e426dc0931948452e8491e3d65087abc07d
```

The digest was resolved from Docker Hub on 2026-04-25 via `docker buildx imagetools inspect alpine:3.21`. Digest updates become explicit PRs. `apk` package versions remain pinned as today.

**Alternative considered.** Also pin `ghcr.io/cldotdev/...` by digest. N/A after rename; the project image is built locally and referenced by tag. Pinning the digest of the local tag is pointless because the local daemon produces it fresh each build.

### Image Tag and Build Flow

New image tag: `local/archive-sift:latest`. The `local/` prefix signals "not a registry path" and discourages any future push to a registry without an explicit decision. `bin/archive-sift` builds the image on first run if it is absent. The wrapper does not pull from any registry.

### Seccomp Profile

Ship `docker/seccomp.json`, a copy of Docker's default seccomp profile minus syscalls the container never needs:

- `ptrace`: no debugging inside the container.
- `bpf`, `perf_event_open`: no tracing.
- `keyctl`, `add_key`, `request_key`: no keyring.
- `userfaultfd`: not used by 7z/zip/coreutils/bash.
- `mount`, `umount2`, `pivot_root`, `chroot`: container is read-only; no nested mounts.
- `unshare`, `setns`: no namespacing.
- `clone` with `CLONE_NEWUSER`, `CLONE_NEWNS`, `CLONE_NEWNET`, and similar flags: only ordinary thread creation is allowed.

**Alternative considered.** Use gVisor (`runsc`) as the runtime. Rejected for this change: requires the host operator to install and configure a non-default Docker runtime. Seccomp requires no user-side configuration. gVisor is called out as future work.

### README Live-Malware Warning

A prominent warning block is added immediately after the introduction:

> **The extracted output is live malware.** Files in the output ZIP or directory may be actual malicious executables, scripts, or installers. Do not open, execute, or double-click anything in the output on a normal workstation. Transfer the output to an analysis environment (VM snapshot, isolated host, malware sandbox) before inspecting it.

The warning is placed before the usage section so it cannot be missed by a user skimming the README.

### Rename Mechanics

- Directories and file moves use `git mv` to preserve history.
- No shims: `bin/repack` is removed, not symlinked to `bin/archive-sift`.
- No registry migration: the old `ghcr.io/cldotdev/vt-repack:*` tags are untouched by this change. If the repository is ever pushed to a registry under the new name, that happens in a separate change.
- OpenSpec capability IDs (`archive-extraction`, `cli-wrapper`) are kept. Only Purpose text and requirement bodies change.

## Risks and Trade-Offs

- **Rejecting archive entries may hide real malware.** If a genuine archive happens to carry a suspicious file under a pathological name (e.g., a real malware family that embeds NUL bytes in its archive entry), the validator will skip it. Mitigation: rejected entries are logged with their reason, so an analyst can rerun with raw 7z for forensic review. This is acceptable because the tool is a pre-filter, not an authoritative triage system.
- **Resource caps may reject legitimate large archives.** A 200-DLL installer is not unusual; the default 4 GiB total cap absorbs that, but an unusually large game asset bundle misclassified as "suspicious" could trip the per-file limit. Mitigation: caps are tunable via environment variables.
- **Seccomp profile may break 7z on exotic archive formats.** Some formats (e.g., SquashFS-in-7z, delta compression) may use syscalls we did not anticipate. Mitigation: the profile ships as a separate file; users can override with `ARCHIVE_SIFT_SECCOMP_PATH=/path/to/other.json` or `=unconfined` to opt out.
- **Rename breaks anyone with scripts calling `bin/repack`.** The repository is pre-1.0, so this is accepted. The old binary and image name are removed cleanly without a deprecation window.
- **Base image digest pinning requires manual updates.** A Dependabot-equivalent job can be added later; not in scope.
- **Path validator differs subtly from 7z's own normalization.** An entry 7z considers safe may still be rejected by the validator. That is intentional: we want stricter validation than 7z provides.
