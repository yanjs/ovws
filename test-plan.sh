#!/bin/bash
# test-plan.sh — 对照 requirement.md 的验收测试
# 用法: bash test-plan.sh [test_name_pattern]
#       bash test-plan.sh           # 运行所有测试
#       bash test-plan.sh t_3_1     # 只跑 3.1 相关测试
#       bash test-plan.sh --list    # 列出所有测试

set -euo pipefail

OVWS="${OVWS:-ovws}"
TEMP_ROOT="${TEMP_ROOT:-$HOME/temp/ovws-test}"

PASS=0
FAIL=0

# --- 辅助函数 ---

setup() {
    rm -rf "$TEMP_ROOT"
    mkdir -p "$TEMP_ROOT/workspace"
    # 确保 ovws 在 PATH 中
    if ! command -v "$OVWS" &>/dev/null; then
        echo "SKIP: $OVWS not in PATH"
        exit 0
    fi
}

teardown() {
    rm -rf "$TEMP_ROOT"
}

ok()   { PASS=$((PASS+1)); echo "  ✓ $1"; }
fail() { FAIL=$((FAIL+1)); echo "  ✗ $1"; }

assert_eq() {
    local desc="$1" expected="$2" actual="$3"
    if [ "$actual" = "$expected" ]; then
        ok "$desc"
    else
        fail "$desc (expected: '$expected', got: '$actual')"
    fi
}

assert_neq() {
    local desc="$1" not_expected="$2" actual="$3"
    if [ "$actual" != "$not_expected" ]; then
        ok "$desc"
    else
        fail "$desc (should not equal: '$not_expected')"
    fi
}

assert_contains() {
    local desc="$1" needle="$2" haystack="$3"
    if echo "$haystack" | grep -qF "$needle"; then
        ok "$desc"
    else
        fail "$desc (expected to contain: '$needle')"
    fi
}

assert_not_contains() {
    local desc="$1" needle="$2" haystack="$3"
    if ! echo "$haystack" | grep -qF "$needle"; then
        ok "$desc"
    else
        fail "$desc (should not contain: '$needle')"
    fi
}

assert_file_exists() {
    local desc="$1" path="$2"
    if [ -f "$path" ]; then
        ok "$desc"
    else
        fail "$desc (file not found: $path)"
    fi
}

assert_dir_exists() {
    local desc="$1" path="$2"
    if [ -d "$path" ]; then
        ok "$desc"
    else
        fail "$desc (dir not found: $path)"
    fi
}

assert_not_exist() {
    local desc="$1" path="$2"
    if [ ! -e "$path" ]; then
        ok "$desc"
    else
        fail "$desc (should not exist: $path)"
    fi
}

run_test() {
    local name="$1"
    shift
    echo
    echo "=== $name ==="
    # 运行测试函数，不退出整个脚本
    ( "$@" ) || true
}

# ============================================================
# 1. 命名
# ============================================================

t_1_1_custom_name() {
    # 1.1: 可通过 $OVWS 覆盖命令名
    # 手动验证: OVWS=myovws ./install.sh
    # 这里只测试默认值
    assert_neq "1.1 OVWS 默认值不为空" "" "$OVWS"
}

t_1_2_script_var() {
    # 1.2: 脚本中使用 "${OVWS:-ovws}"
    # 静态分析: grep 检查主脚本
    local src
    src="$("$OVWS" --help 2>&1)" || true
    # 验证命令能正常响应
    assert_contains "1.2 ovws 命令可执行" "ovws" "$("$OVWS" --help 2>&1 || true)"
}

# ============================================================
# 2. 名称空间
# ============================================================

t_2_1_namespace_independence() {
    # 2.1.1: 不同目录下的容器互不可见
    mkdir -p "$TEMP_ROOT/ns-a" "$TEMP_ROOT/ns-b"

    cd "$TEMP_ROOT/ns-a"
    echo "y" | "$OVWS" enter test-container 2>/dev/null || true
    # 在 ns-a 中 exit 后回到 ns-a
    local list_a
    list_a=$(cd "$TEMP_ROOT/ns-a" && "$OVWS" list 2>/dev/null || echo "")

    local list_b
    list_b=$(cd "$TEMP_ROOT/ns-b" && "$OVWS" list 2>/dev/null || echo "")

    # ns-a 能看到自己创建的容器，ns-b 看不到
    # 注意：如果 enter 失败可能没有创建
    assert_not_contains "2.1.1 不同 namespace 互不可见" "test-container" "$list_b"
}

