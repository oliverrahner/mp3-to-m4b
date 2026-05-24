#!/usr/bin/env bash
# Regression: --fix-inplace must not overwrite the original with a 0-byte
# file. The earlier bug pre-created a temp via mktemp, ffmpeg then prompted
# for overwrite on stderr (which was piped to /dev/null), and the empty
# placeholder got mv'd over the source.

set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

SCRATCH="$(make_scratch repair_inplace)"
trap 'rm -rf "$SCRATCH"' EXIT

build_mp3 "$SCRATCH/01.mp3" 440 1 \
  title="T1" artist="A" album_artist="A" album="Alb"
build_concatenated_mp3 "$SCRATCH/02_bad.mp3" 550 660 1 \
  title="T2" artist="A" album_artist="A" album="Alb"

ORIG_SIZE_BAD="$(file_size "$SCRATCH/02_bad.mp3")"
ORIG_SIZE_CLEAN="$(file_size "$SCRATCH/01.mp3")"

OUT="$SCRATCH/out.m4b"
# No stdin needed: metadata is consistent, so no picker prompts.
"$SCRIPT" --fix-inplace "$SCRATCH" "$OUT" >"$SCRATCH/log" 2>&1 </dev/null

# Both source files must still be non-empty (the 0-byte bug regression).
NEW_SIZE_BAD="$(file_size "$SCRATCH/02_bad.mp3")"
NEW_SIZE_CLEAN="$(file_size "$SCRATCH/01.mp3")"

if [[ "$NEW_SIZE_BAD" -le 0 ]]; then
  echo "  FAIL: in-place repair left 02_bad.mp3 at 0 bytes (regression!)" >&2
  exit 1
fi

# The clean file should be untouched (only flagged files get repaired).
assert_eq "$NEW_SIZE_CLEAN" "$ORIG_SIZE_CLEAN" "untouched clean file size"

# The repaired file should differ from the original (it was re-encoded).
if [[ "$NEW_SIZE_BAD" == "$ORIG_SIZE_BAD" ]]; then
  echo "  FAIL: 02_bad.mp3 unchanged — repair didn't run" >&2
  exit 1
fi

# Repaired file must no longer trigger the "concatenated" warning.
PROBE_ERR="$(mktemp)"
ffprobe -v warning "$SCRATCH/02_bad.mp3" 2>"$PROBE_ERR" >/dev/null || true
if grep -qi "concatenated" "$PROBE_ERR"; then
  echo "  FAIL: repaired file still flagged as concatenated by ffprobe" >&2
  cat "$PROBE_ERR" >&2
  rm -f "$PROBE_ERR"
  exit 1
fi
rm -f "$PROBE_ERR"

# Log must mention the repair, not a failure.
LOG="$(cat "$SCRATCH/log")"
assert_contains "$LOG" "Repaired in-place: 02_bad.mp3" "in-place repair message"

assert_file_nonempty "$OUT"
assert_eq "$(chapter_count "$OUT")" "2" "chapter count"
