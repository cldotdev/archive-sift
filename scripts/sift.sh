#!/usr/bin/env bash
set -euo pipefail

DEFAULT_PATTERN='\.(exe|dll|sys|scr|com|drv|ocx|cpl|msi|msix|bat|cmd|ps1|vbs|vbe|wsf|hta|lnk|inf|reg|jar)(;1)?(\.|$)'
INPUT=""
OUTPUT=""
PATTERN=""

validate_uint() {
  [[ "$2" =~ ^[0-9]+$ ]] || { echo "Error: $1 must be a non-negative integer, got '$2'" >&2; exit 1; }
}

MAX_FILES="${ARCHIVE_SIFT_MAX_FILES:-10000}"
MAX_FILE_BYTES="${ARCHIVE_SIFT_MAX_FILE_BYTES:-1073741824}"
MAX_TOTAL_BYTES="${ARCHIVE_SIFT_MAX_TOTAL_BYTES:-4294967296}"
SIFT_TIMEOUT="${ARCHIVE_SIFT_TIMEOUT:-1800}"
MAX_NEST_DEPTH="${ARCHIVE_SIFT_MAX_NEST_DEPTH:-3}"

validate_uint ARCHIVE_SIFT_MAX_FILES "$MAX_FILES"
validate_uint ARCHIVE_SIFT_MAX_FILE_BYTES "$MAX_FILE_BYTES"
validate_uint ARCHIVE_SIFT_MAX_TOTAL_BYTES "$MAX_TOTAL_BYTES"
validate_uint ARCHIVE_SIFT_TIMEOUT "$SIFT_TIMEOUT"
validate_uint ARCHIVE_SIFT_MAX_NEST_DEPTH "$MAX_NEST_DEPTH"

ARCHIVE_EXTS=(zip iso 7z rar cab wim tar gz bz2 xz)
ARCHIVE_EXT_REGEX="\\.($(IFS='|'; echo "${ARCHIVE_EXTS[*]}"))$"

usage() {
  cat >&2 <<'USAGE'
Usage: archive-sift --input <path> --output <path> [--pattern <regex>]

Extract suspicious files from archives. If --output ends with .zip,
the tool produces a ZIP archive. Otherwise, it writes files to a directory.
Both modes generate a manifest with SHA-256 hashes.

Options:
  --input    Path to an archive file or directory containing archives
  --output   Path for the output (ZIP file or directory)
  --pattern  Override the default suspicious file extension regex
USAGE
  exit 1
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --input|--output|--pattern)
      [[ $# -ge 2 ]] || { echo "Error: $1 requires a value" >&2; usage; }
      ;;&
    --input)  INPUT="$2";   shift 2 ;;
    --output) OUTPUT="$2";  shift 2 ;;
    --pattern) PATTERN="$2"; shift 2 ;;
    *) echo "Error: unknown argument: $1" >&2; usage ;;
  esac
done

[[ -z "$INPUT" ]]  && { echo "Error: --input is required" >&2; usage; }
[[ -z "$OUTPUT" ]] && { echo "Error: --output is required" >&2; usage; }

EXT_REGEX="${PATTERN:-$DEFAULT_PATTERN}"

if [[ "${OUTPUT,,}" == *.zip ]]; then
  OUTPUT_MODE="zip"
else
  OUTPUT_MODE="dir"
fi

EXTRACT_DIR="/tmp/sift-extract"
rm -rf "$EXTRACT_DIR"
mkdir -p "$EXTRACT_DIR"
trap 'rm -rf "$EXTRACT_DIR"' EXIT

