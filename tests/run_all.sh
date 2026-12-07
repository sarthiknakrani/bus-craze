#!/usr/bin/env bash
# Headless test suite runner for Bus Fever Party clone
#
# Every test is a `extends SceneTree` script that ends in quit(n). A failed
# GDScript assert() or a runtime error aborts the function BEFORE quit() runs,
# so the SceneTree main loop spins forever and the test never exits. This
# runner therefore wraps every invocation in a hard timeout and treats a
# timeout as a failure - without it the suite never finishes (it used to hang
# on the 3rd file, test_all_geometric_tracks_qa.gd).
set -u

TOTAL=0
PASSED=0
FAILED=0
TIMED_OUT=0
FAILED_TESTS=()
TIMEOUT_TESTS=()

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

# Seconds a single test may run before it is killed. Raise with TEST_TIMEOUT.
TEST_TIMEOUT="${TEST_TIMEOUT:-120}"
LOG_DIR="${TEST_LOG_DIR:-$(mktemp -d "${TMPDIR:-/tmp}/busparty_test_logs.XXXXXX")}"
mkdir -p "$LOG_DIR" || exit 1
LOG_DIR="$(cd "$LOG_DIR" && pwd)" || exit 1
SAVE_DIR="$(mktemp -d "$LOG_DIR/saves.XXXXXX")" || exit 1
# Each test gets a fresh save path; never modify the player's real save.
TEST_FILES=()
if [ "$#" -gt 0 ]; then
    for arg in "$@"; do
        name="$(basename "$arg")"
        case "$name" in test_*.gd) ;; *) echo "Invalid test: $arg" >&2; exit 2 ;; esac
        [ -f "$SCRIPT_DIR/$name" ] || { echo "Missing test: $arg" >&2; exit 2; }
        TEST_FILES+=("$SCRIPT_DIR/$name")
    done
else
    while IFS= read -r path; do
        TEST_FILES+=("$path")
    done < <(find "$SCRIPT_DIR" -maxdepth 1 -name "test_*.gd" | sort)
fi

echo "=========================================================="
echo "=== Running Bus Party Headless Test Suite (timeout ${TEST_TIMEOUT}s/test) ==="
echo "=========================================================="

while IFS= read -r test_path; do
    [ -z "$test_path" ] && continue
    test_file=$(basename "$test_path")

    TOTAL=$((TOTAL + 1))
    printf "[%2d] Running tests/%-36s " "$TOTAL" "$test_file..."

    log="$LOG_DIR/${test_file%.gd}.log"
    # perl's alarm() gives us a portable timeout - macOS has no timeout(1).
    # NOTE: the timeout must be pulled off @ARGV into a variable first; writing
    # `alarm shift @ARGV` silently drops the child's output.
    if BUSPARTY_TEST_SAVE_PATH="$SAVE_DIR/${test_file%.gd}.cfg" \
        perl -e 'my $t = shift @ARGV; alarm $t; exec @ARGV' "$TEST_TIMEOUT" \
        godot --headless --path "$PROJECT_DIR" --script "res://tests/$test_file" \
        < /dev/null > "$log" 2>&1; then
        # Exit code 0 is not enough: some tests print [FAIL] lines and still
        # exit 0. Treat any [FAIL] in the output as a failure.
        if grep -Eq '\[FAIL\]|SCRIPT ERROR:|Parse Error:' "$log"; then
            echo "FAIL (assertion or script error in log)"
            FAILED=$((FAILED + 1))
            FAILED_TESTS+=("tests/$test_file")
        else
            echo "PASS"
            PASSED=$((PASSED + 1))
        fi
    else
        rc=$?
        if [ "$rc" -eq 142 ] || [ "$rc" -eq 124 ]; then
            echo "TIMEOUT (${TEST_TIMEOUT}s)"
            TIMED_OUT=$((TIMED_OUT + 1))
            TIMEOUT_TESTS+=("tests/$test_file")
        else
            echo "FAIL (exit $rc)"
            FAILED=$((FAILED + 1))
            FAILED_TESTS+=("tests/$test_file")
        fi
    fi
done < <(printf '%s\n' "${TEST_FILES[@]}")

echo "=========================================================="
echo "=== Summary: $PASSED / $TOTAL passed, $FAILED failed, $TIMED_OUT timed out ==="
echo "=== Logs: $LOG_DIR ==="
echo "=========================================================="

if [ $FAILED -gt 0 ]; then
    echo "Failing tests:"
    for ft in "${FAILED_TESTS[@]}"; do
        echo "  - $ft"
    done
fi

if [ $TIMED_OUT -gt 0 ]; then
    echo "Timed out (likely a failed assert that never reached quit()):"
    for ft in "${TIMEOUT_TESTS[@]}"; do
        echo "  - $ft"
    done
fi

[ $FAILED -gt 0 ] && exit 1
[ $TIMED_OUT -gt 0 ] && exit 2
exit 0
