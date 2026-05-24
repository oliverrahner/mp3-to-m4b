#!/usr/bin/env bash
# Embedded cover art in source MP3s must:
#   - NOT be encoded as motion video (the original libx264 bug), and
#   - end up in the output m4b as an attached_pic stream when no loose
#     cover image was placed in the source directory.

set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

SCRATCH="$(make_scratch artwork)"
trap 'rm -rf "$SCRATCH"' EXIT

# Synthesize a small JPEG cover and embed it as attached_pic in each MP3.
COVER="$SCRATCH/cover.jpg"
ffmpeg -v error -y -f lavfi -i "color=c=red:s=320x320:d=0.1" -frames:v 1 "$COVER"

INPUT="$SCRATCH/Book"
mkdir -p "$INPUT"
for i in 1 2; do
  ffmpeg -v error -y -f lavfi -i "sine=frequency=$((400+i*100)):duration=1" -i "$COVER" \
    -map 0:a -map 1:v -c:a libmp3lame -c:v mjpeg -id3v2_version 3 \
    -metadata title="C$i" -metadata artist="A" -metadata album="Alb" -metadata album_artist="A" \
    "$INPUT/0$i.mp3"
done

# Important: COVER lives in SCRATCH, not INPUT, so the script must
# fall back to extracting from the first MP3.

OUT="$SCRATCH/out.m4b"
"$SCRIPT" "$INPUT" "$OUT" >"$SCRATCH/log" 2>&1 </dev/null

assert_file_nonempty "$OUT"
assert_eq "$(chapter_count "$OUT")" "2" "chapter count"

assert_eq "$(attached_pic_count "$OUT")" "1" "attached_pic stream count"

# The cover stream's codec must be the original mjpeg/png (i.e. -c:v copy
# worked), not h264 / libx264.
COVER_CODEC="$(first_video_codec "$OUT")"
if [[ "$COVER_CODEC" != "mjpeg" && "$COVER_CODEC" != "png" ]]; then
  echo "  FAIL: cover stream codec='$COVER_CODEC' (expected mjpeg or png)" >&2
  exit 1
fi

# Defensive: the libx264 / PNG-signature errors from the original bug must
# not appear anywhere in the log.
LOG="$(cat "$SCRATCH/log")"
if [[ "$LOG" == *"libx264"* ]] || [[ "$LOG" == *"Invalid PNG signature"* ]]; then
  echo "  FAIL: encoder tried to treat cover as motion video. Log excerpt:" >&2
  echo "$LOG" | grep -E "libx264|PNG signature" | head -5 >&2
  exit 1
fi

# Size sanity: book of two ~1s tones at 64kbps should stay well under 1 MB.
OUT_SIZE=$(file_size "$OUT")
if (( OUT_SIZE > 1000000 )); then
  echo "  FAIL: output is $OUT_SIZE bytes — encoder likely picked up motion video" >&2
  exit 1
fi
