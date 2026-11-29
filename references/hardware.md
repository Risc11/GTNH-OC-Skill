# 硬件分档与探测

数据来自 GTNH-OC 1.7.10 默认配置（`application.conf` / 组件源码）。**服务器可以改配置**，所以程序应探测而非假设；下表用于设计阶段估算，以及给用户写"最低要求"。

## 0. 默认假设：满配 T3

除非用户明确说明低配/精简/机器人/微控制器，**设计基准按满配 T3**：

- T3 CPU + T3 内存（768 KB）+ T3 GPU + T3 硬盘（4 MB）；
- T3 屏幕 160×50 / 256 色，带触摸 + 键盘；
- 有线 + 无线网卡；按需加数据卡/因特网卡。

代码仍要运行时探测 `gpu.maxResolution()` / `gpu.maxDepth()` / `computer.freeMemory()`；探测到 T1/T2 或小屏时自动降级，不硬编码 T3 尺寸。

## 1. 总表

| 部件 | T1 | T2 | T3 | 说明 |
|---|---|---|---|---|
| CPU 组件上限 | 8 | 12 | 16 | 超过会开机报组件溢出 |
| CPU 调用预算 | 0.5/tick | 1.0/tick | 1.5/tick | 与内存取平均 |
| 内存 | 192 KB | 384 KB | 768 KB | 另有 1.5/2.5/3.5 档：256/512/1024 KB |
| 硬盘 | 1 MB | 2 MB | 4 MB | 软盘 512 KB；`/tmp` 64 KB |
| 显卡分辨率上限 | 50×16 | 80×25 | 160×50 | 与屏幕取较低值 |
| 色深 | 1 bit（2 色） | 4 bit（16 色） | 8 bit（256 色） | 与屏幕取较低值 |
| GPU 每 tick 操作 | 见性能文档 | 约为 T1 的 4 倍 | 约为 T1 的 12 倍 | 成本表在 `performance.md` |
| VRAM | 800 格 | 4000 格 | 24000 格 | = 最大分辨率像素 × 1/2/3 页 |
| 屏幕 | 50×16 2 色 | 80×25 16 色 | 160×50 256 色 | T2+ 支持触摸 |

补充：

- EEPROM：代码 4 KB、数据 256 B；
- 单次文件读取缓冲上限 2048 B；每文件系统句柄上限 16；
- 事件队列上限约 256；
- 默认 5 秒不让出会被强制终止；
- 能量上限由电容/发电决定，与等级无关。

## 2. 档位识别（运行时）

没有直接的 "CPU tier" API，用探测组合判断：

```lua
local component = require("component")
local computer = require("computer")

local function tierInfo()
  local t = { gpu = 0, ram = computer.totalMemory() }
  if component.isAvailable("gpu") then
    local w, h = component.gpu.maxResolution()
    if w >= 160 then t.gpu = 3
    elseif w >= 80 then t.gpu = 2
    else t.gpu = 1 end
    t.res = {w, h}
  end
  -- 内存字节数分档（考虑 64 位缩放，只做粗判）
  if t.ram <= 256 * 1024 then t.ramTier = 1
  elseif t.ram <= 512 * 1024 then t.ramTier = 2
  else t.ramTier = 3 end
  return t
end
```

注意 `gpu.maxResolution()` 是 GPU 与屏幕的共同上限，小屏幕会把它拉低；用它算 UI 布局正合适，但不要用它反推 GPU 等级。

### 完整探测片段（程序启动时跑一次并缓存）

```lua
local component = require("component")
local computer  = require("computer")

local function probe()
  local info = {
    w = 50, h = 16, depth = 1,          -- 默认按 T1 兜底
    ram = computer.totalMemory(),
    free = computer.freeMemory(),        -- 字节，已按架构缩放
  }
  if component.isAvailable("gpu") then
    local gpu = component.gpu
    info.w, info.h = gpu.maxResolution() -- GPU 与已绑定屏幕的共同上限
    info.depth = gpu.maxDepth()
    info.vram  = gpu.totalMemory()       -- 单位：字符格数
  end
  return info
end
```

- 探测有开销，**只在启动做一次**并缓存结果，不要每帧调。
- `component.isAvailable(type)` 判断后再取 `component.<type>`；需要指定某个组件时用 `component.proxy(addr)`。

## 3. 降级设计

推荐以 **T1 可用** 为底线，功能按档位加码：

| 能力 | T1 策略 | T2/T3 才启用 |
|---|---|---|
| 分辨率 | 50×16，单栏布局 | 多栏、侧边栏 |
| 刷新 | 1 Hz 定时刷新 | 2～5 Hz |
| 列表 | 每页 10 行 | 每页 20+ 行 |
| 颜色 | 2～4 色 | 16/256 色、调色板主题 |
| 双缓冲 | 不用 | 复杂图形时用 |
| 网络 | 纯文本协议 | 可分片传输较大数据 |

代码里用 `maxResolution`/`maxDepth` 钳制，缺失组件走降级分支，不要到处写 `if tier == 'T2'`。

## 4. 常见硬件组合与建议

- **T1 电脑 + T1 屏**：只做单屏状态面板/控制台；不要做图形界面或动画；程序尽量常驻低刷新。
- **T2 电脑 + T2 屏**：通用配置，菜单/仪表盘都可行；注意 80×25 的布局密度。
- **T3 电脑 + T3 屏**：可以做大表格、多栏、简单图表；仍要控制重绘面积。
- **服务器机架**：性能=服务器等级，组件数更多；适合常驻服务，但每台服务器仍是独立预算。
- **机器人/无人机/微控制器**：无屏幕或小屏，程序应无 UI、纯逻辑，输出走网络或红石。

## 5. 屏幕尺寸与布局约束

- 坐标 1 基，`x ∈ [1,w]`、`y ∈ [1,h]`；`gpu.set` 超出部分被截断但不换行。
- 中文/宽字符占 2 列，需要用 `unicode.wlen`/`wtrunc` 计算宽度，否则排版错位。
- 保留行：标题 1 行 + 状态/提示 1 行，内容区 `h-2` 行。
- 触摸坐标与文本格一一对应（1 格 = 1 触摸单位）；分栏按钮最小高度建议 1 行、宽度 ≥ 8 列，方便手指点击。

## 6. 能耗与供电

- 每次屏幕写入、文件写入、网络发送都耗能；持续高频操作会先把电容耗空，然后写入开始失败。
- 供电不稳的场景：降低刷新率、减少整屏 fill、把日志改成批量追加、避免持续网络广播。
- 程序应处理 `nil, "not enough energy"`：暂停重试（带退避）或降级（如停止动画、只保留文字）。
