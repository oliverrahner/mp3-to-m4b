#!/usr/bin/env bash
# When the user omits OUTPUT_FILE, the script must derive a sensible name
# from resolved metadata: "<author> - <title>.m4b", next to INPUT_DIR.
# Author preference: composer > album_artist > artist.
# Title preference:  album    > title        > dir name.

set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

# --- Case 1: composer present → wins as author -------------------------------
SCRATCH="$(make_scratch defname)"
trap 'rm -rf "$SCRATCH"' EXIT

# Put the actual input dir one level down so the parent is a stable scratch.
INPUT="$SCRATCH/Band 02"
mkdir -p "$INPUT"

for i in 1 2; do
  ffmpeg -v error -y -f lavfi -i "sine=frequency=$((400+i*100)):duration=1" \
    -metadata title="C$i" \
    -metadata artist="Rufus Beck" \
    -metadata album_artist="Rufus Beck" \
    -metadata album="Harry Potter und die Kammer des Schreckens" \
    -metadata composer="J. K. Rowling" \
    -c:a libmp3lame "$INPUT/0$i.mp3"
done

# No OUTPUT_FILE arg → derived.
"$SCRIPT" "$INPUT" >"$SCRATCH/log" 2>&1 </dev/null

EXPECTED="$SCRATCH/J. K. Rowling - Harry Potter und die Kammer des Schreckens.m4b"
if [[ ! -f "$EXPECTED" ]]; then
  echo "  FAIL: expected default output at: $EXPECTED" >&2
  echo "  Actual contents of $SCRATCH:" >&2
  ls -la "$SCRATCH" >&2
  exit 1
fi
assert_file_nonempty "$EXPECTED"
assert_eq "$(chapter_count "$EXPECTED")" "2" "chapter count"

# --- Case 2: no composer → falls back to album_artist ------------------------
SCRATCH2="$(make_scratch defname_fallback)"
trap 'rm -rf "$SCRATCH" "$SCRATCH2"' EXIT

INPUT2="$SCRATCH2/Some Book"
mkdir -p "$INPUT2"
for i in 1 2; do
  ffmpeg -v error -y -f lavfi -i "sine=frequency=$((400+i*100)):duration=1" \
    -metadata title="C$i" \
    -metadata artist="Narrator A" \
    -metadata album_artist="Narrator A" \
    -metadata album="Some Title" \
    -c:a libmp3lame "$INPUT2/0$i.mp3"
done

"$SCRIPT" "$INPUT2" >"$SCRATCH2/log" 2>&1 </dev/null

EXPECTED2="$SCRATCH2/Narrator A - Some Title.m4b"
if [[ ! -f "$EXPECTED2" ]]; then
  echo "  FAIL: composer-fallback expected output at: $EXPECTED2" >&2
  ls -la "$SCRATCH2" >&2
  exit 1
fi

# --- Case 3: title contains a "/" → must be sanitised, not split a path ------
SCRATCH3="$(make_scratch defname_sanitize)"
trap 'rm -rf "$SCRATCH" "$SCRATCH2" "$SCRATCH3"' EXIT

INPUT3="$SCRATCH3/Risky"
mkdir -p "$INPUT3"
for i in 1 2; do
  ffmpeg -v error -y -f lavfi -i "sine=frequency=$((400+i*100)):duration=1" \
    -metadata title="C$i" \
    -metadata artist="A/B" \
    -metadata album_artist="A/B" \
    -metadata album="Book: One/Two" \
    -metadata composer="Auth/or" \
    -c:a libmp3lame "$INPUT3/0$i.mp3"
done

"$SCRIPT" "$INPUT3" >"$SCRATCH3/log" 2>&1 </dev/null

# All /, : replaced with -.
EXPECTED3="$SCRATCH3/Auth-or - Book- One-Two.m4b"
if [[ ! -f "$EXPECTED3" ]]; then
  echo "  FAIL: sanitised default not found at: $EXPECTED3" >&2
  ls -la "$SCRATCH3" >&2
  exit 1
fi
