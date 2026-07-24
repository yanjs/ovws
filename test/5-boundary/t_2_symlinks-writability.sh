#!/bin/bash
# req 5.2: 符号链接的可写性取决于被指向目标的可写性
. "$(dirname "$0")/../lib/harness.sh"
setup

box=$(sandbox_dir symlink-test)
mkdir -p "$box/target-writable" "$box/target-readonly"
chmod 555 "$box/target-readonly"
ln -sf "$box/target-writable" "$box/link-w"
ln -sf "$box/target-readonly" "$box/link-ro"

# 5.2.2: 指向可写目录的符号链接可写入 (host 侧验证)
if touch "$box/link-w/test-file" 2>/dev/null; then
    _pass "5.2.2 指向可写目录的符号链接可写入"
    rm -f "$box/link-w/test-file"
else
    _fail "5.2.2 指向可写目录的符号链接应可写入"
fi
# 5.2.3: 指向只读目录的符号链接不可写入 (权限位测试, 沙箱 mapped-root 下跳过)
if ! is_privileged; then
    if touch "$box/link-ro/test-file" 2>/dev/null; then
        _fail "5.2.3 指向只读目录的符号链接应不可写入"
    else
        _pass "5.2.3 指向只读目录的符号链接不可写入"
    fi
else
    skip "5.2.3 权限位语义 (沙箱 mapped-root 下不适用)"
fi

# 5.2.1: 符号链接可写性 = 目标可写性 (sanity: 两链接目标 perms 已设置)
chmod 755 "$box/target-readonly"

summary
teardown
exit_code
