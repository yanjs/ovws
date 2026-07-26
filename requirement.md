# 需求说明

开发一款适合多 ai agent 同时读写的虚拟环境。要求在磁盘空间极为紧张的环境工作，目标为最小的空间 overhead 的同时，性能也不能损失。无需 root 权限。

---

## 1. 命名

- [ ] 1. 命令命名为 `ovws`（含义是 overlay workspace），可通过环境变量 `$OVWS` 覆盖
- [ ] 2. 所有脚本中应使用 `"${OVWS:-ovws}"` 引用命令名，而非硬编码

---

## 2. 名称空间

`ovws` 的所有操作限定在当前目录的名称空间（namespace）下，名称空间由当前工作目录的绝对路径确定。

### 2.1 独立性

- [ ] 1. 在 `~` 和 `~/proj` 下分别运行 `ovws`，是两个完全独立的环境，互不可见
- [ ] 2. `ovws list` 只列出当前名称空间下的容器，看不到其他名称空间的容器
- [ ] 3. `ovws merge <name>` 只在当前名称空间下查找容器

### 2.2 路径确定

- [ ] 1. 名称空间由当前工作目录的绝对路径确定
- [ ] 2. 路径 `/home/user` 和 `/home/user/`（带尾斜杠）视为同一名称空间

### 2.3 存储结构

- [ ] 1. overlay 数据存放在 `~/.ovws/<绝对路径>/containers/<name>/` 下
- [ ] 2. `~/.ovws/<绝对路径>/containers/` 下的目录名与 `ovws list` 输出一致
- [ ] 3. 示例：当前目录 `/home/user/proj`，overlay 数据路径为 `~/.ovws/home/user/proj/containers/`

---

## 3. 命令接口

### 3.1 `ovws` / `ovws enter`

- [ ] 1. `ovws`（无参数）显示帮助，等价于 `ovws help`（不进入虚拟环境；进入需显式 `ovws enter`。避免误触发有副作用的隔离环境）
- [ ] 2. `ovws enter`（无参数）：进入当前目录 `./`（固定为 `$OVWS_ROOT`）的虚拟环境，自动生成唯一名称
- [ ] 3. 自动生成的名称在 `$OVWS_ROOT` 名称空间内唯一
- [ ] 4. 每次无参数调用生成不同的名称
- [ ] 5. `ovws enter <name>`：进入指定名称的虚拟环境
- [ ] 6. 指定名称不存在时自动创建并进入；已存在则重入该容器
- [ ] 7. 容器名必须是单一路径分量：禁止 `/`、禁止 `.` / `..`，否则报错 `Invalid container name`（`enter` / `merge` / `rm` 均校验）

### 3.2 `exit`（container 内命令）

- [ ] 1. container 内执行 `exit` 退出到 host
- [ ] 2. 退出后 shell prompt 回到 host
- [ ] 3. 退出后 overlay 数据永久保留，不自动删除

### 3.3 `ovws list`

- [ ] 1. 列出当前名称空间下的所有容器
- [ ] 2. 每个容器显示：名称 + 创建时间
- [ ] 3. 空名称空间时输出空列表

### 3.4 `ovws merge <name>`

- [ ] 1. 将指定容器的 overlay 合入 host 对应路径
- [ ] 2. 容器名称不存在时报错
- [ ] 3. 支持 `-y` / `--yes` 跳过确认（非交互）

### 3.5 `ovws rm <name>`

- [ ] 1. 删除指定容器的 overlay 数据
- [ ] 2. 删除后 `ovws list` 不再显示该容器
- [ ] 3. 容器名称不存在时报错
- [ ] 4. 不能删除当前正在运行的容器（容器目录下 `running.lock` 被 session `flock` 持有则视为运行中；避免依赖 host `/proc/mounts`，因其看不到其他 mount namespace）
- [ ] 5. 不能 merge 当前正在运行的容器（与 3.5.4 相同判定）

### 3.6 `ovws help` / `ovws --help`

- [ ] 1. 显示帮助信息
- [ ] 2. `ovws help` 和 `ovws --help` 输出相同

### 3.7 `ovws version` / `ovws --version`

- [ ] 1. 显示版本号
- [ ] 2. `ovws version` 和 `ovws --version` 输出相同

### 3.8 通用要求

- [ ] 1. 所有命令在非 root 用户下可执行
- [ ] 2. 所有命令不需要 sudo 提权

---

## 4. 虚拟环境规则

### 4.1 `pwd` 一致性

- [ ] 1. host 和 container 内 `pwd` 输出相同
- [ ] 2. container 内未修改的文件与 host 完全一致（内容、权限、类型、目录结构）
- [ ] 3. container 内与 host 的差异仅限于：container 中修改/新建/删除的文件，以及穿透目录中的内容

### 4.2 只读规则

#### 4.2.1 `$OVWS_ROOT` 以内

