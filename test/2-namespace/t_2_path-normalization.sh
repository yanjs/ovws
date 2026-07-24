#!/bin/bash
# req 2.2: 名称空间由当前工作目录绝对路径确定；带尾斜杠视为同一 namespace
. "$(dirname "$0")/../lib/harness.sh"
setup

box=$(sandbox_dir ns-slash)
mkdir -p "$box"
# create a container from the no-slash path
name=$(auto_container "$box" <<'EOF'
echo x > x.txt
exit
EOF
)

# 2.2.2: /path 与 /path/ 同一 namespace
list_without=$(cd "$box" && ovws list 2>/dev/null || true)
list_with=$(cd "$box/" && ovws list 2>/dev/null || true)
assert_eq "2.2.2 尾斜杠不影响 namespace" "$list_without" "$list_with"

# 2.2.1: namespace 由绝对路径确定 (sanity: it's stable across invocations)
assert_contains "2.2.1 namespace 由绝对路径确定" "$name" "$list_without"

summary
teardown
exit_code
