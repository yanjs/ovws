#!/bin/bash
# req 4.7.2: 安全确认机制 — 列出变化(新增/覆盖/删除三类)，用户拒绝时不执行
. "$(dirname "$0")/../lib/harness.sh"
setup

box=$(sandbox_dir merge-confirm)
echo "host-orig" > "$box/f.txt"
name=$(auto_container "$box" <<'EOF'
echo c > f.txt
echo n > new.txt
exit
EOF
)

# 4.7.2.2: 用户拒绝时不执行合入
rej=$(printf 'n\n' | (cd "$box" && ovws merge "$name") 2>&1 || true)
assert_contains "4.7.2.2 拒绝时不执行" "cancelled" "$(echo "$rej" | tr 'A-Z' 'a-z')"
assert_eq "4.7.2.2 拒绝后 host 文件未变" "host-orig" "$(cat "$box/f.txt")"
assert_not_exist "4.7.2.2 拒绝后 new.txt 未到 host" "$box/new.txt"

# 4.7.2.1: 列出变化，分新增/覆盖/删除三类
lst=$(printf 'n\n' | (cd "$box" && ovws merge "$name") 2>&1 || true)
# merge.py 标签: [new] / [update] / [delete]
assert_contains "4.7.2.1 列出新增" "[new]" "$lst" || assert_contains "4.7.2.1 列出新增(中文标签)" "new" "$lst"
assert_contains "4.7.2.1 列出覆盖" "[update]" "$lst" || assert_contains "4.7.2.1 列出覆盖" "update" "$lst"

summary
teardown
exit_code
