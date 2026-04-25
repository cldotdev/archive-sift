## MODIFIED Requirements

### Requirement: Mount Volumes with Correct Permissions

The CLI SHALL mount the input path as read-only. The output SHALL use a dedicated temporary staging directory. In directory output mode, the staging directory SHALL be created under the same parent directory as the requested `--output` path. The staging directory SHALL be restricted to owner-only access (`chmod 700`) immediately after creation. After the container exits, the result is copied from staging to the final output path. When the input is a single file, it SHALL be mounted at `/data/input/<filename>`. When the input is a directory, it SHALL be mounted at `/data/input`.

#### Scenario: File Input Volume Mount

- **WHEN** input is `/downloads/game.iso`
- **THEN** it is mounted as `-v /downloads/game.iso:/data/input/game.iso:ro`

#### Scenario: Directory Input Volume Mount

- **WHEN** input is `/downloads/games/`
- **THEN** it is mounted as `-v /downloads/games:/data/input:ro`

#### Scenario: Directory Output Staging Uses the Output Parent Directory

- **WHEN** the user runs `bin/archive-sift --input game.iso --output /share/ZFS2_DATA/extracted`
- **THEN** the CLI creates the directory-mode staging area under `/share/ZFS2_DATA/` instead of the host default temp location
- **AND THEN** the staging directory remains hidden from the final `/share/ZFS2_DATA/extracted` output path until materialization succeeds
