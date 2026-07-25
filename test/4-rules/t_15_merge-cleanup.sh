#!/bin/bash
# req 4.7.5: merge 成功后自动删除 overlay 数据；失败时保留
# 锁路径 = namespace 目录下 .merge.lock
. "$(dirname "$0")/../lib/harness.sh"
setup

box=$(sandbox_dir merge-cleanup)
name=$(auto_container "$box" <<'EOF'
echo c > new.txt
exit
EOF
)
container_path="$(ns_dir "$box")/$name"

# 4.7.5.1: merge 成功后自动删除 overlay 数据
printf 'y\n' | (cd "$box" && ovws merge "$name") >/dev/null 2>&1 || true
assert_not_exist "4.7.5.1 merge 成功后 overlay 数据自动删除" "$container_path"

# 4.7.5.2: merge 失败时保留 overlay 数据 — 占住 namespace 级锁模拟失败条件
n2=$(auto_container "$box" <<'EOF'
echo c2 > new2.txt
exit
EOF
)
container2="$(ns_dir "$box")/$n2"
echo fake > "$(ns_dir "$box")/.merge.lock"
out=$(printf 'y\n' | (cd "$box" && ovws merge "$n2") 2>&1 || true)
assert_dir_exists "4.7.5.2 merge 失败时保留 overlay 数据" "$container2"
rm -f "$(ns_dir "$box")/.merge.lock"
# 清理
printf 'y\n' | (cd "$box" && ovws merge "$n2") >/dev/null 2>&1 || true

summary
teardown
exit_code
