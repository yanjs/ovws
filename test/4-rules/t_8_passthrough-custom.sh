#!/bin/bash
# req 4.4.3: 自定义穿透目录 — 绝对/相对路径; 不存在则跳过(不报错不创建)
. "$(dirname "$0")/../lib/harness.sh"
setup

box=$(sandbox_dir pass-custom)
abs_pt="$box-ext-pt"   # 在 $OVWS_ROOT 以外的绝对路径穿透目录
mkdir -p "$abs_pt"
echo "host-abs" > "$abs_pt/f.txt"

auto_container "$box" --passthrough "$abs_pt" <<EOF
echo "ct-abs" >> "$abs_pt/f.txt"
exit
EOF
# 4.4.3.1: 自定义穿透目录(root 外)写入直达 host — 正常工作
assert_contains "4.4.3.1 自定义穿透写入直达 host" "ct-abs" "$(cat "$abs_pt/f.txt")"

# 4.4.3.4: 穿透目录不存在时不报错不创建, 跳过 (走 overlay 隔离, 不穿透)
missing_ext="$box-ext-missing"
auto_container "$box" --passthrough "$missing_ext" <<EOF
echo "into-missing" > "$missing_ext/x.txt" 2>/dev/null && echo "MISSING_W=ok" || echo "MISSING_W=fail"
exit
EOF
out2=$(capture)
assert_contains "4.4.3.4 不存在穿透目录不报错 (进入成功)" "MISSING_W=" "$out2"
assert_not_contains "4.4.3.4 不存在的穿透目录写入应走 overlay 不穿透 host" "into-missing" "$(cat "$missing_ext/x.txt" 2>/dev/null || echo '')"

# 4.4.3.2: 相对路径穿透目录 (解析相对 $OVWS_ROOT, 即在 root 内) — 目录须预存在
mkdir -p "$box/rel-pt"
auto_container "$box" --passthrough rel-pt <<EOF
echo "ct-rel" >> rel-pt/g.txt 2>/dev/null && echo "REL_W=ok" || echo "REL_W=fail"
exit
EOF
out=$(capture)
assert_contains "4.4.3.2 相对路径穿透可写" "REL_W=ok" "$out"

summary
teardown
exit_code
