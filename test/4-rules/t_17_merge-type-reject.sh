#!/bin/bash
# req 4.7.1.4/5: 文件↔目录类型冲突时拒绝 merge，不部分写入
. "$(dirname "$0")/../lib/harness.sh"
setup

box=$(sandbox_dir merge-type)
echo "was-file" > "$box/node"

name=$(auto_container "$box" <<'EOF'
echo touch > marker.txt
exit
EOF
)

# 手工构造 upper 类型冲突（unprivileged overlay 常无法完成 file→dir 替换）
upper="$(upper_dir "$box" "$name")"
rm -f "$upper/node"
mkdir -p "$upper/node"
echo child > "$upper/node/child"

out=$(printf 'y\n' | (cd "$box" && ovws merge "$name") 2>&1 || true)
assert_contains "4.7.1.4 类型冲突拒绝 merge" "type conflict" "$(echo "$out" | tr 'A-Z' 'a-z')"
assert_file_exists "4.7.1.4 host 仍为文件" "$box/node"
assert_eq "4.7.1.4 host 内容未改" "was-file" "$(cat "$box/node")"
assert_not_exist "4.7.1.4 未部分写入 child" "$box/node/child"
assert_dir_exists "4.7.1.4 失败后保留 container" "$(ns_dir "$box")/$name"

summary
teardown
exit_code
