#!/bin/bash
# req 3.6: ovws help / ovws --help 显示帮助，输出相同
. "$(dirname "$0")/../lib/harness.sh"
setup

h1=$("$OVWS_BIN" help 2>&1 || true)
h2=$("$OVWS_BIN" --help 2>&1 || true)
assert_neq "3.6.1 help 输出非空" "" "$h1"
assert_eq "3.6.2 help 与 --help 输出相同" "$h1" "$h2"

summary
teardown
exit_code
