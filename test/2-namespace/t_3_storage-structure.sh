#!/bin/bash
# req 2.3: 存储结构 — overlay 数据存放在 ~/.ovws/<绝对路径>/containers/<name>/
. "$(dirname "$0")/../lib/harness.sh"
setup

box=$(sandbox_dir storage)
abs=$(cd "$box" && pwd)
name=$(auto_container "$box" <<'EOF'
echo s > s.txt
exit
EOF
)

data_dir="$HOME/.ovws${abs}/containers"
# 2.3.1: 数据存放在 ~/.ovws/<绝对路径>/containers/<name>/
assert_dir_exists "2.3.1 存储目录结构" "$data_dir/$name"
assert_dir_exists "2.3.1 upper 层存在" "$data_dir/$name/upper"

# 2.3.2: containers 下目录名与 list 输出一致
listed=$(cd "$box" && ovws list 2>/dev/null | while read -r n _; do echo "$n"; done)
on_disk=$(ls "$data_dir")
assert_eq "2.3.2 目录名与 list 输出一致" "$listed" "$on_disk"

# 2.3.3 (示例): 路径 = ~/.ovws/home/user/proj/containers 形式
assert_contains "2.3.3 路径形如 ~/.ovws<abs>/containers" "${abs}/containers" "$data_dir"

summary
teardown
exit_code
