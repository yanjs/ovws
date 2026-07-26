#!/bin/bash
# req 4.2.2: 只读 bind 对存在的系统目录必须成功；失败则 enter 失败
# 用生成脚本静态检查：不再对存在目录使用 || true 吞掉错误
. "$(dirname "$0")/../lib/harness.sh"
setup

script=$(python3 /ovws-bin/lib/enter_setup.py \
    --root-dir /home/felix/sandbox/x \
    --upper-dir /tmp/u --work-dir /tmp/w --merged-dir /tmp/m 2>/dev/null || true)

# 在沙箱内路径可能不同；直接读仓库生成逻辑的特征
gen=$(python3 - <<'PY'
import importlib.util
spec = importlib.util.spec_from_file_location("es", "/ovws-bin/lib/enter_setup.py")
m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
print(m.generate_script("/home/x", "/tmp/u", "/tmp/w", "/tmp/m", []))
PY
)

assert_contains "4.2.2 存在目录 bind-ro 失败则 exit" "failed to bind-ro" "$gen"
# 只检查 bind-ro 行，不把 stage umount 的 || true 算进去
ro_lines=$(printf '%s\n' "$gen" | grep 'mount --bind -o ro' || true)
assert_not_contains "4.2.2 bind-ro 不再 || true" "|| true" "$ro_lines"
assert_contains "4.2.2 仅当目录存在时 bind" "if [ -d /etc ]" "$gen"

# 功能回归：正常 enter 后 /etc 仍只读
box=$(sandbox_dir ro-bind-ok)
auto_container "$box" <<'EOF'
echo x >> /etc/ovws-probe 2>/dev/null && echo "[ETC=ok_bug]" || echo "[ETC=denied]"
exit
EOF
assert_contains "4.2.2 正常 enter 后 /etc 只读" "[ETC=denied]" "$(capture)"

summary
teardown
exit_code
