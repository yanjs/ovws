#!/bin/bash
# runner.sh — discover and run all ovws tests, summarize.
# Usage:
#   bash test/runner.sh              # run all
#   bash test/runner.sh 4_2          # filter by filename pattern
#   bash test/runner.sh --list
set -uo pipefail

TEST_DIR="$(cd "$(dirname "$0")" && pwd)"
pattern="${1:-}"

if [ "${1:-}" = "--list" ]; then
    find "$TEST_DIR" -mindepth 2 -name 't_*.sh' | sort | sed "s#$TEST_DIR/##"
    exit 0
fi

TOTAL_PASS=0 TOTAL_FAIL=0 TOTAL_XFAIL=0 TOTAL_XPASS=0 TOTAL_SKIP=0
RAN=0

# Extract one tag's number from a [pass=N fail=N xfail=N xpass=N skip=N] line.
# Match the tag as a whole word (anchored after space or [) to avoid
# xpass matching pass, etc.
get_val() {
    echo "$1" | tr -d '[]' | tr ' ' '\n' | sed -n "s/^$2=\([0-9]\+\).*$/\1/p"
}

tests=$(find "$TEST_DIR" -mindepth 2 -name 't_*.sh' | sort)
for t in $tests; do
    if [ -n "$pattern" ] && [ "$pattern" != "--list" ]; then
        case "$(basename "$t")" in
            *"$pattern"*) ;;
            *) continue ;;
        esac
    fi
    RAN=$((RAN+1))
    echo
    echo "=== $(basename "$t") ==="
    # Run each test inside the chroot sandbox (run_in_sandbox from harness).
    out=$(bash -c '. "'"$TEST_DIR"'/lib/harness.sh"; run_in_sandbox "'"$t"'"' 2>&1)
    rc=$?
    echo "$out"
    line=$(echo "$out" | grep -oE '\[pass=[0-9]+ fail=[0-9]+ xfail=[0-9]+ xpass=[0-9]+ skip=[0-9]+\]' | tail -1)
    if [ -n "$line" ]; then
        pass=$(get_val "$line" pass)
        fail=$(get_val "$line" fail)
        TOTAL_PASS=$((TOTAL_PASS + pass))
        TOTAL_FAIL=$((TOTAL_FAIL + fail))
        TOTAL_XFAIL=$((TOTAL_XFAIL + $(get_val "$line" xfail)))
        TOTAL_XPASS=$((TOTAL_XPASS + $(get_val "$line" xpass)))
        TOTAL_SKIP=$((TOTAL_SKIP + $(get_val "$line" skip)))
        if [ "$rc" -ne 0 ] && [ "$fail" -eq 0 ]; then
            echo "  ✗ test process exited with status $rc"
            TOTAL_FAIL=$((TOTAL_FAIL + 1))
        fi
    else
        echo "  ✗ test produced no summary (exit status $rc)"
        TOTAL_FAIL=$((TOTAL_FAIL + 1))
    fi
done

echo
echo "========================"
echo "Files run : $RAN"
echo "PASS      : $TOTAL_PASS"
echo "FAIL      : $TOTAL_FAIL"
echo "XFAIL     : $TOTAL_XFAIL  (known-bug, expected to fail)"
echo "XPASS     : $TOTAL_XPASS  (xfail passed — bug may be fixed!)"
echo "SKIP      : $TOTAL_SKIP"
echo "========================"
# Sweep any sandbox/namespace leftovers from interrupted tests.
chmod -R u+rwx "$HOME/.ovws-test" "$HOME/.ovws/home" "$HOME/.ovws/tmp" 2>/dev/null || true
rm -rf "$HOME/.ovws-test" "$HOME/.ovws/home" "$HOME/.ovws/tmp" 2>/dev/null || true
[ "$TOTAL_FAIL" -eq 0 ]
