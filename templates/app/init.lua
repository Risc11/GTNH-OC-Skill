-- init.lua — {{NAME}} 入口
-- 结构：入口只做"载入配置/工具 → 启动界面或 CLI → pcall 兜底"。

local src = debug.getinfo(1, "S").source or ""
local DIR = src:gsub("^@", ""):match("^(.*)[/\\]") or "."

local util = dofile(DIR .. "/lib/util.lua")
local config = dofile(DIR .. "/config.lua")

local component = require("component")
local event = require("event")
local computer = require("computer")

local function draw(gpu)
  local w, h = gpu.getResolution()
  gpu.fill(1, 1, w, h, " ")
  gpu.set(1, 1, config.title)
  gpu.set(1, 3, "Version: " .. config.version)
  gpu.set(1, 4, "Uptime : " .. math.floor(computer.uptime()) .. "s")
  gpu.set(1, 6, "q or Ctrl+C to quit")
end

local function main()
  util.log("start")
  local gpu = component.isAvailable("gpu") and component.gpu or nil
  if gpu then
    local mw, mh = gpu.maxResolution()
    gpu.setResolution(mw, mh)
    gpu.setDepth(gpu.maxDepth() or 1)
    gpu.setBackground(0x101820)
    gpu.setForeground(0xE6E6E6)
    while true do
      draw(gpu)
      local name, addr, char = event.pull(config.refresh)
      if name == "interrupted" then break end
      if name == "key_down" and char == "q" then break end
    end
    gpu.setForeground(0xFFFFFF)
    gpu.setBackground(0x000000)
  else
    print(config.title .. " " .. config.version)
    event.pull()
  end
  util.log("stop")
end

local ok, err = xpcall(main, debug.traceback)
if not ok then
  util.log("FATAL " .. tostring(err))
  print("failed: " .. tostring(err))
end
