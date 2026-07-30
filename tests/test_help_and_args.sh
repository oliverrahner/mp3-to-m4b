#!/usr/bin/env bash
# --help must print usage and exit 0 without touching ffmpeg/ffprobe or the
# filesystem. Unknown options must be rejected instead of being silently
# passed on as a positional argument (INPUT_DIR).

set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

# --- --help / -h exit 0 and print usage --------------------------------------
for flag in --help -h; do
  set +e
  OUT="$("$SCRIPT" "$flag" 2>&1 </dev/null)"
  RC=$?
  set -e
  assert_eq "$RC" "0" "exit code for $flag"
  assert_contains "$OUT" "Usage:"        "$flag output"
  assert_contains "$OUT" "INPUT_DIR"     "$flag output"
  assert_contains "$OUT" "--fix-inplace" "$flag output"
  assert_contains "$OUT" "--stream-copy" "$flag output"
  # Help must not start doing work.
  if [[ "$OUT" == *"Reading metadata"* || "$OUT" == *"[error]"* ]]; then
    echo "  FAIL: $flag did more than print usage:" >&2
    echo "$OUT" | sed 's/^/    /' >&2
    exit 1
  fi
done

# --help must win even when combined with other flags, in either order.
set +e
OUT="$("$SCRIPT" --debug --help 2>&1 </dev/null)"; RC=$?
set -e
assert_eq "$RC" "0" "exit code for '--debug --help'"
assert_contains "$OUT" "Usage:" "'--debug --help' output"

# --- unknown options are rejected --------------------------------------------
SCRATCH="$(make_scratch helpargs)"
trap 'rm -rf "$SCRATCH"' EXIT

set +e
OUT="$("$SCRIPT" --bogus "$SCRATCH" 2>&1 </dev/null)"; RC=$?
set -e
if [[ $RC -eq 0 ]]; then
  echo "  FAIL: unknown option --bogus was accepted" >&2
  exit 1
fi
assert_contains "$OUT" "Unknown option: --bogus" "unknown-option error"
# The old behaviour leaked the option into INPUT_DIR, so the failure came from
# realpath/find rather than from argument validation.
if [[ "$OUT" == *"realpath"* || "$OUT" == *"No .mp3 files found"* ]]; then
  echo "  FAIL: unknown option leaked into INPUT_DIR:" >&2
  echo "$OUT" | sed 's/^/    /' >&2
  exit 1
fi

# --- too many positional arguments are rejected ------------------------------
set +e
OUT="$("$SCRIPT" a b c 2>&1 </dev/null)"; RC=$?
set -e
if [[ $RC -eq 0 ]]; then
  echo "  FAIL: three positional arguments were accepted" >&2
  exit 1
fi
assert_contains "$OUT" "Too many arguments" "too-many-args error"

# --- '--' ends option parsing so dash-leading paths still work ---------------
DASHDIR="$SCRATCH/-weird dir"
mkdir -p "$DASHDIR"
for i in 1 2; do
  ffmpeg -v error -y -f lavfi -i "sine=frequency=$((400+i*100)):duration=1" \
    -metadata title="C$i" -metadata album="Alb" -c:a libmp3lame "$DASHDIR/0$i.mp3"
done

"$SCRIPT" -- "$DASHDIR" >"$SCRATCH/log" 2>&1 </dev/null

EXPECTED="$SCRATCH/-weird dir.m4b"
if [[ ! -f "$EXPECTED" ]]; then
  echo "  FAIL: expected output at: $EXPECTED" >&2
  ls -la "$SCRATCH" >&2
  exit 1
fi
assert_file_nonempty "$EXPECTED"
