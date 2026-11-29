# 屏幕 UI：GPU / term / 触摸

> 默认机型：T3 160×50/256 色。**布局按 `maxResolution` 自适应，实际探测到 T1/T2 时降级**；不要把 160×50 写死。

## 1. 选层

| 场景 | 选择 | 原因 |
|---|---|---|
| 命令行输出、日志滚动 | `term.write` + `print` | 自动换行/滚动，零布局成本 |
| 菜单、表单、仪表盘 | `gpu` 直接绘制 | 需要定位、颜色、局部刷新 |
| 全屏动画/复杂图形 | `gpu` + VRAM 缓冲 + 低频 blit | 避免闪烁，但 blt 有成本 |
| 无屏幕环境 | 不引入任何 UI 代码 | 服务/工具不应依赖 gpu |

`term` 内部也是操作 GPU，但按行输出、自动滚动，适合文本；一旦需要"固定布局 + 局部更新"，用 `gpu` 更省。

## 2. 基础绘制

```lua
local component = require("component")
local gpu = component.gpu                 -- 首选 GPU

local w, h = gpu.maxResolution()          -- GPU 与屏幕的共同上限
gpu.setResolution(w, h)                   -- 可降分辨率换速度/省电
gpu.setDepth(gpu.maxDepth())              -- T2 最多 4，T3 最多 8

gpu.setBackground(0x101820)
gpu.setForeground(0xE0E0E0)
gpu.fill(1, 1, w, h, " ")                 -- 一次清屏（启动时）
gpu.set(1, 1, "标题")
```

规则：

- 颜色是 `0xRRGGBB`（不是 `#rrggbb`，也不要依赖 `colors` 模块）。
- `gpu.set` **不自动换行**，超宽被截断；换行自己按行写。
- 坐标 1 基；写入前 `x >= 1`、`y >= 1`、`x + 宽度 - 1 <= w`。
- 一次 `gpu.set` 写整行，成本固定；逐字符写会多消耗 10～80 倍预算。
- 颜色变更也收费：整帧只设必要的前景/背景，按颜色分组绘制。
- 退出时恢复颜色（`setForeground(0xFFFFFF)`、`setBackground(0x000000)`），避免影响后续程序。

## 3. 布局

```text
┌──────────────────────────────┐  y=1        标题
│ 标题栏                        │
├──────────────────────────────┤  y=2
│ 内容区（h-3 行）              │
│                              │
├──────────────────────────────┤  y=h-1
│ 状态栏（提示/按键/错误）       │
└──────────────────────────────┘  y=h
```

- 内容行数 = `h - 3`；按钮高度至少 1 行、宽度 ≥ 8 列。
- 每行输出前补空格到宽度（或先用空格 fill 该行），避免上一帧残留。
- 中文宽度按 2 列计算：`unicode.wlen` 量宽、`unicode.wtrunc` 截断。

## 4. 脏区重绘（默认方案）

```lua
local shadow = {}

local function drawRow(y, text)
  text = text:sub(1, w)
  if shadow[y] ~= text then
    shadow[y] = text
    gpu.set(1, y, text)
  end
end

local function drawStatus(msg)
  drawRow(h, msg .. string.rep(" ", math.max(0, w - #msg)))
end
```

- 只重绘内容变化的行；状态栏单独更新。
- 页面切换/布局改变时才整块 `fill` 重画（低频）。
- 刷新由事件或定时器驱动，不要死循环连续重绘。

## 5. 触摸与键盘

事件实际签名（`playerName` 仅在 `inputUsername=true` 时追加，默认 true）：

| 事件 | 参数 |
|---|---|
| `touch` | `screenAddr, x, y, button[, playerName]` |
| `drag` | `screenAddr, x, y, button[, playerName]` |
| `scroll` | `screenAddr, x, y, delta[, playerName]` |
| `drop` | `screenAddr, x, y, button[, playerName]` |
| `key_down` / `key_up` | `keyboardAddr, char, code[, playerName]` |

