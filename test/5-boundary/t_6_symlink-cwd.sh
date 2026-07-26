#!/bin/bash
# req 5.3.4: cwd 含 symlink 时拒绝 enter/list/merge/rm
. "$(dirname "$0")/../lib/harness.sh"
setup

box=$(sandbox_dir real-proj)
link="$(dirname "$box")/link-proj-$$"
ln -s "$box" "$link"

out=$(cd "$link" && ovws enter 2>&1 || true)
assert_contains "5.3.4 symlink cwd 拒绝 enter" "symlinks" "$(echo "$out" | tr 'A-Z' 'a-z')"

out2=$(cd "$link" && ovws list 2>&1 || true)
assert_contains "5.3.4 symlink cwd 拒绝 list" "symlinks" "$(echo "$out2" | tr 'A-Z' 'a-z')"

# 真实路径仍可用
name=$(auto_container "$box" <<'EOF'
exit
EOF
)
assert_contains "5.3.4 真实路径可 enter" "$name" "$(cd "$box" && ovws list 2>/dev/null || true)"

rm -f "$link"
summary
teardown
exit_code
