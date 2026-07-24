#!/bin/bash
# req 5.4: 可写性判定 — mkdir/mv/删除取决于父目录可写性
# 注: 这些是 host 侧权限位测试; 沙箱内进程是 mapped-root (CAP_DAC_OVERRIDE),
# 555 语义不适用 → is_privileged 时 perm_cmd 跳过而非误报失败。
. "$(dirname "$0")/../lib/harness.sh"
setup

box=$(sandbox_dir writability)
mkdir -p "$box/parent-w" "$box/parent-ro"
echo "del" > "$box/parent-w/del.txt"
echo "del" > "$box/parent-ro/del.txt"
chmod 555 "$box/parent-ro"
echo "src" > "$box/src-file"

# 5.4.1
if ! is_privileged; then
    mkdir "$box/parent-w/newdir" 2>/dev/null && _pass "5.4.1 父目录可写时 mkdir 成功" || _fail "5.4.1 父目录可写时 mkdir 应成功"
    mkdir "$box/parent-ro/newdir" 2>/dev/null && _fail "5.4.1 父目录只读时 mkdir 应失败" || _pass "5.4.1 父目录只读时 mkdir 失败"
else
    skip "5.4.1 权限位语义 (沙箱 mapped-root 下不适用)"
fi

# 5.4.2
if ! is_privileged; then
    mv "$box/src-file" "$box/parent-w/dst" 2>/dev/null && _pass "5.4.2 父目录可写时 mv 成功" || _fail "5.4.2 父目录可写时 mv 应成功"
    echo "src" > "$box/src-file"
    mv "$box/src-file" "$box/parent-ro/dst" 2>/dev/null && _fail "5.4.2 父目录只读时 mv 应失败" || _pass "5.4.2 父目录只读时 mv 失败"
else
    skip "5.4.2 权限位语义 (沙箱 mapped-root 下不适用)"
fi

# 5.4.3
if ! is_privileged; then
    rm -f "$box/parent-w/del.txt" 2>/dev/null && _pass "5.4.3 父目录可写时删除成功" || _fail "5.4.3 父目录可写时删除应成功"
    rm -f "$box/parent-ro/del.txt" 2>/dev/null && _fail "5.4.3 父目录只读时删除应失败" || _pass "5.4.3 父目录只读时删除失败"
else
    skip "5.4.3 权限位语义 (沙箱 mapped-root 下不适用)"
fi

chmod 755 "$box/parent-ro"
summary
teardown
exit_code