- [ ] 1. `$OVWS_ROOT` 及以下的目录继承 host 的可写性（host 可写的目录 container 内也可写）
- [ ] 2. `$OVWS_ROOT` 下 host 可写的目录，container 内也可写
- [ ] 3. 可在 `$OVWS_ROOT` 下新建目录
- [ ] 4. 可在 `$OVWS_ROOT` 下新建文件
- [ ] 5. 可在 `$OVWS_ROOT` 下删除文件

> 注：原 4.2.1.3「host 只读目录 container 内继承只读」已砍掉——在 unshare `--map-root-user` 的 user namespace 下无法绕过 `CAP_DAC_OVERRIDE`，只读权限位继承不可实现且非核心目标。host 只读保护由 4.2.2（`/` 只读）在 namespace 层面统一处理。

#### 4.2.2 `$OVWS_ROOT` 以外

- [ ] 1. 不在 `$OVWS_ROOT` 以下的目录在 container 内全部只读
- [ ] 2. 防止 ai agent 乱删东西
- [ ] 3. container 内不能在 `/etc` 下新建/修改/删除文件
- [ ] 4. container 内不能在 `/usr` 下新建/修改/删除文件
- [ ] 5. container 内不能在 `/` 下新建/修改/删除文件
- [ ] 6. container 内不能在 `/home/other-user/` 下写入（不属于 `$OVWS_ROOT`）
- [ ] 7. container 内不能在 `/var` 下写入（含 `/var/tmp`；不属于穿透目录时）

实现方案：进入新 mount namespace 后，先把会被 overlay 或只读 bind 覆盖的穿透目录 bind 到 `/tmp` 暂存，再对 host 目录（`/home`、`/etc`、`/usr`、`/bin`、`/sbin`、`/lib`、`/lib64`、`/opt`、`/var`、`/srv`、`/mnt`、`/media`、`/root`）逐一 `mount --bind -o ro` 设为只读（user namespace 内无法 `remount,ro` 整个 `/`）。**目录在 host 上存在时 bind 失败则 enter 失败**（不再 `|| true` 静默跳过）；目录不存在则跳过。随后将 `$OVWS_ROOT` overlay 和暂存的穿透目录 bind 回原路径，作为明确的可写例外；`/tmp` 等未被覆盖的穿透目录保持原 mount。

### 4.3 写入隔离

#### 4.3.1 container 与 host 隔离

- [ ] 1. container 内在 `$OVWS_ROOT` 下新建文件，host 对应路径看不到
- [ ] 2. container 内在 `$OVWS_ROOT` 下修改文件，host 对应文件不变
- [ ] 3. container 内在 `$OVWS_ROOT` 下删除文件，host 对应文件不受影响
- [ ] 4. 退出后再进入同一 container，之前的写入仍然存在

#### 4.3.2 多 container 隔离

- [ ] 1. Container A 在 `$OVWS_ROOT` 下创建的文件，Container B（同一 namespace，不同名称）看不到
- [ ] 2. Container A 和 B 各自独立写入，互不影响
- [ ] 3. 两个 container 同时存在时，各自看到的都是 host 的原始文件

### 4.4 穿透目录

#### 4.4.1 默认列表

- [ ] 1. 默认穿透目录列表包括 `/tmp` 和 `~/.ccache`
- [ ] 2. `~/.ccache` 的实际路径在进入前（host 侧）展开，`~` 解析为 host 的 `$HOME`

#### 4.4.2 穿透行为

- [ ] 1. 穿透目录可读可写，写入的内容体现在 host 的相同目录
- [ ] 2. 穿透目录不被 overlay 隔离（写入直接到 host，不走 upper 层）
- [ ] 3. 穿透目录不受只读规则限制（即使不在 `$OVWS_ROOT` 下也可写）
- [ ] 4. `$OVWS_ROOT` 下包含穿透目录时，该目录写入直接到 host
- [ ] 5. 同一 `$OVWS_ROOT` 下，非穿透目录正常走 overlay 隔离

#### 4.4.3 自定义穿透目录

- [ ] 1. 进入时可通过参数追加自定义穿透目录列表
- [ ] 2. 自定义穿透目录支持绝对路径和相对路径，相对路径相对于 `$OVWS_ROOT` 解析
- [ ] 3. 自定义穿透目录行为与默认穿透目录一致（可读可写、写入直达 host、不走 overlay）
- [ ] 4. 穿透目录在 host 上不存在时，**不报错也不创建**，跳过该目录（不隐式 `mkdir`；维护"实际存在的穿透目录列表"，只对存在的做 bind 挂载。不存在的目录在 container 内走 overlay 隔离，不穿透）
- [ ] 5. 穿透目录列表不做去重，重复或包含关系不影响功能

### 4.5 禁止嵌套

- [ ] 1. 已经在 container 内（`OVWS_ROOT` 存在）时，再次执行任何 `ovws` 子命令被拒绝（含 `enter` / `merge` / `rm` / `list`；`help` / `version` 除外）
- [ ] 2. 通过判断环境变量 `OVWS_ROOT` 是否存在来实现

### 4.6 overlay 存储

- [ ] 1. `~/.ovws/` 用于存放进入过的 container 的 overlay 数据
- [ ] 2. 每个 container 的数据彼此独立
- [ ] 3. `enter` 在 session 结束后清理 host 侧临时文件（inner 脚本、merged 挂载点目录）；不泄漏到 `$TMPDIR`

