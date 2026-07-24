#!/bin/bash
# req 4.4.2: 穿透目录可读可写、写入直达 host、不走 overlay upper 层
# KNOWN BUG: 实测 --passthrough 对 $OVWS_ROOT 内的目录不生效。
# enter 脚本在 overlay bind 到 $root_dir 之后才 bind --bind "$d" "$d"，
# 但 bind 源/目标解析未正确覆盖 overlay，写入仍落进 upper 层，host 不变。
# (ovws:141-147 的 passthrough bind 顺序/路径有误。)
. "$(dirname "$0")/../lib/harness.sh"
setup

box=$(sandbox_dir pass-behavior)
pt_in_root="$box/pt-dir"
mkdir -p "$pt_in_root"
echo "host-pt" > "$pt_in_root/f.txt"

name=$(auto_container "$box" --passthrough "$pt_in_root" <<EOF
echo "ct-write" >> "$pt_in_root/f.txt"
exit
EOF
)
# 4.4.2.1: 穿透目录写入应直达 host (bug: 仍走 overlay, host 不变)
xfail "4.4.2.1 穿透写入应直达 host (bug: --passthrough 未覆盖 overlay)" \
    assert_eq "4.4.2.1 穿透目录写入直达 host" $'host-pt\nct-write' "$(cat "$pt_in_root/f.txt")"
# 4.4.2.2: 穿透写入不应进 upper 层 (bug: 实际进 upper)
upper=$(upper_dir "$box" "$name")
found=$(find "$upper" -name 'f.txt' 2>/dev/null | head -1)
xfail "4.4.2.2 穿透写入不应走 upper (bug: 写入落进 upper)" \
    assert_eq "4.4.2.2 upper 不含穿透文件" "" "$found"
# 4.4.2.4: $OVWS_ROOT 下含穿透目录时写入直达 host (同 bug)
xfail "4.4.2.4 root 内穿透应直写 host (bug: 同 4.4.2.1)" \
    assert_eq "4.4.2.4 穿透目录在 root 内也直写 host" $'host-pt\nct-write' "$(cat "$pt_in_root/f.txt")"

summary
teardown
exit_code
