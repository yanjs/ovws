#!/bin/bash
# req 4.3.1: container 与 host 隔离 — 新建/修改/删除不泄漏；退出后再进入仍存在
. "$(dirname "$0")/../lib/harness.sh"
setup

box=$(sandbox_dir iso-host)
echo "host-val" > "$box/orig.txt"

name=$(auto_container "$box" <<'EOF'
# 4.3.1.1: 新建文件 host 看不到
echo new > created.txt
# 4.3.1.2: 修改文件 host 不变 (先修改，不要删，便于再进入验证)
echo modified > orig.txt
exit
EOF
)
# host 侧验证
assert_not_exist "4.3.1.1 host 看不到 container 新建文件" "$box/created.txt"
assert_eq "4.3.1.2 host 文件内容不变" "host-val" "$(cat "$box/orig.txt")"

# 4.3.1.4: 退出后再进入同一 container，之前的写入仍然存在
reenter "$box" "$name" <<'EOF'
echo "RE-created=$(cat created.txt 2>/dev/null || echo MISSING)"
echo "RE-orig=$(cat orig.txt 2>/dev/null || echo MISSING)"
exit
EOF
out=$(capture)
assert_contains "4.3.1.4 再进入保留新建文件" "RE-created=new" "$out"
assert_contains "4.3.1.4 再进入保留修改" "RE-orig=modified" "$out"

# 4.3.1.3: container 内删除文件，host 不受影响
reenter "$box" "$name" <<'EOF'
rm -f orig.txt
exit
EOF
assert_file_exists "4.3.1.3 host 文件未被 container 删除影响" "$box/orig.txt"

summary
teardown
exit_code