```lua
local event = require("event")

while true do
  local name, addr, a, b, c = event.pull(1.0)   -- 1s 超时也用于定时刷新
  if name == "interrupted" then break end
  if name == "touch" then
    local x, y = tonumber(a), tonumber(b)       -- 必须转换；精确模式下可能是浮点
    if x and y then handleTouch(math.floor(x), math.floor(y)) end
    -- c = button（1 左键 / 2 右键）
  elseif name == "key_down" then
    local char, code = a, b                     -- char 可打印字符（可能 nil），code 键码
    handleKey(char, code)
  end
  redrawIfDirty()
end
```

坐标从 1 开始、与文本格一一对应；精确模式（AR 眼镜等）下是浮点，做命中测试前先取整。
`scroll` 用于列表翻页：按 `c`（delta）的正负移动光标/页偏移，并节流（每次滚动只重绘可见区）。

### 命中测试

```lua
local buttons = {
  {label = "开始", y = 5, h = 1, action = start},
  {label = "停止", y = 7, h = 1, action = stop},
}

local function handleTouch(x, y)
  for _, b in ipairs(buttons) do
    if y >= b.y and y < b.y + b.h and x >= 2 and x <= 2 + 8 then
      b.action()
      return
    end
  end
end
```

触摸与文本格 1:1，`x`/`y` 就是 1 基坐标；拖拽(`drag`)/滚轮(`scroll`)事件按需处理，注意节流。

## 6. 列表与滚动

- 只渲染当前页（`可见行数` 条），`scroll` 只是行偏移；
- 上下键/滚轮改变偏移后重绘可见区，不重建整表；
- 数据源很大时按页读取（文件按行扫、网络分页），不要一次全量读入；
- 滚动条用一列字符绘制即可，避免整屏重算。

## 7. 双缓冲：什么时候值得

```lua
local buf = gpu.allocateBuffer(w, h)     -- T1 通常只能开 1 个全屏页
gpu.setActiveBuffer(buf)
-- 在 buf 中绘制（不消耗调用预算，但占 VRAM）
gpu.setActiveBuffer(0)
gpu.bitblt(0, 1, 1, w, h, buf, 1, 1)     -- 脏页回屏：按源页整页面积收费，整页 ≈ 1 tick
```

- **收费规则**：VRAM→VRAM 免费；脏页→屏幕按**源页宽×高 / 屏幕面积**收费，**不是你复制的矩形大小**。从整屏缓冲里 blit 一小块，仍按整页收费；要"局部更新便宜"，缓冲本身就要小（例如状态栏单独开 80×2 的页）。
- **值得**：复杂整屏场景、低帧率（1～5 fps）、用小块缓冲做局部刷新。
- **不值得**：文本菜单、状态栏、逐行更新（直接 `gpu.set` 更便宜）。
- T1 只有约 1 个全屏页的 VRAM（800 格），T2 约 2 页，T3 约 3 页；分配失败要降级。
- 不要每帧整页 blit：整页成本接近甚至超过一个 tick 的预算，会触发暂停。

## 8. 刷新策略

| 场景 | 策略 |
|---|---|
| 静态菜单 | 只在选择/翻页时重绘变化行 |
| 状态面板 | 1～2 Hz 定时刷新，差异渲染 |
| 实时曲线 | 固定小区域重绘，或低分辨率字符图 |
| 输入框 | 每次按键只改光标行 + 状态栏 |
| 动画 | 限制 fps，优先局部更新，必要时缓冲 |

用 `event.pull(timeout)` 的超时做定时刷新，避免 `os.sleep` 后无法响应输入。

## 9. 兼容与降级

- 无 `gpu`/`screen`：退回 `print`/`term`，或纯服务模式；
- 屏幕更小：布局按 `maxResolution` 计算，不要写死 80×25；
- 色深更低：只使用 16 色以内的安全颜色；T1 只用黑白对比；
- 触摸不可用：同时提供键盘快捷键，并在状态栏提示；
- 屏幕被其他程序/玩家改分辨率：捕获绘制失败（`pcall`），重新探测后重建布局。

## 10. UI 自测清单

1. 目标最小屏幕（如 50×16）下所有内容不越界、不重叠；
2. 每帧屏幕操作次数 ≤ 预算的一半（见 `performance.md`）；
3. 只改一行时，真的只调用 1～2 次 `gpu.set`（可在代码里临时加计数打印，游戏内观察）；
4. 退出/报错后颜色恢复、光标可见；
5. 连续按键 100 次不闪屏、不 OOM、不超时；
6. 中文/宽字符不截断半个字。
