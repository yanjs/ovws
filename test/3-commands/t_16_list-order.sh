#!/bin/bash
# req 3.3: list 按创建时间排序；时间可解析
. "$(dirname "$0")/../lib/harness.sh"
setup

box=$(sandbox_dir list-order)
n1=$(auto_container "$box" <<'EOF'
exit
EOF
)
sleep 1
n2=$(auto_container "$box" <<'EOF'
exit
EOF
)

listed=$(cd "$box" && ovws list 2>/dev/null || true)
first=$(echo "$listed" | awk 'NR==1{print $1}')
second=$(echo "$listed" | awk 'NR==2{print $1}')
assert_eq "3.3 list 按创建时间先旧后新 (第一)" "$n1" "$first"
assert_eq "3.3 list 按创建时间先旧后新 (第二)" "$n2" "$second"

# 时间列非 unknown（沙箱有 GNU date）
t1=$(echo "$listed" | awk 'NR==1{$1=""; print substr($0,2)}')
assert_neq "3.3 list 显示可读时间" "unknown" "$t1"

summary
teardown
exit_code
