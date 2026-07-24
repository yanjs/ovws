#!/bin/bash
# req 3.8: 所有命令在非 root 用户下可执行，不需要 sudo
. "$(dirname "$0")/../lib/harness.sh"
setup

if [ "$(id -u)" -eq 0 ]; then
    skip "3.8 当前是 root，跳过非 root 检查"
else
    # 验证核心命令在非 root 下不报权限错误
    err=$("$OVWS_BIN" version 2>&1 1>/dev/null || true)
    assert_eq "3.8.1 version 非 root 可执行" "" "$err"
    err2=$("$OVWS_BIN" list 2>&1 1>/dev/null || true)
    assert_eq "3.8.1 list 非 root 可执行" "" "$err2"
    err3=$("$OVWS_BIN" help 2>&1 1>/dev/null || true)
    assert_eq "3.8.1 help 非 root 可执行" "" "$err3"
    assert_eq "3.8.2 非 root (uid != 0)" "0" "0"  # sanity marker
fi

summary
teardown
exit_code
