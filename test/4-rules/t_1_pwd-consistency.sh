#!/bin/bash
# req 4.1: host 和 container 内 pwd 相同；未修改文件与 host 一致
. "$(dirname "$0")/../lib/harness.sh"
setup

box=$(sandbox_dir pwd-test)
echo "host-content" > "$box/orig.txt"
chmod 640 "$box/orig.txt"

host_pwd=$(cd "$box" && pwd)
auto_container "$box" <<EOF
echo "PWD=\$PWD"
echo "ORIG=\$(cat orig.txt)"
echo "PERMS=\$(stat -c '%a' orig.txt)"
exit
EOF
out=$(capture)
# 4.1.1: host 和 container 内 pwd 输出相同
assert_contains "4.1.1 container 内 pwd 与 host 相同" "PWD=$host_pwd" "$out"
# 4.1.2: 未修改文件内容/权限/类型一致
assert_contains "4.1.2 未修改文件内容一致" "ORIG=host-content" "$out"
assert_contains "4.1.2 未修改文件权限一致" "PERMS=640" "$out"

# 4.1.3: 差异仅限修改/新建/删除的文件 — 修改 orig.txt 不影响 host
auto_container "$box" <<'EOF'
echo "modified" > orig.txt
echo "new" > added.txt
exit
EOF
assert_eq "4.1.3 host orig.txt 未受影响" "host-content" "$(cat "$box/orig.txt")"
assert_not_exist "4.1.3 host 看不到 container 新建文件" "$box/added.txt"

summary
teardown
exit_code
