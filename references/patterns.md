# 编程模式与骨架

所有模式都以"低负载、可验证、可恢复"为前提。示例是骨架，按需裁剪。

## 0. 最小主程序骨架

任何交互式程序的基础结构：探测 → 事件循环（带让出点）→ 清理 → 出错兜底。

```lua
local component = require("component")
local event     = require("event")
local computer  = require("computer")

local function cleanup() pcall(function()
  local gpu = component.isAvailable("gpu") and component.gpu
  if gpu then gpu.setForeground(0xFFFFFF); gpu.setBackground(0x000000) end
end) end

local function main()
  -- 初始化：探测硬件、载入配置、缓存组件代理
  while true do
    local name = event.pull(1.0)          -- 1 秒让出点，也兼做定时刷新
    if name == "interrupted" then break end
    -- 分发事件；只有状态变化才重绘
  end
end

local ok, err = xpcall(main, debug.traceback)
cleanup()
if not ok then print("运行失败: " .. tostring(err)) end
```

要点：循环里永远有 `event.pull`/`os.sleep`；`xpcall` 包住主流程；`cleanup` 无条件执行（成功失败都恢复屏幕）。

## 1. 常驻服务骨架

```lua
local component = require("component")
local event     = require("event")
local fs        = require("filesystem")

local NAME = "myservice"
local PORT = 9000

local function log(msg) -- 简化：生产环境用轮转日志
  local h = fs.open("/home/" .. NAME .. ".log", "a")
  if h then h:write(os.date("%H:%M:%S") .. " " .. msg .. "\n"); h:close() end
end

local function main()
  local modem = component.isAvailable("modem") and component.modem
  if not modem then return nil, "需要 modem" end
  modem.open(PORT)

  -- 心跳：每 5 秒一次，广播或发给已知节点
  event.timer(5, function()
    modem.broadcast(PORT, "hb", computer.uptime())
  end, math.huge)

  local lastBeat = computer.uptime()
  while true do
    local _, _, from, port, _, cmd = event.pull(1)
    if cmd == "ping" and from then
      modem.send(from, PORT, "pong", computer.uptime())
    elseif cmd == "stop" and from == CONTROL_ADDR then
      break
    end

    -- 超时清理：连接/请求表必须有上限
    if computer.uptime() - lastBeat > 30 then
      lastBeat = computer.uptime()
      -- 清理过期节点
    end
  end
  modem.close()
end

local ok, err = xpcall(main, debug.traceback)
if not ok then log("FATAL " .. tostring(err)) end
```

要点：端口固定或写配置；心跳用 `event.timer`；每个循环都有 `event.pull(1)` 让出；退出时关端口。

## 2. 请求/应答协议

```lua
-- 请求：type + id + payload
local function packReq(id, typ, payload)
  return "req", id, typ, payload
end

-- 服务端收到后回：type="res", id, ok, data
-- 客户端等待：event.pull(timeout, "modem_message")，匹配 id
```

规则：

- 每条请求带**唯一自增 id**；响应带同一个 id；
- 客户端 pending 表有上限（如 32）和超时（如 5 秒），超时删除；
- 单包超过 `modem.maxPacketSize()` 就分片（`seq/total`）；
- 所有来自网络的值都要 `tonumber`/`type` 校验，长度截断；
- 协议版本字段放第一位，便于升级。

## 通信最小化原则（游戏内 vs 外部）

游戏内 OC 的通信**只做最简、实用**；重活（复杂协议、持久化、多端协调、鉴权、可视化）放**外部**（桌面程序或外部服务）。游戏内只保留：

- **固定端点**：端口固定、地址可配置（点对点填地址，或广播）；不搞自动发现/多跳路由，除非确实需要。
- **纯文本或简单值**：`serialization` 只用于小表；复杂结构拆成多条简单消息或放外部。
- **低频心跳**：`event.timer(≥5s)` 一次，不要每秒广播；心跳只证明"我在线"。
- **超时即断线**：每次 `event.pull(timeout)`，超时视为断线，重连退避（1/2/4… 上限 30s）；不做复杂状态协商。
- **校验与限长**：所有网络值 `tonumber`/`type` 校验，长度截断（`MAX_CMD`）；单包 ≤ `modem.maxPacketSize()`，长数据分片。
- **有界 pending**：客户端待确认表上限（如 32）+ 超时删除。
- **收到即处理**：不在主循环里同步做重活；重活转外部或丢给线程/队列。

模板：`templates/modem-service.lua`（服务端）、`templates/modem-client.lua`（客户端）。

## 3. 配置

```lua
-- config.lua：纯默认值，可被 /etc/myapp.cfg 覆盖
return {
  port = 9000,
  refresh = 1.0,
  maxClients = 8,
  logPath = "/home/myapp.log",
}
```

