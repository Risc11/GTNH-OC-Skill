-- modem-client.lua — 最简通信客户端（游戏内桥接）
-- 注意：这是一种可行写法，不是规定结构；单机需求不需要通信部分。
-- 原则：游戏内 OC 的通信只做"最简单、实用"——把本地状态发出去，处理外部回发的最简命令。
-- 复杂协议/持久化/多端协调放外部（桌面程序或外部服务）；这里只保证"发得出、收得到、断线能重连"。

local component = require("component")
local event     = require("event")
local computer  = require("computer")

local SERVER   = ""     -- 服务端地址；空串 = 广播。点对点建议填地址。
local PORT     = 9000
local INTERVAL = 5      -- 上报间隔（秒），低频即可
local MAX_CMD  = 64     -- 命令长度上限

local modem = component.isAvailable("modem") and component.modem or error("需要 modem 组件")

-- 只发可序列化的简单值；单包不超过 modem.maxPacketSize()，长数据分片。
local function send(cmd, ...)
  if SERVER ~= "" then
    return pcall(modem.send, SERVER, PORT, cmd, ...)
  else
    return pcall(modem.broadcast, PORT, cmd, ...)
  end
end

local function report()
  send("status", computer.uptime())     -- 只发最简单的一条状态
end

-- 只处理最简命令；重活转交外部。
local function handle(cmd, ...)
  if type(cmd) ~= "string" or #cmd > MAX_CMD then return end
  if cmd == "ping" then
    send("pong", computer.uptime())
  end
end

local function main()
  modem.open(PORT)
  report()
  event.timer(INTERVAL, report, math.huge)      -- 低频上报，不做每秒广播
  while true do
    local name, localAddr, from, port, dist, cmd = event.pull(1)   -- 让出点
    if name == "interrupted" then break end
    if name == "modem_message" and port == PORT then
      local ok, err = pcall(handle, cmd)
      if not ok then print("handle failed: " .. tostring(err)) end
    end
  end
  pcall(modem.close, PORT)
end

local ok, err = xpcall(main, debug.traceback)
if not ok then print("client failed: " .. tostring(err)) end
