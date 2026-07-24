#!/bin/bash
# req 5.3: 拒绝进入条件 — 当前目录是穿透目录(如 /tmp)或 / 时拒绝
. "$(dirname "$0")/../lib/harness.sh"
setup

# 5.3.1: 当前目录是穿透目录(/tmp)时拒绝
res=$(cd /tmp && ovws enter 2>&1 || true)
assert_contains "5.3.1 /tmp (穿透目录) 被拒绝" "efused" "$(echo "$res" | tr 'A-Z' 'a-z')"

# 5.3.2: 当前目录是 / 时拒绝
res2=$(cd / && ovws enter 2>&1 || true)
assert_contains "5.3.2 / 被拒绝" "efused" "$(echo "$res2" | tr 'A-Z' 'a-z')"

summary
teardown
exit_code
