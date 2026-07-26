# ovws 测试套件

对照 [`requirement.md`](../requirement.md) 的逐项验收测试。每项可独立运行，也可整套跑。

## 用法

```bash
# 跑全部
bash test/runner.sh

# 只跑匹配的文件 (按文件名子串过滤)
bash test/runner.sh readonly       # 匹配含 "readonly" 的文件
bash test/runner.sh 4_            # 跑 4 节
bash test/runner.sh t_3_           # 跑 3 节

# 单独跑一个测试
bash test/4-rules/t_3_readonly-outside-root.sh

# 列出所有测试
bash test/runner.sh --list
```

每个测试文件输出 `✓`/`✗`/`~`/`!`/`-` 行，末尾一行汇总
`[pass=N fail=N xfail=N xpass=N skip=N]`，退出码 = fail 数。

### 可选 Podman 环境

Podman 不是 ovws 的运行依赖。若 host 项目位于 NTFS/FUSE，或希望使用一次性
测试环境，可用 helper 在 Debian slim image 中构建依赖，并把测试 sandbox
放在原生 Linux tmpfs：

```bash
# 构建 image 并跑全部测试
bash test/podman.sh

# 只跑文件名匹配 merge-basic 的测试
bash test/podman.sh --no-build merge-basic

# 仅构建 image
bash test/podman.sh --build-only
```

容器需要 `--privileged` 才能在内部使用 user/mount namespace、chroot 和
overlayfs。因此该环境适合功能测试，不用于证明容器逃逸等安全边界。
使用 rootless Podman 时，还需先为当前用户配置 `/etc/subuid` 和
`/etc/subgid`；helper 会在构建前检查。

Podman helper 会依次运行两层测试：

1. `runner.sh`：mapped-root chroot 沙箱，验证 overlay、merge 和隔离行为。
2. `runner-user.sh`：以真实非 root `tester` 进程验证普通权限位、非 root
   命令、`/` 写保护；mount fixture 由容器 root 创建后再降权验证。

第二层覆盖第一层因 mapped-root 限制而 SKIP 的 7 项边界断言。

## 结构

```
test/
├── lib/harness.sh          # 共享原语: setup/teardown, auto_container, assert_*, xfail
├── runner.sh                # 收集并跑所有 t_*.sh
├── runner-user.sh           # Podman 内真实非 root 权限/边界测试
├── podman.sh                # 可选 Podman 两层测试入口
├── Containerfile.podman     # 可选测试 image
├── 1-naming/                # req 1   命名
├── 2-namespace/             # req 2   名称空间
├── 3-commands/              # req 3   命令接口
├── 4-rules/                 # req 4   虚拟环境规则 (只读/隔离/穿透/嵌套/合入)
└── 5-boundary/              # req 5   边界情况
```

文件名 = `t_<小序号>_<描述>.sh`，序号仅用节内小号 (1, 2, 3…)，
便于需求大节号变动时文件名稳定。文件内注释标明对应 requirement.md 编号。

## 状态标记

- `✓` PASS — 断言通过。
- `✗` FAIL — 断言失败，**红，需要修**。
- `~` **XFAIL** — 已知 bug，断言按"正确行为"写但当前会失败；不阻塞套件。bug 修好后自动转 `!`。
- `!` **XPASS** — xfail 的断言意外通过了 → bug 可能已被修复，留意。
- `-` SKIP — 环境无法构造场景 (如 user ns 内不能 bind mount)，不是 bug。

## 已知 bug (XFAIL 记录)

| req | 现象 | 根因 |
|-----|------|------|
| 4.2.3 | host 只读子目录 container 内仍可写 | `--map-root-user` 绕过 555 权限检查 |
| 3.1.5 | `ovws enter <新名>` 报 not found | 无 create 命令；enter 对新建场景拒绝 |
| 4.4.2/4.4.3 | root 内 `--passthrough` 未覆盖 overlay | bind 顺序/路径解析有误 (`ovws:141-147`) |
| 4.4.3.4 | 不存在的穿透目录未 `mkdir -p` | enter 流程无 mkdir 步骤 |

## 安全模型 (runner 用)

`bash test/runner.sh` 把每个测试文件关进一个 **chroot 沙箱**（外层 `unshare --user --mount --map-root-user` + self-bind + chroot）：
- 所有写入（`$HOME`、`/etc`、`/tmp`、`/usr`，乃至上述 bug 的泄漏）全部落进沙箱目录，**真实 host 文件系统不可能被改**。
- 非 root（mapped root 在 userns 内无 CAP 逃逸 chroot）。
- ovws 以 `OVWS_INNERNS=1` 运行，复用外层 userns、只取新 mount ns（见 `ovws:161-169`）——避免在 chroot 内嵌套 `unshare --user`（`/proc` 缺失会失败）。
- 单独 `bash test/x.sh`（不经过 runner）在真实 host 上跑，**不**有此隔离；仅供快速调试。

> 沙箱内进程是 mapped-root (uid 0)，拥有 CAP_DAC_OVERRIDE，会绕过 555 权限位。因此纯权限位测试（5.2.3、5.4、5.1.1）在沙箱内 SKIP；4.2.2.3/5/6 改记为 XFAIL（应靠 mount-ro 而非 perms 拒绝）。

## 环境要求

- 原生 Linux 文件系统 (ext4/xfs/btrfs)，非 NTFS/FUSE
- 内核支持 overlayfs + unprivileged user namespace + 嵌套 userns（外层 `--user`、内层 `--mount`）
- `unshare`、`rsync`、`python3`、`findmnt`、`setpriv`（沙箱内权限位 SKIP 用，可选）

## 性能注意

`ovws enter` 涉及 `unshare` + mount + `exec bash`，CPU 满载时较慢。
整机高负载 (load > 50) 时 4 节测试可能超时；可设 `OVWS_TIMEOUT` 调大：

```bash
OVWS_TIMEOUT=120 bash test/runner.sh
```
