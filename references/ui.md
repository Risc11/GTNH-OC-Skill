# 屏幕 UI：事实、成本与降级

> 默认机型 T3 160×50 / 256 色。实际行列数取 `gpu.getResolution()` / `maxResolution()`；探测到 T1/T2 或小屏时降级，不要把 160×50 写死。

## 1. term 还是 gpu（选择依据与原因）

| 场景 | 可用 | 原因 |
|---|---|---|
| 命令行输出、日志滚动 | `term.write` / `print` | 自动换行与滚动，零布局成本 |
| 菜单、表单、仪表盘 | `gpu` 直接绘制 | 需要定位、颜色、局部更新 |
| 全屏动画 / 复杂图形 | `gpu` + VRAM 缓冲 + 低频 `bitblt` | 避免闪烁，但 `bitblt` 有成本 |
| 无屏幕环境 | 不引入 UI 代码 | 服务 / 工具不应依赖 gpu |

`term` 内部同样操作 GPU，但按行输出、自动滚动；一旦需要"固定布局 + 局部更新"，`gpu` 的单次调用成本更低。

## 2. 绘制事实

- 颜色是 `0xRRGGBB`（不是 `#rrggbb`）；`colors` 模块在部分环境不存在。
- `gpu.set` 不自动换行，超宽部分被截断；坐标 1 基。
- `gpu.set` 按**调用次数**收费，与字符串长度无关：一次写整行 80 字符和写 1 字符成本相同；逐字符写会多消耗 10～80 倍预算。
- 颜色变更也收费：整帧只设必要的前景/背景，按颜色分组绘制。
- `gpu.fill` 按调用收费，但能量随面积增长；整屏清屏是重操作，低频使用。
- 退出时恢复颜色（`setForeground(0xFFFFFF)`、`setBackground(0x000000)`），否则会影响后续程序。

## 3. 尺寸与文字

- 行列数用 `gpu.getResolution()` / `maxResolution()` 获取；`maxResolution()` 是 GPU 与已绑定屏幕的共同上限。
- 中文/宽字符占 2 列：用 `unicode.wlen` 量宽、`unicode.wtrunc` 截断，不要用 `#s` 或 `string.sub` 直接切。
- 触摸坐标与文本格 1:1（1 格 = 1 触摸单位）；精确模式（AR 眼镜等）下为浮点数，命中测试前先取整。

## 4. 事件签名（`playerName` 仅 `inputUsername=true` 时追加，默认 true）

| 事件 | 参数 |
|---|---|
| `touch` | `screenAddr, x, y, button[, playerName]` |
| `drag` | `screenAddr, x, y, button[, playerName]` |
| `scroll` | `screenAddr, x, y, delta[, playerName]` |
| `drop` | `screenAddr, x, y, button[, playerName]` |
| `key_down` / `key_up` | `keyboardAddr, char, code[, playerName]` |

## 5. 事件与刷新事实

- `event.pull(timeout)` 的超时本身可以当定时器用；`os.sleep` 会消费信号，需要"等某个事件"时不要用 `sleep` 轮询。
- 高频事件（拖拽、滚轮）要节流：每个事件都重绘会直接吃掉预算。
- `scroll` 的 delta 正负决定翻页方向；只重绘可见区。
- 停下来不重绘是正确状态：屏幕内容会保留，不需要持续刷新。

## 6. 局部更新与双缓冲（成本事实）

- 只写变化行能把每帧屏幕操作压到 1～2 次；整屏 `fill` + 全量重绘是每帧几十次调用。
- **双缓冲收费规则**：VRAM→VRAM 免费；脏 VRAM 页→屏幕按**源页宽×高 / 屏幕面积**收费，不是你复制的矩形大小。从整屏缓冲里 blit 一小块仍按整页收费。
- 整页 `bitblt` ≈ 一个 tick 的预算；T1 直接吃满，T3 首次可能抛 `LimitReached`。
- VRAM 页数：T1 约 1 个全屏页（800 格），T2 约 2 页，T3 约 3 页；分配失败要降级。
- 适用：复杂整屏场景、低帧率（1～5 fps）、把**小尺寸**缓冲 blit 到屏幕。
- 不适用：文本菜单、状态栏、逐行更新（直接 `gpu.set` 更便宜）。

## 7. 兼容与降级（事实）

- 无 `gpu` / `screen`：退回 `print` / `term`，或纯服务模式。
- 屏幕更小：行列数按 `maxResolution` 计算；`gpu.set` 越界会被截断。
- 色深更低：T1 只有 2 色、T2 16 色；低色深下只使用实际支持的颜色。
- 触摸不可用：`screen.isTouchModeInverted` 与键盘事件可作输入来源。
- 分辨率被其他程序/玩家改动：绘制可能失败，重新探测 `maxResolution` 后重建布局。
