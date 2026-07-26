#!/bin/bash
# req 4.7.4: 并发控制 — namespace 级 flock 禁止多 container 同时 merge
. "$(dirname "$0")/../lib/harness.sh"
setup

box=$(sandbox_dir merge-conc)
n1=$(auto_container "$box" <<'EOF'
echo a > a.txt
exit
EOF
)
n2=$(auto_container "$box" <<'EOF'
echo b > b.txt
exit
EOF
)
nsd="$(ns_dir "$box")"
lock="$nsd/.merge.lock"

# 用 flock 占住 namespace 级锁（空文件不再能挡住）
touch "$lock"
( flock 8; sleep 60 ) 8>"$lock" &
holder=$!
for _ in $(seq 1 20); do
    flock -n "$lock" true 2>/dev/null || break
    sleep 0.05
done

# 4.7.4.2: 锁持有时 merge 报错
res=$(printf 'y\n' | (cd "$box" && ovws merge "$n1") 2>&1 || true)
assert_contains "4.7.4.2 锁存在时 merge 报错" "in progress" "$(echo "$res" | tr 'A-Z' 'a-z')"

# 4.7.4.1: 同一 namespace 下不同容器也互斥
res_c=$(printf 'y\n' | (cd "$box" && ovws merge "$n2") 2>&1 || true)
assert_contains "4.7.4.1 不同容器同时 merge 也被锁拒绝" "in progress" "$(echo "$res_c" | tr 'A-Z' 'a-z')"

kill -9 "$holder" 2>/dev/null || true
wait "$holder" 2>/dev/null || true
sleep 0.1

# 4.7.4.3: 释放锁后 merge 可正常执行
res2=$(printf 'y\n' | (cd "$box" && ovws merge "$n1") 2>&1 || true)
assert_contains "4.7.4.3 释放锁后 merge 成功" "Merge complete" "$res2"
res3=$(printf 'y\n' | (cd "$box" && ovws merge "$n2") 2>&1 || true)
assert_contains "4.7.4.3 释放锁后另一容器可继续 merge" "Merge complete" "$res3"

summary
teardown
exit_code
