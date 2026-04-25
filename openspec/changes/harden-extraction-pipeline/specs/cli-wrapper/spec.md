## MODIFIED Requirements

### Requirement: Mount Volumes with Correct Permissions

The CLI SHALL mount the input path as read-only. The output SHALL use a dedicated temporary staging directory mounted into the container, not the user's output directory. The staging directory SHALL be restricted to owner-only access (`chmod 700`) immediately after creation. The container SHALL run as the host user's UID and GID via `--user "$(id -u):$(id -g)"` so that the bind-mounted staging directory is writable regardless of the host user's identity. After the container exits, the result is moved from staging to the final output path. When the input is a single file, it SHALL be mounted at `/data/input/<filename>`. When the input is a directory, it SHALL be mounted at `/data/input`.

#### Scenario: File Input Volume Mount

- **WHEN** input is `/downloads/game.iso`
- **THEN** it is mounted as `-v /downloads/game.iso:/data/input/game.iso:ro`

#### Scenario: Directory Input Volume Mount

- **WHEN** input is `/downloads/games/`
- **THEN** it is mounted as `-v /downloads/games:/data/input:ro`

#### Scenario: Host UID Is Not 1000

- **WHEN** the host user's UID is 501 (e.g., macOS default)
- **THEN** the container runs with `--user 501:<host-gid>` and can write to the staging directory without permission errors

#### Scenario: Host UID Is 1000

- **WHEN** the host user's UID is 1000
- **THEN** the container runs with `--user 1000:<host-gid>` and behaves identically to before
