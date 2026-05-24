#!/usr/bin/env bash
# Shared helpers for mp3_to_m4b tests.
# Sourced — not executed.

set -euo pipefail

# Resolve project paths once.
TEST_LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$TEST_LIB_DIR")"
SCRIPT="$PROJECT_DIR/mp3_to_m4b"

# Per-test scratch dir. Cleaned up by the test's EXIT trap.
make_scratch() {
  local name="$1"
  local dir
  dir="$(mktemp -d -t "mp3m4b_${name}_XXXX")"
  echo "$dir"
}

# build_mp3 OUT FREQ DURATION [tag=value ...]
# Synthesizes a clean tone MP3 with the given ID3 tags.
build_mp3() {
  local out="$1" freq="$2" dur="$3"; shift 3
  local meta_args=()
  for kv in "$@"; do meta_args+=( -metadata "$kv" ); done
  ffmpeg -v error -y -f lavfi -i "sine=frequency=${freq}:duration=${dur}" \
    "${meta_args[@]}" -c:a libmp3lame "$out"
}

# build_concatenated_mp3 OUT FREQ1 FREQ2 DUR [tag=value ...]
# Produces a byte-concatenation of two MP3s — ffprobe flags this with
# "invalid concatenated file detected", which is the trigger for the
# repair phase.
build_concatenated_mp3() {
  local out="$1" f1="$2" f2="$3" dur="$4"; shift 4
  local tmp
  tmp="$(mktemp -d)"
  build_mp3 "$tmp/a.mp3" "$f1" "$dur" "$@"
  build_mp3 "$tmp/b.mp3" "$f2" "$dur" "$@"
  cat "$tmp/a.mp3" "$tmp/b.mp3" > "$out"
  rm -rf "$tmp"
}

# Portable file-size in bytes (BSD stat and GNU stat differ).
file_size() {
  if stat -f%z "$1" >/dev/null 2>&1; then
    stat -f%z "$1"
  else
    stat -c%s "$1"
  fi
}

# Assertion helpers. Each prints a one-line diagnostic on failure and
# returns non-zero so the test's `set -e` aborts.
assert_file_nonempty() {
  local f="$1"
  if [[ ! -s "$f" ]]; then
    echo "  FAIL: expected non-empty file: $f" >&2
    return 1
  fi
}

assert_eq() {
  local actual="$1" expected="$2" label="${3:-value}"
  if [[ "$actual" != "$expected" ]]; then
    echo "  FAIL: $label: expected '$expected', got '$actual'" >&2
    return 1
  fi
}

assert_contains() {
  local haystack="$1" needle="$2" label="${3:-output}"
  if [[ "$haystack" != *"$needle"* ]]; then
    echo "  FAIL: $label missing substring: '$needle'" >&2
    return 1
  fi
}

# Read m4b chapter count via ffprobe.
chapter_count() {
  ffprobe -v quiet -print_format json -show_chapters "$1" \
    | python3 -c "import sys,json; print(len(json.load(sys.stdin).get('chapters',[])))"
}

# Count streams in a file whose disposition.attached_pic flag is set.
attached_pic_count() {
  ffprobe -v quiet -print_format json -show_streams "$1" \
    | python3 -c "
import sys, json
n = 0
for s in json.load(sys.stdin).get('streams', []):
    if s.get('disposition', {}).get('attached_pic'):
        n += 1
print(n)
"
}

# Codec name of the first video stream (or empty string).
first_video_codec() {
  ffprobe -v quiet -print_format json -show_streams "$1" \
    | python3 -c "
import sys, json
for s in json.load(sys.stdin).get('streams', []):
    if s.get('codec_type') == 'video':
        print(s.get('codec_name','')); break
"
}

# Read a single format tag from an audio file.
tag_value() {
  local file="$1" tag="$2"
  ffprobe -v quiet -print_format json -show_entries "format_tags=$tag" "$file" \
    | python3 -c "
import sys, json
tags = json.load(sys.stdin).get('format', {}).get('tags', {})
for k, v in tags.items():
    if k.lower() == '$tag'.lower():
        print(v); break
"
}
