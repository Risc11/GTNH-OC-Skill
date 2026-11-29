-- modem-service.lua — 常驻 modem 服务示例
-- 注意：这是一种可行写法，不是规定结构；简单需求只取其中需要的要点。
-- 演示：端口监听、请求应答、心跳、客户端表上限、日志轮转。
-- 目标：任意档位；纯文本协议，单包限长，循环内有阻塞让出点。
-- 用法：安装到 /usr/bin/msvc 后运行 `msvc`；Ctrl+C 退出。

local component = require("component")
local event     = require("event")
local fs        = require("filesystem")
local computer  = require("computer")

local PORT       = 9000
local LOG        = "/home/modem-service.log"
local LOG_MAX    = 64 * 1024
local MAX_CLIENTS = 16
local MAX_CMD    = 64
local LOG_CHECK_EVERY = 20    -- 每 N 次写日志才检查一次大小，省 fs.size 开销

local modem = component.isAvailable("modem") and component.modem or error("需要 modem 组件")
local clients = {}
local logWrites = 0

local function log(msg)
  local h = fs.open(LOG, "a")
  if not h then return end
  h:write(os.date("%H:%M:%S") .. " " .. tostring(msg) .. "\n")
  h:close()
  logWrites = logWrites + 1
  if logWrites % LOG_CHECK_EVERY == 0 and (fs.size(LOG) or 0) > LOG_MAX then
    fs.remove(LOG .. ".1")
    fs.rename(LOG, LOG .. ".1")
  end
end

local function remember(addr)
  if not addr then return end
  if not clients[addr] then
    local n = 0
    for _ in pairs(clients) do n = n + 1 end
    if n >= MAX_CLIENTS then return end        -- 有界：满了就不记
  end
  clients[addr] = computer.uptime()
end

local function reply(addr, ...)
  if not addr then return end
  local ok, sent, reason = pcall(modem.send, addr, PORT, ...)
  if not ok or not sent then log("send failed: " .. tostring(reason or sent or "unknown")) end
end

local function handle(from, cmd)
  if type(cmd) ~= "string" or #cmd > MAX_CMD then return end
  remember(from)
  if cmd == "ping" then
    reply(from, "pong", computer.uptime())
  elseif cmd == "get" then
    local n = 0
    for _ in pairs(clients) do n = n + 1 end
    reply(from, "status", n, computer.uptime())
  elseif cmd == "stop" then
    -- 演示：任何来源都能停服。生产环境必须加白名单/口令校验，
    -- 例如比对 from == CONTROL_ADDR，或要求带正确 token 才返回 "stop"。
    return "stop"
  end
end

local function main()
  modem.open(PORT)
  log("service started on port " .. PORT)

  -- 心跳：每 10 秒广播一次；times=math.huge 表示一直重复
  event.timer(10, function()
    pcall(modem.broadcast, PORT, "hb", computer.uptime())
  end, math.huge)

  local lastCleanup = computer.uptime()
  while true do
    local name, localAddr, from, port, dist, cmd = event.pull(1)
    if name == "interrupted" then
      break
    elseif name == "modem_message" then
      if port == PORT and handle(from, cmd) == "stop" then
        log("stop requested by " .. tostring(from))
        break
      end
    end

    -- 定期清理超时客户端，防止表无限增长
    if computer.uptime() - lastCleanup > 60 then
      lastCleanup = computer.uptime()
      for addr, seen in pairs(clients) do
        if computer.uptime() - seen > 300 then clients[addr] = nil end
      end
    end
  end

  pcall(modem.close, PORT)
  log("service stopped")
end

local ok, err = xpcall(main, debug.traceback)
if not ok then
  log("FATAL " .. tostring(err))
  print("msvc 运行失败: " .. tostring(err))
end
