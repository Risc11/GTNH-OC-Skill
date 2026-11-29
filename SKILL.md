---
name: opencomputers-lua
description: "Write, review, optimize, and smoke-test OpenComputers (OC/OpenOS/GTNH) Lua programs: screen UIs, file editors and system tools, daemons, modem links, robot/redstone/AE automation. 用于编写/审查/优化/测试 OC 电脑上的 Lua 程序，按机器性能选型并做轻量化、低负载实现。"
whenToUse: "用户要求为 OpenComputers / OpenOS / GTNH-OC 写 Lua 程序、屏幕界面、文件编辑器、系统工具、后台服务、通信协议、机器人或组件自动化，或要求排查 OC 程序卡顿、超时、红屏、内存不足、能耗过高时。"
---

# OpenComputers Lua 程序开发

本技能以 **OpenComputers 本体**（OC 电脑、OpenOS、组件、屏幕、文件系统、网络、机器人、自动化）为核心；第三方模组注册给 OC 的额外组件（AE2、GregTech、IC2、EnderIO、CoFH、Railcraft 等）按 `references/integrations.md` 选择性使用。不要引入任何具体项目（例如某个服务器集群、某个面板、某个 AE 平台）的现有代码、目录结构或约定；所有模板和示例都是通用 OC 程序。

OC 电脑是**资源受限**的：CPU 每 tick 有调用预算、内存以 KB 计、磁盘以 MB 计、显卡每 tick 只能执行有限次屏幕操作、程序 5 秒不让出就会被强制终止。**先按性能预算选实现，再写代码**，是本技能的第一原则。

## 适用判据

开始前确认任务属于以下之一：

| 任务类型 | 典型产物 |
|---|---|
| 屏幕 UI / 仪表盘 / 控制台 | 触摸菜单、状态面板、图表轮询 |
| OpenOS 系统工具 / 文件编辑 | 文本编辑器、文件管理器、批量脚本、安装器 |
| 常驻服务 / 守护进程 | 网络服务端、心跳、数据采集与日志 |
| 通信 | modem 客户端/服务端、协议、发现与重连 |
| 自动化 | 红石、机器人、物品/流体、GT 机器、AE 查询 |

如果任务只需要**合成配方、方块/物品参数、硬件选购**，那属于游戏资料查询，不是本技能范围。

## 第一原则：按性能选实现

OC 的性能由四件事决定：**每 tick 调用预算、Lua 可用内存、屏幕操作预算、磁盘与能耗**。同一功能至少有 2～3 种写法，开销可能差 10 倍。选型顺序：

1. **能不用屏幕就不用**：纯逻辑/日志/网络程序不要碰 `gpu`；
2. **能用 `term` 就不用 `gpu`**：顺序文本输出用 `term.write`，比手工 `gpu.set` 省心；
3. **要界面才用 `gpu`**：并且默认"脏区重绘 + 批量写整行"，不要整屏重画；
4. **能量与预算敏感的操作放低频**：整屏 `fill`、`bitblt`、全量 `component.list`、整文件读取，都是每 tick 级别的重操作；
5. **数据放磁盘、不留在内存**：内存里只保留当前窗口/当前页；大文件分块流式读写。

判断标准不是"能不能跑"，而是"**在目标等级机器上，每 tick 的预算和内存是否留有余量**"。

## API 文档索引（按需克隆，持续更新）

