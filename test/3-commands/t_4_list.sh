#!/bin/bash
# req 3.3: ovws list 列出当前 namespace 所有容器，显示名称+创建时间；空时输出空
. "$(dirname "$0")/../lib/harness.sh"
setup

box=$(sandbox_dir list-test)
# 3.3.3: 空 namespace 输出空列表
empty=$(cd "$box" && ovws list 2>/dev/null || true)
assert_eq "3.3.3 空 namespace 输出空列表" "" "$empty"

n=$(auto_container "$box" <<'EOF'
echo x > x.txt
exit
EOF
)
# 3.3.1: 列出当前 namespace 下所有容器
out=$(cd "$box" && ovws list 2>/dev/null || true)
assert_contains "3.3.1 list 含已创建容器" "$n" "$out"
# 3.3.2: 每个容器显示 名称 + 创建时间
assert_contains "3.3.2 list 显示创建时间" "2026" "$out" || \
assert_contains "3.3.2 list 显示创建时间(年份段)" "20" "$out"

summary
teardown
exit_code
