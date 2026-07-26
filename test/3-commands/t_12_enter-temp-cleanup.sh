#!/bin/bash
# req 4.6.3: enter 结束后不泄漏 host 临时文件
. "$(dirname "$0")/../lib/harness.sh"
setup

box=$(sandbox_dir temp-clean)
tmpdir="${TMPDIR:-/tmp}"
before=$(find "$tmpdir" -maxdepth 1 \( -name 'ovws-enter-*' -o -name 'tmp.*' \) 2>/dev/null | wc -l)

auto_container "$box" <<'EOF'
exit
EOF

after=$(find "$tmpdir" -maxdepth 1 \( -name 'ovws-enter-*' -o -name 'tmp.*' \) 2>/dev/null | wc -l)
# 允许少量无关 tmp；本次 enter 不应净增 ovws-enter-* 
left=$(find "$tmpdir" -maxdepth 1 -name 'ovws-enter-*' 2>/dev/null | wc -l)
assert_eq "4.6.3 无残留 ovws-enter-* 脚本" "0" "$left"

summary
teardown
exit_code
