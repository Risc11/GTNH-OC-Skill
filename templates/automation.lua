-- automation.lua — 简单轮询自动化示例（无屏幕）
-- 用途：红石条件 → 红石输出；换成 AE/GT/transposer/robot 时改 readCondition/applyAction 两处即可。
-- 注意：这是一种可行写法，不是规定结构；简单需求只取其中需要的要点，不必照抄退避/电量/xpcall。
-- 游戏内 OC 的主要用途是"简单自动化"：周期探测一个条件，满足时执行一个动作。
-- 约束来自技能的事实与硬约束：组件启动时缓存、只写变化、每循环让出、失败退避有界、电量余量、pcall 兜底。

local component = require("component")
local event     = require("event")
local computer  = require("computer")
local sides     = require("sides")

local IN_SIDE   = sides.left     -- 条件侧
local OUT_SIDE  = sides.right    -- 动作侧
local INTERVAL  = 1.0            -- 轮询间隔（秒）；低频更省电
local MAX_RETRY = 5              -- 连续失败上限
local BACKOFF   = 2              -- 重试退避基数（秒），2/4/8/16 上限 30

-- 启动时缓存组件（不要在循环里 component.list / component.redstone）
local redstone = component.isAvailable("redstone") and component.redstone or error("需要 redstone 卡")

-- 条件：默认红石输入 >0 视为激活。
-- 换成机器：gt.getEUStored()、me 网络物品数、tank.getFluidAmount() 等。
local function readCondition()
  return (redstone.getInput(IN_SIDE) or 0) > 0
end

-- 动作：默认驱动红石输出。只写"变化"，避免高频翻转。
local function applyAction(on)
  return redstone.setOutput(OUT_SIDE, on and 15 or 0)
end

local last = nil

local function tick()
  local want = readCondition() and true or false
  if want ~= last then
    local ok, err = applyAction(want)
    if ok then
      last = want
      print("output -> " .. (want and "ON" or "OFF"))
    else
      print("action failed: " .. tostring(err))
    end
  end
end

local function main()
  pcall(tick)                             -- 启动先应用一次初始状态
  local retry = 0
  while true do
    local name = event.pull(INTERVAL)     -- 让出点 + 定时轮询
    if name == "interrupted" then break end
    if computer.energy() < 1 then
      print("low energy")
      os.sleep(BACKOFF)
    else
      local ok, err = pcall(tick)
      if ok then
        retry = 0
      else
        retry = retry + 1
        print("tick failed: " .. tostring(err))
        if retry >= MAX_RETRY then print("stopping after failures"); break end
        os.sleep(math.min(BACKOFF * retry, 30))   -- 有界退避
      end
    end
  end
end

local ok, err = xpcall(main, debug.traceback)
if not ok then print("automation failed: " .. tostring(err)) end
