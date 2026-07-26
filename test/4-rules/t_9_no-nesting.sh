#!/bin/bash
# req 4.5: 禁止嵌套 — 已在 container 内时再次 ovws 被拒绝
. "$(dirname "$0")/../lib/harness.sh"
setup

box=$(sandbox_dir no-nest)
name=$(auto_container "$box" <<'EOF'
# 4.5.1: container 内再次 ovws enter 被拒绝 (OVWS_ROOT 已设置)
nested=$(ovws enter 2>&1 | head -1) || true
echo "NEST_ENTER=$nested"
# 4.5.1: merge/rm/list 同样拒绝，避免在 overlay 视图上误 merge 删容器
merge_out=$(ovws merge nested-name 2>&1 | head -1) || true
echo "NEST_MERGE=$merge_out"
rm_out=$(ovws rm nested-name 2>&1 | head -1) || true
echo "NEST_RM=$rm_out"
list_out=$(ovws list 2>&1 | head -1) || true
echo "NEST_LIST=$list_out"
echo x > keep.txt
exit
EOF
)
out=$(capture)
assert_contains "4.5.1 container 内 enter 被拒绝" "Already inside ovws" "$out"
assert_contains "4.5.1 container 内 merge 被拒绝" "NEST_MERGE=Error: Already inside ovws" "$out"
assert_contains "4.5.1 container 内 rm 被拒绝" "NEST_RM=Error: Already inside ovws" "$out"
assert_contains "4.5.1 container 内 list 被拒绝" "NEST_LIST=Error: Already inside ovws" "$out"

# 误 merge 未删掉容器 / 未丢变更
assert_contains "4.5.1 容器未被误删" "$name" "$(cd "$box" && ovws list 2>/dev/null || true)"
assert_file_exists "4.5.1 upper 仍保留写入" "$(upper_dir "$box" "$name")/keep.txt"

# 4.5.2: 通过判断 OVWS_ROOT 是否存在实现 (env var 在容器内已设置)
auto_container "$box" <<'EOF'
echo "OVWS_ROOT_SET=${OVWS_ROOT:+yes}"
# help/version 仍可用
ver=$(ovws version 2>&1 | head -1) || true
echo "NEST_VERSION=$ver"
exit
EOF
env_out=$(capture)
assert_contains "4.5.2 容器内 OVWS_ROOT 已设置" "OVWS_ROOT_SET=yes" "$env_out"
assert_contains "4.5.1 help/version 例外可用" "NEST_VERSION=0." "$env_out"

summary
teardown
exit_code
