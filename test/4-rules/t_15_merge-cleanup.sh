#!/bin/bash
# req 4.7.5: merge 成功后自动删除；失败/无变更时保留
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

# 4.7.5.2: merge 失败时保留 — flock 占住锁
n2=$(auto_container "$box" <<'EOF'
echo c2 > new2.txt
exit
EOF
)
container2="$(ns_dir "$box")/$n2"
lock="$(ns_dir "$box")/.merge.lock"
touch "$lock"
( flock 8; sleep 60 ) 8>"$lock" &
holder=$!
for _ in $(seq 1 20); do
    flock -n "$lock" true 2>/dev/null || break
    sleep 0.05
done
out=$(printf 'y\n' | (cd "$box" && ovws merge "$n2") 2>&1 || true)
assert_dir_exists "4.7.5.2 merge 失败时保留 overlay 数据" "$container2"
kill -9 "$holder" 2>/dev/null || true
wait "$holder" 2>/dev/null || true
sleep 0.1

# 4.7.5.3: 无变更时不删除容器
n3=$(auto_container "$box" <<'EOF'
exit
EOF
)
container3="$(ns_dir "$box")/$n3"
out3=$(cd "$box" && ovws merge -y "$n3" 2>&1 || true)
assert_contains "4.7.5.3 无变更提示 Nothing" "Nothing to merge" "$out3"
assert_dir_exists "4.7.5.3 无变更不删除容器" "$container3"

# 清理
printf 'y\n' | (cd "$box" && ovws merge "$n2") >/dev/null 2>&1 || true
(cd "$box" && ovws rm "$n3") >/dev/null 2>&1 || true

summary
teardown
exit_code
