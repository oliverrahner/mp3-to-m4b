#!/usr/bin/env bash
# Mismatched per-file metadata: script must enumerate options for each
# conflicting tag and accept the user's choice. We pipe answers on stdin.

set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

SCRATCH="$(make_scratch mismatch)"
trap 'rm -rf "$SCRATCH"' EXIT

build_mp3 "$SCRATCH/01.mp3" 440 1 \
  title="T1" artist="Alice" album_artist="Alice" album="Book A" date="2020"
build_mp3 "$SCRATCH/02.mp3" 550 1 \
  title="T2" artist="Bob"   album_artist="Alice" album="Book B" date="2021"

OUT="$SCRATCH/out.m4b"
# Picker order matches the loop in mp3_to_m4b: artist, album_artist, album,
# date, genre, comment, composer — only tags with >1 value actually prompt.
# Here we have mismatches on: artist, album, date. (album_artist matches.)
# Genre/comment/composer are empty → auto-skipped.
# Answer "1" to each prompt to pick the first option.
printf '1\n1\n1\n' | "$SCRIPT" "$SCRATCH" "$OUT" >"$SCRATCH/log" 2>&1

assert_file_nonempty "$OUT"
assert_eq "$(chapter_count "$OUT")" "2" "chapter count"
assert_eq "$(tag_value "$OUT" artist)" "Alice" "artist tag (chose option 1)"
assert_eq "$(tag_value "$OUT" album)"  "Book A" "album tag (chose option 1)"
assert_eq "$(tag_value "$OUT" date)"   "2020"   "date tag (chose option 1)"

# Verify the picker actually fired — log must show the menu for each conflict.
LOG="$(cat "$SCRATCH/log")"
assert_contains "$LOG" "Multiple values found for 'artist'" "picker for artist"
assert_contains "$LOG" "Multiple values found for 'album'"  "picker for album"
assert_contains "$LOG" "Multiple values found for 'date'"   "picker for date"

# Negative: album_artist matches across files → must NOT prompt.
if grep -q "Multiple values found for 'album_artist'" "$SCRATCH/log"; then
  echo "  FAIL: picker fired for album_artist even though all files agree" >&2
  exit 1
fi