### 4.7 合入（merge）

#### 4.7.1 基本合入

- [ ] 1. 将当前名称空间下指定 container 的 overlay 写入 host 的对应路径
- [ ] 2. 不提供子路径粒度，合入整个 `$OVWS_ROOT`
- [ ] 3. host 和 overlay 都修改了同一文件，host 的改动被 overlay 覆盖
- [ ] 4. 若同一路径在 host 与 upper 类型不同（文件↔目录等），**拒绝 merge** 并报错，不部分写入（不做复杂替换）
- [ ] 5. apply 前做 preflight：目标类型不兼容则拒绝，避免半写入
- [ ] 6. 文件权限位（mode）变更视为 update 并合入 host

#### 4.7.2 安全确认机制

- [ ] 1. merge 前总是列出变化文件（分新增/覆盖/删除三类），用户确认后执行
- [ ] 2. 用户拒绝时不执行合入

#### 4.7.3 Whiteout 处理

whiteout（overlayfs 中标记删除的字符设备）在遍历 upper 层时自然归类为"删除"，无需特殊处理，安全确认机制同样适用。

#### 4.7.4 并发控制

- [ ] 1. 使用 namespace 级 `.merge.lock` + `flock` 禁止多 container 同时 merge（进程异常退出后锁自动释放，无陈旧锁）
- [ ] 2. 第一个 merge 未完成时，第二个 merge 报错
- [ ] 3. merge 完成后释放锁，后续 merge 可正常执行

#### 4.7.5 自动清理

- [ ] 1. merge 成功应用变更后，自动删除该容器的 overlay 数据（等价于自动执行 `ovws rm`）
- [ ] 2. merge 失败时保留 overlay 数据，不自动删除
- [ ] 3. 无变更（Nothing to merge）时**不删除**容器

### 4.8 必要设备节点

container 继承 host 的 `/dev`（不对 `/dev` 做 overlay 或整目录只读 bind），保证常用设备可用：

- [ ] 1. `/dev/null` 为字符设备，可写（丢弃输出）
- [ ] 2. `/dev/zero` 为字符设备，可读（零填充）
- [ ] 3. `/dev/urandom` 为字符设备，可读（非阻塞熵）
- [ ] 4. `/dev/random` 为字符设备，可读
- [ ] 5. 不要求在 container 内 `mknod`；以 host 已有节点为准

---

## 5. 边界情况

### 5.1 `$OVWS_ROOT` 下包含 mount 点

- [ ] 1. `$OVWS_ROOT` 下包含 mount 点（含 **恰好挂在 `$OVWS_ROOT` 本身**）时，拒绝进入并提示 `$OVWS_ROOT contains mount points, unsupported`

### 5.2 符号链接

- [ ] 1. 符号链接的可写性取决于被指向的目标的可写性
- [ ] 2. 指向可写目录的符号链接，通过该链接写入成功
- [ ] 3. 指向只读目录的符号链接，通过该链接写入失败

### 5.3 拒绝进入条件

- [ ] 1. 当前目录 `./` 本身是穿透目录（如 `/tmp`）时，拒绝进入虚拟环境
- [ ] 2. 当前目录是 `/` 时，拒绝进入（因包含 `/proc` `/sys` `/dev`）
- [ ] 3. 路径含 overlay 不安全字符（`:` / `,` / 换行）时拒绝进入；其余路径在生成脚本中安全引用（含空格），不得被 shell 二次展开
- [ ] 4. 当前工作目录路径含符号链接（`pwd -L` ≠ `pwd -P`）时拒绝 enter/list/merge/rm，要求先 `cd` 到真实路径（避免 namespace 分裂）

### 5.5 容器元数据与 merge 路径

- [ ] 1. host 侧写入 `created`（时间戳）与 `root`（进入时的绝对路径）；`list` 只展示有 `created` 的容器；**新建** enter 失败则删除半成品目录
- [ ] 2. `ovws merge` 必须在与 `root` 文件相同的目录执行，否则拒绝（禁止从子目录误 merge）

### 5.4 可写性判定

- [ ] 1. `mkdir <path>` 成功与否取决于 `<path>` 父目录的可写性
- [ ] 2. `mv <src> <dst>` 成功与否取决于 `<dst>` 父目录的可写性
- [ ] 3. 删除文件视为一种写入操作，受父目录可写性约束

---

## 6. 未来需求（待细化，暂不实现）

- [ ] 1. 存在后台进程时 `exit` 的行为（未定义，退出时检测并提示"仍有 N 个进程，数据已保留，请手动清理"）
- [ ] 2. host 目录被修改后 container 的不一致问题

---

## 7. 依赖

- [ ] 1. 可依赖 overlayfs 实现文件系统隔离
- [ ] 2. 可依赖 `unshare --user --mount` 实现无需 root 的 mount namespace
- [ ] 3. 可依赖 `python3` 实现 merge；`rsync` 仅用于安装脚本拷贝，非合入路径
