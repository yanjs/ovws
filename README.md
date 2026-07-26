# ovws — overlay workspace

多 AI agent 共享虚拟环境。零拷贝、零 root、零污染 host。

> ⚠️ **受限支持**：ovws 依赖 overlayfs 内核模块，需要项目目录在原生 Linux 文件系统（ext4、xfs、btrfs）上。
> 如果项目位于 NTFS/FUSE/exFAT 分区（如 WSL 中的 `/mnt/c/`、`/mnt/d/`），**不可用**。
> 解决方案：将项目移到 WSL 原生文件系统（如 `/home/user/projects/`）。

## 安装

### 依赖
- `python3`、`rsync`
- 内核支持 overlayfs 和 user namespace（Linux 5.11+，一般已开启）
- 项目目录需在原生 Linux 文件系统（ext4/xfs/btrfs），NTFS/FUSE 不支持

克隆并安装：

```bash
git clone <repo> ~/.local/share/ovws
~/.local/share/ovws/install.sh
```

`install.sh` 会自动创建符号链接到 `~/.local/bin/`，并检查 `~/.local/bin` 是否在 `$PATH` 中。

也可手动安装：

```bash
mkdir -p ~/.local/share ~/.local/bin
git clone <repo> ~/.local/share/ovws
ln -s ~/.local/share/ovws/ovws ~/.local/bin/ovws
```

### 验证

```bash
ovws version
```

### 卸载

```bash
rm ~/.local/bin/ovws
rm -rf ~/.local/share/ovws
```

### 更新

```bash
cd ~/.local/share/ovws && git pull
```

## 快速开始

```bash
cd ~/my-project

# 进入虚拟环境
ovws enter

# 你现在在 container 中，可以随意读写
touch test.txt
rm -rf node_modules
npm install

# 退出，数据保留
exit

# 看看 host 有没有被污染
ls test.txt        # host 看不到，还在 container 里
ls node_modules    # host 的 node_modules 完好无损

# 列出容器
ovws list

# 确认修改无误后，合入 host
ovws merge <name>

# 清理旧容器
ovws rm <name>
```

## 术语

| 术语 | 含义 |
|------|------|
| **host** | 运行 `ovws` 前的原始环境 |
| **container** | 进入 `ovws` 后的隔离环境 |
| **`$OVWS_ROOT`** | 进入时所在的目录，固定为此值 |
| **namespace** | 由 `$OVWS_ROOT` 的绝对路径确定，不同目录下的容器互不可见 |
| **穿透目录** | 写入直接到 host 的目录，不经过 overlay 隔离 |

## 命令参考

### `ovws enter [name]`

进入虚拟环境。

- `ovws`（无参数）：显示帮助，不进入虚拟环境（避免误触发隔离环境）
- 无 `name`：自动生成唯一名称并进入
- 有 `name`：进入指定名称的容器；不存在则自动创建并进入，已存在则重入

### `exit`

在 container 内执行，退出到 host。overlay 数据永久保留。

### `ovws list`

列出当前名称空间下的所有容器。

### `ovws merge [-y|--yes] <name>`

将指定容器的 overlay 合入 host。必须在 **enter 时的同一目录** 执行。

- 合入前列出变更（新增 / 覆盖 / 删除），默认需确认；`-y` 跳过确认
- 无变更时不删除容器；成功应用变更后自动删除该容器
- 文件↔目录类型冲突时拒绝合入（不做复杂替换）

### `ovws rm <name>`

删除指定容器的 overlay 数据。不能删除正在运行的容器。

### `ovws help`

显示帮助信息。

### `ovws version`

显示版本号。

## 工作流

### 日常使用

```bash
# 进入
cd /path/to/work
ovws enter

# 在 container 中工作...
# 编辑、编译、测试、清理，随意操作

# 退出
exit

# 合入
ovws merge <name>
```

### 多 agent 并行

```bash
# Agent A
cd /shared-project
ovws enter   # 容器 A

# Agent B（另一个终端）
cd /shared-project
ovws enter   # 容器 B（与 A 隔离）

# 各自工作，互不影响
# 各自 merge 或丢弃
```

## 工作原理

```
host 文件系统（只读 lower）
        │
  ┌─────┴─────┐
  │ overlayfs │  ← upper 层存于 ~/.ovws/...
  └─────┬─────┘
        │
container（lower + upper 合并视图）
        │
  写入 → upper 层，host 不受影响
  穿透目录 → 直接写入 host
```

核心依赖：

- `unshare --user --mount`：无需 root 创建 mount namespace
- `overlayfs`：文件系统级隔离，只记录变更
- `python3`：enter 挂载脚本生成与 merge 合入
- `rsync`：仅 `install.sh` 安装拷贝用（合入不依赖 rsync）

## 项目结构

```
ovws/
├── ovws                 ← bash 主脚本（入口、路由、enter/list/merge/rm）
├── lib/
│   ├── enter_setup.py   ← 生成 enter 内 mount 脚本
│   └── merge.py         ← merge 变更检测与应用
└── requirement.md       ← 详细需求与测试点
```

运行时（不在仓库中）：

```
~/.ovws/<绝对路径>/containers/<name>/
├── upper/            ← overlay upper 层
├── work/             ← overlay work 层
├── created           ← 创建时间（epoch）
├── root              ← enter 时的 $OVWS_ROOT
└── running.lock      ← session flock（运行中）
```

## 开发计划

按优先级分阶段实现：

| 优先级 | 模块 | 语言 | 对应需求 |
|--------|------|------|---------|
| P0 | `enter` / `exit` | bash | 3.1, 3.2, 4.1~4.6 |
| P1 | `list` / `rm` | bash | 3.3, 3.5 |
| P2 | `merge`（含 merge.py） | bash + python | 3.4, 4.7 |
| P3 | `help` / `version` | bash | 3.6, 3.7 |

## 限制

- 不支持嵌套进入（已在 container 中时再次 `ovws` 被拒绝）
- 当前目录是 `/tmp` 等穿透目录时无法进入
- 当前目录是 `/` 时无法进入
- 存在后台进程时 `exit` 行为未定义

## 参考

- [需求规格](./requirement.md) — 详细需求与测试点（84 个）
