## Why

Two concerns motivate this change.

**Hardening.** Independent reviews surfaced gaps between the tool's stated role (handle untrusted, possibly malicious archives) and its current implementation:

- **Data loss on empty result.** When the container finds no suspicious files, `bin/repack` calls `rm -rf "$OUTPUT"` on the user-specified path. If the user points `--output` at an existing directory, that directory and its contents are destroyed. The failure mode has nothing to do with malware; it is a wrapper bug that can delete unrelated user data.
- **Fragile parsing of adversarial archive entries.** The listing produced by `7z l -slt` is parsed with `awk`/`grep` on a text stream. Entries containing newlines, control characters, `..` segments, absolute paths, or pathologically long names can desynchronize the parser, prevent entries from being extracted, or corrupt the manifest. An attacker who controls archive filenames can exploit this to hide payloads from the filter.
- **No wall-clock, file-count, or size caps.** Memory, PID, and tmpfs caps mitigate runaway resource use, but a crafted archive can still pin the container at maximum resource draw for a long time, or expand to thousands of tiny files that clog downstream tooling.
- **Supply chain.** `FROM alpine:3.21` is a mutable tag. `ghcr.io/cldotdev/vt-repack:latest` is trusted by tag alone, never verified by digest. A tool whose job is to handle malicious input should know exactly which bytes it is running.
- **No defense in depth at the syscall layer.** The container uses Docker's default seccomp profile. If 7-Zip hits a parser CVE, the process still has Docker's full default allowlist available.
- **Users are not warned that the output is live malware.** README's threat model covers the processing stage but never says "do not open the output ZIP on your normal workstation."

**Rename.** The project name `vt-repack` and image `ghcr.io/cldotdev/vt-repack` bake VirusTotal into the tool's identity. The extraction-and-manifest workflow is useful for any malware triage pipeline (Hybrid Analysis, MalwareBazaar, local sandboxes, internal CI). Decoupling the name and image keeps VirusTotal as one example use case rather than the defining one, and makes the project build and run locally rather than pull from a registry.

## What Changes

### Hardening

- **BREAKING (safety fix)**: On an empty result or failure, the wrapper MUST NOT delete or modify any pre-existing path at `--output`. The output path is created only when there is content to write, and the wrapper never calls `rm -rf` on a user-supplied path.
- **BREAKING (safety fix)**: Archive entries whose paths contain NUL, newline, other ASCII control characters (0x01-0x1F, 0x7F), `..` path segments, or leading `/` are rejected before extraction. Entries exceeding 4096 bytes of path are also rejected. Rejected entries are logged and not extracted; they do not appear in the manifest.
- Add wall-clock timeout around `7z` invocations (default 1800 s, configurable via `ARCHIVE_SIFT_TIMEOUT`).
- Add per-archive caps: max file count (default 10000, `ARCHIVE_SIFT_MAX_FILES`), max per-file uncompressed size (default 1 GiB, `ARCHIVE_SIFT_MAX_FILE_BYTES`), max total uncompressed size (default 4 GiB, `ARCHIVE_SIFT_MAX_TOTAL_BYTES`). Computed from `7z l -slt` before extraction; archive is rejected if any cap would be exceeded.
- Pin Dockerfile base image to digest: `FROM alpine:3.21@sha256:48b0309ca019d89d40f670aa1bc06e426dc0931948452e8491e3d65087abc07d`.
- Ship a tight seccomp profile at `docker/seccomp.json` and apply it via `--security-opt seccomp=...`.
- README gains a prominent "output is live malware" warning block near the top of the security section.

### Rename

- **BREAKING**: Project renamed from `vt-repack` to `archive-sift`.
- **BREAKING**: Docker image renamed from `ghcr.io/cldotdev/vt-repack:latest` to `local/archive-sift:latest`. The image is built locally; the wrapper no longer references a registry path. Existing local images under the old tag continue to exist until the user removes them; no migration logic is included.
- **BREAKING**: Host-facing binary renamed `bin/repack` -> `bin/archive-sift`.
- Internal extraction script renamed `scripts/repack.sh` -> `scripts/sift.sh`. Container entry point updated to match.
- README rewritten to drop VirusTotal-specific framing: VT is listed as one example destination alongside other malware analysis services, not the primary motivation.
- OpenSpec capability purpose statements updated to remove VT-specific language.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `archive-extraction`: Adds path validation for archive entries, resource and timeout caps, and robust listing parsing. The purpose statement is decoupled from VirusTotal.
- `cli-wrapper`: Fixes destructive handling of `--output`, renames image and binary, pins image by digest, and adds a seccomp profile. The purpose statement is decoupled from VirusTotal.

## Impact

- `Dockerfile`: base image pinned to digest; `COPY` path updated to `scripts/sift.sh`; `ENTRYPOINT` path updated.
- `bin/archive-sift` (was `bin/repack`): image tag renamed, seccomp mount added, output materialization moved out of destructive path, usage text updated.
- `scripts/sift.sh` (was `scripts/repack.sh`): adds `validate_entry` and `process_record` helpers; rewrites listing parser to be record-based (blank-line delimited); adds inline resource cap enforcement and `timeout` wrapping for both `7z l` and `7z x`; disables symlink extraction via `-snl`.
- `docker/seccomp.json`: new file, allowlist-style profile derived from Docker default minus `ptrace`, `keyctl`, `bpf`, `userfaultfd`, `unshare`, `clone3` with new namespaces, and similar unneeded syscalls.
- `README.md`: rewritten. New top-of-file warning block; examples no longer name VT specifically as the only workflow; image build instructions replace any pull hints.
- `openspec/specs/archive-extraction/spec.md` and `openspec/specs/cli-wrapper/spec.md`: updated on sync/archive.
- `.dockerignore`: unchanged (already allows `scripts/`); confirm that `docker/` is included in the build context.
- No new runtime dependencies. The `timeout` command comes from `coreutils`, which is already installed.
- No data migration. Users with an existing `ghcr.io/cldotdev/vt-repack:latest` local image can ignore or `docker rmi` it.
