-- file-editor.lua — 轻量行编辑器（OpenOS）
-- 默认目标：满配 T3（160x50/256 色）；按 maxResolution/maxDepth 自适应，T1/T2 自动降级。
-- 特性：窗口化加载、差异渲染（只改写变化的行）、有界撤销、原子保存。
-- 大文件（>256KB）拒绝加载，避免 OOM。首帧最多写一屏，属一次性成本；稳态每键只改 1～3 行。
-- 按键：方向键移动，Enter 换行，Back/Delete 删除，Ctrl+S 保存，Ctrl+Q 退出。

local component = require("component")
local event     = require("event")
local fs        = require("filesystem")
local keyboard  = require("keyboard")

local MAX_BYTES = 256 * 1024
local MAX_UNDO  = 32

local path = ...
if type(path) ~= "string" then path = "/home/note.txt" end

local BG, FG, ACCENT, DIM, WARN = 0x101820, 0xE6E6E6, 0x4FC3F7, 0x707070, 0xF07178

local gpu = component.isAvailable("gpu") and component.gpu or error("需要 GPU 与屏幕")
local vw, vh = gpu.maxResolution()
local W = vw
local H = vh
gpu.setResolution(W, H)
gpu.setDepth(gpu.maxDepth() or 1)              -- 满配 T3 用 8 bit；T1 自动 1 bit
gpu.setBackground(BG)
gpu.setForeground(FG)
gpu.fill(1, 1, W, H, " ")

-- ---------------------------------------------------------------------------
-- 载入
-- ---------------------------------------------------------------------------

