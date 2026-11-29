# OpenOS 自带命令速查

游戏内默认就有的命令，**不用安装、不用自己写**。做任何事之前先在这里找一遍——能直接用命令解决，就不要写 Lua。

来源：OpenComputers 官方源码生成的命令文档（`commands/opencomputers-*`）。**以游戏内 `man <命令>` 和 `which <命令>` 为准**；不同版本可能增删。

## 0. 三条最常用的"元命令"

| 命令 | 用法 | 说明 |
|---|---|---|
| `man` | `man TOPIC` | 打开内置手册页（分页器） |
| `which` | `which COMMAND` | 查命令解析到的实际路径（确认某命令存不存在） |
| `lua` | `lua` | **进入交互式 Lua 模式**；`lua FILE` 执行脚本 |

> OpenOS 的 shell（`sh`）是**命令解释器**，不是 Lua 解释器。要跑 Lua 片段：先输 `lua` 回车，或写成 `.lua` 文件再执行——这才是"进入模式"的正确做法。

> `lua` 有三点容易误解：
> 1. **没有 `-e` 参数**。`lua -e ...` 会把 `-e` 当文件名，报 `could not open -e for reading`（`bin/lua.lua` 只取 `args[1]`）。远程执行片段要先把代码写到 `/tmp/x.lua`，再 `lua /tmp/x.lua`。
> 2. `lua FILE` 的实际流程是：读文件（去掉开头 `#!` 行）→ `load` → `pcall(script, ...)`；出错打印错误并 `os.exit(false)`。所以它适合跑独立片段，**不适合长期驻留**（要常驻就写自己的程序，用 `rc` 起）。
> 3. 报错长度不同：交互式 `lua`（无参）用 `xpcall(code, debug.traceback)`，**报错是整段 traceback**；`lua FILE` 用 `pcall`，只有一行 message。做远程执行/日志回传时要限长（参考实现截到 8 KB），否则可能占满屏幕或内存。
> 4. `lua FILE` 的参数会先经过 `shell.parse`：以 `-` 开头的参数会被当作选项吃掉。要给脚本传选项，写成 `lua FILE -- --list`，或直接执行脚本文件（`/home/bin/foo.lua --list`）。

## 1. 文件与目录

| 命令 | 用法 | 说明 |
|---|---|---|
| `ls` | `ls [OPTIONS] [FILE...]` | 列目录，支持格式化/排序/递归 |
| `list` | `list [PATH]` | 最小开销的原始目录列表（只要名字时用它，比 `ls` 快） |
| `cat` | `cat [FILE...]` | 原样输出文件内容 |
| `less` | `less [FILE]` | 可滚动分页查看（大文件首选） |
| `head` | `head [OPTION]... [FILE]...` | 输出开头若干行/字节 |
| `grep` | `grep [OPTIONS] PATTERN [FILE...]` | 按 Lua 模式查找匹配行，可递归 |
| `find` | `find [PATH] [--type=d\|f\|s] [--name=EXPR] [--iname=EXPR]` | 递归查找文件、目录或符号链接 |
| `tree` | `tree [OPTIONS] [FILE...]` | 树状显示目录 |
| `pwd` / `cd` | `pwd` / `pwd -P` / `cd DIR` / `cd -` | 当前目录（`-P` 解析真实路径）/ 切换目录 |
| `cp` | `cp [OPTIONS] SOURCE... DEST` | 复制文件、符号链接或整棵目录树 |
| `mv` | `mv [OPTIONS] SOURCE... DEST` | 移动或重命名 |
| `rm` | `rm [OPTIONS] FILE...` | 删除文件、链接或目录 |
| `mkdir` / `rmdir` | `mkdir DIRECTORY...` / `rmdir DIR` | 建目录 / 删空目录（可级联删空父目录） |
| `touch` | `touch FILE` | 更新修改时间或建空文件 |
| `ln` | `ln FILE [TARGET]` | 创建虚拟符号链接 |
| `du` | `du [OPTIONS] [FILE...]` | 汇总文件大小与目录递归占用 |
| `df` | `df [FILE]...` | 文件系统容量与剩余空间 |
| `mktmp` | `mktmp [OPTIONS] [PATH]` | 建带随机名的临时文件/目录 |
| `edit` | `edit FILE` | **内置全屏文本编辑器**（改小配置文件够用） |
| `mount` | `mount` / `mount LABEL PATH` / `mount ADDRESS PATH` / `mount --bind PATH PATH` | 列出挂载 / 挂接文件系统 |
| `umount` | `umount PATH` / 按文件系统身份 | 卸载 |
| `label` | `label FILE [STRING]` / `label -a ADDRESS [STRING]` | 读/改文件系统标签 |

> 看大文件用 `less`，不要用 `cat`；只要文件名用 `list`，不要用 `ls`——省预算的小习惯。

## 2. 系统、组件与硬件

