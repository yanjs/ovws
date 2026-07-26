#!/bin/bash
# Optional Podman wrapper for running the test suite on a native Linux tmpfs.
set -euo pipefail

TEST_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$TEST_DIR/.." && pwd)"
IMAGE="${OVWS_PODMAN_IMAGE:-localhost/ovws-test:latest}"
build=true
run=true

usage() {
    cat <<EOF
Usage: bash test/podman.sh [--build-only | --no-build] [test-filter]

Build and run the ovws test suite in an optional Podman environment.
The test-filter is passed to test/runner.sh (for example: merge-basic).

Environment:
  OVWS_PODMAN_IMAGE  Image name (default: $IMAGE)
  OVWS_TIMEOUT       Per-enter timeout passed to the test suite
EOF
}

case "${1:-}" in
    --help|-h)
        usage
        exit 0
        ;;
    --build-only)
        run=false
        shift
        ;;
    --no-build)
        build=false
        shift
        ;;
esac

if [ "$#" -gt 1 ]; then
    usage >&2
    exit 2
fi

if ! command -v podman >/dev/null 2>&1; then
    echo "Error: podman is not installed. It is optional and only needed for this test wrapper." >&2
    exit 1
fi

if [ "$(id -u)" -ne 0 ]; then
    current_user="$(id -un)"
    if ! grep -q "^${current_user}:" /etc/subuid 2>/dev/null \
        || ! grep -q "^${current_user}:" /etc/subgid 2>/dev/null; then
        cat >&2 <<EOF
Error: rootless Podman has no subordinate UID/GID range for '$current_user'.
Configure /etc/subuid and /etc/subgid, then run 'podman system migrate'.
See: https://docs.podman.io/en/latest/markdown/podman.1.html#rootless-mode
EOF
        exit 1
    fi
fi

if $build; then
    podman build \
        --file "$TEST_DIR/Containerfile.podman" \
        --tag "$IMAGE" \
        "$TEST_DIR"
fi

if $run; then
    podman_args=(
        run --rm
        --privileged
        --security-opt label=disable
        --user root
        --tmpfs /home/tester:rw,exec,dev,suid,size=1g,mode=0700
        --volume "$REPO_ROOT:/src:ro"
    )
    if [ -n "${OVWS_TIMEOUT:-}" ]; then
        podman_args+=(--env "OVWS_TIMEOUT=$OVWS_TIMEOUT")
    fi

    test_args=()
    [ "$#" -eq 1 ] && test_args+=("$1")
    podman "${podman_args[@]}" "$IMAGE" bash -c '
        chown tester:tester "$HOME"
        sandbox_rc=0
        setpriv --reuid=tester --regid=tester --init-groups \
            bash test/runner.sh "$@" || sandbox_rc=$?

        user_rc=0
        OVWS_PODMAN_USER_TESTS=1 OVWS_TEST_USER=tester \
            bash test/runner-user.sh "$@" || user_rc=$?

        [ "$sandbox_rc" -eq 0 ] && [ "$user_rc" -eq 0 ]
    ' bash "${test_args[@]}"
fi