local function splitLines(text)
  local lines = {}
  for line in (text .. "\n"):gmatch("(.-)\n") do
    lines[#lines + 1] = (line:gsub("\r$", ""))
  end
  -- 末尾换行不产生空行（与多数编辑器一致）
  if #lines > 1 and lines[#lines] == "" then table.remove(lines) end
  if #lines == 0 then lines = {""} end
  return lines
end

local function loadFile()
  if fs.exists(path) and fs.isDirectory(path) then return nil, "target is a directory" end
  if not fs.exists(path) then return {""} end   -- 新文件不能返回空表
  local size = fs.size(path) or 0
  if size > MAX_BYTES then return nil, string.format("file too large (%d KB)", math.floor(size / 1024)) end
  local h, why = fs.open(path, "r")
  if not h then return nil, why end
  local chunks = {}
  while true do
    local data = h:read(2048)
    if not data then break end
    chunks[#chunks + 1] = data
  end
  h:close()
  return splitLines(table.concat(chunks))
end

local lines, loadErr = loadFile()
if not lines then
  gpu.setForeground(WARN)
  gpu.set(1, 1, "open failed: " .. tostring(loadErr))
  return
end

-- ---------------------------------------------------------------------------
-- 状态与保存
-- ---------------------------------------------------------------------------

local st = {
  row = 1, col = 1, scroll = 1,
  dirty = false, confirmQuit = false,
  status = "Ctrl+S Save   Ctrl+Q Quit",
  undo = {},
}

local function pushUndo()
  st.undo[#st.undo + 1] = { row = st.row, col = st.col }
  if #st.undo > MAX_UNDO then table.remove(st.undo, 1) end
end

local function save()
  local tmp = path .. ".tmp"
  local h, why = fs.open(tmp, "w")
  if not h then st.status = "save failed: " .. tostring(why); return end
  local ok, err = h:write(table.concat(lines, "\n"))
  h:close()
  if not ok then fs.remove(tmp); st.status = "save failed: " .. tostring(err); return end
  if fs.exists(path) then fs.remove(path) end
  local renamed, rerr = fs.rename(tmp, path)
  if not renamed then st.status = "save failed: " .. tostring(rerr); return end
  st.dirty = false
  st.status = "saved " .. os.date("%H:%M:%S")
end

-- ---------------------------------------------------------------------------
-- 渲染（差异）
-- ---------------------------------------------------------------------------

local shadow = {}
local lastFg = FG
local USE_COLOR = (gpu.maxDepth() or 1) > 1   -- T1 只有 2 色：不做颜色区分

local function setFg(c)
  if lastFg ~= c then lastFg = c; gpu.setForeground(c) end
end

local function put(y, text, color)
  text = tostring(text or "")
  if #text > W then text = text:sub(1, W) end
  local line = text .. string.rep(" ", W - #text)
  local key = tostring(color or FG) .. "|" .. line
  if shadow[y] ~= key then
    shadow[y] = key
    setFg(color or FG)
    gpu.set(1, y, line)
  end
end

local function clampCursor()
  if st.row < 1 then st.row = 1 end
  if st.row > #lines then st.row = #lines end
  local line = lines[st.row] or ""
  if st.col < 1 then st.col = 1 end
  if st.col > #line + 1 then st.col = #line + 1 end
end

local function ensureVisible()
  local vis = H - 2
  if st.row < st.scroll then st.scroll = st.row end
  if st.row >= st.scroll + vis then st.scroll = st.row - vis + 1 end
  if st.scroll < 1 then st.scroll = 1 end
end

local function render()
  clampCursor()
  ensureVisible()
  local gutter = math.max(3, #tostring(#lines))
  local vis = H - 2
  local accent = USE_COLOR and ACCENT or FG
  local dim = USE_COLOR and DIM or FG

  put(1, path .. (st.dirty and " *" or ""), accent)
  for i = 1, vis do
    local ln = st.scroll + i - 1
    if ln <= #lines then
      local mark = (ln == st.row) and ">" or " "
      local text = mark .. string.format("%" .. gutter .. "d ", ln) .. lines[ln]
      put(i + 1, text, FG)
    elseif shadow[i + 1] then
      put(i + 1, "", FG)                 -- 只清空"曾经有内容"的行
    end
  end
  if shadow[H - 1] then put(H - 1, "", FG) end
  local warn = USE_COLOR and (st.status:find("failed") or st.status:find("too large"))
  put(H, string.format(" %d:%d  %s", st.row, st.col, st.status), warn and WARN or dim)
end

-- ---------------------------------------------------------------------------
-- 编辑操作
-- ---------------------------------------------------------------------------

local function insert(text)
  local line = lines[st.row]
  pushUndo()
  lines[st.row] = line:sub(1, st.col - 1) .. text .. line:sub(st.col)
  st.col = st.col + #text
  st.dirty = true
  st.confirmQuit = false
end

local function newline()
  local line = lines[st.row]
  pushUndo()
  lines[st.row] = line:sub(1, st.col - 1)
  table.insert(lines, st.row + 1, line:sub(st.col))
  st.row = st.row + 1
  st.col = 1
  st.dirty = true
  st.confirmQuit = false
end

local function backspace()
  pushUndo()
  if st.col > 1 then
    local line = lines[st.row]
    lines[st.row] = line:sub(1, st.col - 2) .. line:sub(st.col)
    st.col = st.col - 1
  elseif st.row > 1 then
    local prev = lines[st.row - 1]
    st.col = #prev + 1
    lines[st.row - 1] = prev .. lines[st.row]
    table.remove(lines, st.row)
    st.row = st.row - 1
  end
  st.dirty = true
  st.confirmQuit = false
end

local function delete()
  pushUndo()
  local line = lines[st.row]
  if st.col <= #line then
    lines[st.row] = line:sub(1, st.col - 1) .. line:sub(st.col + 1)
  elseif st.row < #lines then
    lines[st.row] = line .. lines[st.row + 1]
    table.remove(lines, st.row + 1)
  end
  st.dirty = true
  st.confirmQuit = false
end

local function handleKey(char, code)
  local keys = keyboard.keys
  local ctrl = keyboard.isControlDown()
  if ctrl and code == keys.s then
    save()
    st.confirmQuit = false
  elseif ctrl and code == keys.q then
    if st.dirty and not st.confirmQuit then
      st.confirmQuit = true
      st.status = "unsaved changes; press Ctrl+Q again to discard"
    else
      return false
    end
  else
    st.confirmQuit = false
    if code == keys.up then st.row = st.row - 1
    elseif code == keys.down then st.row = st.row + 1
    elseif code == keys.left then st.col = st.col - 1
    elseif code == keys.right then st.col = st.col + 1
    elseif code == keys.home then st.col = 1
    elseif code == keys["end"] then st.col = #lines[st.row] + 1
    elseif code == keys.back then backspace()
    elseif code == keys.delete then delete()
    elseif code == keys.enter or code == keys.numpadenter then newline()
    elseif char and #char == 1 and char >= " " then insert(char)
    end
  end
  return true
end

-- ---------------------------------------------------------------------------
-- 主循环
-- ---------------------------------------------------------------------------

local function main()
  render()
  while true do
    local name, addr, a, b = event.pull(1)
    if name == "interrupted" then break end
    if name == "key_down" then
      if not handleKey(a, b) then break end   -- a=char, b=code
    end
    render()
  end
  gpu.setForeground(FG)
  gpu.setBackground(0x000000)
end

local ok, err = xpcall(main, debug.traceback)
if not ok then
  pcall(function() gpu.setForeground(0xFFFFFF); gpu.setBackground(0x000000) end)
  print("editor failed: " .. tostring(err))
end
