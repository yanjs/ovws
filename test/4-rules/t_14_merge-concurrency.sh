#!/bin/bash
# req 4.7.4: 并发控制 — .lock 文件禁止多 container 同时 merge
# merge.py 锁路径 = upper 的父目录 (即容器目录) 下 .merge.lock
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
cdir1="$(ns_dir "$box")/$n1"
cdir2="$(ns_dir "$box")/$n2"

# 占住 n1 的锁 (锁在容器目录内)
echo "fake" > "$cdir1/.merge.lock"

# 4.7.4.2: 锁存在时 merge 报错
res=$(printf 'y\n' | (cd "$box" && ovws merge "$n1") 2>&1 || true)
assert_contains "4.7.4.2 锁存在时 merge 报错" "in progress" "$(echo "$res" | tr 'A-Z' 'a-z')"

rm -f "$cdir1/.merge.lock"
# 4.7.4.3: 释放锁后 merge 可正常执行
res2=$(printf 'y\n' | (cd "$box" && ovws merge "$n1") 2>&1 || true)
assert_contains "4.7.4.3 释放锁后 merge 成功" "Merge complete" "$res2"
# n2 仍可独立 merge (不同容器不同锁)
res3=$(printf 'y\n' | (cd "$box" && ovws merge "$n2") 2>&1 || true)
assert_contains "4.7.4.3 另一容器可独立 merge" "Merge complete" "$res3"

summary
teardown
exit_code
