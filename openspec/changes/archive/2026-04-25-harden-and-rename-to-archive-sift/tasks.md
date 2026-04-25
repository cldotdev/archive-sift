## 1. Rename Project

- [x] 1.1 `git mv bin/repack bin/archive-sift`
- [x] 1.2 `git mv scripts/repack.sh scripts/sift.sh`
- [x] 1.3 In `Dockerfile`, update `COPY --chmod=0755 scripts/sift.sh /usr/local/bin/archive-sift` and `ENTRYPOINT ["/sbin/tini", "--", "/usr/local/bin/archive-sift"]`.
- [x] 1.4 In `bin/archive-sift`, change `IMAGE_NAME="ghcr.io/cldotdev/vt-repack:latest"` to `IMAGE_NAME="local/archive-sift:latest"`; update all usage/help text referencing the old name.
- [x] 1.5 In `scripts/sift.sh`, update usage/help text and any log prefixes that embed the tool name.
- [x] 1.6 Rewrite `README.md` title, tagline, and examples to use `archive-sift` and `bin/archive-sift`. Drop VT-first framing in the intro; list VT alongside other malware analysis destinations as examples. Remove any references to pulling from `ghcr.io`; document the local build flow.
- [x] 1.7 Update `openspec/specs/archive-extraction/spec.md` and `openspec/specs/cli-wrapper/spec.md` Purpose lines to remove VT-specific language (handled automatically at change-archive time via delta; this task is a reminder to verify the archive step reflects the change).

## 2. Fix Destructive Output Handling

- [x] 2.1 In `bin/archive-sift`, remove the pre-run `mkdir -p "$OUTPUT_DIR"` call that creates the user-specified output directory before the container runs.
- [x] 2.2 In `bin/archive-sift`, remove the `rm -rf "$OUTPUT"` and `rm -f "$OUTPUT" "$MANIFEST_DEST"` calls from the empty-result branches.
- [x] 2.3 In `bin/archive-sift`, when staging has content after the container exits, materialize `$OUTPUT`:
  - ZIP mode: `mv "$STAGING_DIR/$OUTPUT_NAME" "$OUTPUT"` (and sibling manifest).
  - Directory mode: `mkdir -p "$OUTPUT"`, then `cp -a "$STAGING_DIR/." "$OUTPUT/"`. Fail with a clear error if `$OUTPUT` exists as a non-directory.
- [x] 2.4 Add scenario coverage to `specs/cli-wrapper/spec.md` delta for: existing non-empty output directory preserved when no files produced; existing file at `$OUTPUT` path preserved when no files produced.
- [x] 2.5 Manual test: `--output` pointing at an existing non-empty directory, with an archive that has no suspicious files -> directory must be untouched after run.

## 3. Validate Archive Entry Paths

- [x] 3.1 In `scripts/sift.sh`, add `validate_entry <path>` function that returns non-zero on any of: contains 0x00-0x1F or 0x7F; is `.`, `..`, or empty; contains `..` segment after splitting on `/`; starts with `/`; exceeds 4096 bytes.
- [x] 3.2 Rewrite the listing parser to read `7z l -slt` output record-by-record (split on blank lines), extracting `Path`, `Size`, `Attributes` per record. Reject any record whose `Path` fails `validate_entry`.
- [x] 3.3 Log each rejected entry to stderr with its reason (use `printf '%q'` for safe display of control chars). Emit a summary count: `[!] Rejected N unsafe entries`.
- [x] 3.4 Rejected entries must not be passed to `7z x -i@listfile` and must not appear in the manifest.
- [x] 3.5 Fixture test: craft a ZIP with entries named `../evil.exe`, `/etc/cron.d/rogue`, `bad\nname.exe`, and one legitimate `good.exe`; verify only `good.exe` is extracted and three rejections are logged.

## 4. Enforce Resource and Time Caps

- [x] 4.1 In `scripts/sift.sh`, read environment variables with defaults: `ARCHIVE_SIFT_MAX_FILES=10000`, `ARCHIVE_SIFT_MAX_FILE_BYTES=1073741824`, `ARCHIVE_SIFT_MAX_TOTAL_BYTES=4294967296`, `ARCHIVE_SIFT_TIMEOUT=1800`.
- [x] 4.2 After pattern filtering but before extraction, compute: count of matching entries, max of their `Size` values, sum of their `Size` values. Reject the archive with an explicit error if any cap is exceeded.
- [x] 4.3 Wrap each `7z x` call in `timeout -k 30 "$ARCHIVE_SIFT_TIMEOUT"`. Treat timeout as archive failure (non-zero from `extract_archive`).
- [x] 4.4 In `bin/archive-sift`, pass the environment variables into the container via `-e ARCHIVE_SIFT_MAX_FILES` and similar flags when the user has them set on the host.
- [x] 4.5 Document the environment variables in `README.md` under a new "Resource Limits" section.
- [x] 4.6 Fixture test: archive with 1 file of size `MAX_FILE_BYTES + 1` -> rejected with size cap message, exit non-zero per-archive, no partial output.

