#!/bin/bash
# req 4.7.3: Whiteout 处理 — 删除的文件归类为"删除"，安全确认同样适用
. "$(dirname "$0")/../lib/harness.sh"
setup

box=$(sandbox_dir merge-whiteout)
echo "host-del" > "$box/del.txt"
name=$(auto_container "$box" <<'EOF'
rm -f del.txt
exit
EOF
)

# 列出变化应含删除项
lst=$(printf 'n\n' | (cd "$box" && ovws merge "$name") 2>&1 || true)
assert_contains "4.7.3 whiteout 归类为删除" "delete" "$(echo "$lst" | tr 'A-Z' 'a-z')"

# 确认后真正删除
acc=$(printf 'y\n' | (cd "$box" && ovws merge "$name" 2>&1; true) 2>&1 || true)
# merge 已应用：del.txt 应被删除
assert_not_exist "4.7.3 确认后 host 文件被删除" "$box/del.txt"

summary
teardown
exit_code
