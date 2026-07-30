#!/usr/bin/env bash
# When the directory holds exactly one image, it is unambiguously the cover —
# even if it isn't named cover/folder/front/album — provided the MP3s carry no
# embedded artwork. Two or more such images stay ambiguous: no cover is used.

set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

make_book() {   # make_book DIR   → 2 clean MP3s, no embedded artwork
  local dir="$1"
  mkdir -p "$dir"
  local i
  for i in 1 2; do
    ffmpeg -v error -y -f lavfi -i "sine=frequency=$((400+i*100)):duration=1" \
      -metadata title="C$i" -metadata artist="A" -metadata album="Alb" \
      -metadata album_artist="A" -c:a libmp3lame "$dir/0$i.mp3"
  done
}

# --- Case 1: single oddly named image → used as cover ------------------------
SCRATCH="$(make_scratch cover_sole)"
trap 'rm -rf "$SCRATCH"' EXIT

INPUT="$SCRATCH/Book"
make_book "$INPUT"
ffmpeg -v error -y -f lavfi -i "color=c=blue:s=320x320:d=0.1" -frames:v 1 \
  "$INPUT/scan_0001.jpg"

OUT="$SCRATCH/out.m4b"
"$SCRIPT" "$INPUT" "$OUT" >"$SCRATCH/log" 2>&1 </dev/null

LOG="$(cat "$SCRATCH/log")"
assert_contains "$LOG" "Using sole image in directory as cover: scan_0001.jpg" \
  "sole-image selection message"
assert_eq "$(attached_pic_count "$OUT")" "1" "attached_pic stream count"

# Verify the pixels are the blue image we planted.
EXTRACTED="$SCRATCH/extracted.jpg"
ffmpeg -v error -y -i "$OUT" -map 0:v -c copy "$EXTRACTED"
RGB=$(ffmpeg -v error -i "$EXTRACTED" -vf "scale=1:1" -f rawvideo -pix_fmt rgb24 - 2>/dev/null | xxd -p -c 3)
R=$((16#${RGB:0:2})); G=$((16#${RGB:2:2})); B=$((16#${RGB:4:2}))
if (( B < R + 50 )) || (( B < G + 50 )); then
  echo "  FAIL: extracted cover RGB=($R,$G,$B) — not the blue sole image" >&2
  exit 1
fi

# --- Case 2: embedded artwork wins over an oddly named loose image -----------
SCRATCH2="$(make_scratch cover_sole_embed)"
trap 'rm -rf "$SCRATCH" "$SCRATCH2"' EXIT

INPUT2="$SCRATCH2/Book"
mkdir -p "$INPUT2"
EMBED_COVER="$SCRATCH2/embed.jpg"
ffmpeg -v error -y -f lavfi -i "color=c=red:s=320x320:d=0.1" -frames:v 1 "$EMBED_COVER"
for i in 1 2; do
  ffmpeg -v error -y -f lavfi -i "sine=frequency=$((400+i*100)):duration=1" -i "$EMBED_COVER" \
    -map 0:a -map 1:v -c:a libmp3lame -c:v mjpeg -id3v2_version 3 \
    -metadata title="C$i" -metadata artist="A" -metadata album="Alb" -metadata album_artist="A" \
    "$INPUT2/0$i.mp3"
done
ffmpeg -v error -y -f lavfi -i "color=c=green:s=320x320:d=0.1" -frames:v 1 \
  "$INPUT2/scan_0001.jpg"

OUT2="$SCRATCH2/out.m4b"
"$SCRIPT" "$INPUT2" "$OUT2" >"$SCRATCH2/log" 2>&1 </dev/null

LOG2="$(cat "$SCRATCH2/log")"
assert_contains "$LOG2" "Using embedded cover from" "embedded-cover selection message"
if [[ "$LOG2" == *"Using sole image in directory"* ]]; then
  echo "  FAIL: loose image beat the embedded artwork" >&2
  exit 1
fi

# --- Case 3: two oddly named images → ambiguous, no cover --------------------
SCRATCH3="$(make_scratch cover_sole_ambiguous)"
trap 'rm -rf "$SCRATCH" "$SCRATCH2" "$SCRATCH3"' EXIT

INPUT3="$SCRATCH3/Book"
make_book "$INPUT3"
ffmpeg -v error -y -f lavfi -i "color=c=blue:s=320x320:d=0.1" -frames:v 1 "$INPUT3/scan_0001.jpg"
ffmpeg -v error -y -f lavfi -i "color=c=green:s=320x320:d=0.1" -frames:v 1 "$INPUT3/scan_0002.png"

OUT3="$SCRATCH3/out.m4b"
"$SCRIPT" "$INPUT3" "$OUT3" >"$SCRATCH3/log" 2>&1 </dev/null

LOG3="$(cat "$SCRATCH3/log")"
assert_contains "$LOG3" "2 images in the directory" "ambiguity warning"
assert_eq "$(attached_pic_count "$OUT3")" "0" "attached_pic stream count"

# --- Case 4: a conventionally named image still wins -------------------------
SCRATCH4="$(make_scratch cover_sole_named)"
trap 'rm -rf "$SCRATCH" "$SCRATCH2" "$SCRATCH3" "$SCRATCH4"' EXIT

INPUT4="$SCRATCH4/Book"
make_book "$INPUT4"
ffmpeg -v error -y -f lavfi -i "color=c=blue:s=320x320:d=0.1" -frames:v 1 "$INPUT4/cover.jpg"
ffmpeg -v error -y -f lavfi -i "color=c=green:s=320x320:d=0.1" -frames:v 1 "$INPUT4/scan_0001.jpg"

OUT4="$SCRATCH4/out.m4b"
"$SCRIPT" "$INPUT4" "$OUT4" >"$SCRATCH4/log" 2>&1 </dev/null

LOG4="$(cat "$SCRATCH4/log")"
assert_contains "$LOG4" "Using cover image: cover.jpg" "named-cover selection message"
assert_eq "$(attached_pic_count "$OUT4")" "1" "attached_pic stream count"
