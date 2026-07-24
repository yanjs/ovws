#!/bin/bash
# req 3.4: ovws merge <name> 合入 host；不存在时报错
. "$(dirname "$0")/../lib/harness.sh"
setup

box=$(sandbox_dir merge-test)
# 3.4.2: 容器名不存在时报错
res=$(cd "$box" && ovws merge nonexistent 2>&1 || true)
assert_contains "3.4.2 merge 不存在容器报 not found" "not found" "$res"

# 3.4.1: 将指定容器 overlay 合入 host 对应路径
n=$(auto_container "$box" <<'EOF'
echo merged > merged.txt
exit
EOF
)
out=$(printf 'y\n' | (cd "$box" && ovws merge "$n") 2>&1 || true)
assert_contains "3.4.1 merge 应用写入到 host" "Merge complete" "$out"
assert_file_exists "3.4.1 host 收到合入文件" "$box/merged.txt"
assert_eq "3.4.1 合入文件内容正确" "merged" "$(cat "$box/merged.txt")"

summary
teardown
exit_code
