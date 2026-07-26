#!/bin/bash
# runner-user.sh — boundary checks that require a real non-root process.
# Invoked by test/podman.sh after the mapped-root sandbox suite.
set -uo pipefail

if [ "${OVWS_PODMAN_USER_TESTS:-0}" != "1" ]; then
    echo "Error: runner-user.sh is intended for the disposable Podman test environment." >&2
    exit 1
fi
if [ "$(id -u)" -ne 0 ]; then
    echo "Error: runner-user.sh needs container root to prepare mount fixtures." >&2
    exit 1
fi

TEST_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$TEST_DIR/.." && pwd)"
OVWS_BIN="$REPO_ROOT/ovws"
TEST_USER="${OVWS_TEST_USER:-tester}"
TEST_HOME="$(getent passwd "$TEST_USER" | cut -d: -f6)"
BASE="$TEST_HOME/.ovws-user-tests-$$"
pattern="${1:-}"
PASS=0
FAIL=0
MOUNT_FIXTURE=""
ROOT_PROBE="/ovws-root-write-probe-$$"

pass() { PASS=$((PASS + 1)); echo "  ✓ $1"; }
fail() { FAIL=$((FAIL + 1)); echo "  ✗ $1"; }

assert_contains() {
    local description="$1" needle="$2" haystack="$3"
    if printf '%s' "$haystack" | grep -qF -- "$needle"; then
        pass "$description"
    else
        fail "$description (expected to contain: '$needle')"
    fi
}

selected() {
    [ -z "$pattern" ] || [[ "$1" == *"$pattern"* ]]
}

run_user() {
    setpriv --reuid="$TEST_USER" --regid="$TEST_USER" --init-groups \
        env HOME="$TEST_HOME" PATH="$REPO_ROOT:/usr/bin:/bin" "$@"
}

cleanup() {
    if [ -n "$MOUNT_FIXTURE" ]; then
        umount "$MOUNT_FIXTURE" 2>/dev/null || true
    fi
    rm -f "$ROOT_PROBE" 2>/dev/null || true
    chmod -R u+rwx "$BASE" 2>/dev/null || true
    rm -rf "$BASE" "$TEST_HOME/.ovws" 2>/dev/null || true
}
trap cleanup EXIT

mkdir -p "$BASE"
chown "$TEST_USER:$TEST_USER" "$BASE"

if selected "no-root"; then
    echo
    echo "=== user:no-root ==="
    if [ "$(run_user id -u)" -ne 0 ] \
        && run_user "$OVWS_BIN" version >/dev/null \
        && run_user "$OVWS_BIN" list >/dev/null \
        && run_user "$OVWS_BIN" help >/dev/null; then
        pass "3.8 commands run without root or sudo"
    else
        fail "3.8 commands should run without root or sudo"
    fi
fi

if selected "root-readonly"; then
    echo
    echo "=== user:root-readonly ==="
    project="$BASE/root-readonly"
    run_user mkdir -p "$project"
    command="echo x > \"$ROOT_PROBE\" 2>/dev/null && echo '[ROOT_WRITABLE]' || echo '[ROOT_DENIED]'"
    out=$(printf '%s\nexit\n' "$command" | run_user bash -c 'cd "$1" && timeout 20 "$2" enter' _ "$project" "$OVWS_BIN" 2>&1 || true)
    if printf '%s' "$out" | grep -qF "[ROOT_DENIED]" && [ ! -e "$ROOT_PROBE" ]; then
        pass "4.2.2.5 container cannot write to /"
    else
        fail "4.2.2.5 container should not write to /"
    fi
fi

if selected "mountpoint-reject"; then
    echo
    echo "=== user:mountpoint-reject ==="
    project="$BASE/with-mount"
    source_dir="$BASE/mount-source"
    MOUNT_FIXTURE="$project/mnt"
    mkdir -p "$project" "$source_dir" "$MOUNT_FIXTURE"
    chown -R "$TEST_USER:$TEST_USER" "$project" "$source_dir"
    if mount --bind "$source_dir" "$MOUNT_FIXTURE"; then
        out=$(run_user bash -c 'cd "$1" && "$2" enter' _ "$project" "$OVWS_BIN" 2>&1 || true)
        assert_contains "5.1.1 project containing a mount point is rejected" "contains mount points" "$out"
        umount "$MOUNT_FIXTURE" 2>/dev/null || true
        MOUNT_FIXTURE=""
    else
        fail "5.1.1 could not create mount-point fixture"
    fi
fi

if selected "symlinks-writability"; then
    echo
    echo "=== user:symlinks-writability ==="
    symlink_box="$BASE/symlinks"
    run_user mkdir -p "$symlink_box/target-readonly"
    run_user chmod 555 "$symlink_box/target-readonly"
    run_user ln -s "$symlink_box/target-readonly" "$symlink_box/link-readonly"
    if run_user touch "$symlink_box/link-readonly/probe" 2>/dev/null; then
        fail "5.2.3 symlink to a read-only directory should not be writable"
    else
        pass "5.2.3 symlink to a read-only directory is not writable"
    fi
    run_user chmod 755 "$symlink_box/target-readonly"
fi

if selected "writability-rules"; then
    echo
    echo "=== user:writability-rules ==="
    permissions_box="$BASE/permissions"
    run_user mkdir -p "$permissions_box/parent-readonly"
    run_user touch "$permissions_box/parent-readonly/delete-me" "$permissions_box/source"
    run_user chmod 555 "$permissions_box/parent-readonly"

    if run_user mkdir "$permissions_box/parent-readonly/new-directory" 2>/dev/null; then
        fail "5.4.1 mkdir should fail under a read-only parent"
    else
        pass "5.4.1 mkdir fails under a read-only parent"
    fi
    if run_user mv "$permissions_box/source" "$permissions_box/parent-readonly/moved" 2>/dev/null; then
        fail "5.4.2 mv should fail into a read-only parent"
    else
        pass "5.4.2 mv fails into a read-only parent"
    fi
    if run_user rm "$permissions_box/parent-readonly/delete-me" 2>/dev/null; then
        fail "5.4.3 deletion should fail under a read-only parent"
    else
        pass "5.4.3 deletion fails under a read-only parent"
    fi
    run_user chmod 755 "$permissions_box/parent-readonly"
fi

if selected "dev-nodes"; then
    echo
    echo "=== user:dev-nodes ==="
    project="$BASE/dev-nodes"
    run_user mkdir -p "$project"
    command='
if [ -c /dev/null ] && : > /dev/null; then echo "[NULL=ok]"; else echo "[NULL=fail]"; fi
z=$(head -c 8 /dev/zero | wc -c); echo "[ZERO_N=$z]"
u=$(head -c 16 /dev/urandom | wc -c); echo "[URAND_N=$u]"
r=$(head -c 8 /dev/random | wc -c); echo "[RAND_N=$r]"
'
    out=$(printf '%s\nexit\n' "$command" | run_user bash -c 'cd "$1" && timeout 20 "$2" enter' _ "$project" "$OVWS_BIN" 2>&1 || true)
    assert_contains "4.8.1 /dev/null usable" "[NULL=ok]" "$out"
    assert_contains "4.8.2 /dev/zero readable" "[ZERO_N=8]" "$out"
    assert_contains "4.8.3 /dev/urandom readable" "[URAND_N=16]" "$out"
    assert_contains "4.8.4 /dev/random readable" "[RAND_N=8]" "$out"
fi

echo
echo "========================"
echo "User PASS : $PASS"
echo "User FAIL : $FAIL"
echo "========================"
[ "$FAIL" -eq 0 ]
