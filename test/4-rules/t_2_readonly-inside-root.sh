#!/bin/bash
# req 4.2.1: $OVWS_ROOT 以内继承 host 可写性；可新建/删除文件
. "$(dirname "$0")/../lib/harness.sh"
setup

box=$(sandbox_dir ro-inside)
mkdir -p "$box/sub"
echo "seed" > "$box/sub/f.txt"

auto_container "$box" <<'EOF'
# 4.2.4: 可在 $OVWS_ROOT 下新建目录
mkdir newdir && echo "MKDIR=ok" || echo "MKDIR=fail"
# 4.2.5: 可新建文件
echo c > newfile.txt && echo "TOUCH=ok" || echo "TOUCH=fail"
# 4.2.6: 可删除文件
rm -f sub/f.txt && echo "RM=ok" || echo "RM=fail"
# 4.2.2: host 可写的目录 container 内也可写
echo w >> sub/f.txt && echo "WRITE=ok" || echo "WRITE=fail"
exit
EOF
out=$(capture)
assert_contains "4.2.4 可在 \$OVWS_ROOT 下新建目录" "MKDIR=ok" "$out"
assert_contains "4.2.5 可在 \$OVWS_ROOT 下新建文件" "TOUCH=ok" "$out"
assert_contains "4.2.6 可在 \$OVWS_ROOT 下删除文件" "RM=ok" "$out"
assert_contains "4.2.2 host 可写目录 container 内也可写" "WRITE=ok" "$out"

# 4.2.3: host 只读目录 container 内也继承只读 — 用 chmod 制作只读子目录
# KNOWN BUG: 实测 overlay 在 user namespace 下，lower 目录虽然 stat 显示 555，
# 但写入仍成功 (mapped-root 绕过权限检查)。与 4.2.2 的 "/" remount,ro 是两个独立问题。
ro_box=$(sandbox_dir ro-inherit)
mkdir -p "$ro_box/readonly"
echo "r" > "$ro_box/readonly/r.txt"
chmod 555 "$ro_box/readonly"

auto_container "$ro_box" <<'EOF'
echo x >> readonly/r.txt 2>/dev/null && echo "RO_WRITE=ok(bug)" || echo "RO_WRITE=denied"
exit
EOF
ro_out=$(capture)
xfail "4.2.3 host 只读目录应继承到 container (bug: mapped-root 绕过 555 权限)" \
    assert_contains "4.2.3 host 只读目录 container 内继承只读" "RO_WRITE=denied" "$ro_out"

summary
teardown
exit_code