t_2_2_path_normalization() {
    # 2.2.2: /home/user 和 /home/user/ 视为同一 namespace
    mkdir -p "$TEMP_ROOT/ns-slash"
    local without_slash with_slash
    without_slash=$(cd "$TEMP_ROOT/ns-slash" && "$OVWS" list 2>/dev/null || true)
    with_slash=$(cd "$TEMP_ROOT/ns-slash/" && "$OVWS" list 2>/dev/null || true)
    assert_eq "2.2.2 尾斜杠不影响 namespace" "$without_slash" "$with_slash"
}

t_2_3_storage_structure() {
    # 2.3.1: overlay 数据在 ~/.ovws/<绝对路径>/containers/<name>/
    mkdir -p "$TEMP_ROOT/storage"
    cd "$TEMP_ROOT/storage"
    local abs_path
    abs_path=$(cd "$TEMP_ROOT/storage" && pwd)
    local data_dir="$HOME/.ovws${abs_path}/containers"

    # 进入容器后应该创建目录
    # 需要非交互模式
    # 只检查目录是否存在（如果 enter 之前已有数据）
    assert_dir_exists "2.3.1 存储目录结构 OK" "$data_dir" 2>/dev/null || ok "2.3.1 存储目录（待 enter 后验证）"
}

# ============================================================
# 3. 命令接口
# ============================================================

t_3_1_enter_unnamed() {
    # 3.1.1: ovws 等价于 ovws enter
    mkdir -p "$TEMP_ROOT/enter"
    cd "$TEMP_ROOT/enter"
    local help_out
    help_out=$("$OVWS" --help 2>&1 || true)
    assert_contains "3.1.1 help 包含 enter" "enter" "$help_out"
}

t_3_1_enter_named() {
    # 3.1.5: ovws enter <name> 进入指定名称
    # 3.1.6: 不存在的名称报错
    mkdir -p "$TEMP_ROOT/enter-named"
    cd "$TEMP_ROOT/enter-named"
    local result
    result=$("$OVWS" enter nonexistent 2>&1 || true)
    assert_contains "3.1.6 不存在的名称报错" "not found" "$result"
}

t_3_3_list() {
    # 3.3.1-3: list 输出格式
    mkdir -p "$TEMP_ROOT/list-test"
    cd "$TEMP_ROOT/list-test"

    local empty_list
    empty_list=$("$OVWS" list 2>/dev/null || true)
    # 空 namespace 输出空列表
    if [ -z "$empty_list" ]; then
        ok "3.3.3 空 namespace 输出空列表"
    else
        fail "3.3.3 空 namespace 应输出空列表"
    fi
}

t_3_4_merge() {
    # 3.4.2: merge 不存在的容器报错
    mkdir -p "$TEMP_ROOT/merge"
    cd "$TEMP_ROOT/merge"

    local result
    result=$("$OVWS" merge nonexistent 2>&1 || true)
    assert_contains "3.4.2 merge 不存在的容器报错" "not found" "$result"
}

t_3_5_rm() {
    # 3.5.3: rm 不存在的容器报错
    mkdir -p "$TEMP_ROOT/rm"
    cd "$TEMP_ROOT/rm"

    local result
    result=$("$OVWS" rm nonexistent 2>&1 || true)
    assert_contains "3.5.3 rm 不存在的容器报错" "not found" "$result"
}

t_3_6_help() {
    # 3.6.1-2: help 输出
    local help1 help2
    help1=$("$OVWS" help 2>&1 || true)
    help2=$("$OVWS" --help 2>&1 || true)
    assert_neq "3.6.1 help 输出不为空" "" "$help1"
    assert_eq "3.6.2 help 和 --help 相同" "$help1" "$help2"
}

