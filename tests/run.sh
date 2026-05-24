#!/usr/bin/env bash
# Test harness for mp3_to_m4b.
#
# Usage:
#   ./tests/run.sh              # run all tests
#   ./tests/run.sh test_repair  # run tests whose filename contains 'test_repair'
#
# Each test_*.sh file is an independent bash script. It exits 0 on success,
# non-zero on failure. The harness prints a per-test pass/fail line and
# returns the count of failures as its own exit code.

set -uo pipefail

TESTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FILTER="${1:-}"

GREEN='\033[0;32m'; RED='\033[0;31m'; DIM='\033[2m'; RESET='\033[0m'

mapfile -t TESTS < <(find "$TESTS_DIR" -maxdepth 1 -name 'test_*.sh' | sort)
[[ ${#TESTS[@]} -gt 0 ]] || { echo "No tests found in $TESTS_DIR"; exit 2; }

PASS=0; FAIL=0
FAILED_NAMES=()

for t in "${TESTS[@]}"; do
  name="$(basename "$t" .sh)"
  [[ -n "$FILTER" && "$name" != *"$FILTER"* ]] && continue

  echo -ne "${DIM}running${RESET} $name ... "
  if log="$(bash "$t" 2>&1)"; then
    echo -e "${GREEN}PASS${RESET}"
    PASS=$(( PASS + 1 ))
  else
    echo -e "${RED}FAIL${RESET}"
    echo "$log" | sed 's/^/    /'
    FAIL=$(( FAIL + 1 ))
    FAILED_NAMES+=("$name")
  fi
done

echo ""
echo -e "${PASS} passed, ${FAIL} failed"
if [[ $FAIL -gt 0 ]]; then
  for n in "${FAILED_NAMES[@]}"; do echo "  - $n"; done
  exit 1
fi
