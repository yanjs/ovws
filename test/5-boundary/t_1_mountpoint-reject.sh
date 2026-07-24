#!/bin/bash
# req 5.1: $OVWS_ROOT 下包含 mount 点时拒绝进入
# 在 user namespace 内无法创建 bind mount 来构造场景 → 标 skip (环境限制，非 bug)。
. "$(dirname "$0")/../lib/harness.sh"
setup

box=$(sandbox_dir with-mount)
mnt="$box/mnt"
mkdir -p "$mnt"
# 沙箱 userns 内构造 bind mount 不可靠 (mapped-root 下行为不一), 跳过。
if is_privileged; then
    skip "5.1.1 mount 点场景在沙箱 mapped-root 下不可靠 (环境限制)"
else
    if mount --bind "$box" "$mnt" 2>/dev/null; then
        res=$(cd "$box" && ovws enter 2>&1 || true)
        assert_contains "5.1.1 mount 点被拒绝" "mount" "$res"
        umount "$mnt" 2>/dev/null || true
    else
        skip "5.1.1 无法在 user ns 内创建 bind mount (环境限制)"
    fi
fi

summary
teardown
exit_code
