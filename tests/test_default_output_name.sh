#!/usr/bin/env bash
# When the user omits OUTPUT_FILE, the script must derive the name from the
# input directory: "<INPUT_DIR_NAME>.m4b", placed next to INPUT_DIR.
# Metadata tags must NOT influence the default name. An explicitly given
# OUTPUT_FILE always wins.

set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

# --- Case 1: directory name wins over metadata -------------------------------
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

# No OUTPUT_FILE arg → derived from the directory name, not from the tags.
"$SCRIPT" "$INPUT" >"$SCRATCH/log" 2>&1 </dev/null

EXPECTED="$SCRATCH/Band 02.m4b"
if [[ ! -f "$EXPECTED" ]]; then
  echo "  FAIL: expected default output at: $EXPECTED" >&2
  echo "  Actual contents of $SCRATCH:" >&2
  ls -la "$SCRATCH" >&2
  exit 1
fi
assert_file_nonempty "$EXPECTED"
assert_eq "$(chapter_count "$EXPECTED")" "2" "chapter count"

# The metadata-derived name of the old scheme must not appear.
if [[ -f "$SCRATCH/J. K. Rowling - Harry Potter und die Kammer des Schreckens.m4b" ]]; then
  echo "  FAIL: metadata-derived name was used instead of the directory name" >&2
  exit 1
fi

# --- Case 2: directory name with ':' is sanitised ----------------------------
SCRATCH2="$(make_scratch defname_sanitize)"
trap 'rm -rf "$SCRATCH" "$SCRATCH2"' EXIT

INPUT2="$SCRATCH2/Book: One"
mkdir -p "$INPUT2"
for i in 1 2; do
  ffmpeg -v error -y -f lavfi -i "sine=frequency=$((400+i*100)):duration=1" \
    -metadata title="C$i" \
    -metadata album="Some Title" \
    -c:a libmp3lame "$INPUT2/0$i.mp3"
done

"$SCRIPT" "$INPUT2" >"$SCRATCH2/log" 2>&1 </dev/null

EXPECTED2="$SCRATCH2/Book- One.m4b"
if [[ ! -f "$EXPECTED2" ]]; then
  echo "  FAIL: sanitised default not found at: $EXPECTED2" >&2
  ls -la "$SCRATCH2" >&2
  exit 1
fi
assert_file_nonempty "$EXPECTED2"

# --- Case 3: explicit OUTPUT_FILE overrides the default ----------------------
SCRATCH3="$(make_scratch defname_explicit)"
trap 'rm -rf "$SCRATCH" "$SCRATCH2" "$SCRATCH3"' EXIT

INPUT3="$SCRATCH3/Ignored Dir Name"
mkdir -p "$INPUT3"
for i in 1 2; do
  ffmpeg -v error -y -f lavfi -i "sine=frequency=$((400+i*100)):duration=1" \
    -metadata title="C$i" \
    -metadata album="Some Title" \
    -c:a libmp3lame "$INPUT3/0$i.mp3"
done

EXPECTED3="$SCRATCH3/chosen name.m4b"
"$SCRIPT" "$INPUT3" "$EXPECTED3" >"$SCRATCH3/log" 2>&1 </dev/null

assert_file_nonempty "$EXPECTED3"
if [[ -f "$SCRATCH3/Ignored Dir Name.m4b" ]]; then
  echo "  FAIL: default name was written despite an explicit OUTPUT_FILE" >&2
  exit 1
fi