validate_entry() {
  local path="$1"

  if [[ -z "$path" ]]; then
    echo "empty path"
    return 1
  fi

  if [[ "$path" == /* ]]; then
    echo "absolute path"
    return 1
  fi

  if [[ "$path" == *\\* ]]; then
    echo "contains backslash"
    return 1
  fi

  if (( ${#path} > 4096 )); then
    echo "path exceeds 4096 bytes (${#path})"
    return 1
  fi

  local clean="${path//[$'\x01'-$'\x1f'$'\x7f']/}"
  if [[ "$clean" != "$path" ]]; then
    echo "contains control characters"
    return 1
  fi

  local -a disguise_chars=(
    $'‪' $'‫' $'‬' $'‭' $'‮'
    $'⁦' $'⁧' $'⁨' $'⁩'
    $'​' $'‌' $'‍'
    $'﻿'
  )
  local c
  for c in "${disguise_chars[@]}"; do
    if [[ "$path" == *"$c"* ]]; then
      echo "contains invisible Unicode character"
      return 1
    fi
  done

  if [[ "$path" == *$' ' || "$path" == *$'\t' ]]; then
    echo "ends with whitespace"
    return 1
  fi

  IFS='/' read -ra segments <<< "$path"
  local seg
  for seg in "${segments[@]}"; do
    if [[ "$seg" == ".." ]]; then
      echo "contains '..' path segment"
      return 1
    fi
    if [[ "$seg" == *$' ' || "$seg" == *$'\t' ]]; then
      echo "segment ends with whitespace"
      return 1
    fi
  done

  return 0
}

CUMULATIVE_FILE_COUNT=0
CUMULATIVE_TOTAL_BYTES=0

extract_archive() {
  local archive="$1"
  local dest_prefix="$2"
  local depth="${3:-0}"
  local dest="$EXTRACT_DIR/$dest_prefix"

  if (( depth == 0 )); then
    CUMULATIVE_FILE_COUNT=0
    CUMULATIVE_TOTAL_BYTES=0
  fi

  echo "[*] Listing: $archive"

  local listing
  if ! listing=$(timeout -k 30 "$SIFT_TIMEOUT" 7z l -slt -- "$archive" 2>&1); then
    echo "    [!] Failed to list archive contents" >&2
    echo "    $listing" >&2
    return 1
  fi

  local -a match_paths=()
  local -a match_sizes=()
  local -a nested_paths=()
  local -a nested_sizes=()
  local rejected=0
  local current_path=""
  local current_size=""
  local current_folder=0
  local in_files=0
  local malformed=0

  process_record() {
    [[ -n "$current_path" ]] || return 0

    if (( malformed )); then
      rejected=$((rejected + 1))
      printf '    [!] Rejected: %q (malformed listing record)\n' "$current_path" >&2
      return 0
    fi

    local reason
    if ! reason=$(validate_entry "$current_path"); then
      rejected=$((rejected + 1))
      printf '    [!] Rejected: %q (%s)\n' "$current_path" "$reason" >&2
      return 0
    fi

    if (( current_folder )); then
      return 0
    fi

    local lc_path="${current_path,,}"
    if [[ "$lc_path" =~ $EXT_REGEX ]]; then
      match_paths+=("$current_path")
      match_sizes+=("${current_size:-0}")
    fi

    if [[ "$lc_path" =~ $ARCHIVE_EXT_REGEX ]]; then
      nested_paths+=("$current_path")
      nested_sizes+=("${current_size:-0}")
    fi
  }

  while IFS= read -r line; do
    if [[ "$line" == ----------* ]]; then
      in_files=1
      continue
    fi

    (( in_files )) || continue

    if [[ -z "$line" ]]; then
      process_record
      current_path=""
      current_size=""
      current_folder=0
      malformed=0
      continue
    fi

    case "$line" in
      "Path = "*) current_path="${line#Path = }" ;;
      "Size = "*)
        current_size="${line#Size = }"
        if ! [[ "$current_size" =~ ^[0-9]+$ ]]; then
          malformed=1
        elif (( ${#current_size} > 19 )) || \
             { (( ${#current_size} == 19 )) && \
               (( 10#${current_size:0:10} > 9223372036 || \
                  (10#${current_size:0:10} == 9223372036 && 10#${current_size:10} > 854775807) )); }; then
          malformed=1
        fi
        ;;
      "Folder = +"*) current_folder=1 ;;
      *" = "*) ;;
      *)
        if [[ -n "$current_path" ]]; then
          malformed=1
        fi
        ;;
    esac
  done <<< "$listing"

  process_record

  if (( rejected > 0 )); then
    echo "    [!] Rejected $rejected unsafe entries (see log above)"
  fi

  local -A extract_set=()
  local -a extract_paths=()
  local p
  for p in "${match_paths[@]}" "${nested_paths[@]}"; do
    if [[ -z "${extract_set[$p]+x}" ]]; then
      extract_paths+=("$p")
      extract_set[$p]=1
    fi
  done

  if [[ ${#extract_paths[@]} -eq 0 ]]; then
    echo "    No suspicious files found"
    return 0
  fi

  local max_size=0
  local level_total=0
  local size
  for size in "${match_sizes[@]}" "${nested_sizes[@]}"; do
    if (( size > max_size )); then
      max_size=$size
    fi
    level_total=$((level_total + size))
  done

  local new_file_count=$((CUMULATIVE_FILE_COUNT + ${#match_paths[@]}))
  local new_total_bytes=$((CUMULATIVE_TOTAL_BYTES + level_total))

  if (( new_file_count > MAX_FILES )); then
    echo "    [!] File count cap exceeded: $new_file_count files (limit: $MAX_FILES)" >&2
    return 1
  fi

  if (( max_size > MAX_FILE_BYTES )); then
    echo "    [!] Per-file size cap exceeded: $max_size bytes (limit: $MAX_FILE_BYTES)" >&2
    return 1
  fi

  if (( new_total_bytes > MAX_TOTAL_BYTES )); then
    echo "    [!] Total size cap exceeded: $new_total_bytes bytes (limit: $MAX_TOTAL_BYTES)" >&2
    return 1
  fi

  CUMULATIVE_FILE_COUNT=$new_file_count
  CUMULATIVE_TOTAL_BYTES=$new_total_bytes

  if (( ${#match_paths[@]} > 0 )); then
    echo "    Found ${#match_paths[@]} suspicious files"
  fi
  if (( ${#nested_paths[@]} > 0 )); then
    echo "    Found ${#nested_paths[@]} nested archives"
  fi

  local stage
  stage="$(mktemp -d)"

  local listfile
  listfile="$(mktemp)"
  printf '%s\n' "${extract_paths[@]}" > "$listfile"

  local stderr_log
  stderr_log="$(mktemp)"

  local extracted=0
  local bulk_rc=0
  local extract_start=$SECONDS
  timeout -k 30 "$SIFT_TIMEOUT" 7z x -snl -o"$stage" -y -i@"$listfile" -- "$archive" > /dev/null 2>"$stderr_log" || bulk_rc=$?
  if (( bulk_rc == 0 )); then
    extracted=${#extract_paths[@]}
  elif (( bulk_rc == 124 || bulk_rc == 137 )); then
    echo "    [!] Extraction timed out after ${SIFT_TIMEOUT}s" >&2
    rm -f "$listfile" "$stderr_log"
    rm -rf "$stage"
    return 1
  else
    if [[ -s "$stderr_log" ]]; then
      echo "    [!] 7z bulk extraction stderr:" >&2
      head -n 50 "$stderr_log" >&2
    fi
    for p in "${extract_paths[@]}"; do
      local remaining=$(( SIFT_TIMEOUT - (SECONDS - extract_start) ))
      if (( remaining <= 0 )); then
        echo "    [!] Fallback extraction timed out after ${SIFT_TIMEOUT}s" >&2
        rm -f "$listfile" "$stderr_log"
        rm -rf "$stage"
        return 1
      fi
      : > "$stderr_log"
      if timeout -k 30 "$remaining" 7z x -snl -o"$stage" -y -- "$archive" "$p" > /dev/null 2>"$stderr_log"; then
        extracted=$((extracted + 1))
      else
        echo "    Warning: failed to extract: $p" >&2
        if [[ -s "$stderr_log" ]]; then
          echo "    [!] 7z stderr:" >&2
          head -n 50 "$stderr_log" >&2
        fi
      fi
    done
  fi
  rm -f "$listfile" "$stderr_log"
  find "$stage" -type l -delete 2>/dev/null || true

  if [[ $extracted -eq 0 ]]; then
    echo "    [!] All extractions failed" >&2
    rm -rf "$stage"
    return 1
  fi

  for p in "${nested_paths[@]}"; do
    local nested_file="$stage/$p"
    if [[ ! -f "$nested_file" ]]; then
      continue
    fi
    if (( depth + 1 >= MAX_NEST_DEPTH )); then
      echo "    [!] Skipping nested archive (depth limit $MAX_NEST_DEPTH): $p" >&2
    else
      local nested_prefix
      if [[ "$dest_prefix" == "." ]]; then
        nested_prefix="$p"
      else
        nested_prefix="$dest_prefix/$p"
      fi
      if ! extract_archive "$nested_file" "$nested_prefix" "$((depth + 1))"; then
        rm -rf "$stage"
        return 1
      fi
    fi
    if ! [[ "${p,,}" =~ $EXT_REGEX ]]; then
      rm -f "$nested_file"
    fi
  done

  mkdir -p "$dest"
  cp -rL "$stage"/. "$dest"/
  rm -rf "$stage"

  echo "    Extracted $extracted files"
  return 0
}

total_success=0
total_fail=0

if [[ -d "$INPUT" ]]; then
  archives=()
  find_args=()
  for ext in "${ARCHIVE_EXTS[@]}"; do
    [[ ${#find_args[@]} -gt 0 ]] && find_args+=(-o)
    find_args+=(-iname "*.$ext")
  done
  mapfile -t archives < <(
    find "$INPUT" -maxdepth 1 -type f \( "${find_args[@]}" \) | sort
  )

  if [[ ${#archives[@]} -eq 0 ]]; then
    echo "Error: no archive files found in $INPUT" >&2
    exit 1
  fi

  echo "Found ${#archives[@]} archive(s) in directory"
  for archive in "${archives[@]}"; do
    prefix="$(basename "$archive")"
    if extract_archive "$archive" "$prefix"; then
      total_success=$((total_success + 1))
    else
      echo "Error: failed to process: $archive" >&2
      total_fail=$((total_fail + 1))
    fi
  done
elif [[ -f "$INPUT" ]]; then
  if extract_archive "$INPUT" "."; then
    total_success=$((total_success + 1))
  else
    echo "Error: failed to process: $INPUT" >&2
    total_fail=$((total_fail + 1))
  fi
else
  echo "Error: input path does not exist: $INPUT" >&2
  exit 1
fi

if [[ $total_success -eq 0 ]]; then
  echo "Error: no archives were successfully processed" >&2
  exit 1
fi

find "$EXTRACT_DIR" ! -type f ! -type d -delete 2>/dev/null || true

find "$EXTRACT_DIR" -type f -exec chmod -x {} +

file_count=$(find "$EXTRACT_DIR" -type f | wc -l)

if [[ $file_count -eq 0 ]]; then
  echo "No suspicious files found in any archive"
  exit 0
fi

generate_manifest() {
  local base_dir="$1"
  local manifest_path="$2"
  local tmp_manifest
  tmp_manifest="$(mktemp)"

  (cd "$base_dir" && find . -type f -not -name "manifest.txt" -print0 | sort -z | while IFS= read -r -d '' f; do
    rel="${f#./}"
    hash=$(sha256sum "$f" | cut -d ' ' -f 1)
    size=$(stat -c '%s' "$f")
    mime=$(file --brief --mime-type "$f")
    printf '%s\t%s\t%s\t%s\n' "$hash" "$size" "$mime" "$rel"
  done) > "$tmp_manifest"

  mv "$tmp_manifest" "$manifest_path"
}

echo ""

if [[ "$OUTPUT_MODE" == "zip" ]]; then
  echo "[*] Packing $file_count files into ZIP..."
  (cd "$EXTRACT_DIR" && find . -type f -print0 | sort -z | xargs -0 zip -q -- "$OUTPUT")

  manifest_path="${OUTPUT%.[zZ][iI][pP]}.manifest.txt"
  generate_manifest "$EXTRACT_DIR" "$manifest_path"

  output_size=$(stat -c '%s' "$OUTPUT" 2>/dev/null || echo "unknown")
  output_human=$(numfmt --to=iec --suffix=B "$output_size" 2>/dev/null || echo "$output_size bytes")

  echo ""
  echo "=== Summary ==="
  echo "Files extracted: $file_count"
  echo "Output: $OUTPUT ($output_human)"
  echo "Manifest: $manifest_path"
else
  echo "[*] Copying $file_count files to output directory..."
  mkdir -p "$OUTPUT"
  (cd "$EXTRACT_DIR" && find . -type f -print0 | xargs -0 cp --parents -t "$OUTPUT" --)

  generate_manifest "$OUTPUT" "$OUTPUT/manifest.txt"

  echo ""
  echo "=== Summary ==="
  echo "Files extracted: $file_count"
  echo "Output: $OUTPUT"
  echo "Manifest: $OUTPUT/manifest.txt"
fi

if [[ $total_fail -gt 0 ]]; then
  echo "Warnings: $total_fail archive(s) failed to process"
fi
