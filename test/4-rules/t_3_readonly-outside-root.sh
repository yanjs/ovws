#!/bin/bash
# req 4.2.2: $OVWS_ROOT 以外的目录在 container 内只读
# 实现: host 目录先 bind -o ro，再挂 overlay root 和显式穿透目录作为可写例外
. "$(dirname "$0")/../lib/harness.sh"
setup

box=$(sandbox_dir ro-outside)
probe="$HOME/.ovws-probe-$$"
echo "host" > "$probe"

container_home_probe=$(printf 'echo leak >> "%s" 2>/dev/null && echo "[MARK_HOME=ok_bug]" || echo "[MARK_HOME=denied]"\n' "$probe")

var_probe="/var/tmp/ovws-var-probe-$$"
rm -f "$var_probe"

auto_container "$box" <<EOF
echo x > /should-not-root 2>/dev/null && echo "[MARK_ROOT=ok_bug]" || echo "[MARK_ROOT=denied]"
echo x >> /etc/ovws-probe 2>/dev/null && echo "[MARK_ETC=ok_bug]" || echo "[MARK_ETC=denied]"
echo x >> /usr/ovws-probe 2>/dev/null && echo "[MARK_USR=ok_bug]" || echo "[MARK_USR=denied]"
$container_home_probe
echo x >> /home/ovws-nobody 2>/dev/null && echo "[MARK_OTHERHOME=ok_bug]" || echo "[MARK_OTHERHOME=denied]"
echo leaked > "$var_probe" 2>/dev/null && echo "[MARK_VAR=ok_bug]" || echo "[MARK_VAR=denied]"
exit
EOF
out=$(capture)

# 4.2.2.3/4/5: 系统目录 bind -o ro 生效
assert_contains "4.2.2.4 /usr 只读" "[MARK_USR=denied]" "$out"
assert_contains "4.2.2.3 /etc 只读" "[MARK_ETC=denied]" "$out"
# 4.2.2.5 / 只读: sandbox 的 / 是 chroot 根 (tmpdir), mapped-root 拥有, 可写 — 无法验证, SKIP
# 真实非 root 用户在真实 / 上写不了 (普通权限), 非 ovws ro bind 功劳
if is_privileged; then
    skip "4.2.2.5 / 只读 (沙箱 chroot 根由 mapped-root 拥有, 无法验证)"
else
    assert_contains "4.2.2.5 / 只读" "[MARK_ROOT=denied]" "$out"
fi

# 4.2.2.1: $HOME 中 $OVWS_ROOT 和穿透目录以外只读
host_after=$(cat "$probe" 2>/dev/null)
assert_contains "4.2.2.1 \$HOME 外只读" "[MARK_HOME=denied]" "$out"
assert_eq "4.2.2.1 host 探针内容不变" "host" "$host_after"

# 4.2.2.6: /home/other-user 不可写
assert_contains "4.2.2.6 /home/other-user 不可写" "[MARK_OTHERHOME=denied]" "$out"

# 4.2.2.7: /var (含 /var/tmp) 只读，不得泄漏到 host
assert_contains "4.2.2.7 /var/tmp 只读" "[MARK_VAR=denied]" "$out"
assert_not_exist "4.2.2.7 host /var/tmp 无泄漏" "$var_probe"

rm -f "$probe" "$var_probe" /should-not-root 2>/dev/null

summary
teardown
exit_code
