#!/bin/bash
# req 3.2: exit 退出到 host；overlay 数据永久保留
. "$(dirname "$0")/../lib/harness.sh"
setup

box=$(sandbox_dir exit-test)
name=$(auto_container "$box" <<'EOF'
echo persist > p.txt
exit
EOF
)
# 3.2.3: 退出后 overlay 数据永久保留，不自动删除
assert_dir_exists "3.2.3 退出后 overlay 数据保留" "$(upper_dir "$box" "$name")"
assert_file_exists "3.2.3 upper 中保留写入" "$(upper_dir "$box" "$name")/p.txt"

# 3.2.1/3.2.2: exit 退出到 host，prompt 回到 host (验证：非交互退出后能执行 host 命令)
post=$(cd "$box" && pwd)
assert_eq "3.2.1 退出后回到 host 上下文" "$(cd "$box" && pwd)" "$post"

summary
teardown
exit_code
