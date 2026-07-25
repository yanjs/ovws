#!/bin/bash
# req 4.2.1: $OVWS_ROOT 以内继承 host 可写性；可新建/删除文件
# (原 4.2.1.3 host 只读继承已砍掉——user namespace 下 CAP_DAC_OVERRIDE 无法绕过,
#  只读保护改由 4.2.2 "/" remount,ro 在 namespace 层统一处理。)
. "$(dirname "$0")/../lib/harness.sh"
setup

box=$(sandbox_dir ro-inside)
mkdir -p "$box/sub"
echo "seed" > "$box/sub/f.txt"

auto_container "$box" <<'EOF'
# 4.2.1.3: 可在 $OVWS_ROOT 下新建目录
mkdir newdir && echo "MKDIR=ok" || echo "MKDIR=fail"
# 4.2.1.4: 可新建文件
echo c > newfile.txt && echo "TOUCH=ok" || echo "TOUCH=fail"
# 4.2.1.5: 可删除文件
rm -f sub/f.txt && echo "RM=ok" || echo "RM=fail"
# 4.2.1.2: host 可写的目录 container 内也可写
echo w >> sub/f.txt && echo "WRITE=ok" || echo "WRITE=fail"
exit
EOF
out=$(capture)
assert_contains "4.2.1.3 可在 \$OVWS_ROOT 下新建目录" "MKDIR=ok" "$out"
assert_contains "4.2.1.4 可在 \$OVWS_ROOT 下新建文件" "TOUCH=ok" "$out"
assert_contains "4.2.1.5 可在 \$OVWS_ROOT 下删除文件" "RM=ok" "$out"
assert_contains "4.2.1.2 host 可写目录 container 内也可写" "WRITE=ok" "$out"

summary
teardown
exit_code
