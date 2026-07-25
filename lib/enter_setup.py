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

# 需只读 bind 的系统目录 (req 4.2.2.3/4/5)
# /home 不在此列 —— ro /home 会锁死 /home 下穿透目录挂载点 (如 ~/.ccache)
READONLY_SYS_DIRS = ("/etc", "/usr", "/bin", "/sbin", "/lib", "/lib64", "/opt")


def generate_script(root_dir, upper_dir, work_dir, merged_dir, pass_dirs):
    """生成 in-namespace bash 脚本。

    挂载序列 (顺序敏感):
      1. make-rprivate /
      2. 暂存 root 内穿透目录到 root 外 stage (overlay 前, bind 源=host 真实)
      3. 挂 overlay 到 merged_dir
      4. bind merged_dir -> root_dir (overlay 覆盖 root 视图)
      5. bind stage (host 真实) -> root 内穿透目录 (覆盖 overlay)
      6. 系统目录 bind -o ro
      7. 设 OVWS_ROOT, cd, exec bash

    root 外的穿透目录无需 bind: namespace 内该路径未被 overlay 覆盖, 本就是 host 真实.
    """
    # root 内的穿透目录 (需暂存 + bind 回覆盖 overlay)
    inner_pt = [d for d in pass_dirs if d.startswith(root_dir + "/")]

    lines = [
        "#!/bin/bash",
        "set -euo pipefail",
        "",
        "# 关闭 mount 传播",
        "mount --make-rprivate /",
        "",
        "# 1. root 外暂存区 (host 真实穿透目录快照)",
        "stage_dir=$(mktemp -d)",
    ]

    # 2. 暂存 root 内穿透目录 (overlay 前)
    for d in inner_pt:
        rel = d[len(root_dir) + 1:]
        stage_d = f"$stage_dir/{rel}"  # $ 字面量, Python 不展开
        lines.append(f'mkdir -p "{stage_d}" && if [ -d "{d}" ]; then mount --bind "{d}" "{stage_d}"; fi')

    lines += [
        "",
        "# 3. 挂载 overlay",
        f'mount -t overlay overlay -o lowerdir="{root_dir}",upperdir="{upper_dir}",workdir="{work_dir}" "{merged_dir}"',
        "",
        "# 4. 用 overlay 替换当前目录",
        f'mount --bind "{merged_dir}" "{root_dir}"',
        "",
        "# 5. root 内穿透目录: bind 暂存(host 真实) 覆盖 overlay",
    ]

    # 5. bind stage -> root 内穿透目录 (overlay 后)
    for d in inner_pt:
        rel = d[len(root_dir) + 1:]
        stage_d = f"$stage_dir/{rel}"
        lines.append(f'if [ -d "{d}" ]; then mount --bind "{stage_d}" "{d}"; fi')

    # 6. 系统目录只读
    lines.append("")
    lines.append("# 6. 系统目录只读 (bind -o ro)")
    for sys_dir in READONLY_SYS_DIRS:
        lines.append(f'mount --bind -o ro "{sys_dir}" "{sys_dir}" 2>/dev/null || true')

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
