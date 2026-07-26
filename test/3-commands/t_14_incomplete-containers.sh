#!/bin/bash
# req 5.5.1: 无 created 的半成品不出现在 list
. "$(dirname "$0")/../lib/harness.sh"
setup

box=$(sandbox_dir incomplete)
ns="$(ns_dir "$box")"
mkdir -p "$ns/ghost/upper" "$ns/ghost/work"
# 无 created / root

# 先创建一个正常容器作对照
name=$(auto_container "$box" <<'EOF'
echo ok > f.txt
exit
EOF
)

listed=$(cd "$box" && ovws list 2>/dev/null || true)
assert_contains "5.5.1 正常容器出现在 list" "$name" "$listed"
assert_not_contains "5.5.1 半成品 ghost 不出现在 list" "ghost" "$listed"

summary
teardown
exit_code
