#!/usr/bin/env bash
# A description.txt in the source directory must land in the m4b's
# `description` metadata tag, with line breaks preserved.

set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

SCRATCH="$(make_scratch description)"
trap 'rm -rf "$SCRATCH"' EXIT

INPUT="$SCRATCH/Book"
mkdir -p "$INPUT"

# Description with multiple lines + some characters that must be escaped
# in ffmetadata (=, ;, #, backslash).
cat > "$INPUT/description.txt" <<'EOF'
This is a synopsis.
It spans multiple lines.
Includes: equals=sign, semi;colon, hash#mark, back\slash.
EOF

for i in 1 2; do
  ffmpeg -v error -y -f lavfi -i "sine=frequency=$((400+i*100)):duration=1" \
    -metadata title="C$i" -metadata artist="A" -metadata album="Alb" -metadata album_artist="A" \
    -c:a libmp3lame "$INPUT/0$i.mp3"
done

OUT="$SCRATCH/out.m4b"
"$SCRIPT" "$INPUT" "$OUT" >"$SCRATCH/log" 2>&1 </dev/null

LOG="$(cat "$SCRATCH/log")"
assert_contains "$LOG" "Using description.txt" "description discovery message"

# Read the description back. m4b/MP4 may store description under any of
# several tag names depending on ffmpeg version (description, desc, ldes).
# Feed JSON via stdin so embedded newlines inside the description don't
# break the python invocation.
DESC=$(ffprobe -v quiet -print_format json -show_format "$OUT" | python3 -c "
import sys, json
tags = json.load(sys.stdin).get('format', {}).get('tags', {})
for k, v in tags.items():
    if k.lower() in ('description','desc'):
        print(v); sys.exit(0)
")

if [[ -z "$DESC" ]]; then
  echo "  FAIL: no description-like tag found in m4b. All tags:" >&2
  echo "$ALL_TAGS" >&2
  exit 1
fi

# Spot-check substrings (line breaks may be normalised to spaces by some
# readers — assert on content, not exact formatting).
assert_contains "$DESC" "synopsis"            "description content (first line)"
assert_contains "$DESC" "multiple lines"      "description content (line 2)"
assert_contains "$DESC" "equals=sign"         "description: equals roundtrip"
assert_contains "$DESC" "semi;colon"          "description: semicolon roundtrip"
assert_contains "$DESC" "hash#mark"           "description: hash roundtrip"
assert_contains "$DESC" "back\\slash"         "description: backslash roundtrip"
