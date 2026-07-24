#!/bin/bash
# req 3.1.5–6: ovws enter <name> 进入指定名称；不存在时报错，不自动创建
# KNOWN BUG: ovws enter <name> 对新建场景永远报 "not found"，因为无 create 命令。
# 测试如实反映：新建 = xfail；re-enter 已存在 = pass。
. "$(dirname "$0")/../lib/harness.sh"
setup

box=$(sandbox_dir enter-named)

# 先用 auto 容器制造一个"已存在的名字"
existing=$(auto_container "$box" <<'EOF'
echo seed > seed.txt
exit
EOF
)
assert_neq "setup: 生成已存在容器名" "" "$existing"

# 3.1.5 (re-enter 分支): 进入已存在的指定名称容器
reenter "$box" "$existing" <<'EOF'
cat seed.txt
exit
EOF
out=$(capture)
assert_contains "3.1.5 进入已存在的指定名称容器" "seed" "$out"

# 3.1.6: 不存在的名称报错，不自动创建
res=$(cd "$box" && ovws enter does-not-exist 2>&1 || true)
assert_contains "3.1.6 不存在名称报 not found" "not found" "$res"

# 3.1.5 (新建分支, KNOWN BUG): 用新名字 enter 应能进入并创建，但当前实现拒绝。
# 断言"正确行为"(rc=0、无 not found)；bug 在时此断言失败 → XFAIL；修好后 → XPASS。
enter_new_out=$(cd "$box" && timeout "${OVWS_TIMEOUT:-20}" ovws enter fresh-name <<< $'exit\n' 2>&1 || true)
xfail "3.1.5 enter <新名> 应创建并进入 (bug: 当前拒绝新建)" \
    assert_not_contains "3.1.5 新建名 enter 不报 not found" "not found" "$enter_new_out"

summary
teardown
exit_code
