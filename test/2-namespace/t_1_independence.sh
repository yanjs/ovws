#!/bin/bash
# req 2.1: 名称空间独立性 — 不同目录互不可见，list/merge 只在本 namespace 查找
. "$(dirname "$0")/../lib/harness.sh"
setup

box_a=$(sandbox_dir ns-a)
box_b=$(sandbox_dir ns-b)

# 2.1.1: 在 ns-a 创建一个容器，ns-b 看不到
name=$(auto_container "$box_a" <<'EOF'
echo a > a.txt
exit
EOF
)
assert_neq "2.1.1 ns-a 创建了容器" "" "$name"

list_a=$(cd "$box_a" && ovws list 2>/dev/null || true)
list_b=$(cd "$box_b" && ovws list 2>/dev/null || true)
assert_contains "2.1.1 ns-a 能看到自己创建的容器" "$name" "$list_a"
assert_not_contains "2.1.1 ns-b 看不到 ns-a 的容器" "$name" "$list_b"

# 2.1.2: list 只列出当前 namespace
assert_contains "2.1.2 list 限定本 namespace" "$name" "$list_a"
assert_not_contains "2.1.2 list 不含其他 namespace" "ns-b" "$list_a"

# 2.1.3: merge 只在当前 namespace 查找 — ns-b merge ns-a 的容器应报 not found
res=$(cd "$box_b" && ovws merge "$name" 2>&1 || true)
assert_contains "2.1.3 merge 跨 namespace 报 not found" "not found" "$res"

summary
teardown
exit_code
