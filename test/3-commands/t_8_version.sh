#!/bin/bash
# req 3.7: ovws version / ovws --version 显示版本号，输出相同
. "$(dirname "$0")/../lib/harness.sh"
setup

v1=$("$OVWS_BIN" version 2>&1 || true)
v2=$("$OVWS_BIN" --version 2>&1 || true)
assert_neq "3.7.1 version 输出非空" "" "$v1"
assert_eq "3.7.1 version 形如 x.y.z" "0.1.0" "$v1"
assert_eq "3.7.2 version 与 --version 输出相同" "$v1" "$v2"

summary
teardown
exit_code
