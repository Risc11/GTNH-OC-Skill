-- screen-menu.lua — 轻量屏幕菜单示例
-- 注意：这是一种可行写法，不是规定结构；简单需求可只取其中几行，不必照抄整页重绘。
-- 默认目标：满配 T3（160x50/256 色）；按 maxResolution/maxDepth 自适应，T1/T2 自动降级。
-- 核心是"脏行重绘"：每帧只写变化行，整屏只在启动时清一次，换页只清内容区。
-- 用法：安装到 /usr/bin/menu 后运行 `menu`；q 或 Ctrl+C 退出。
-- 运行时文本保持 ASCII；T1（2 色）自动禁用强调色。

local component = require("component")
local event     = require("event")
local keyboard  = require("keyboard")

local BG, FG, ACCENT, DIM = 0x101820, 0xE6E6E6, 0x4FC3F7, 0x707070

local PAGES = {
  { title = "Main",    items = {"Status panel", "File tools", "Network settings"} },
  { title = "Files",   items = {"Browse", "Edit config", "View log"} },
  { title = "Network", items = {"Status", "Reconnect", "Back to main"} },
}

local state = { page = 1, sel = 1, status = "Up/Down Select  Enter OK  Left/Right Page  q Quit" }
local screen = { w = 50, h = 16, shadow = {}, fg = nil }
local renderedPage = nil
local USE_COLOR = false

local function setup()
  local gpu = component.isAvailable("gpu") and component.gpu or error("需要 GPU 与屏幕")
  local mw, mh = gpu.maxResolution()
  screen.w = mw
  screen.h = mh
  gpu.setResolution(screen.w, screen.h)
  gpu.setDepth(gpu.maxDepth() or 1)              -- 满配 T3 用 8 bit；T1 自动 1 bit
  USE_COLOR = (gpu.maxDepth() or 1) > 1          -- T1 只有 2 色：不做颜色区分
  gpu.setBackground(BG)
  gpu.setForeground(FG)
  gpu.fill(1, 1, screen.w, screen.h, " ")        -- 只在启动清一次
  screen.fg = FG
  renderedPage = state.page                      -- 首帧已是空白，不需要再清内容区
  return gpu
end

-- 写一行：内容或颜色没变就不调用 gpu，省预算也省电。
local function put(gpu, y, text, color)
  local w = screen.w
  text = tostring(text or "")
  if #text > w then text = text:sub(1, w) end
  local line = text .. string.rep(" ", w - #text)
  color = color or FG
  local key = tostring(color) .. "|" .. line
  if screen.shadow[y] ~= key then
    screen.shadow[y] = key
    if screen.fg ~= color then
      screen.fg = color
      gpu.setForeground(color)
    end
    gpu.set(1, y, line)
  end
end

local function draw(gpu)
  local page = PAGES[state.page]
  if renderedPage ~= state.page then
    gpu.fill(1, 3, screen.w, screen.h - 4, " ")
    for yy = 3, screen.h - 2 do screen.shadow[yy] = nil end
    renderedPage = state.page
  end

  local accent = USE_COLOR and ACCENT or FG
  local dim = USE_COLOR and DIM or FG
  put(gpu, 1, " " .. page.title)
  local y = 3
  for i, item in ipairs(page.items) do
    local mark = (i == state.sel) and " > " or "   "
    put(gpu, y + i - 1, mark .. item, (i == state.sel) and accent or FG)
  end
  put(gpu, screen.h - 1, string.rep("-", screen.w), dim)
  put(gpu, screen.h, " " .. state.status, dim)
end

local function selectPage(delta)
  local n = #PAGES
  state.page = ((state.page - 1 + delta) % n) + 1
  state.sel = 1
  state.status = "Page " .. state.page .. ": " .. PAGES[state.page].title
end

local function activate()
  local page = PAGES[state.page]
  local item = page.items[state.sel]
  if not item then return end
  -- 在这里接业务逻辑；模板只回显。
  state.status = "Selected: " .. item
end

local function handleKey(char, code)
  local keys = keyboard.keys
  if code == keys.up then
    state.sel = math.max(1, state.sel - 1)
  elseif code == keys.down then
    state.sel = math.min(#PAGES[state.page].items, state.sel + 1)
  elseif code == keys.left then
    selectPage(-1)
  elseif code == keys.right then
    selectPage(1)
  elseif code == keys.enter then
    activate()
  elseif char == "q" then
    return false
  elseif char == "1" or char == "2" or char == "3" then
    local p = tonumber(char)
    if p and PAGES[p] then state.page = p; state.sel = 1 end
  end
  return true
end

local function handleTouch(x, y)
  local first = 3
  local idx = y - first + 1
  if y >= first and idx <= #PAGES[state.page].items then
    state.sel = idx
    activate()
  end
  return true
end

local function main()
  local gpu = setup()
  draw(gpu)

  while true do
    -- 事件驱动 + 1s 超时，兼顾定时刷新与让出调度
    local name, addr, a, b = event.pull(1)
    if name == "interrupted" then break end
    if name == "key_down" then
      if not handleKey(a, b) then break end          -- a=char, b=code
    elseif name == "touch" then
      handleTouch(a, b)                              -- a=x, b=y
    end
    draw(gpu)
  end

  gpu.setForeground(0xFFFFFF)
  gpu.setBackground(0x000000)
end

local ok, err = xpcall(main, debug.traceback)
if not ok then
  pcall(function() local g = component.gpu; g.setForeground(0xFFFFFF); g.setBackground(0x000000) end)
  print("menu failed: " .. tostring(err))
end
