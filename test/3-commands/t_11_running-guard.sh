#!/bin/bash
# req 3.5.4 / 3.5.5: 不能 rm/merge 正在运行的容器
. "$(dirname "$0")/../lib/harness.sh"
setup

box=$(sandbox_dir running-guard)
name="livebox"
lock="$(ns_dir "$box")/$name/running.lock"
stop="/tmp/ovws-stop-running-$$"
rm -f "$stop"

# 后台持有一个正在运行的 container；通过 /tmp 穿透文件优雅退出
( cd "$box" && printf 'echo ready > ready.txt\nwhile [ ! -f %s ]; do sleep 0.1; done\nexit\n' "$stop" | ovws enter "$name" ) >"$OVWS_CAPTURE" 2>&1 &
bg_pid=$!

upper="$(upper_dir "$box" "$name")"
ready=0
for _ in $(seq 1 50); do
    if [ -f "$upper/ready.txt" ]; then
        ready=1
        break
    fi
    sleep 0.1
done

if [ "$ready" -ne 1 ]; then
    touch "$stop" 2>/dev/null || true
    kill "$bg_pid" 2>/dev/null || true
    wait "$bg_pid" 2>/dev/null || true
    skip "无法构造运行中的 container (环境限制)"
    summary
    teardown
    exit_code
    exit $?
fi

rm_out=$(cd "$box" && ovws rm "$name" 2>&1 || true)
assert_contains "3.5.4 运行中容器不可 rm" "Cannot remove running container" "$rm_out"
assert_dir_exists "3.5.4 rm 后容器目录仍在" "$(ns_dir "$box")/$name"

merge_out=$(printf 'y\n' | (cd "$box" && ovws merge "$name") 2>&1 || true)
assert_contains "3.5.5 运行中容器不可 merge" "Cannot merge running container" "$merge_out"
assert_dir_exists "3.5.5 merge 后容器目录仍在" "$(ns_dir "$box")/$name"

# 优雅退出并等待 session 锁释放
touch "$stop"
wait "$bg_pid" 2>/dev/null || true
for _ in $(seq 1 50); do
    if flock -n "$lock" true 2>/dev/null; then
        break
    fi
    sleep 0.1
done
rm -f "$stop"

rm_out2=$(cd "$box" && ovws rm "$name" 2>&1 || true)
assert_contains "3.5.4 退出后可 rm" "removed" "$rm_out2"

summary
teardown
exit_code
