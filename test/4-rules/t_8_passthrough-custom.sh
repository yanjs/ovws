#!/bin/bash
# req 4.4.3: 自定义穿透目录 — 绝对/相对路径，host 不存在时 mkdir -p
# NOTE: 自定义穿透在 $OVWS_ROOT 以外工作正常；在 $OVWS_ROOT 以内受
# t_7 同一 bug 影响 (--passthrough 未覆盖 overlay)。root 外的部分正常验证。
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

# 4.4.3.4: 穿透目录在 host 不存在时自动 mkdir -p 创建
# KNOWN BUG: enter 脚本对不存在的自定义穿透目录未做 mkdir -p，进入后写入失败。
missing_ext="$box-ext-missing"
auto_container "$box" --passthrough "$missing_ext" <<EOF
echo "into-missing" > "$missing_ext/x.txt" 2>/dev/null && echo "MISSING_W=ok" || echo "MISSING_W=fail"
exit
EOF
out2=$(capture)
xfail "4.4.3.4 不存在穿透目录应自动 mkdir -p (bug: 未创建)" \
    assert_contains "4.4.3.4 不存在穿透目录自动创建" "MISSING_W=ok" "$out2"

# 4.4.3.2: 相对路径穿透目录 (解析相对 $OVWS_ROOT, 即在 root 内) — 受 t_7 bug 影响
auto_container "$box" --passthrough rel-pt <<EOF
echo "ct-rel" >> rel-pt/g.txt 2>/dev/null && echo "REL_W=ok" || echo "REL_W=fail"
exit
EOF
out=$(capture)
xfail "4.4.3.2 相对路径穿透 (root 内, bug: 同 4.4.2)" \
    assert_contains "4.4.3.2 相对路径穿透可写" "REL_W=ok" "$out"

summary
teardown
exit_code
