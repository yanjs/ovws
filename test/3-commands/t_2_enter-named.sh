#!/bin/bash
# req 3.1.5–6: ovws enter <name> 进入指定名称
# 语义(已确认): 不存在 → 自动创建并进入; 已存在 → 重入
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

# 3.1.5 (新建分支) + 3.1.6: 用新名字 enter 应创建并进入, 不报 not found
enter_new_out=$(cd "$box" && timeout "${OVWS_TIMEOUT:-20}" ovws enter fresh-name <<< $'exit\n' 2>&1 || true)
assert_not_contains "3.1.6 不存在名称自动创建 (不报 not found)" "not found" "$enter_new_out"

# 新建后容器应出现在 list 中
listed=$(cd "$box" && ovws list 2>/dev/null | while read -r n _; do echo "$n"; done)
assert_contains "3.1.5 新建名 enter 后出现在 list" "fresh-name" "$listed"

summary
teardown
exit_code
