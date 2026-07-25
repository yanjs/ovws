#!/bin/bash
# req 4.7.4: 并发控制 — namespace 级 .lock 禁止多 container 同时 merge
# 锁路径 = namespace 目录 (~/.ovws/<abs>/containers/.merge.lock), 同一 namespace
# 下所有容器 merge 互斥 (因都写入同一 host $OVWS_ROOT)。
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

# 占住 namespace 级锁
echo "fake" > "$nsd/.merge.lock"

# 4.7.4.2: 锁存在时 merge 报错 (同容器)
res=$(printf 'y\n' | (cd "$box" && ovws merge "$n1") 2>&1 || true)
assert_contains "4.7.4.2 锁存在时 merge 报错" "in progress" "$(echo "$res" | tr 'A-Z' 'a-z')"

# 4.7.4.1: 同一 namespace 下, 不同容器 merge 也互斥 (锁在 namespace 级)
res_c=$(printf 'y\n' | (cd "$box" && ovws merge "$n2") 2>&1 || true)
assert_contains "4.7.4.1 不同容器同时 merge 也被锁拒绝" "in progress" "$(echo "$res_c" | tr 'A-Z' 'a-z')"

rm -f "$nsd/.merge.lock"
# 4.7.4.3: 释放锁后 merge 可正常执行
res2=$(printf 'y\n' | (cd "$box" && ovws merge "$n1") 2>&1 || true)
assert_contains "4.7.4.3 释放锁后 merge 成功" "Merge complete" "$res2"
# 4.7.4.3: 串行场景下, 前一个释放锁后, 另一容器可继续 merge
res3=$(printf 'y\n' | (cd "$box" && ovws merge "$n2") 2>&1 || true)
assert_contains "4.7.4.3 释放锁后另一容器可继续 merge" "Merge complete" "$res3"

summary
teardown
exit_code
