#!/usr/bin/env bash
# pick_value() returns the chosen metadata value on stdout, via command
# substitution — so anything else it prints to stdout becomes the tag value.
# Both warning paths (invalid choice, and EOF on a closed stdin) must therefore
# write to stderr, or the audiobook ends up tagged with "[warn] …".

set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

# --- Case 1: EOF on stdin while a tag needs picking --------------------------
SCRATCH="$(make_scratch picker_eof)"
trap 'rm -rf "$SCRATCH"' EXIT

INPUT="$SCRATCH/Book"
mkdir -p "$INPUT"
# Distinct titles and no album at all: the script has to ask for the book title.
for i in 1 2; do
  ffmpeg -v error -y -f lavfi -i "sine=frequency=$((400+i*100)):duration=1" \
    -metadata title="Kapitel 00$i" -metadata artist="A" -metadata album_artist="A" \
    -c:a libmp3lame "$INPUT/0$i.mp3"
done

OUT="$SCRATCH/out.m4b"
"$SCRIPT" "$INPUT" "$OUT" >"$SCRATCH/log" 2>&1 </dev/null

assert_file_nonempty "$OUT"
TITLE="$(tag_value "$OUT" title)"
if [[ "$TITLE" == *"[warn]"* || "$TITLE" == *"No input available"* ]]; then
  echo "  FAIL: warning text leaked into the title tag: '$TITLE'" >&2
  exit 1
fi
assert_eq "$TITLE" "" "title tag with no input available"

# --- Case 2: invalid choice, then a valid one -------------------------------
SCRATCH2="$(make_scratch picker_retry)"
trap 'rm -rf "$SCRATCH" "$SCRATCH2"' EXIT

INPUT2="$SCRATCH2/Book"
mkdir -p "$INPUT2"
for i in 1 2; do
  ffmpeg -v error -y -f lavfi -i "sine=frequency=$((400+i*100)):duration=1" \
    -metadata title="Kapitel 00$i" -metadata artist="A" -metadata album_artist="A" \
    -metadata album="Alb $i" -c:a libmp3lame "$INPUT2/0$i.mp3"
done

OUT2="$SCRATCH2/out.m4b"
# 'x' is rejected (prints a warning), '2' picks the second album value.
printf 'x\n2\n' | "$SCRIPT" "$INPUT2" "$OUT2" >"$SCRATCH2/log" 2>&1

assert_file_nonempty "$OUT2"
ALBUM="$(tag_value "$OUT2" album)"
if [[ "$ALBUM" == *"[warn]"* || "$ALBUM" == *"Please enter"* ]]; then
  echo "  FAIL: retry warning leaked into the album tag: '$ALBUM'" >&2
  exit 1
fi
assert_eq "$ALBUM" "Alb 2" "album tag after an invalid then valid choice"
