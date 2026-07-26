#!/bin/bash
# req 4.7.1.6: 文件 mode 变更应被检测并合入
. "$(dirname "$0")/../lib/harness.sh"
setup

box=$(sandbox_dir merge-meta)
echo "same" > "$box/mode.txt"
chmod 600 "$box/mode.txt"

name=$(auto_container "$box" <<'EOF'
chmod 644 mode.txt
exit
EOF
)

out=$(printf 'y\n' | (cd "$box" && ovws merge "$name") 2>&1 || true)
assert_contains "4.7.1.6 merge 列出 mode 变更" "mode.txt" "$out"
assert_contains "4.7.1.6 merge 完成" "Merge complete" "$out"
mode=$(stat -c '%a' "$box/mode.txt")
assert_eq "4.7.1.6 host mode 已合入" "644" "$mode"

summary
teardown
exit_code