## 5. Pin Base Image by Digest

- [x] 5.1 Update `Dockerfile` first line to `FROM alpine:3.21@sha256:48b0309ca019d89d40f670aa1bc06e426dc0931948452e8491e3d65087abc07d`.
- [x] 5.2 Verify the digest with `docker buildx imagetools inspect alpine:3.21` at implementation time; if upstream has moved, update the digest and note the new value in the PR.
- [x] 5.3 Add a `# Base image: alpine 3.21 (pinned by digest; update via docker buildx imagetools inspect alpine:3.21)` comment above the `FROM` line.

## 6. Add Seccomp Profile

- [x] 6.1 Create `docker/seccomp.json` by starting from Docker's default seccomp profile and denying: `ptrace`, `bpf`, `perf_event_open`, `keyctl`, `add_key`, `request_key`, `userfaultfd`, `mount`, `umount`, `umount2`, `pivot_root`, `chroot`, `unshare`, `setns`, `clone3`, `name_to_handle_at`, `open_by_handle_at`, `finit_module`, `init_module`, `delete_module`, `kexec_load`, `kexec_file_load`, `io_uring_setup`, `io_uring_enter`, `io_uring_register`.
- [x] 6.2 In `bin/archive-sift`, add `--security-opt "seccomp=${ARCHIVE_SIFT_SECCOMP_PATH:-$SCRIPT_DIR/docker/seccomp.json}"` to the Docker args.
- [x] 6.3 Allow opt-out: if `ARCHIVE_SIFT_SECCOMP_PATH=unconfined`, pass `--security-opt seccomp=unconfined` instead; document the escape hatch in README.
- [x] 6.4 Verify: run the repack flow on a known-good archive; ensure no `Operation not permitted` errors from 7z, zip, or coreutils.
- [x] 6.5 Add `docker/` to `.dockerignore` allowlist if it does not already pass through (currently `.dockerignore` has `!scripts/`; add `!docker/`).

## 7. Documentation

- [x] 7.1 Rewrite `README.md` top-of-file block with the project's new name and a broader tagline ("Extract suspicious files from large archives for malware analysis").
- [x] 7.2 Add a **Safety Warning** block before usage: "The extracted output is live malware." with concrete advice.
- [x] 7.3 Update the **Security Model** section to include the seccomp profile and the new caps.
- [x] 7.4 Add a **Resource Limits** section documenting the four environment variables and their defaults.
- [x] 7.5 Update **How It Works** to mention path validation.
- [x] 7.6 Replace every `bin/repack` in examples with `bin/archive-sift`.
- [x] 7.7 Replace VT-specific sentences with destination-agnostic phrasing; keep one VT example and add one generic "malware analysis sandbox" example.

## 8. Verification

- [x] 8.1 `bash -n bin/archive-sift` and `bash -n scripts/sift.sh` pass.
- [x] 8.2 `shellcheck bin/archive-sift scripts/sift.sh` clean (or all findings explained).
- [x] 8.3 `docker build -t local/archive-sift:latest .` succeeds.
- [x] 8.4 Golden path: build a small test ZIP with a `.exe` and a `.txt`; `bin/archive-sift --input test.zip --output out.zip`; verify manifest has one entry and the .exe is present.
- [x] 8.5 Empty-result path: archive with no matches; verify `$OUTPUT` is untouched when it pre-exists.
- [x] 8.6 Hostile-name path: archive with `../evil.exe` entry; verify it is rejected and logged.
- [x] 8.7 Cap trip: set `ARCHIVE_SIFT_MAX_FILES=1` and run on an archive with 2 matches; verify rejection message and exit code.
- [x] 8.8 Seccomp path: normal run with default profile produces the same output as baseline (pre-change) on the same archive.

## 9. OpenSpec Bookkeeping

- [x] 9.1 Run `openspec validate harden-and-rename-to-archive-sift --strict` before opening the PR.
- [x] 9.2 After merge, run the archive step to move the change into `openspec/changes/archive/` and sync deltas into `openspec/specs/`.
