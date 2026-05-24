#!/usr/bin/env bash
# Default (non-inplace) repair: malformed MP3s are re-encoded into a temp
# dir and consumed from there. The original file on disk must NOT change.

set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

SCRATCH="$(make_scratch repair_copy)"
trap 'rm -rf "$SCRATCH"' EXIT

build_mp3 "$SCRATCH/01.mp3" 440 1 \
  title="T1" artist="A" album_artist="A" album="Alb"
build_concatenated_mp3 "$SCRATCH/02_bad.mp3" 550 660 1 \
  title="T2" artist="A" album_artist="A" album="Alb"

ORIG_SIZE_BAD="$(file_size "$SCRATCH/02_bad.mp3")"

OUT="$SCRATCH/out.m4b"
"$SCRIPT" "$SCRATCH" "$OUT" >"$SCRATCH/log" 2>&1 </dev/null

# Originals must be untouched in non-inplace mode.
NEW_SIZE_BAD="$(file_size "$SCRATCH/02_bad.mp3")"
assert_eq "$NEW_SIZE_BAD" "$ORIG_SIZE_BAD" "non-inplace: original size unchanged"

LOG="$(cat "$SCRATCH/log")"
assert_contains "$LOG" "Repaired copy: 02_bad.mp3" "repair-copy message"

assert_file_nonempty "$OUT"
assert_eq "$(chapter_count "$OUT")" "2" "chapter count"
