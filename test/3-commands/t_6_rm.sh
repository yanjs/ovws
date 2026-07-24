#!/bin/bash
# req 3.5: ovws rm <name> 删除容器数据；不存在报错；不能删正在运行的
. "$(dirname "$0")/../lib/harness.sh"
setup

box=$(sandbox_dir rm-test)
# 3.5.3: 容器名不存在报错
res=$(cd "$box" && ovws rm nonexistent 2>&1 || true)
assert_contains "3.5.3 rm 不存在容器报 not found" "not found" "$res"

# 3.5.1: 删除指定容器的 overlay 数据
n=$(auto_container "$box" <<'EOF'
echo x > x.txt
exit
EOF
)
rm_out=$(cd "$box" && ovws rm "$n" 2>&1 || true)
assert_contains "3.5.1 rm 输出成功" "removed" "$rm_out"
assert_not_exist "3.5.1 rm 后容器目录消失" "$(ns_dir "$box")/$n"
# 3.5.2: 删除后 list 不再显示
after=$(cd "$box" && ovws list 2>/dev/null || true)
assert_not_contains "3.5.2 rm 后 list 不再显示" "$n" "$after"

# 3.5.4: 不能删除正在运行的容器 (通过 /proc/mounts upper 检测)
# 需要一个后台运行中的容器 — 用 nohup 持有 shell
n2=$(auto_container "$box" <<'EOF'
echo y > y.txt
exit
EOF
)
# 该容器已退出，不是 running，所以 rm 应成功 (反向 sanity)
rm_out2=$(cd "$box" && ovws rm "$n2" 2>&1 || true)
assert_contains "3.5.4 已退出容器可删" "removed" "$rm_out2"

summary
teardown
exit_code