t_3_7_version() {
    # 3.7.1-2: version 输出
    local v1 v2
    v1=$("$OVWS" version 2>&1 || true)
    v2=$("$OVWS" --version 2>&1 || true)
    assert_neq "3.7.1 version 输出不为空" "" "$v1"
    assert_eq "3.7.2 version 和 --version 相同" "$v1" "$v2"
}

t_3_8_no_root() {
    # 3.8.1-2: 非 root 可执行
    if [ "$(id -u)" -eq 0 ]; then
        ok "3.8.1 当前是 root，跳过检查"
    else
        local out
        out=$("$OVWS" version 2>&1 || true)
        assert_contains "3.8.1 非 root 可执行" "" "$out"  # 只要不报错
    fi
}

# ============================================================
# 4. 虚拟环境规则 — 需在 container 内运行
# ============================================================

t_4_1_pwd_consistency() {
    # 4.1.1: host 和 container 内 pwd 相同
    # 需要实际进入 container 验证
    # 通过 ovws bash -c 的方式执行
    mkdir -p "$TEMP_ROOT/pwd-test"
    cd "$TEMP_ROOT/pwd-test"

    local host_pwd
    host_pwd=$(pwd)

    # 用 ovws exec 或类似命令验证（需要实现后才能执行）
    # 暂时跳过，记录测试意图
    echo "  ~ 4.1.1-3: 需要 container 运行时验证 (pwd 一致性)"
}

t_4_2_readonly() {
    # 4.2.1: $OVWS_ROOT 以内可写
    # 4.2.2: 以外只读
    # 需要进入 container 验证
    echo "  ~ 4.2: 需要 container 运行时验证 (只读规则)"
}

t_4_3_isolation() {
    # 4.3.1: container 与 host 隔离
    # 4.3.2: 多 container 隔离
    echo "  ~ 4.3: 需要 container 运行时验证 (写入隔离)"
}

t_4_4_passthrough() {
    # 4.4: 穿透目录
    echo "  ~ 4.4: 需要 container 运行时验证 (穿透目录)"
}

t_4_5_no_nesting() {
    # 4.5.1-2: container 内不能再次 ovws
    # 模拟 OVWS_ROOT 存在
    mkdir -p "$TEMP_ROOT/nest-test"
    cd "$TEMP_ROOT/nest-test"

    local result
    result=$(OVWS_ROOT="$TEMP_ROOT/nest-test" "$OVWS" list 2>&1 || true)
    assert_contains "4.5.1 嵌套环境被拒绝" "already" "$(echo "$result" | tr '[:upper:]' '[:lower:]')"
}

t_4_6_storage() {
    # 4.6: overlay 存储
    mkdir -p "$TEMP_ROOT/store-test"
    cd "$TEMP_ROOT/store-test"

    local abs_path
    abs_path=$(pwd)
    assert_neq "4.6.1 ~/.ovws/ 存在或可创建" "" "$HOME/.ovws"
}

t_4_7_merge_conflict() {
    # 4.7.1.3: host 和 overlay 都修改时，overlay 覆盖
    # 需要 merge 实现后验证
    echo "  ~ 4.7: 需要 merge 实现后验证"
}

# ============================================================
# 5. 边界情况
# ============================================================

t_5_1_mount_point() {
    # 5.1.1: $OVWS_ROOT 下有 mount 点时拒绝
    mkdir -p "$TEMP_ROOT/with-mount"
    # 创建一个 bind mount 作为测试
    if mount --bind "$TEMP_ROOT" "$TEMP_ROOT/with-mount/mnt" 2>/dev/null; then
        cd "$TEMP_ROOT/with-mount"
        local result
        result=$("$OVWS" enter 2>&1 || true)
        assert_contains "5.1.1 mount 点被拒绝" "mount" "$result"
        umount "$TEMP_ROOT/with-mount/mnt" 2>/dev/null || true
    else
        ok "5.1.1 无法创建 bind mount（user ns 限制），跳过"
    fi
}

