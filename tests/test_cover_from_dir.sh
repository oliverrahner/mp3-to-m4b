#!/usr/bin/env bash
# A loose cover image in the source directory should take precedence over
# any cover embedded in the MP3s, and survive as the m4b's attached_pic.

set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

SCRATCH="$(make_scratch cover_dir)"
trap 'rm -rf "$SCRATCH"' EXIT

INPUT="$SCRATCH/Book"
mkdir -p "$INPUT"

# A green cover.jpg in the input dir (this is what we expect to be picked).
DIR_COVER="$INPUT/cover.jpg"
ffmpeg -v error -y -f lavfi -i "color=c=green:s=320x320:d=0.1" -frames:v 1 "$DIR_COVER"

# A different (red) cover embedded in the MP3s, so we can tell which one won.
EMBED_COVER="$SCRATCH/embed.jpg"
ffmpeg -v error -y -f lavfi -i "color=c=red:s=320x320:d=0.1" -frames:v 1 "$EMBED_COVER"

for i in 1 2; do
  ffmpeg -v error -y -f lavfi -i "sine=frequency=$((400+i*100)):duration=1" -i "$EMBED_COVER" \
    -map 0:a -map 1:v -c:a libmp3lame -c:v mjpeg -id3v2_version 3 \
    -metadata title="C$i" -metadata artist="A" -metadata album="Alb" -metadata album_artist="A" \
    "$INPUT/0$i.mp3"
done

OUT="$SCRATCH/out.m4b"
"$SCRIPT" "$INPUT" "$OUT" >"$SCRATCH/log" 2>&1 </dev/null

# Log must mention that we chose the loose file, not the embedded one.
LOG="$(cat "$SCRATCH/log")"
assert_contains "$LOG" "Using cover image: cover.jpg" "cover-file selection message"
if [[ "$LOG" == *"Using embedded cover from"* ]]; then
  echo "  FAIL: loose cover existed but script extracted the embedded one" >&2
  exit 1
fi

assert_eq "$(attached_pic_count "$OUT")" "1" "attached_pic stream count"

# Extract the embedded cover from the m4b and verify its pixels are
# (predominantly) green — i.e. the dir cover, not the red embedded one.
EXTRACTED="$SCRATCH/extracted.png"
ffmpeg -v error -y -i "$OUT" -map 0:v -c copy "$EXTRACTED"
RGB=$(ffmpeg -v error -i "$EXTRACTED" -vf "scale=1:1" -f rawvideo -pix_fmt rgb24 - 2>/dev/null | xxd -p -c 3)
# Green channel (middle byte) must dominate.
R=$((16#${RGB:0:2})); G=$((16#${RGB:2:2})); B=$((16#${RGB:4:2}))
if (( G < R + 50 )) || (( G < B + 50 )); then
  echo "  FAIL: extracted cover RGB=($R,$G,$B) — green channel doesn't dominate, looks like the embedded red cover won" >&2
  exit 1
fi
