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
import sys

# 需只读 bind 的 host 目录 (req 4.2.2.1/3/4/6)
# 穿透目录会先暂存，再在只读 bind 之后重新挂载为可写。
READONLY_SYS_DIRS = ("/home", "/etc", "/usr", "/bin", "/sbin", "/lib", "/lib64", "/opt")


def generate_script(root_dir, upper_dir, work_dir, merged_dir, pass_dirs):
    """生成 in-namespace bash 脚本。

    挂载序列 (顺序敏感):
      1. make-rprivate /
      2. 暂存会被 overlay/只读 bind 覆盖的穿透目录到 /tmp stage
      3. 挂 overlay 到 merged_dir
      4. host 目录 bind -o ro
      5. bind merged_dir -> root_dir (overlay 覆盖只读 host 视图)
      6. bind stage (host 真实) -> 穿透目录 (恢复显式可写例外)
      7. 设 OVWS_ROOT, cd, exec bash

    /tmp 等未被覆盖的穿透目录保持原 mount，避免把 /tmp bind 到自身内部。
    """
    def is_under(path, parent):
        return path == parent or path.startswith(parent.rstrip("/") + "/")

    covered_pt = [
        d for d in pass_dirs
        if is_under(d, root_dir)
        or any(is_under(d, sys_dir) for sys_dir in READONLY_SYS_DIRS)
    ]
    staged_pt = [(d, f"$stage_dir/{i}") for i, d in enumerate(covered_pt)]

    lines = [
        "#!/bin/bash",
        "set -euo pipefail",
        "",
        "# 关闭 mount 传播",
        "mount --make-rprivate /",
        "",
        "# 1. /tmp 暂存区 (host 真实穿透目录)",
        "stage_dir=$(mktemp -d)",
    ]

    # 2. 在任何只读 bind 之前暂存会被覆盖的穿透目录
    for d, stage_d in staged_pt:
        lines.append(f'mkdir -p "{stage_d}" && if [ -d "{d}" ]; then mount --bind "{d}" "{stage_d}"; fi')

    lines += [
        "",
        "# 3. 挂载 overlay",
        f'mount -t overlay overlay -o lowerdir="{root_dir}",upperdir="{upper_dir}",workdir="{work_dir}" "{merged_dir}"',
        "",
        "# 4. host 目录只读 (显式穿透目录稍后恢复为可写)",
    ]

    for sys_dir in READONLY_SYS_DIRS:
        lines.append(f'mount --bind -o ro "{sys_dir}" "{sys_dir}" 2>/dev/null || true')

    lines += [
        "",
        "# 5. 用 overlay 替换当前目录",
        f'mount --bind "{merged_dir}" "{root_dir}"',
        "",
        "# 6. bind 暂存(host 真实) -> 穿透目录",
    ]

    # 6. 在只读 host 视图和 overlay 之后恢复显式可写穿透目录
    for d, stage_d in staged_pt:
        lines.append(f'if [ -d "{d}" ]; then mount --bind "{stage_d}" "{d}"; fi')

    # 7. 环境变量 + cd + exec
    lines += [
        "",
        "# 7. 设置环境变量并进入",
        f"export OVWS_ROOT={root_dir}",
        f"cd {root_dir}",
        "",
        "exec bash",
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

    # 参数校验: 路径须为绝对
    for label, p in (("root-dir", args.root_dir), ("upper-dir", args.upper_dir),
                     ("work-dir", args.work_dir), ("merged-dir", args.merged_dir)):
        if not p.startswith("/"):
            print(f"Error: {label} must be absolute path: {p}", file=sys.stderr)
            sys.exit(1)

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
