#!/bin/bash
# req 4.5: 禁止嵌套 — 已在 container 内时再次 ovws 被拒绝
. "$(dirname "$0")/../lib/harness.sh"
setup

box=$(sandbox_dir no-nest)
auto_container "$box" <<'EOF'
# 4.5.1: container 内再次 ovws enter 被拒绝 (OVWS_ROOT 已设置)
nested=$(ovws enter 2>&1 | head -1) || true
echo "NEST_RESULT=$nested"
exit
EOF
out=$(capture)
assert_contains "4.5.1 container 内 ovws 被拒绝" "Already inside ovws" "$out"

# 4.5.2: 通过判断 OVWS_ROOT 是否存在实现 (env var 在容器内已设置)
auto_container "$box" <<'EOF'
echo "OVWS_ROOT_SET=${OVWS_ROOT:+yes}"
exit
EOF
env_out=$(capture)
assert_contains "4.5.2 容器内 OVWS_ROOT 已设置" "OVWS_ROOT_SET=yes" "$env_out"

summary
teardown
exit_code
