#!/bin/bash
# req 5.1.1: 拒绝恰好挂在 $OVWS_ROOT 上的 mount（不仅是子路径）
. "$(dirname "$0")/../lib/harness.sh"
setup

# 静态确认匹配逻辑含精确 root（沙箱内难构造 self-mount）
src=$(cat /ovws-bin/ovws)
assert_contains "5.1.1 检测恰好等于 root_dir 的挂载" '"$root_dir"|"$root_dir/"*' "$src"

# Podman/真实环境由 runner-user 覆盖子路径 mount；此处若能 bind 到 box 自身则再验
box=$(sandbox_dir mount-at-root)
if ! is_privileged && mount --bind "$box" "$box" 2>/dev/null; then
    res=$(cd "$box" && ovws enter 2>&1 || true)
    assert_contains "5.1.1 根目录自身为 mount 时拒绝" "mount points" "$(echo "$res" | tr 'A-Z' 'a-z')"
    umount "$box" 2>/dev/null || true
else
    skip "5.1.1 无法 bind 到 root 自身 (环境限制；模式已静态覆盖)"
fi

summary
teardown
exit_code