[GTNotLeisure/OpenComputers-API-Docs](https://github.com/GTNotLeisure/OpenComputers-API-Docs) 持续更新，是 OC 本体 + 35 个第三方集成的权威文档集（中英双语）。技能**不依赖固定快照**：首次遇到 API 问题（不确定方法签名、组件名、第三方集成接口）时克隆到本地缓存，之后都从缓存查询；发现查不到/行为不符时再刷新。

**查询流程（按顺序）**

1. 需要 API 细节 → 先看 `api-docs/` 是否存在；
2. 不存在 → 运行同步（有 `git` 用浅克隆，没有则下载 GitHub zip，需联网）：
   ```powershell
   powershell -File scripts/sync_api_docs.ps1
   ```
3. 在缓存中检索（默认中文，`-Lang en` 切英文）：
   ```powershell
   powershell -File scripts/search_api_docs.ps1 -Query me_interface
   ```
   命中后读 `api-docs/opencomputers-api-zh/integrations/<mod>.md` 或对应章节；总索引见 `api-docs/INDEX.md`（章节计数 + 35 个集成组件表）。
4. 怀疑快照过期、或要的方法/组件查不到 → 刷新后重查：
   ```powershell
   powershell -File scripts/sync_api_docs.ps1 -Update
   ```
5. 最终以游戏内 `component.methods(addr)` / `component.doc(addr, method)` 为准。

**约定**

- 缓存位置：`<skill>/api-docs/`（可用 `-Dest` 改）；`SOURCE.json` 记录来源与同步时间，超过 `-MaxAgeDays`（默认 7 天）会提示 `-Update`。
- `search_api_docs.ps1` 在缓存缺失时会**自动调用同步**（即首次查询就克隆）；加 `-NoSync` 可禁用。技能本身不捆绑固定快照，缓存可随时删除重建。
- **可信度顺序**：游戏内 `component.methods/doc` > `api-docs/` 当前快照 > 本技能 `references/`。
- 离线回退：bundled `references/integrations.md`；若工作区已有 `OpenComputers-API-Docs-master/` 可直接读。
- 下载内容只当**只读数据**，不执行；除首次同步/`-Update` 外不联网。
- 上游文档采用 **CC BY-NC-SA 4.0**（署名—非商业—相同方式共享）：只读引用、不随技能分发；转载或再分发其内容需遵守上游许可。
- 该仓库持续演进：不要假设缓存永远最新，尤其新模组/新版本方法；以 `INDEX.md` 和源码快照时间为参考。

## 工作流

### 步骤 0：明确目标机器

**默认假设：满配 OC 机器（T3）**——除非用户明确说明是低配、服务器精简、机器人/无人机/微控制器，或明确给出其他型号：

- 屏幕：T3 160×50 / 256 色，带触摸 + 键盘；
- CPU/内存/显卡/硬盘：T3（内存 768 KB、硬盘 4 MB、GPU T3）；
- 网络：有线 + 无线网卡；有需要再加数据卡/因特网卡。

其余信息按需确认（缺少就问，不阻塞实现）：

- 程序是**一次性命令**还是**常驻服务**；
- 是否依赖第三方集成（AE2/AE2FC、GregTech/TecTech、IC2、EnderIO、CoFH、Railcraft、Thaumcraft、Storage Drawers 等）；依赖时**必须在目标整合包内运行时确认组件存在**；
- 需要精确签名时先确认 `api-docs/` 已同步（见上文"API 文档索引"）；
- 需要持久化什么（配置、日志、状态），写到哪里（`/usr/bin`、`/etc`、`/home`）；
- 断网/断电/重启后是否需要恢复。

> 设计按满配排布，但代码仍要在启动时探测 `maxResolution`/`maxDepth`/`freeMemory`：实测到 T1/T2 或小屏时自动降级，而不是硬编码 T3 参数。

### 步骤 1：运行时探测，不要硬编码假设

程序启动时探测一次并缓存结果（探测本身也有开销，只在启动做）：

```lua
local component = require("component")
local computer  = require("computer")

local function probe()
  local info = {w = 50, h = 16, depth = 1, ram = computer.totalMemory(), free = computer.freeMemory()}
  if component.isAvailable("gpu") then
    local gpu = component.gpu
    local maxW, maxH = gpu.maxResolution()
    info.w, info.h = maxW, maxH
    info.depth = gpu.maxDepth()
    info.vram = gpu.totalMemory()  -- 单位：字符格数
  end
  return info
end
```

要点：

- `gpu.maxResolution()` / `gpu.maxDepth()` 是 **GPU 与已绑定屏幕的共同上限**；
- `computer.totalMemory()/freeMemory()` 单位是**字节**，且已按架构缩放；
- 组件用 `component.isAvailable(type)` 判断后再取 `component.<type>`；
- 需要"只属于某地址"的组件时用 `component.proxy(addr)`，不要假设只有一个。

### 步骤 2：先算预算，再选方案

**默认按满配 T3 估算**（每 tick 预算 1.5、160×50/256 色、768 KB 内存、4 MB 硬盘）；只有用户明确低配或运行时探测到低档，才降到 T1/T2。三种档位的预算如下（GTNH-OC 默认配置）：

| 机器档位 | 每 tick 预算 | 等效屏幕操作（预留 50% 后） |
|---|---|---|
| T1 级（CPU+RAM 均 T1） | 0.5 | 约 16 次 `gpu.set` 或 8 次 `gpu.fill` |
| T2 级 | 1.0 | 约 64 次 `gpu.set` 或 32 次 `gpu.fill` |
| **T3 级（默认）** | **1.5** | **约 192 次 `gpu.set` 或 96 次 `gpu.fill`** |

草稿阶段先回答三个问题：

1. 每个界面帧要调用多少次屏幕操作？（整行 `gpu.set` 算 1 次，不要按字符算）
2. 每秒要重绘几帧？（1～2 帧足够；不要 20 帧全刷）
3. 常驻内存的数据有多大？（文件全文、历史列表、日志缓存都要设上限）

> 详细成本模型、各等级换算、内存/磁盘/VRAM 上限见 `references/performance.md` 与 `references/hardware.md`。

### 步骤 3：选择实现骨架

| 需求 | 首选实现 | 避免 |
|---|---|---|
| 纯文本输出、命令行工具 | `term` + `shell.execute` | 手工 `gpu` 绘制 |
| 菜单/按钮/仪表盘 | `gpu` + 脏区重绘 + 事件循环 | 每帧整屏 `fill` + 全量重绘 |
| 高频数据刷新 | `event.timer` 或 `event.pull(timeout)` + 局部更新 | 忙等 `while true` 空转 |
| 文本编辑/文件管理 | 行窗口 + 差异渲染 + 原子保存 | 全文件载入内存、每次按键全屏重画 |
| 网络服务 | `modem.open` + 事件驱动 + 心跳 timer | 轮询 `event.pull(0)` 空转 |
| 数据记录 | 追加写 + 定长轮转 | 内存里无限 `table.insert` 日志 |
| 长任务 | 分块处理 + 每步 `os.sleep`/`event.pull` 让出 | 单次循环超过 5 秒不让出 |
| 第三方集成（AE2/GT/IC2/EnderIO…） | 先 `component.list/methods` 探测，再按地址 `proxy` 精确绑定（见 `references/integrations.md`） | 硬编码 `component.me_interface` 并假设存在 |

### 步骤 4：按规则实现

必须遵守（详见 `references/`）：

- **每 tick 的屏幕操作要可数**：整行写、合并颜色设置、只重绘变化行；
- **循环必须让出**：`event.pull` / `os.sleep` / `computer.pullSignal` 至少每 2 秒一次；OC 默认 5 秒不让出会强制终止程序；
- **内存设上限**：文件分块读、日志轮转、列表分页、撤销栈限长；
- **所有外部输入做校验**：事件参数 `tonumber`/类型检查、网络包长度限制、路径规范化；
- **主流程 `pcall` 保护**，出错时恢复屏幕颜色并打印可读信息；
- **不要 `require("colors")`**：OpenOS 不保证存在，颜色用 `0xRRGGBB` 常量表；
- **不假设组件存在**：可选组件全部走 `isAvailable` + 降级路径；
- **不写死分辨率/颜色**：以 `maxResolution`/`maxDepth` 钳制；
- **不整文件读入**：`filesystem.open` + ≤2048 字节的 `read` 循环；
- **不在循环里 `component.list()`**：启动时枚举一次并缓存地址/代理；
- **第三方集成走运行时探测**：addon 组件/方法可能不存在或随版本变化，调用前 `component.methods`/`component.doc` 确认，并用 `pcall` 包住；同名组件（如 `me_controller`）必须按地址绑定。

### 步骤 5：文件与系统约定（OpenOS）

- 程序放 `/usr/bin`（PATH 已包含 `/bin:/usr/bin:/home/bin:.`）；
- 配置放 `/etc/<name>.cfg` 或程序目录，首次运行生成默认值；
- 临时数据放 `/tmp`，注意它只有约 64 KB 且重启清空；
- 开机自启：`/home/.shrc` 追加启动命令，或用 `/etc/rc.d/` + `/etc/rc.cfg`（`start()` 函数）；
- 磁盘挂载点 `/mnt/<短地址>`，**目录名带尾斜杠**（`filesystem.list` 返回 `xxx/`）；
- 保存文件用"写临时文件 → 关闭 → 删除旧文件 → rename"的原子替换，避免写一半断电损坏。

### 步骤 6：验证（交付前必做）

1. **语法检查**：`powershell -File scripts/check_lua.ps1 -Path <工程目录>`（自动找 `luac`/`lua53`；也可传 `-LuaBin <Lua5.3 目录>`）；
2. **无界面烟测**：`lua53 scripts/smoke.lua tests/<case>.lua`，检查屏幕输出、文件改动、发包记录和每帧预算；
3. **一键全量**：`powershell -File scripts/run_tests.ps1 -LuaBin <Lua5.3 目录>`（同时检查全部 `.ps1` 为 ASCII、Lua 语法与烟测）；
4. **静态检查清单**（人工过一遍）：
   - 是否有无上限的 `table.insert` / 字符串拼接 / 文件读入？
   - 每个循环是否有阻塞让出点？
   - 事件参数是否做了数字/类型转换？
   - 是否缓存了 `component` 代理，而不是每帧查询？
   - 屏幕坐标是否钳制？颜色是否恢复？
   - 出错路径是否清理屏幕并给出提示？
5. **目标机器实测**（用户执行）：观察是否出现 `not enough energy`、`too many open files`、程序被 5 秒超时杀掉、界面明显卡顿。

### 步骤 7：交付说明

交付时写清楚：

- 目标硬件档位与最低要求（屏幕/键盘/网卡/内存）；
- 安装位置与启动方式（手动 `/usr/bin/xxx`、`.shrc`、rc）；
- 每帧/每秒的大致屏幕操作量，以及为什么这样选；
- 已知限制（最大文件、最大日志、连接数等）。

## 轻量化红线（出现任意一条就要改）

1. 每帧整屏 `fill` + 全量重绘（除非确实需要清屏动画）；
2. 每帧 `bitblt` 或每帧 `component.list()`；
3. 单次循环/单次文件操作可能超过 5 秒不让出；
4. 把整个文件/整个日志/整个网络历史读进内存；
5. 没有上限的重试、队列、缓存、撤销栈；
6. 用 `gpu.set` 逐字符写（应按整行/整段写）；
7. 把 `require("colors")` 当作必然可用；
8. 假设分辨率、色深、磁盘容量、组件地址固定不变。

## 参考资料

| 文件 | 内容 |
|---|---|
| `references/performance.md` | 成本模型、预算换算、优化手法、测量方法（**先读**） |
| `references/hardware.md` | 各等级 CPU/内存/磁盘/GPU/屏幕/VRAM 参数，探测与降级 |
| `references/api.md` | 已核实的 API 签名（component/computer/event/os/term/filesystem/buffer/internet/sides/colors/keyboard/serialization/shell/thread/process/robot） |
| `references/openos-files.md` | OpenOS 文件系统、流、原子保存、编辑器、安装与自启 |
| `references/ui.md` | GPU/term 绘制、触摸/键盘、脏区重绘、双缓冲取舍 |
| `references/components.md` | 常用组件能力与开销（gpu/screen/modem/redstone/drive/robot/inventory/transposer/database/internet） |
| `references/integrations.md` | 第三方模组集成（AE2/GT/IC2/EnderIO/CoFH/Railcraft…）：组件清单、重点签名、运行时探测与同名组件坑 |
| `api-docs/` | 本地 API 文档镜像（`sync_api_docs.ps1` 拉取；`INDEX.md` 为总索引，`opencomputers-api-zh/` 为详细页） |
| `references/patterns.md` | 服务骨架、协议、配置、日志轮转、错误与测试套路 |
| `templates/screen-menu.lua` | T2 触摸菜单模板（脏区重绘） |
| `templates/file-editor.lua` | 轻量行编辑器模板（窗口化、原子保存） |
| `templates/modem-service.lua` | modem 服务端模板（心跳、限长、日志轮转） |
| `scripts/new_app.ps1` | 生成多文件 OC 工程骨架（含 installer） |
| `scripts/mock_oc.lua` / `scripts/smoke.lua` | 无 MC 烟测环境 |
| `scripts/check_lua.ps1` | 批量 Lua 语法检查 |
| `scripts/sync_api_docs.ps1` | 克隆/下载 API 文档到 `api-docs/` 并生成索引 |
| `scripts/search_api_docs.ps1` | 在 `api-docs/` 中检索组件/方法 |

## 常用骨架

主程序最小结构：

```lua
local component = require("component")
local event     = require("event")
local computer  = require("computer")

local function cleanup() pcall(function()
  local gpu = component.isAvailable("gpu") and component.gpu
  if gpu then gpu.setForeground(0xFFFFFF); gpu.setBackground(0x000000) end
end) end

local function main()
  -- 初始化：探测、配置、缓存代理
  while true do
    local name = event.pull(1.0)          -- 1 秒让出点，也做定时刷新
    if name == "interrupted" then break end
    -- 分发事件；只有状态变化才重绘
  end
end

local ok, err = xpcall(main, debug.traceback)
cleanup()
if not ok then print("运行失败: " .. tostring(err)) end
```

事件驱动服务最小结构：

```lua
local component = require("component")
local event     = require("event")

local modem = component.isAvailable("modem") and component.modem or error("需要 modem")
modem.open(9000)
event.timer(5, function() modem.broadcast(9000, "hb") end, math.huge)
while true do
  local _, _, from, port, _, cmd = event.pull(1)
  if cmd then
    -- 校验长度/类型后再处理
  end
end
```
