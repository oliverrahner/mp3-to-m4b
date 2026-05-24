#!/usr/bin/env bash
# Happy path: clean MP3s with consistent metadata → single m4b with chapters.

set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

SCRATCH="$(make_scratch happy)"
trap 'rm -rf "$SCRATCH"' EXIT

build_mp3 "$SCRATCH/01.mp3" 440 1 title="Chapter One"  artist="Reader" album="Book" album_artist="Reader"
build_mp3 "$SCRATCH/02.mp3" 550 1 title="Chapter Two"  artist="Reader" album="Book" album_artist="Reader"
build_mp3 "$SCRATCH/03.mp3" 660 1 title="Chapter Three" artist="Reader" album="Book" album_artist="Reader"

OUT="$SCRATCH/out.m4b"
# All tags consistent → no picker prompts → no stdin input needed.
if ! "$SCRIPT" "$SCRATCH" "$OUT" >"$SCRATCH/log" 2>&1 </dev/null; then
  echo "  FAIL: mp3_to_m4b exited non-zero. Last lines of log:" >&2
  tail -20 "$SCRATCH/log" >&2
  exit 1
fi

assert_file_nonempty "$OUT"
assert_eq "$(chapter_count "$OUT")" "3" "chapter count"
assert_eq "$(tag_value "$OUT" album)" "Book" "album tag"
assert_eq "$(tag_value "$OUT" artist)" "Reader" "artist tag"
