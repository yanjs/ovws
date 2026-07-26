#!/bin/bash
# req 3.4.3: ovws merge -y / --yes 跳过确认
. "$(dirname "$0")/../lib/harness.sh"
setup

box=$(sandbox_dir merge-yes)
n=$(auto_container "$box" <<'EOF'
echo yesed > y.txt
exit
EOF
)

out=$(cd "$box" && ovws merge -y "$n" 2>&1 || true)
assert_contains "3.4.3 merge -y 无需确认即完成" "Merge complete" "$out"
assert_file_exists "3.4.3 host 收到文件" "$box/y.txt"
if ! printf '%s' "$out" | grep -q 'Apply changes'; then
    _pass "3.4.3 merge -y 不提示确认"
else
    _fail "3.4.3 merge -y 不应提示确认"
fi

summary
teardown
exit_code
