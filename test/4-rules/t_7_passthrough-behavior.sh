#!/bin/bash
# req 4.4.2: 穿透目录可读可写、写入直达 host、不走 overlay upper 层
# 修复: enter 内部脚本先用 root 外 stage 暂存 host 真实穿透目录 (overlay 前),
#       再 bind 回 $root_dir 内穿透目录覆盖 overlay, 使写入直达 host。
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
# 4.4.2.1: 穿透目录写入应直达 host
assert_eq "4.4.2.1 穿透目录写入直达 host" $'host-pt\nct-write' "$(cat "$pt_in_root/f.txt")"
# 4.4.2.2: 穿透写入不应进 upper 层
upper=$(upper_dir "$box" "$name")
found=$(find "$upper" -name 'f.txt' 2>/dev/null | head -1)
assert_eq "4.4.2.2 upper 不含穿透文件" "" "$found"
# 4.4.2.4: $OVWS_ROOT 下含穿透目录时写入直达 host
assert_eq "4.4.2.4 穿透目录在 root 内也直写 host" $'host-pt\nct-write' "$(cat "$pt_in_root/f.txt")"

summary
teardown
exit_code
