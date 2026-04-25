#!/usr/bin/env bats

setup() {
  TEST_TMPDIR="$(mktemp -d)"
  MOCK_BIN="$TEST_TMPDIR/bin"
  mkdir -p "$MOCK_BIN"

  # Mock docker: record staging mount path, optionally produce output
  cat > "$MOCK_BIN/docker" <<'STUB'
#!/usr/bin/env bash
case "$1" in
  image) exit 0 ;;
  build) exit 0 ;;
  run)
    for arg in "$@"; do
      case "$arg" in
        *:/data/output)
          staging="${arg%%:*}"
          echo "$staging" > "${BATS_TEST_TMPDIR:-/tmp}/staging_path"
          if [[ -n "${MOCK_PRODUCE_OUTPUT:-}" ]]; then
            echo "fake" > "$staging/test.exe"
            printf 'abc123\t5\tapplication/x-dosexec\ttest.exe\n' > "$staging/manifest.txt"
          fi
          ;;
      esac
    done
    ;;
esac
STUB
  chmod +x "$MOCK_BIN/docker"

  export PATH="$MOCK_BIN:$PATH"
  export BATS_TEST_TMPDIR="$TEST_TMPDIR"

  PROJECT_DIR="$(cd "$(dirname "$BATS_TEST_FILENAME")/.." && pwd)"
  SIFT="$PROJECT_DIR/bin/archive-sift"

  # Create a fake input archive
  FAKE_INPUT="$TEST_TMPDIR/fake.iso"
  touch "$FAKE_INPUT"
}

teardown() {
  rm -rf "$TEST_TMPDIR"
}

@test "directory-mode staging is created under the output parent" {
  output_parent="$TEST_TMPDIR/dest"
  mkdir -p "$output_parent"
  output_dir="$output_parent/extracted"

  MOCK_PRODUCE_OUTPUT=1 run "$SIFT" --input "$FAKE_INPUT" --output "$output_dir"
  [ "$status" -eq 0 ]

  staging_path="$(cat "$TEST_TMPDIR/staging_path")"
  [[ "$staging_path" == "$output_parent/"* ]]
  [[ "$staging_path" == *".archive-sift-staging."* ]]
}

@test "directory-mode staging parent matches output parent" {
  output_parent="$TEST_TMPDIR/dest"
  mkdir -p "$output_parent"
  output_dir="$output_parent/extracted"

  MOCK_PRODUCE_OUTPUT=1 run "$SIFT" --input "$FAKE_INPUT" --output "$output_dir"
  [ "$status" -eq 0 ]

  staging_path="$(cat "$TEST_TMPDIR/staging_path")"
  staging_parent="$(dirname "$staging_path")"
  [ "$staging_parent" = "$output_parent" ]
}

@test "zip-mode staging uses system temp" {
  output_parent="$TEST_TMPDIR/dest"
  mkdir -p "$output_parent"
  output_zip="$output_parent/out.zip"

  run "$SIFT" --input "$FAKE_INPUT" --output "$output_zip"
  [ "$status" -eq 0 ]

  staging_path="$(cat "$TEST_TMPDIR/staging_path")"
  [[ "$staging_path" != "$output_parent/"* ]]
}

@test "empty run does not create the output directory" {
  output_dir="$TEST_TMPDIR/dest/extracted"

  run "$SIFT" --input "$FAKE_INPUT" --output "$output_dir"
  [ "$status" -eq 0 ]
  [ ! -d "$output_dir" ]
}

@test "pre-existing output directory is cleared on successful extraction" {
  output_dir="$TEST_TMPDIR/dest/extracted"
  mkdir -p "$output_dir"
  echo "old" > "$output_dir/old-file.txt"

  MOCK_PRODUCE_OUTPUT=1 run "$SIFT" --input "$FAKE_INPUT" --output "$output_dir"
  [ "$status" -eq 0 ]
  [ -f "$output_dir/test.exe" ]
  [ ! -f "$output_dir/old-file.txt" ]
}

@test "non-directory output conflict is rejected" {
  output_path="$TEST_TMPDIR/dest/extracted"
  mkdir -p "$(dirname "$output_path")"
  echo "I am a file" > "$output_path"

  MOCK_PRODUCE_OUTPUT=1 run "$SIFT" --input "$FAKE_INPUT" --output "$output_path"
  [ "$status" -ne 0 ]
  [[ "$output" == *"not a directory"* ]]
}

@test "staging directory is cleaned up after success" {
  output_parent="$TEST_TMPDIR/dest"
  mkdir -p "$output_parent"
  output_dir="$output_parent/extracted"

  MOCK_PRODUCE_OUTPUT=1 run "$SIFT" --input "$FAKE_INPUT" --output "$output_dir"
  [ "$status" -eq 0 ]

  leftover="$(find "$output_parent" -maxdepth 1 -name '.archive-sift-staging.*' -print)"
  [ -z "$leftover" ]
}
