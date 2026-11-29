# 常用组件与开销提示

只列最常用组件；**方法名以运行时为准**：`tostring(component.proxy(addr).method)` 可读文档，`component.methods(addr)` 列出全部方法。可选组件一律先 `component.isAvailable(type)`。

## gpu（显卡）

```lua
local gpu = component.gpu
```

绘制：`bind(addr[, reset])`、`getScreen()`、`set/get(x,y[,str[,vertical]])`、`fill(x,y,w,h,char)`、`copy(x,y,w,h,tx,ty)`。
显示：`get/setResolution`、`maxResolution`、`get/setDepth`、`maxDepth`、`get/setViewport`。
颜色：`get/setBackground`、`get/setForeground`、`get/setPaletteColor`（`[0xRRGGBB]` 或调色板索引）。
缓冲：`allocateBuffer([w,h])`、`set/getActiveBuffer`、`buffers()`、`freeBuffer([i])`、`freeAllBuffers()`、`getBufferSize([i])`、`totalMemory()`、`freeMemory()`、`bitblt(...)`。

开销要点（详见 `performance.md`）：屏幕目标按调用计预算；离屏缓冲不耗调用预算；`bitblt` 脏页回屏按**源页整页面积**收费（不是按 blit 矩形）、整页≈1 tick；颜色与调色板变更收费（调色板额外约 0.1s 暂停）；`fill` 按调用收费但能耗随面积。

## screen（屏幕）

`getAspectRatio()` → 宽高比；`getKeyboards()` → 键盘地址；`isOn/turnOn/turnOff()`；`isTouchModeInverted()/setTouchModeInverted(bool)`（触屏与 GUI 的点击模式互换）。

多个屏幕时用 `component.proxy(addr)` 精确控制；`component.screen` 只是首选代理。

## modem（网卡）

```lua
local modem = component.modem
modem.open(9000)                     -- 端口 1..65535
modem.send(addr, 9000, "hello")
modem.broadcast(9000, "ping")
```

| 方法 | 说明 |
|---|---|
| `open(port)` / `close([port])` | 打开/关闭监听端口；断开连接或重启后端口清空 |
| `send(address, port, ...)` / `broadcast(port, ...)` | 发送/广播；返回值只表示已排队 |
| `isOpen(port)` / `isWireless()` / `isWired()` | 状态查询 |
| `maxPacketSize()` | 单包上限，发包前检查 |
| `getStrength()/setStrength(v)`、`getWakeMessage()/setWakeMessage(msg)` | 无线信号/唤醒 |

接收事件：`event.pull("modem_message")` → `localAddr, remoteAddr, port, distance, ...payload`。有线距离通常 0。

要点：只发可序列化的简单值（字符串/数字/表）；单包不要超过 `maxPacketSize`，长数据分片编号；对端地址可能变（重装、换网卡），用"发现+缓存+超时重连"而不是写死。

## redstone（红石卡）

`getInput(side)`、`getOutput(side)`、`setOutput(side, value)`、`getBundledInput/Output(side)`、`setBundledOutput(side, mask)`、`getComparatorInput(side)`（视版本）。
`side` 用 `require("sides")` 常量（bottom=0…left=5）。

要点：`get*` 很快；`set*` 每秒能产生的输出变化有限（约每 tick 一次），不要高频翻转；写之前计算好目标状态。

## filesystem / drive（磁盘）

文件系统组件代理（`fs.get(path)` 或 `component.list("filesystem")`）：

`spaceTotal()`、`spaceUsed()`、`exists(path)`、`size(path)`、`isDirectory(path)`、`lastModified(path)`、`list(path)`、`open(path, mode)`、`makeDirectory`、`remove`、`rename`、`copy`、`seek`、`read/write`（句柄方法）。

`drive` 组件用于软驱：`hasDisk()`、`getDiskLabel?/setDiskLabel?` 等方法视版本；读写软盘建议直接走挂载后的文件系统。

## internet（因特网卡）

需要 2 级插槽。`require("internet")` 提供 `request/open/socket`（见 `api.md`）。
要点：必须设超时；按块读；检查 HTTP 状态/长度；不要在主循环里同步拉大文件。

## robot / drone

`require("robot")` 的移动/检测/物品/工具/流体方法见 `api.md`。无人机用 `component.drone` 的移动接口，`detect` 永远不阻挡。

要点：机器人不能直接访问外部组件；长路径移动要分步、可中断、留电量；每一步检查返回值，不要假设移动成功。

## inventory_controller（物品栏控制）

常见方法（以文档为准）：`getInventorySize(side)`、`getStackInSlot(side, slot)`、`getInventoryName(side)`、`suckFromSlot(side, slot[, amount[, intoSlot]])`、`dropIntoSlot(side, slot[, amount[, fromSlot]])`、`equip([slot])`、`getEquipped()`。
适用于机器人/适配器连接的容器。

## transposer / tank_controller（转运/储罐）

- `transposer`：`getInventorySize(side)`、`getStackInSlot(side, slot)`、`transferItem(fromSide, toSide[, count[, fromSlot[, toSlot]]])`、`getFluidInTank(side, tank)`、`transferFluid(fromSide, toSide, amount[, fromTank[, toTank]])`、`getTankCapacity(side, tank)`。自身无缓存，全部靠 Lua 控制。
- `tank_controller`（多方块储罐）：`getTanks()`、`getTankProperties(i)`、`getFluidInTank`、`setFluidInTank` 等，按代理文档使用。

要点：一次传输尽量批量；先查容量再传；多台同类设备用 `proxy(address)`，不要用首选代理。

## database（数据库组件）

`set(key, value)`、`get(key)`、`find(query)`、`remove(key)`、`clear()`、`size()`。
适合小规模键值索引（坐标表、白名单）；大量数据仍应写文件，数据库组件是内存/方块存储，别当磁盘用。

## 其它

| 组件 | 常用能力 |
|---|---|
| `geolyzer` | `scan(x, z[, y[, opts]])`、`analyze(x, y, z)`：探矿/硬度 |
| `data`（数据卡） | 编解码/哈希/压缩：`encode/decode/crc32/sha256/deflate/inflate`（视版本） |
| `debug`（调试卡） | 世界/玩家/计分板操作，仅创造可用，慎用 |
| `tps_card` | 服务器 TPS 查询 |
| `gt_machine` / `me_*` | GTNH 常见扩展组件，方法通过 `tostring(proxy.method)` 或 `component.doc` 查询，不要写死 |

## 组件访问封装

```lua
local component = require("component")

local cache = {}
local function get(type)
  if cache[type] ~= nil then return cache[type] or nil end
  local proxy = component.isAvailable(type) and component.getPrimary(type) or nil
  cache[type] = proxy or false
  return proxy or nil
end

local function call(proxy, method, ...)
  if not proxy then return nil, "missing component" end
  local f = proxy[method]
  if not f then return nil, "missing method: " .. method end
  return pcall(f, ...)
end
```

原则：**启动时探测并缓存**；运行中组件可能被拆走，绘制/调用失败时捕获错误并重新探测一次，不要无限重试。
