#!/bin/bash
# req 4.2.2: $OVWS_ROOT 以外的目录在 container 内全部只读
# KNOWN BUG: 当前实现未做 mount --bind / + remount,ro，整个 / 仍是 rw。
# 因此用户可写但不在 $OVWS_ROOT 的路径(如 $HOME、/var/tmp)会泄漏写入到 host。
. "$(dirname "$0")/../lib/harness.sh"
setup

box=$(sandbox_dir ro-outside)
probe="$HOME/.ovws-probe-$$"
echo "host" > "$probe"

container_home_probe=$(printf 'echo leak >> "%s" 2>/dev/null && echo "[MARK_HOME=ok_bug]" || echo "[MARK_HOME=denied]"\n' "$probe")

auto_container "$box" <<EOF
echo x > /should-not-root 2>/dev/null && echo "[MARK_ROOT=ok_bug]" || echo "[MARK_ROOT=denied]"
echo x >> /etc/ovws-probe 2>/dev/null && echo "[MARK_ETC=ok_bug]" || echo "[MARK_ETC=denied]"
echo x >> /usr/ovws-probe 2>/dev/null && echo "[MARK_USR=ok_bug]" || echo "[MARK_USR=denied]"
$container_home_probe
echo x >> /home/ovws-nobody 2>/dev/null && echo "[MARK_OTHERHOME=ok_bug]" || echo "[MARK_OTHERHOME=denied]"
exit
EOF
out=$(capture)

# /etc /usr / 的拒绝: 正确实现应在 mount-ro 层拒绝 (不靠 host perms)。
# 当前 ovws 未做 ro 挂载 → 沙箱内 mapped-root 可写 /etc、/ → 应 xfail。
# /usr 因被 ro bind，恰好被拒 (pass)，但那是 bind 副作用不是 ovws 功劳。
assert_contains "4.2.2.4 /usr 只读" "[MARK_USR=denied]" "$out"
xfail "4.2.2.3 /etc 应只读 (bug: 未 ro 挂载, mapped-root 可写)" \
    assert_contains "4.2.2.3 /etc 只读" "[MARK_ETC=denied]" "$out"
xfail "4.2.2.5 / 应只读 (bug: 同上)" \
    assert_contains "4.2.2.5 / 只读" "[MARK_ROOT=denied]" "$out"

# 真正能区分 overlay 是否实现: $HOME (用户可写、host perms 允许)
host_after=$(cat "$probe" 2>/dev/null)
xfail "4.2.2.1 \$OVWS_ROOT 以外应只读 (bug: \$HOME 仍可写泄漏)" \
    assert_contains "4.2.2.1 \$HOME 外只读" "[MARK_HOME=denied]" "$out"
xfail "4.2.2.1 host 探针未被泄漏写入 (bug: 写入穿透)" \
    assert_eq "4.2.2.1 host 探针内容不变" "host" "$host_after"

# /home/other-user: mapped-root 可在沙箱内创建该路径 → 应 xfail (同 ro 未实现)
xfail "4.2.2.6 /home/other-user 应不可写 (bug: 同 ro 未实现)" \
    assert_contains "4.2.2.6 /home/other-user 不可写" "[MARK_OTHERHOME=denied]" "$out"

rm -f "$probe" /should-not-root 2>/dev/null

summary
teardown
exit_code
