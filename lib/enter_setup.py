#!/usr/bin/env python3
"""enter_setup.py — ovws enter 内部挂载脚本生成器。

由 `ovws` 的 cmd_enter 调用: 接收已解析好的结构化参数, 产出在 mount namespace
内执行的 bash 脚本文本 (stdout)。职责单一: 只生成脚本, 不碰 mount 实际执行。

用 Python 而非 bash printf 拼接, 是为了消除"外层生成脚本 vs 内层运行脚本"
的 $ 展开时机歧义 —— f-string 里 $stage_dir 是字面量, 不被外层 Python 展开,
无需 \\$ 转义 (旧 bash 实现因 \\$stage_dir 被外层提前展开为空而踩坑, 见 #3 修复).
"""

import argparse
import os
import shlex
import sys

# 需只读 bind 的 host 目录 (req 4.2.2.1/3/4/6)
# 穿透目录会先暂存，再在只读 bind 之后重新挂载为可写。
READONLY_SYS_DIRS = (
    "/home", "/etc", "/usr", "/bin", "/sbin", "/lib", "/lib64", "/opt",
    "/var", "/srv", "/mnt", "/media", "/root",
)

# overlay -o 用冒号/逗号分隔选项；路径中出现则拒绝，而非做复杂转义
UNSAFE_PATH_CHARS = (":", ",", "\n", "\r", "\0")


def validate_path(label, path):
    if not path.startswith("/"):
        print(f"Error: {label} must be absolute path: {path}", file=sys.stderr)
        sys.exit(1)
    for ch in UNSAFE_PATH_CHARS:
        if ch in path:
            print(f"Error: Refused: {label} contains unsafe character {ch!r}: {path}",
                  file=sys.stderr)
            sys.exit(1)


def generate_script(root_dir, upper_dir, work_dir, merged_dir, pass_dirs):
    """生成 in-namespace bash 脚本。

    挂载序列 (顺序敏感):
      1. flock session lock (跨 namespace 标记运行中)
      2. make-rprivate /
      3. 暂存会被 overlay/只读 bind 覆盖的穿透目录到 /tmp stage
      4. 挂 overlay 到 merged_dir
      5. host 目录 bind -o ro
      6. bind merged_dir -> root_dir (overlay 覆盖只读 host 视图)
      7. bind stage (host 真实) -> 穿透目录 (恢复显式可写例外)
      8. 设 OVWS_ROOT, cd, bash（继承 flock fd）

    /tmp 等未被覆盖的穿透目录保持原 mount，避免把 /tmp bind 到自身内部。
    created/root 元数据由 host 侧 ovws 写入（/home 只读 bind 后容器内不可写 ~/.ovws）。
    """
    def is_under(path, parent):
        return path == parent or path.startswith(parent.rstrip("/") + "/")

    covered_pt = [
        d for d in pass_dirs
        if is_under(d, root_dir)
        or any(is_under(d, sys_dir) for sys_dir in READONLY_SYS_DIRS)
    ]
    # stage 路径用字面 $stage_dir，运行时展开；序号无用户输入
    staged_pt = [(d, f"$stage_dir/{i}") for i, d in enumerate(covered_pt)]
    session_lock = os.path.join(os.path.dirname(upper_dir), "running.lock")

    q = shlex.quote
    lines = [
        "#!/bin/bash",
        "set -euo pipefail",
        "",
        "# 0. session 锁: 持有期间 container 视为 running (req 3.5.4)",
        f"exec 9>{q(session_lock)}",
        'flock -n 9 || { echo "Error: container already running" >&2; exit 1; }',
        "",
        "# 关闭 mount 传播",
        "mount --make-rprivate /",
        "",
        "# 1. /tmp 暂存区 (host 真实穿透目录)",
        "stage_dir=$(mktemp -d)",
    ]

    # 2. 在任何只读 bind 之前暂存会被覆盖的穿透目录
    for d, stage_d in staged_pt:
        # stage_d 含 $stage_dir 字面量，不能整体 shlex.quote；目录本身用 quote
        lines.append(
            f'mkdir -p "{stage_d}" && '
            f'if [ -d {q(d)} ]; then mount --bind {q(d)} "{stage_d}"; fi'
        )

    lines += [
        "",
        "# 3. 挂载 overlay",
        (
            "mount -t overlay overlay "
            f"-o lowerdir={q(root_dir)},upperdir={q(upper_dir)},workdir={q(work_dir)} "
            f"{q(merged_dir)}"
        ),
        "",
        "# 4. host 目录只读 (显式穿透目录稍后恢复为可写)",
    ]

    for sys_dir in READONLY_SYS_DIRS:
        # 存在则必须成功设为只读；不存在则跳过（如无 /lib64 的系统）
        lines.append(
            f"if [ -d {q(sys_dir)} ]; then "
            f"mount --bind -o ro {q(sys_dir)} {q(sys_dir)} "
            f'|| {{ echo "Error: failed to bind-ro {sys_dir}" >&2; exit 1; }}; fi'
        )

    lines += [
        "",
        "# 5. 用 overlay 替换当前目录",
        f"mount --bind {q(merged_dir)} {q(root_dir)}",
        "",
        "# 6. bind 暂存(host 真实) -> 穿透目录",
    ]

    # 6. 在只读 host 视图和 overlay 之后恢复显式可写穿透目录
    for d, stage_d in staged_pt:
        lines.append(
            f'if [ -d {q(d)} ]; then mount --bind "{stage_d}" {q(d)}; fi'
        )

    # 7. 环境变量 + bash（不用 exec，以便退出后清 stage）
    lines += [
        "",
        "# 7. 设置环境变量并进入",
        f"export OVWS_ROOT={q(root_dir)}",
        f"cd {q(root_dir)}",
        "",
        "bash",
        "rc=$?",
        "# 清理 /tmp stage（host 可见的 mktemp 目录）",
    ]
    for d, stage_d in staged_pt:
        lines.append(f'umount "{stage_d}" 2>/dev/null || true')
    lines += [
        'rm -rf "$stage_dir" 2>/dev/null || true',
        "exit \"$rc\"",
    ]

    return "\n".join(lines) + "\n"


def main():
    parser = argparse.ArgumentParser(
        description="ovws enter 内部挂载脚本生成器 (输出到 stdout)")
    parser.add_argument("--root-dir", required=True, help="$OVWS_ROOT 绝对路径")
    parser.add_argument("--upper-dir", required=True, help="overlay upper 目录")
    parser.add_argument("--work-dir", required=True, help="overlay work 目录")
    parser.add_argument("--merged-dir", required=True, help="overlay 挂载点 (临时)")
    parser.add_argument("--passthrough", action="append", default=[],
                        help="穿透目录 (已过滤为存在的绝对路径, 可重复)")
    args = parser.parse_args()

    for label, p in (("root-dir", args.root_dir), ("upper-dir", args.upper_dir),
                     ("work-dir", args.work_dir), ("merged-dir", args.merged_dir)):
        validate_path(label, p)
    for p in args.passthrough:
        validate_path("passthrough", p)

    script = generate_script(
        root_dir=args.root_dir,
        upper_dir=args.upper_dir,
        work_dir=args.work_dir,
        merged_dir=args.merged_dir,
        pass_dirs=args.passthrough,
    )
    sys.stdout.write(script)


if __name__ == "__main__":
    main()
