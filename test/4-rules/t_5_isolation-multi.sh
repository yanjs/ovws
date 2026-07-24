#!/bin/bash
# req 4.3.2: 多 container 隔离 — A/B 各自独立，互不可见，看到的都是 host 原始
. "$(dirname "$0")/../lib/harness.sh"
setup

box=$(sandbox_dir iso-multi)
echo "shared-seed" > "$box/common.txt"

# A 创建私有文件
auto_container "$box" <<'EOF'
echo from-A > a-only.txt
echo A-overwrite > common.txt
exit
EOF
# B 创建私有文件，看不到 A 的写入 (re-enter A 的名字? 不, B 是新容器, 看到 host 原始)
auto_container "$box" <<'EOF'
echo "B-sees-common=$(cat common.txt 2>/dev/null)"
echo "B-sees-a-only=$(cat a-only.txt 2>/dev/null || echo MISSING)"
echo from-B > b-only.txt
exit
EOF
b_out=$(capture)
# 4.3.2.3: B 看到 host 的原始文件 (common.txt 仍是 shared-seed)
assert_contains "4.3.2.3 B 看到 host 原始 common" "B-sees-common=shared-seed" "$b_out"
# 4.3.2.1: A 的私有文件 B 看不到
assert_contains "4.3.2.1 B 看不到 A 的私有文件" "B-sees-a-only=MISSING" "$b_out"

# 4.3.2.2: A/B 各自独立写入 — upper 层各自只含自己的写入
# 取两个最新容器名 (A 是倒数第二, B 是倒数第一)
a_name=$(cd "$box" && ovws list 2>/dev/null | while read -r n _; do echo "$n"; done | tail -2 | head -1)
b_name=$(cd "$box" && ovws list 2>/dev/null | while read -r n _; do echo "$n"; done | tail -1)
a_upper=$(upper_dir "$box" "$a_name")
b_upper=$(upper_dir "$box" "$b_name")
assert_file_exists "4.3.2.2 A upper 含 a-only.txt" "$a_upper/a-only.txt"
assert_not_exist "4.3.2.2 A upper 不含 b-only.txt" "$a_upper/b-only.txt"
assert_file_exists "4.3.2.2 B upper 含 b-only.txt" "$b_upper/b-only.txt"
assert_not_exist "4.3.2.2 B upper 不含 a-only.txt" "$b_upper/a-only.txt"

summary
teardown
exit_code
