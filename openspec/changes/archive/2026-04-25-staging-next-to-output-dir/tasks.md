## 1. Host Wrapper Staging Placement

- [x] 1.1 Update `bin/archive-sift` so directory-mode output creates its staging directory under the resolved parent directory of `--output` instead of the host default temp location.
- [x] 1.2 Keep ZIP-mode staging behavior unchanged.
- [x] 1.3 Make staging creation fail fast with a clear error when the output parent cannot host a temporary directory.

## 2. Directory Materialization Semantics

- [x] 2.1 Preserve the existing empty-run behavior so a successful no-output run does not touch the user-supplied output path.
- [x] 2.2 Preserve the existing directory-mode overwrite flow, including clearing old destination contents before copying in staged files.
- [x] 2.3 Preserve cleanup of the temporary staging directory on success and on normal failure paths.

## 3. Regression Verification

- [x] 3.1 Add a shell regression check that confirms directory-mode staging is created under the output parent directory and not under `/tmp`.
- [x] 3.2 Add a shell regression check that covers empty runs, pre-existing output directories, and non-directory output conflicts.
- [x] 3.3 Run the relevant end-to-end or syntax checks to verify the wrapper still passes its existing supported scenarios.
