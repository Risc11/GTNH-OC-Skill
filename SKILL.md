---
name: opencomputers-lua
description: "OpenComputers / OpenOS / GTNH 的 Lua 开发：屏幕 UI、系统工具、常驻服务、最简通信、文件导入、机器人/红石/AE 自动化，按机器性能做低负载实现。"
whenToUse: "为 OpenComputers / OpenOS / GTNH-OC 写或排查 Lua 程序：屏幕界面、自动化、通信、文件导入，或卡顿/超时/红屏/内存不足/能耗过高。"
---

# OpenComputers Lua 开发

OC 是**资源受限**环境：每 tick 调用预算、KB 级内存、MB 级磁盘、显卡每 tick 有限次屏幕操作、5 秒不让出就被杀。**先算预算，再选实现。**

三条铁律：

1. **先用自带命令**：`wget`、`edit`、`ls/list`、`find`、`grep`、`rc`、`oppm`、`components`、`resolution`、`redstone`… 能用命令解决就不写 Lua。
2. **按性能选型**：能不用屏幕就不用；能用 `term` 就不用 `gpu`；要界面就脏区重绘、整行写。
3. **默认不讲即假设**：按满配 T3 直接给方案，不等玩家回答；需要确认的事做成一段可粘贴的自检片段。

## 适用判据

| 任务 | 产物 |
|---|---|
| 屏幕 UI / 仪表盘 | 触摸菜单、状态面板 → `templates/screen-menu.lua` |
| 简单自动化 | 红石/机器/AE 轮询闭环 → `templates/automation.lua` |
| 常驻服务 / 通信 | modem 服务端 / 最简客户端 → `templates/modem-service.lua`、`modem-client.lua` |
| 文件导入 | PC→OC 优先 `wget` → `references/transfer.md` |
| 系统工具 | 批量脚本、安装器 → `templates/app/` |

只要合成配方/方块参数/硬件选购 → 不属于本技能。

## 工作流

**0. 目标机器**：默认满配 T3（160×50/256 色、768 KB 内存、4 MB 硬盘、预算 1.5/tick）；用户说明低配/机器人/微控制器才降档。设计按 T3，代码必须探测并自动降级。

**1. 探测**：启动时探测一次并缓存（`maxResolution`/`maxDepth`/`freeMemory`/`isAvailable`）。在 OC 上跑 Lua 片段要先输 `lua` 进交互模式，或写成 `.lua` 文件运行——`sh` 是命令解释器，**不能**直接把 Lua 语句粘到命令行。简单探测直接用命令：`components`、`lshw`、`free`、`address`。

**2. 算预算**：每 tick 预算 T1=0.5 / T2=1.0 / T3=1.5；`gpu.set` 按**调用次数**计费（整行写算 1 次）。草稿先答：每帧几次屏幕操作？每秒几帧？常驻内存多大？默认 1～2 帧/秒、只重绘变化行、预留 50% 余量。详见 `references/performance.md`。

**3. 选骨架**：

| 需求 | 首选 | 避免 |
|---|---|---|
| 纯文本 / 命令行 | `term` + `shell.execute` | 手工 `gpu` 绘制 |
| 菜单 / 仪表盘 | `gpu` + 脏区重绘 + 事件循环 | 每帧整屏 `fill` |
| 自动化 | 缓存组件 + `event.pull(interval)` + 只写变化 | 循环里 `component.list()`、不查返回值、无限重试 |
| 通信 | `modem.open` + 事件驱动 + 低频心跳，重活放外部 | 每秒广播、复杂协议、无超时重连 |
| PC→OC 传文件 | `wget -Q URL /home/x` + PC 起 HTTP 服务 | 自己写下载器、逐块打印进度 |
| 数据记录 | 追加写 + 定长轮转 | 内存里无限 `table.insert` |
| 长任务 | 分块处理 + 每步让出 | 单次循环超过 5 秒 |
| 第三方集成 | `component.list/methods` 探测 + 按地址 `proxy` | 硬编码 `component.me_interface` |

**4. 实现要点**：缓存组件代理（不在循环里查）；每个循环 ≤2 秒必有阻塞让出点；所有外部输入校验（`tonumber`/类型/长度）；可选组件 `isAvailable` + 降级路径；不整文件读入（`read` ≤2048 B 分块）；日志/队列/缓存全部有上限；主流程 `xpcall`，出错恢复屏幕颜色。

**5. 文件与系统**：程序放 `/usr/bin`；配置 `/etc/<name>.cfg`；临时数据 `/tmp`（64 KB、重启清空）；自启用 `/home/.shrc` 或 `/etc/rc.d/`；保存用原子替换（temp → close → 删旧 → rename）；挂载点目录名带尾斜杠。

**6. 验证**：唯一自动化环节是语法检查 `powershell -File scripts/check_lua.ps1 -Path <目录>`（一键版 `scripts/run_checks.ps1`）。**不做 mock/烟测**，运行行为在游戏内实测：`not enough energy`、`too many open files`、`not enough memory`、5 秒超时、界面卡顿。

**7. 交付**：写清档位与最低要求、安装/启动方式、每帧屏幕操作量、已知限制；需要玩家确认的事给**可粘贴自检片段**（含怎么进 `lua` 模式）。

## 红线（出现即改）

1. 每帧整屏 `fill` + 全量重绘
2. 每帧 `bitblt` 或每帧 `component.list()`
3. 单次循环/文件操作可能超过 5 秒不让出
4. 把整个文件/日志/网络历史读进内存
5. 没有上限的重试、队列、缓存
6. 用 `gpu.set` 逐字符写
7. 把 `require("colors")` 当作必然可用
8. 硬编码分辨率、色深、磁盘容量、组件地址

## 参考资料（按需读，不要一次全读）

| 文件 | 什么时候读 |
|---|---|
| `references/commands.md` | **先查**：自带命令能否直接完成 |
| `references/performance.md` | 算预算、优化手法、测量 |
| `references/hardware.md` | 档位参数、探测、降级策略 |
| `references/api.md` | API 签名、API 文档同步与检索流程 |
| `references/transfer.md` | PC→OC 传文件：wget、配置放行、失败文案 |
| `references/automation.md` | 自动化约束：状态机、返回检查、退避、看门狗 |
| `references/patterns.md` | 服务骨架、协议、配置、日志、错误处理 |
| `references/openos-files.md` | 文件系统、流、原子保存、安装与自启 |
| `references/ui.md` | GPU/term 绘制、触摸、脏区重绘、双缓冲 |
| `references/components.md` | 组件能力与开销 |
| `references/integrations.md` | AE2/GT/IC2 等第三方组件 |
| `templates/` | 菜单、自动化、modem 服务端/客户端、多文件骨架 |
| `scripts/` | 语法检查、脚手架、API 文档同步与检索 |
