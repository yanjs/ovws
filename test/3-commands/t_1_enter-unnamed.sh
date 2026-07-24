#!/bin/bash
# req 3.1: ovws 等价于 ovws enter；无参数进入并自动生成唯一名称
. "$(dirname "$0")/../lib/harness.sh"
setup

box=$(sandbox_dir enter)

# 3.1.1: ovws 等价于 ovws enter (help lists enter)
help_out=$("$OVWS_BIN" --help 2>&1 || true)
assert_contains "3.1.1 help 含 enter" "enter" "$help_out"

# 3.1.2: 无参数 enter 进入当前目录，生成唯一名称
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
assert_neq "3.1.2 无参数调用进入虚拟环境" "" "$n1"
# 3.1.4: 每次无参数调用生成不同名称
assert_neq "3.1.4 每次生成不同名称" "$n1" "$n2"

# 3.1.3: 自动名在 namespace 内唯一
all=$(cd "$box" && ovws list 2>/dev/null | while read -r n _; do echo "$n"; done)
dup=$(echo "$all" | sort | uniq -d)
assert_eq "3.1.3 自动名 namespace 内唯一" "" "$dup"

summary
teardown
exit_code
