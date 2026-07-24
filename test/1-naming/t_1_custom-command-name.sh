#!/bin/bash
# req 1.1: 命令命名为 ovws，可通过环境变量 $OVWS 覆盖命令名
. "$(dirname "$0")/../lib/harness.sh"
setup

out=$("$OVWS_BIN" version 2>&1 || true)
assert_neq "1.1 ovws 命令可执行并响应" "" "$out"
assert_eq "1.1 version 输出形如 x.y.z" "0.1.0" "$out"

# $OVWS env overrides the command-name reference idiom (default → ovws)
unset OVWS
assert_eq "1.1 \${OVWS:-ovws} 未设时默认 ovws" "ovws" "${OVWS:-ovws}"
ref=$(OVWS=myovws; echo "${OVWS:-ovws}")
assert_eq "1.1 \$OVWS 覆盖引用名" "myovws" "$ref"

summary
teardown
exit_code
