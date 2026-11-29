---
name: opencomputers-lua
description: "OpenComputers / OpenOS / GTNH 的 Lua 开发：屏幕 UI、系统工具、常驻服务、最简通信、文件导入与局域网下载链路、机器人/红石/AE 自动化，按机器性能做低负载实现。"
whenToUse: "为 OpenComputers / OpenOS / GTNH-OC 写或排查 Lua 程序：屏幕界面、自动化、通信、文件导入/局域网下载、OC 联网配置，或卡顿/超时/程序报错/内存不足/能耗过高。"
---

# OpenComputers Lua 开发

OC 是**资源受限**环境：每 tick 调用预算、KB 级内存、MB 级磁盘、显卡每 tick 有限次屏幕操作、5 秒不让出就被杀。

本技能提供**事实、硬约束与可选项**，不规定实现形状。

## 优先级

1. 用户的实际需求与既有约束（机器档位、屏幕尺寸、语言、代码量、交互方式）。
2. **硬约束**：违反会直接失败（被杀、卡服、OOM、换机器即崩）。
3. 其余都是事实与可选项。需求简单时少写结构——不要为了"规范"加状态机、配置层、日志轮转、测试脚手架。

## 事实速记

| 事实 | 数值 / 行为 |
|---|---|
| 每 tick 调用预算 | T1 0.5 / T2 1.0 / T3 1.5，取所有 CPU/内存部件的平均值 |
| 超预算 | 抛 `LimitReached`，程序暂停到下一 tick |
| 屏幕成本 | `gpu.set` 等按**调用次数**收费，与字符串长度无关；整行写算 1 次 |
| 时间 | 单次不让出超过 5 秒会被强制终止 |
| 默认满配 T3 | 160×50 / 256 色 / 768 KB 内存 / 4 MB 磁盘；探测到低配再降级 |
| 内存与磁盘 | 内存 KB 级；`/tmp` 64 KB 且重启清空；每文件系统 16 个打开句柄 |
| 组件 | 每个组件首次 `proxy` 开销明显，代理与地址启动时取一次 |
| 能量 | 屏幕/文件/网络/机器人每次操作都耗能，电量不足时返回 `nil, "not enough energy"` |

## 适用判据

| 任务 | 先看 |
|---|---|
| 屏幕 UI / 仪表盘 | `references/ui.md`、`references/performance.md` |
| 简单自动化 | `references/patterns.md`、`templates/automation.lua` |
| 常驻服务 / 通信 | `references/patterns.md`、`templates/modem-service.lua`、`modem-client.lua` |
| 文件导入 / 局域网下载链路 | `references/transfer.md`（先 `wget`）；多文件、可重复同步看 `references/transfer-lan.md` |
| PC 侧远程下指令 / 回传结果 | `references/remote-control.md`（可选，非默认路径） |
| 系统工具 / 命令行 | `references/commands.md`（能用自带命令就不写 Lua） |
| API 签名 / 行为 | `references/api.md`、`references/components.md` |
| computer API / 关机重启 | `references/api.md`（注意必须 `require("computer")`） |
| 第三方模组组件 | `references/integrations.md` |

只要合成配方 / 方块参数 / 硬件选购 → 不属于本技能。

## 最小配方（够用即可，需要时再升级）

| 需求 | 最小做法 | 升级时机 |
|---|---|---|
| 红石条件 → 输出 | 缓存 `redstone` 代理；`event.pull(1)` 轮询；只在目标值变化时写 | 多阶段 / 断点恢复 → 状态机 |
| 状态面板 | `term` 定时差异刷新 | 要定位 / 颜色 / 局部更新 → `gpu` 行级写 |
| 周期性任务 | `event.timer` | 需跨重启继续 → 自启脚本 |
| 单文件导入 | `wget -Q URL /home/x` | 要校验 / 续传 / 自定义头 → 外部 HTTP 服务 |
| 两台机通信 | modem 固定端口 + 一条命令 | 多端 / 发现 / 复杂协议 → 外部服务 |
| 常驻服务 | 事件循环 + 退出清理 | 单次任务 → 不必常驻 |

## 工作方式（按需取用，不是必走流程）

- **默认假设**：按满配 T3 直接给方案，不等待确认；需要确认的事项做成可粘贴的自检片段（含进入 `lua` 模式的方法）。
- 需要探测时只探一次并缓存：`components`、`lshw`、`free`、`address`，或 `component.isAvailable` / `gpu.maxResolution`。
- 先查自带命令能否直接完成（`references/commands.md`）。
- 需要界面时再算屏幕预算；常态 1～2 帧/秒、只重绘变化行。
- 交付写清：档位要求、安装/启动方式、每帧屏幕操作量、已知限制。
- 验证只有语法检查：`scripts/check_lua.ps1 -Path <目录>`（一键 `scripts/run_checks.ps1`）；找不到 luac 时用 `-LuaBin <Lua5.3目录>` 或 `$env:LUA_BIN`。**不做 mock/烟测**，运行行为在游戏内实测：`not enough energy`、`too many open files`、`not enough memory`、5 秒超时、界面卡顿。
- **"链路 / 部署 / 长期同步"类需求先分诊**：确认 3 件事：同步哪些文件、是否要改游戏配置、能否完全重启游戏；验收标准写成"游戏内自检通过"。不要默认扩成完整服务器 + 同步器 + 配置脚本。
- 只有单文件/一次性传输才适用"默认不问直接给"；涉及改配置或搭链路时先确认上述 3 件事。

## 硬约束（违反即失败；这是后果，不是风格）

1. 单次循环 / 文件操作超过 5 秒不让出 → 被杀，可能留下未清理的屏幕。
2. 每帧整屏 `fill` + 全量重绘，或每帧 `bitblt` → 预算超支、卡顿。
3. 循环里 `component.list()` / `component.proxy()` → 每 tick 建表，预算与内存双耗。
4. 把整个文件 / 日志 / 网络历史读进内存 → OOM。
5. 没有上限的重试、队列、缓存、日志 → 内存 / 磁盘 / 能耗失控。
6. 硬编码分辨率、色深、磁盘容量、组件地址 → 换机器即崩。
7. 用 `gpu.set` 逐字符写 → 调用次数爆（整行一次写的成本相同）。
8. 把 `require("colors")` 当作必然可用 → 部分环境不存在，程序报错。

## 参考资料（按需读，不要一次全读）

| 文件 | 内容 |
|---|---|
| `references/commands.md` | OpenOS 自带命令（78 条），**先查** |
| `references/performance.md` | 四个预算、GPU 成本表、内存/磁盘/事件上限、反模式 |
| `references/hardware.md` | 档位参数、探测方法、降级事实 |
| `references/api.md` | API 签名与行为、版本差异 |
| `references/transfer.md` | PC→OC 传文件：`wget`、配置放行、错误文案 |
| `references/transfer-lan.md` | 局域网多文件链路：清单格式、两段式安装、wget 当函数、URL 转义、`.part` 替换 |
| `references/remote-control.md` | 远端控制（PC 命令桥 + OC agent）：协议、限长、inflight、安全，**可选** |
| `references/patterns.md` | 自动化与通信的事实、边界、常见场景、反模式 |
| `references/openos-files.md` | 文件系统 API、路径、自启、断电安全 |
| `references/ui.md` | GPU/term 事实、事件签名、成本与降级 |
| `references/components.md` | 组件方法清单与开销 |
| `references/integrations.md` | AE2/GT/IC2 等第三方组件 |
| `templates/` | 可选示例：一种写法，不是规定结构 |
| `scripts/` | 语法检查、API 文档同步与检索 |
