#!/bin/bash
# req 4.4.1: 默认穿透目录 (/tmp, ~/.ccache)；~/.ccache 路径在 host 侧展开
. "$(dirname "$0")/../lib/harness.sh"
setup

box=$(sandbox_dir pass-default)
pt_probe="/tmp/ovws-pt-$$"
echo "host-tmp" > "$pt_probe"

# /tmp 是默认穿透目录 — 写入应直达 host
auto_container "$box" <<EOF
echo "container-to-tmp" >> "$pt_probe"
exit
EOF
assert_eq "4.4.1.1 /tmp 默认穿透可写" $'host-tmp\ncontainer-to-tmp' "$(cat "$pt_probe")"

# ~/.ccache 在 host 侧展开为 $HOME/.ccache
ccache_host="$HOME/.ccache"
mkdir -p "$ccache_host"
echo "host-ccache" > "$ccache_host/probe-$$"
auto_container "$box" <<EOF
echo "container-ccache" >> "$ccache_host/probe-$$"
exit
EOF
assert_contains "4.4.1.2 ~/.ccache host 侧展开为 \$HOME/.ccache" "container-ccache" "$(cat "$ccache_host/probe-$$" 2>/dev/null)"

rm -f "$pt_probe" "$ccache_host/probe-$$"

summary
teardown
exit_code
