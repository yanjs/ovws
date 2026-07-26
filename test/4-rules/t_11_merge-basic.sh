#!/bin/bash
# req 4.7.1: 基本合入 — 整个 $OVWS_ROOT 合入 host；overlay 覆盖 host 同名改动
. "$(dirname "$0")/../lib/harness.sh"
setup

box=$(sandbox_dir merge-basic)
echo "host-orig" > "$box/f.txt"
# 在容器运行前就建好将被删除的文件，使容器 rm 产生 whiteout
echo "to-delete" > "$box/to-delete.txt"
# 未触碰的 host 子目录不会出现在 upper 中，合入时必须保留
mkdir -p "$box/untouched"
echo "keep" > "$box/untouched/keep.txt"

name=$(auto_container "$box" <<'EOF'
echo "container-merged" > f.txt
echo "container-new" > new.txt
rm -f to-delete.txt
exit
EOF
)

out=$(printf 'y\n' | (cd "$box" && ovws merge "$name") 2>&1 || true)
# 4.7.1.1: overlay 写入合入 host 对应路径
assert_file_exists "4.7.1.1 合入后 host 收到 new.txt" "$box/new.txt"
assert_eq "4.7.1.1 合入后 new.txt 内容" "container-new" "$(cat "$box/new.txt")"
# 4.7.1.3: host 和 overlay 都改了同一文件 — overlay 覆盖 host
assert_eq "4.7.1.3 overlay 覆盖 host 同名改动" "container-merged" "$(cat "$box/f.txt")"
# 4.7.1.2: 不提供子路径粒度，整个 root 合入 (new + delete 都生效)
assert_not_exist "4.7.1.2 删除也合入 host" "$box/to-delete.txt"
# upper 中缺失表示未修改，而不是删除
assert_eq "4.7.1.1 保留未触碰的 host 子目录" "keep" "$(cat "$box/untouched/keep.txt" 2>/dev/null)"

summary
teardown
exit_code