| 命令 | 用法 | 说明 |
|---|---|---|
| `components` | `components [FILTER...]` / `components -l` / `--limit=COUNT` | **列出可见组件**（排障第一步） |
| `primary` | `primary TYPE` / `primary TYPE ADDRESS` | 查/切某类型的主组件 |
| `address` | `address` | 输出本机组件地址（modem 通信要用） |
| `lshw` | `lshw` | 硬件概览 |
| `free` | `free` | 内存总量/已用/空闲 |
| `ps` | `ps` | 进程树与运行时统计 |
| `dmesg` | `dmesg [EVENT...]` | 持续打印事件（调试事件流） |
| `uptime` | `uptime` | 现实运行时长 |
| `date` | `date` | **游戏内**日期时间 |
| `time` | `time [COMMAND [ARGS...]]` | 测命令耗时 |
| `hostname` | `hostname [NAME] [--update]` | 查/设主机名 |
| `resolution` | `resolution` / `resolution W H` | 查/改屏幕分辨率 |
| `redstone` | `redstone SIDE [VALUE]` / `redstone -b SIDE COLOR [VALUE]` / `redstone -w [VALUE]` / `redstone -f [FREQ]` | 读写普通/捆绑/无线红石 |
| `clear` / `echo` / `yes` | `clear` / `echo TEXT` / `yes [STRING...]` | 清屏 / 输出 / 重复输出 |

## 3. 启动、服务与安装

| 命令 | 用法 | 说明 |
|---|---|---|
| `rc` | `rc SERVICE COMMAND [ARGS...]` / `rc SERVICE` | 管理 `/etc/rc.d/` 服务（**开机自启走这个**） |
| `source` | `source FILE` | 在子 shell 按行执行脚本 |
| `sleep` | `sleep NUMBER[SUFFIX]...` | 暂停（可带单位） |
| `install` | `install [NAME] [OPTIONS]...` | 把程序装到系统路径 |
| `flash` | `flash -l` / `flash -r FILE` / `flash [-q] BIOS_FILE [LABEL]` | 读/存/重写 EEPROM（**只有 4 KB**） |
| `reboot` / `shutdown` | `reboot` / `shutdown` | 重启 / 关机并清屏 |
| `oppm` | `oppm` | OpenPrograms 包管理器（联网装现成程序） |

## 4. shell 环境

| 命令 | 用法 | 说明 |
|---|---|---|
| `sh` | `sh` | 启动标准交互式 shell |
| `alias` / `unalias` | `alias NAME=value` / `unalias NAME` | 别名管理 |
| `set` / `unset` | `set VAR=VALUE` / `unset VAR` | 环境变量管理（`PATH` 也在里面） |
| `which` | `which COMMAND` | 命令路径 |

## 5. 网络与传输

| 命令 | 用法 | 说明 |
|---|---|---|
| `wget` | `wget URL [FILE]` | **HTTP 下载，流式写盘**；`-f` 覆盖、`-q` 安静、`-Q` 超级安静；失败自动删残留 |
| `pastebin` | `pastebin get ID FILE` / `pastebin put FILE` / `pastebin run ID [ARGS]` | 粘贴板传输：下载 / 上传 / 直接运行 |
| `useradd` / `userdel` | `useradd NAME` / `userdel NAME` | 授权/移除玩家用户 |

> PC → OC 传文件最简路径就是 `wget`；完整流程、配置放行、低性能影响要点见 `references/transfer.md`。
> `pastebin` 可作备选，但要求外网可达且内容公开，**别传敏感内容**。

## 6. 数据处理（需要数据卡）

| 命令 | 用法 | 说明 |
|---|---|---|
| `base64` | `base64 [FILE...]` | Base64 编/解码 |
| `md5sum` / `sha256sum` | `md5sum [FILE...]` / `sha256sum [FILE...]` | 摘要校验；**两者都会把整个文件读进内存**，只适合小文件 |
| `deflate` / `inflate` | `deflate` / `inflate` | 压缩/解压（走数据卡） |
| `gpg` | `gpg -ce FILE` 等 | 加密/解密/签名/验签/生成密钥 |

## 7. 机器人与结构（机器人上可用）

| 命令 | 用法 | 说明 |
|---|---|---|
| `build` | `build PLAN` | 按 `0`/`1` 分层蓝图搭建 |
| `dig` | `dig SIZE` | 向下挖方形竖井，遇到不可破坏方块停止 |
| `go` | `go DIRECTION [COUNT]` | 按次数移动/转向 |
| `maze` | `maze WIDTH LENGTH` | 生成并挖随机迷宫 |
| `refuel` | `refuel` | 查看/加注/弹出机器人燃料 |
| `irc` | `irc NICKNAME [SERVER[:PORT]]` | 全屏 IRC 聊天客户端 |

## 8. MCNET 软件网络栈（需要网络卡）

| 命令 | 用法 | 说明 |
|---|---|---|
| `ifconfig` | `ifconfig` | 查接口状态、绑定额外本地地址 |
| `ping` | `ping ...` | 类似 ICMP 的探测 |
| `nc` | `nc ...` | 终端输入输出桥接到 TCP 套接字 |
| `arp` | `arp` | 查 ARP 表 |
| `route` | `route` | 查路由表 |

> 这套是 OC 自己的软件网络栈（网络卡 `network` 组件），**和 `internet` 卡的 HTTP 是两回事**：前者用于 OC↔OC，后者才连真实网络。

## 9. 常见问题

- **`lua` 才有交互 Lua 模式**；直接把 Lua 语句粘到 shell 里不会执行。
- `lua` **没有 `-e`**：`lua -e 'code'` 会把 `-e` 当文件名（报 `could not open -e`），代码要先落盘成 `/tmp/x.lua` 再 `lua /tmp/x.lua`。
- `wget` 不加 `-f` 遇到同名文件会拒绝覆盖。
- `sha256sum` / `md5sum` 整读进内存；大文件只比 `df` / 文件大小。
- `flash` 的 EEPROM 只有 4 KB，长程序必须放磁盘。
- `oppm` / `pastebin` 都要联网，且受 `config/OpenComputers.cfg` 的 `internet` 规则限制（见 `references/transfer.md`）。
