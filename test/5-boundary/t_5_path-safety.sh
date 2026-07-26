#!/bin/bash
# req 5.3.3: 路径安全 — 空格可用；shell 元字符不得二次展开；overlay 危险字符拒绝
. "$(dirname "$0")/../lib/harness.sh"
setup

# 5.3.3: 含空格的项目路径可进入
box=$(sandbox_dir "path with spaces")
name=$(auto_container "$box" <<'EOF'
pwd
exit
EOF
)
out=$(capture)
assert_contains "5.3.3 含空格路径可进入" "$box" "$out"
assert_contains "5.3.3 含空格路径出现在 list" "$name" "$(cd "$box" && ovws list 2>/dev/null || true)"

# 5.3.3: 路径中的 $() 不得在 enter 脚本中展开执行
inject_parent=$(sandbox_dir inject-parent)
marker="/tmp/ovws-path-inject-$$"
rm -f "$marker"
inject_box="${inject_parent}/p\$(touch ${marker})"
mkdir -p "$inject_box"
res=$(cd "$inject_box" && ovws enter injectbox 2>&1 <<<'exit' || true)
assert_not_exist "5.3.3 路径 \$() 不被二次展开执行" "$marker"
# enter 本身可成功或因其它原因失败；关键是不得执行 touch
rm -rf "$inject_box" "$marker" 2>/dev/null || true

# 5.3.3: overlay 不安全字符拒绝进入
bad=$(sandbox_dir "bad:colon")
bad_out=$(cd "$bad" && ovws enter 2>&1 || true)
assert_contains "5.3.3 冒号路径被拒绝" "refused" "$(echo "$bad_out" | tr 'A-Z' 'a-z')"

summary
teardown
exit_code