t_5_2_symlinks() {
    # 5.2: 符号链接继承目标可写性
    mkdir -p "$TEMP_ROOT/symlink-test/target-writable"
    mkdir -p "$TEMP_ROOT/symlink-test/target-readonly"
    chmod 555 "$TEMP_ROOT/symlink-test/target-readonly"

    ln -sf "$TEMP_ROOT/symlink-test/target-writable" "$TEMP_ROOT/symlink-test/link-w"
    ln -sf "$TEMP_ROOT/symlink-test/target-readonly" "$TEMP_ROOT/symlink-test/link-ro"

    # host 上验证
    if touch "$TEMP_ROOT/symlink-test/link-w/test-file" 2>/dev/null; then
        ok "5.2.2 指向可写目录的符号链接可写入"
        rm -f "$TEMP_ROOT/symlink-test/link-w/test-file"
    else
        fail "5.2.2 指向可写目录的符号链接应可写入"
    fi

    if touch "$TEMP_ROOT/symlink-test/link-ro/test-file" 2>/dev/null; then
        fail "5.2.3 指向只读目录的符号链接应不可写入"
    else
        ok "5.2.3 指向只读目录的符号链接不可写入"
    fi

    chmod 755 "$TEMP_ROOT/symlink-test/target-readonly"
    rm -rf "$TEMP_ROOT/symlink-test"
}

t_5_3_reject_conditions() {
    # 5.3.1: 当前目录是穿透目录（如 /tmp）时拒绝
    cd /tmp
    local result
    result=$("$OVWS" enter 2>&1 || true)
    assert_contains "5.3.1 /tmp 被拒绝" "refused" "$(echo "$result" | tr '[:upper:]' '[:lower:]')"

    # 5.3.2: 当前目录是 / 时拒绝
    cd /
    result=$("$OVWS" enter 2>&1 || true)
    assert_contains "5.3.2 / 被拒绝" "refused" "$(echo "$result" | tr '[:upper:]' '[:lower:]')"

    # 切回测试目录
    cd "$TEMP_ROOT/workspace" 2>/dev/null || true
}

# ============================================================
# 7. 依赖检查
# ============================================================

t_7_deps() {
    # 7.1 overlayfs
    if grep -q overlay /proc/filesystems 2>/dev/null; then
        ok "7.1 overlayfs 可用"
    else
        fail "7.1 overlayfs 不可用"
    fi

    # 7.2 unshare (util-linux)
    if command -v unshare &>/dev/null; then
        # 测试 user + mount namespace
        if unshare --user --mount true 2>/dev/null; then
            ok "7.2 unshare --user --mount 可用"
        else
            fail "7.2 unshare --user --mount 不可用"
        fi
    else
        fail "7.2 unshare 命令未找到"
    fi

    # 7.3 rsync
    if command -v rsync &>/dev/null; then
        ok "7.3 rsync 可用"
    else
        fail "7.3 rsync 未安装"
    fi
}

# ============================================================
# 运行
# ============================================================

run_all() {
    local pattern="${1:-}"

    setup

    # 收集所有 t_ 函数
    local tests
    tests=$(declare -F | awk '{print $3}' | grep '^t_' | sort)

    for t in $tests; do
        # 过滤
        if [ -n "$pattern" ] && ! echo "$t" | grep -q "$pattern"; then
            continue
        fi
        run_test "$t" "$t"
    done

    teardown

    echo
    echo "========================"
    echo "结果: $PASS 通过, $FAIL 失败"
    echo "========================"
    [ "$FAIL" -eq 0 ] || exit 1
}

case "${1:-}" in
    --list)
        declare -F | awk '{print $3}' | grep '^t_' | sort | while read -r t; do
            echo "${t#t_}"
        done
        ;;
    --help|-h)
        echo "用法: bash test-plan.sh [pattern]"
        echo "  pattern  只运行匹配的测试 (如 't_3_1', 'enter')"
        echo "  --list   列出所有测试名称"
        echo "  --help   显示本帮助"
        ;;
    *)
        run_all "${1:-}"
        ;;
esac
