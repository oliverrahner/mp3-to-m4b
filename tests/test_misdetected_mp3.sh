#!/usr/bin/env bash
# Some MP3s carry an ID3v2 payload that out-scores ffmpeg's MP3 probe, so the
# file is detected as raw video (vvc/h264) with no audio stream and no
# duration. Two things then went wrong:
#   * the concat demuxer made the same mistake at encode time, and
#   * dur_ms 0 produced "END=START-1", which the ffmetadata demuxer rejects
#     with "Chapter end time N before start N+1", killing the whole encode.
#
# The misdetection depends on ffmpeg's probe scoring (seen with 6.1, not with
# 8.1), so it cannot be triggered portably from a crafted file. Instead we put
# an ffprobe shim on PATH that reports the misdetected shape for one file, and
# let the real ffmpeg do all the actual work.

set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

SCRATCH="$(make_scratch misdetect)"
trap 'rm -rf "$SCRATCH"' EXIT

REAL_FFPROBE="$(command -v ffprobe)"
REAL_FFMPEG="$(command -v ffmpeg)"
SHIM_DIR="$SCRATCH/bin"
mkdir -p "$SHIM_DIR"

# ffprobe shim: for any invocation naming a path that matches $MISDETECT_MATCH,
# answer like a misdetected file — a video stream, no audio, no duration.
cat > "$SHIM_DIR/ffprobe" <<'SHIM'
#!/usr/bin/env bash
match=0
for a in "$@"; do
  case "$a" in
    *"$MISDETECT_MATCH"*) match=1 ;;
  esac
done
if [[ $match -eq 1 ]]; then
  for a in "$@"; do
    if [[ "$a" == "json" ]]; then
      # Shape of a real misdetection: tags survive, duration and audio do not.
      cat <<'JSON'
{
    "streams": [ { "codec_name": "vvc", "codec_type": "video" } ],
    "format": { "tags": { "title": "Kapitel 002", "album": "Alb", "artist": "A" } }
}
JSON
      exit 0
    fi
  done
  exit 0   # csv queries: answer nothing, like a probe that found nothing
fi
exec "$REAL_FFPROBE" "$@"
SHIM

# ffmpeg shim: only used by case 2, to also defeat the decode-based duration
# measurement ("-f null") for the marked file. Everything else is the real one.
cat > "$SHIM_DIR/ffmpeg" <<'SHIM'
#!/usr/bin/env bash
if [[ -n "${MISDETECT_BLOCK_MEASURE:-}" ]]; then
  match=0; isnull=0
  for a in "$@"; do
    case "$a" in
      *"$MISDETECT_MATCH"*) match=1 ;;
      null) isnull=1 ;;
    esac
  done
  [[ $match -eq 1 && $isnull -eq 1 ]] && exit 0
fi
exec "$REAL_FFMPEG" "$@"
SHIM

chmod +x "$SHIM_DIR/ffprobe" "$SHIM_DIR/ffmpeg"
export REAL_FFPROBE REAL_FFMPEG

make_book() {   # make_book DIR N
  local dir="$1" n="$2" i
  mkdir -p "$dir"
  for (( i = 1; i <= n; i++ )); do
    ffmpeg -v error -y -f lavfi -i "sine=frequency=$((400+i*100)):duration=1" \
      -metadata title="Kapitel 00$i" -metadata album="Alb" -metadata artist="A" \
      -metadata album_artist="A" -c:a libmp3lame "$dir/0$i.mp3"
  done
}

# --- Case 1: misdetected input is remuxed, all chapters survive ---------------
INPUT="$SCRATCH/Book"
make_book "$INPUT" 3

OUT="$SCRATCH/out.m4b"
# Match the original path only: after the remux, the temp copy probes truthfully.
MISDETECT_MATCH="$INPUT/02.mp3" PATH="$SHIM_DIR:$PATH" \
  "$SCRIPT" "$INPUT" "$OUT" >"$SCRATCH/log" 2>&1 </dev/null

LOG="$(cat "$SCRATCH/log")"
assert_contains "$LOG" "Did not probe as MP3 audio: 02.mp3" "misdetection warning"
assert_contains "$LOG" "Remuxed copy: 02.mp3" "remux message"
if [[ "$LOG" == *"before start"* ]]; then
  echo "  FAIL: chapter END landed before START" >&2
  echo "$LOG" | sed 's/^/    /' >&2
  exit 1
fi
assert_file_nonempty "$OUT"
assert_eq "$(chapter_count "$OUT")" "3" "chapter count"

# --- Case 2: duration that cannot be determined at all -----------------------
# The chapter mark is dropped (a zero-length chapter would abort the encode),
# but the audio is still concatenated and the encode succeeds.
INPUT2="$SCRATCH/Book2"
make_book "$INPUT2" 3

OUT2="$SCRATCH/out2.m4b"
MISDETECT_MATCH="02.mp3" MISDETECT_BLOCK_MEASURE=1 PATH="$SHIM_DIR:$PATH" \
  "$SCRIPT" "$INPUT2" "$OUT2" >"$SCRATCH/log2" 2>&1 </dev/null

LOG2="$(cat "$SCRATCH/log2")"
assert_contains "$LOG2" "Unknown duration for 02.mp3" "unknown-duration warning"
if [[ "$LOG2" == *"before start"* ]]; then
  echo "  FAIL: chapter END landed before START" >&2
  echo "$LOG2" | sed 's/^/    /' >&2
  exit 1
fi
assert_file_nonempty "$OUT2"
assert_eq "$(chapter_count "$OUT2")" "2" "chapter count (the unmeasurable file gets no mark)"
