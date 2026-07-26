#!/bin/bash
# req 5.5.2: merge 必须在 enter root 执行，子目录拒绝
. "$(dirname "$0")/../lib/harness.sh"
setup

box=$(sandbox_dir merge-root)
name=$(auto_container "$box" <<'EOF'
echo data > d.txt
exit
EOF
)

mkdir -p "$box/sub"
out=$(printf 'y\n' | (cd "$box/sub" && ovws merge "$name") 2>&1 || true)
assert_contains "5.5.2 子目录 merge 被拒绝" "enter root" "$(echo "$out" | tr 'A-Z' 'a-z')"
assert_dir_exists "5.5.2 拒绝后保留容器" "$(ns_dir "$box")/$name"
assert_not_exist "5.5.2 未误写入 host" "$box/d.txt"

# 从正确 root 可 merge
out2=$(cd "$box" && ovws merge -y "$name" 2>&1 || true)
assert_contains "5.5.2 从 enter root merge 成功" "Merge complete" "$out2"
assert_file_exists "5.5.2 host 收到文件" "$box/d.txt"

summary
teardown
exit_code