```lua
local function loadConfig()
  local def = dofile("/usr/bin/myapp/config.lua")
  local ok, user = pcall(dofile, "/etc/myapp.cfg")
  if ok and type(user) == "table" then
    for k, v in pairs(user) do
      if type(v) == type(def[k]) then def[k] = v end
    end
  end
  return def
end
```

校验范围（端口 1～65535、刷新 ≥0.2 等）；首次运行生成默认配置文件。

## 4. 状态持久化

```lua
local serial = require("serialization")
local fs = require("filesystem")

local function saveState(state)
  local tmp = "/home/myapp.state.tmp"
  local h = fs.open(tmp, "w")
  if not h then return false end
  h:write(serial.serialize(state))
  h:close()
  if fs.exists("/home/myapp.state") then fs.remove("/home/myapp.state") end
  return fs.rename(tmp, "/home/myapp.state")
end

local function loadState()
  local h = fs.open("/home/myapp.state", "r")
  if not h then return {} end
  local chunks, total = {}, 0
  while true do
    local data = h:read(2048)              -- 单次读上限 2048
    if not data then break end
    total = total + #data
    if total > 64 * 1024 then h:close(); return {} end
    chunks[#chunks + 1] = data
  end
  h:close()
  local ok, state = pcall(serial.unserialize, table.concat(chunks))
  if not ok or type(state) ~= "table" then return {} end
  return state
end
```

状态里加 `version` 字段，升级时迁移；状态文件超过上限拒绝加载（防内存爆）。

## 5. 命令行程序骨架

```lua
local shell = require("shell")
local function usage()
  print("用法: myapp <init|run|status> [--force]")
end

local params, options = shell.parse(...)
local cmd = params[1] or "help"
if cmd == "help" then usage(); return end
if cmd == "run" then
  local ok, err = xpcall(main, debug.traceback)
  if not ok then io.stderr:write(tostring(err) .. "\n"); os.exit(1) end
end
```

- 参数解析用 `shell.parse`，不要手写 `arg[1]`；
- 错误写 `io.stderr`，返回非零退出码（`os.exit`）；
- `--help` 必须可用，不启动任何硬件。

## 6. 错误处理与恢复

```lua
local function safeMain()
  local ok, err = xpcall(main, debug.traceback)
  if not ok then
    -- 尽量恢复到可用状态
    pcall(function()
      local gpu = component.isAvailable("gpu") and component.gpu
      if gpu then gpu.setForeground(0xFFFFFF); gpu.setBackground(0x000000) end
    end)
    print("失败: " .. tostring(err))
  end
end
```

- 主流程 `xpcall`；组件调用失败时返回 `nil, reason`，不要用错误文案做分支；
- 网络/磁盘错误要退避重试（如 1、2、4 秒，上限 30 秒），且重试次数有上限；
- 清理顺序：停定时器 → 关端口/文件 → 恢复屏幕 → 保存状态。

## 7. 日志轮转

见 `openos-files.md` 第 6 节；生产环境检查周期设为每 20 次写入一次，日志文件上限 64～256 KB。

## 8. 测试

```bash
# 只做语法检查（本技能不做 mock/烟测）
powershell -File scripts/check_lua.ps1 -Path myapp
```

测试原则：

- 业务逻辑与 UI 分离，便于单独核对与替换；
- 运行行为**在游戏内实测**：启动、写文件、发包、每帧是否卡顿；
- 边界靠人工确认：空数据、满页、超长行、非法输入、保存失败；
- 交付前在真实 OC 上跑一遍，观察 `not enough energy`、超时被杀、屏幕撕裂。

## 9. 发布检查清单

- [ ] 目标硬件写清楚（屏幕/键盘/网卡/内存）；
- [ ] 无 `colors` 依赖；颜色/分辨率/组件全部探测；
- [ ] 循环有让出点；单帧屏幕操作在预算内；
- [ ] 文件/日志/队列/缓存都有上限；
- [ ] 保存是原子的；异常路径关闭句柄；
- [ ] 端口/路径/配置可改，不写死；
- [ ] `luac` 语法通过；
- [ ] 安装/自启方式写进 README；
- [ ] 退出/崩溃后屏幕颜色恢复。

## 10. 代码风格（OC 环境）

- 单文件 < 400 行，超过按职责拆分（state / ui / io / main）；
- 常量集中在文件顶部（端口、路径、颜色、上限）；
- 不用 `goto`、不用元表魔法（可读性/内存都更差，除非明确需要）；
- 不把大表当参数在函数间反复传递；
- 使用局部变量（`local`），避免全局污染与沙盒问题；
- 注释写"为什么"，不写"是什么"。
