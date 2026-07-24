#!/bin/bash
# req 4.6: ~/.ovws/ 存放进入过的 container 的 overlay 数据，彼此独立
. "$(dirname "$0")/../lib/harness.sh"
setup

box=$(sandbox_dir store)
n1=$(auto_container "$box" <<'EOF'
echo a > a.txt
exit
EOF
)
n2=$(auto_container "$box" <<'EOF'
echo b > b.txt
exit
EOF
)
# 4.6.1: ~/.ovws/ 存在且有数据
assert_dir_exists "4.6.1 ~/.ovws 存在" "$HOME/.ovws"
# 4.6.2: 每个 container 数据彼此独立 (upper 层各自只含自己的文件)
assert_file_exists "4.6.2 container1 upper 独立" "$(upper_dir "$box" "$n1")/a.txt"
assert_file_exists "4.6.2 container2 upper 独立" "$(upper_dir "$box" "$n2")/b.txt"
assert_not_exist "4.6.2 container1 upper 不含 container2 写入" "$(upper_dir "$box" "$n1")/b.txt"
assert_not_exist "4.6.2 container2 upper 不含 container1 写入" "$(upper_dir "$box" "$n2")/a.txt"

summary
teardown
exit_code
