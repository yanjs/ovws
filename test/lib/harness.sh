#!/bin/bash
# harness.sh — shared primitives for ovws tests.
# Each test file is independently runnable: `bash test/<section>/<file>.sh`.
#
# SAFETY MODEL: tests run inside a chroot sandbox wrapped by an outer user
# namespace (unshare --user --mount --map-root-user + self-bind + chroot).
# All writes — $HOME, /etc, /tmp, /usr, even bugs that would leak outside
# $OVWS_ROOT — land inside the sandbox. The real host filesystem is never
# touched. ovws runs with OVWS_INNERNS=1 so it reuses the outer userns
# and only takes a mount namespace (see ovws:161-169).

set -uo pipefail

HARNESS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$HARNESS_DIR/../.." && pwd)"
# OVWS_BIN resolves via PATH (works both on host and inside the chroot sandbox,
# where /ovws-bin/ovws is on PATH). Don't use an absolute host path.
OVWS_BIN="ovws"
# On host, make `ovws` findable via PATH (harmless extra entry in chroot).
case ":$PATH:" in *":$REPO_ROOT:"*) ;; *) export PATH="$REPO_ROOT:$PATH" ;; esac

# Test user inside the sandbox chroot — derived from the invoking user so the
# harness carries no hardcoded username. HOME inside the chroot is
# /home/$TEST_USER. These are exported so runner-inner (a child process) and
# the chroot's /etc/passwd use the same values.
TEST_USER="${TEST_USER:-$(id -un)}"
TEST_UID="${TEST_UID:-$(id -u)}"
TEST_GID="${TEST_GID:-$(id -g)}"
TEST_HOME="/home/$TEST_USER"
export TEST_USER TEST_UID TEST_GID TEST_HOME

# Sandbox root (the chroot). One per test-file process.
SANDBOX="${SANDBOX:-$HOME/.ovws-test/sandbox-$$}"
export OVWS_TEST=1

PASS=0
FAIL=0
XFAIL=0
XPASS=0
SKIP=0

# --- sandbox setup/teardown ---

