# OpenOS 文件系统、路径与自启（事实）

## 1. 目录与 PATH

| 路径 | 用途 |
|---|---|
| `/` | 根文件系统（启动盘） |
| `/bin` | 系统命令（OpenOS 自带） |
| `/usr/bin` | 用户程序目录，在 PATH 中 |
| `/home/bin` | 用户私有命令，在 PATH 中 |
| `/lib` | 系统库 |
| `/etc` | 配置（`/etc/rc.d`、`/etc/rc.cfg`、`/etc/filesystem.cfg`） |
| `/home` | 用户目录（`.shrc` 在这里） |
| `/mnt/<短地址>` | 其他磁盘挂载点，目录名以 `/` 结尾 |
| `/tmp` | 临时文件系统，约 64 KB，**重启清空** |

PATH 默认 `/bin:/usr/bin:/home/bin:.`；放进 PATH 目录的文件可以直接按文件名运行。

## 2. 文件系统 API 事实

- `require("filesystem")`；路径分隔符是 `/`。
- `fs.list(path)` 返回**迭代器**；目录名带尾部 `/`。
- `fs.open(path, mode)` 的 mode 只有 `r/rb/w/wb/a/ab`，**没有 `"rw"`**；失败返回 `nil, reason`。
- 句柄 `:read(n)` 单次最多 2048 B；EOF 返回 `nil`；错误返回 `nil, reason`。
- 每个文件系统同时打开句柄上限 16；异常路径也必须 `:close()`。
- `fs.size` / `fs.lastModified` / `fs.exists` / `fs.isDirectory` 可用。
- 磁盘剩余：`fs.get(path)` 拿到文件系统代理后调用 `spaceUsed()` / `spaceTotal()`。
- `fs.rename` / `fs.copy` 跨文件系统可能失败，要处理返回值。
- 挂载点目录名带尾斜杠；`fs.mount` / `fs.umount` / `fs.mounts` 管理挂载。

## 3. 读大文件（边界事实）

- 单次 `read` 上限 2048 B，大文件必须循环读。
- 必须设总大小上限（按 `freeMemory()` 收紧）；超过上限拒绝或只读前 N KB。
- 不要一次性把大文件展开成行表：先 `fs.size` 判断。
- 读取本身消耗调用预算和能量。

## 4. 断电安全（后果事实）

- 直接覆盖写原文件，中途断电/失败会留下**不完整文件**，原内容也丢了。
- 安全替换的事实做法：在同目录写临时文件 → `:close()`（确保落盘）→ 校验大小 → 直接 `rename` 覆盖目标（OC 的 `rename` 会覆盖已存在的目标，**不要先 remove 目标**：目标是目录会被递归删除，且 rename 失败时旧文件已经没了）→ 失败时保留临时文件并报告，不能静默丢数据。
- 不同目录可能跨文件系统，rename 会失败。

## 5. 安装与自启（事实）

- 单文件程序放 `/usr/bin/<name>.lua`，输入 `<name>` 即可运行；OC 程序绝大多数是单文件。
- **`shell.resolve` 只在 PATH 里找文件，会跳过目录**：多文件装成 `/usr/bin/<name>/` 后输入 `<name>` 找不到，需要额外一个启动器文件（如 `/usr/bin/<name>.lua`，内容 `dofile("/usr/bin/<name>/init.lua")`）。
- 开机自启的三种方式：

| 方式 | 位置 | 说明 |
|---|---|---|
| `.shrc` | `/home/.shrc` | 每次打开 shell 执行；写程序名即可。**不要加 `&`**，OpenOS sh 不支持后台符号；需要常驻用 rc 服务 |
| rc 服务 | `/etc/rc.d/<name>.lua` + `/etc/rc.cfg` | 需导出 `start()`；适合系统服务 |
| 磁盘 autorun | 挂载盘根目录 `autorun.lua` 或 `.autorun.lua` | 挂载时自动执行；可在 `/etc/filesystem.cfg` 关闭 |

- EEPROM 只有 4 KB，只放引导代码；长程序必须放磁盘。
- `flash` 命令可读/存/重写 EEPROM。

## 6. 日志（事实）

- `/tmp` 只有 64 KB，重启清空；日志放 `/home` 或数据盘。
- 日志没有上限会占满磁盘；常见上限 64～256 KB 并轮转（删除最旧、重命名）。
- 每次 `fs.size` 有开销，可以每 N 次写检查一次。

## 7. 路径与安全（事实）

- 用户输入的路径可能包含 `..`，能逃逸出应用目录；需要 `fs.canonical` 规范化后校验。
- 下载/网络内容不能直接 `load` 执行；先落盘、校验大小与来源。
- 写文件前要检查目标是目录还是文件、磁盘空间是否足够（`spaceUsed` / `spaceTotal`）。
- 并发写同一文件时可用 `/tmp/<name>.lock`：创建失败说明已有实例在跑，退出时删除。
