# 编程模式与骨架

所有模式都以"低负载、可验证、可恢复"为前提。示例是骨架，按需裁剪。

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

见 `openos-files.md` 第 7 节；生产环境检查周期设为每 20 次写入一次，日志文件上限 64～256 KB。

## 8. 测试（无 Minecraft）

```bash
# 语法检查（Windows 自带 powershell 即可；有 pwsh 也可用 pwsh）
powershell -File scripts/check_lua.ps1 -Path myapp
# 烟测：用模拟环境跑模板/程序
lua53 scripts/smoke.lua tests/menu.lua
```

测试原则：

- 业务逻辑与 UI 分离：`lib/state.lua` 可在无屏幕下断言；
- 每个测试模拟"事件序列 + 期望输出"（屏幕文本、文件内容、发包记录、每帧预算）；
- 覆盖边界：空数据、满页、超长行、非法输入、断电保存失败；
- 性能断言：单帧屏幕操作成本 ≤ 目标预算 × 0.5。

## 9. 发布检查清单

- [ ] 目标硬件写清楚（屏幕/键盘/网卡/内存）；
- [ ] 无 `colors` 依赖；颜色/分辨率/组件全部探测；
- [ ] 循环有让出点；单帧屏幕操作在预算内；
- [ ] 文件/日志/队列/缓存都有上限；
- [ ] 保存是原子的；异常路径关闭句柄；
- [ ] 端口/路径/配置可改，不写死；
- [ ] `luac` 通过、mock 烟测通过；
- [ ] 安装/自启方式写进 README；
- [ ] 退出/崩溃后屏幕颜色恢复。

## 10. 代码风格（OC 环境）

- 单文件 < 400 行，超过按职责拆分（state / ui / io / main）；
- 常量集中在文件顶部（端口、路径、颜色、上限）；
- 不用 `goto`、不用元表魔法（可读性/内存都更差，除非明确需要）；
- 不把大表当参数在函数间反复传递；
- 使用局部变量（`local`），避免全局污染与沙盒问题；
- 注释写"为什么"，不写"是什么"。