# Build the chroot skeleton: bind-ro system dirs, self-bind to make / a
# mount point, stage ovws + lib. Called once per test-file by run_in_sandbox.
_build_sandbox() {
    rm -rf "$SANDBOX"
    # /run is NOT bound from host, so test file + harness live there
    # (test sources `../lib/harness.sh` from /run/test.sh → /run/lib).
    mkdir -p "$SANDBOX/bin" "$SANDBOX/lib" "$SANDBOX/lib64" "$SANDBOX/usr" \
             "$SANDBOX/etc" "$SANDBOX/$TEST_HOME" "$SANDBOX/tmp" \
             "$SANDBOX/var/tmp" "$SANDBOX/dev" "$SANDBOX/proc" \
             "$SANDBOX/run/lib" "$SANDBOX/run/t" "$SANDBOX/ovws-bin/lib"
    echo "$TEST_USER:x:$TEST_UID:$TEST_GID::$TEST_HOME:/bin/bash" > "$SANDBOX/etc/passwd"
    echo "$TEST_USER:x:$TEST_GID:" > "$SANDBOX/etc/group"
    cp "$REPO_ROOT/ovws" "$SANDBOX/ovws-bin/ovws"
    cp "$REPO_ROOT"/lib/*.py "$SANDBOX/ovws-bin/lib/"
    cp "$HARNESS_DIR/harness.sh" "$SANDBOX/run/lib/harness.sh"
    chmod +x "$SANDBOX/ovws-bin/ovws"
}

# setup: called by each test file at the start. Creates a fresh sandbox
# subdir (TEMP_ROOT) and a capture file. The chroot itself is provided by
# run_in_sandbox (which wraps this whole test file).
setup() {
    rm -rf "$SANDBOX$TEST_HOME/sandbox"
    mkdir -p "$SANDBOX$TEST_HOME/sandbox"
    OVWS_CAPTURE="$(mktemp)"
    export OVWS_CAPTURE
}

teardown() {
    # Relax perms (tests may chmod 555 dirs) then clean the per-test sandbox
    # subdir. The chroot's ~/.ovws lives under the sandbox home too.
    chmod -R u+w "$SANDBOX$TEST_HOME/sandbox" "$SANDBOX$TEST_HOME/.ovws" 2>/dev/null || true
    rm -rf "$SANDBOX$TEST_HOME/sandbox" "$SANDBOX$TEST_HOME/.ovws" 2>/dev/null || true
    rm -f "$OVWS_CAPTURE" 2>/dev/null || true
}

# run_in_sandbox <test-file>: build sandbox, chroot in, run the test file,
# then tear down mounts. Prints the test's own output.
run_in_sandbox() {
    local test_file="$1"
    local test_abs; test_abs="$(abs_path "$test_file")"
    _build_sandbox
    _write_runner "$SANDBOX"
    cp "$test_abs" "$SANDBOX/run/t/test.sh"
    chmod +x "$SANDBOX/run/t/test.sh"
    export SANDBOX TEST_USER TEST_UID TEST_GID TEST_HOME
    unshare --user --mount --map-root-user bash "$SANDBOX/run/runner-inner.sh"
    local rc=$?
    chmod -R u+rwx "$SANDBOX" 2>/dev/null || true
    rm -rf "$SANDBOX" 2>/dev/null || true
    rmdir "$HOME/.ovws-test" 2>/dev/null || true
    return $rc
}

# _write_runner <sandbox>: emit the in-sandbox runner script. Kept as a
# separate file to avoid quote-escaping hell with nested bash -c strings.
_write_runner() {
    local sb="$1"
    cat > "$sb/run/runner-inner.sh" <<'EOF'
#!/bin/bash
set +e
SB="$1"  # not used; SANDBOX inherited via env
mount --bind "$SANDBOX" "$SANDBOX" 2>/dev/null || true
for d in bin usr lib lib64; do
    mount --bind -o ro "/$d" "$SANDBOX/$d" 2>/dev/null || true
done
# req 4.8: bind host device nodes (userns 内 mknod 不可靠, 且 2>/dev/null
# 在节点缺失时会落成普通文件)
for dev in null zero random urandom; do
    if [ -c "/dev/$dev" ]; then
        touch "$SANDBOX/dev/$dev" 2>/dev/null || true
        mount --bind "/dev/$dev" "$SANDBOX/dev/$dev" 2>/dev/null || true
    fi
done
chroot "$SANDBOX" /bin/bash -c '
    set +e
    mount --make-rprivate /
    export PATH=/ovws-bin:/bin:/usr/bin
    export OVWS_INNERNS=1
    export OVWS_IN_CHROOT=1
    export HOME="$TEST_HOME"
    cd "$TEST_HOME/sandbox" 2>/dev/null || cd /
    bash /run/t/test.sh
    rc=$?
    exit $rc
'
rc=$?
for d in bin usr lib lib64; do umount "$SANDBOX/$d" 2>/dev/null || true; done
for dev in null zero random urandom; do umount "$SANDBOX/dev/$dev" 2>/dev/null || true; done
umount "$SANDBOX" 2>/dev/null || true
exit $rc
EOF
    chmod +x "$sb/run/runner-inner.sh"
}

# --- container helpers (run inside the chroot, where $HOME=/home/$TEST_USER) ---

abs_path() { ( cd "$1" 2>/dev/null && pwd ) || echo "$1"; }

# Whether we're running as mapped-root inside the sandbox (uid 0 with
# CAP_DAC_OVERRIDE). Permission-bit tests (555 dirs) can't be exercised
# meaningfully in this state — they need a non-privileged uid.
is_privileged() { [ "$(id -u)" -eq 0 ]; }

# perm_assert <desc> <cmd...>: run a host-side permission assertion. If we're
# mapped-root in the sandbox, the 555/readonly-bit semantics don't apply
# (CAP_DAC_OVERRIDE bypasses them) — skip instead of false-failing. On a real
# non-root host, run the command normally.
perm_cmd() {
    if is_privileged; then
        skip "$1 (沙箱 mapped-root 下权限位语义不适用)"
        return 0
    fi
    shift
    "$@"
}

# sandbox_dir <name>: fresh subdir under the per-test sandbox.
sandbox_dir() {
    local d="$HOME/sandbox/$1"
    mkdir -p "$d"
    echo "$d"
}

# auto_container <sandboxdir>: enter an auto-named container, stdin = commands.
# Returns the generated container name on stdout; container stdout → $OVWS_CAPTURE.
auto_container() {
    local box="$1"; shift
    : > "$OVWS_CAPTURE"
    ( cd "$box" && timeout "${OVWS_TIMEOUT:-20}" ovws enter "$@" ) >"$OVWS_CAPTURE" 2>&1 || true
    cd "$box" && ovws list 2>/dev/null | while read -r n _; do echo "$n"; done | tail -1
}

capture() { cat "$OVWS_CAPTURE" 2>/dev/null; }

reenter() {
    local box="$1" name="$2"
    : > "$OVWS_CAPTURE"
    ( cd "$box" && timeout "${OVWS_TIMEOUT:-20}" ovws enter "$name" ) >"$OVWS_CAPTURE" 2>&1 || true
}

upper_dir() {
    local box="$1" name="$2"
    local abs; abs="$(cd "$box" && pwd)"
    echo "$HOME/.ovws${abs}/containers/$name/upper"
}

ns_dir() {
    local box="$1"
    local abs; abs="$(cd "$box" && pwd)"
    echo "$HOME/.ovws${abs}/containers"
}

# --- assertions ---

_pass() { PASS=$((PASS+1)); echo "  ✓ $1"; }
_fail() { FAIL=$((FAIL+1)); echo "  ✗ $1"; }

assert_eq() {
    local desc="$1" expected="$2" actual="$3"
    if [ "$actual" = "$expected" ]; then _pass "$desc"
    else _fail "$desc (expected: '$expected', got: '$actual')"; fi
}

assert_neq() {
    local desc="$1" not_expected="$2" actual="$3"
    if [ "$actual" != "$not_expected" ]; then _pass "$desc"
    else _fail "$desc (should not equal: '$not_expected')"; fi
}

assert_contains() {
    local desc="$1" needle="$2" haystack="$3"
    if printf '%s' "$haystack" | grep -qF -- "$needle"; then _pass "$desc"
    else _fail "$desc (expected to contain: '$needle')"; fi
}

assert_not_contains() {
    local desc="$1" needle="$2" haystack="$3"
    if ! printf '%s' "$haystack" | grep -qF -- "$needle"; then _pass "$desc"
    else _fail "$desc (should not contain: '$needle')"; fi
}

assert_file_exists() {
    local desc="$1" path="$2"
    if [ -f "$path" ]; then _pass "$desc"; else _fail "$desc (file not found: $path)"; fi
}
assert_dir_exists() {
    local desc="$1" path="$2"
    if [ -d "$path" ]; then _pass "$desc"; else _fail "$desc (dir not found: $path)"; fi
}
assert_not_exist() {
    local desc="$1" path="$2"
    if [ ! -e "$path" ]; then _pass "$desc"; else _fail "$desc (should not exist: $path)"; fi
}
assert_rc() {
    local desc="$1" expected_rc="$2" actual_rc="$3"
    if [ "$actual_rc" = "$expected_rc" ]; then _pass "$desc"
    else _fail "$desc (expected rc=$expected_rc, got $actual_rc)"; fi
}

xfail() {
    local reason="$1"; shift
    local before_fail=$FAIL
    "$@" >/dev/null 2>&1
    local after_fail=$FAIL
    if [ "$after_fail" -gt "$before_fail" ]; then
        XFAIL=$((XFAIL+1)); FAIL=$((FAIL-1))
        echo "  ~ XFAIL $reason"
    else
        XPASS=$((XPASS+1))
        echo "  ! XPASS $reason (bug may be fixed?)"
    fi
}

skip() {
    SKIP=$((SKIP+1))
    echo "  - SKIP $1"
}

summary() {
    echo "  [pass=$PASS fail=$FAIL xfail=$XFAIL xpass=$XPASS skip=$SKIP]"
}

exit_code() {
    [ "$FAIL" -eq 0 ]
}
