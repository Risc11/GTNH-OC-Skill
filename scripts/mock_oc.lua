-- mock_oc.lua — 无 Minecraft 的 OpenComputers 最小模拟环境。
-- 用途：在桌面 Lua 5.3 上运行 OC 程序，验证屏幕输出、文件读写、网络发包与每帧预算。
-- 限制：只模拟常用 API，不是完整 OC；不要用它替代游戏内实测。

local Mock = {}
Mock.__index = Mock

local KEY = {
  enter = 28, back = 14, delete = 211, numpadenter = 156,
  left = 203, right = 205, up = 200, down = 208,
  home = 199, ["end"] = 207, tab = 15, esc = 1,
  pageUp = 201, pageDown = 209,
  q = 16, s = 31, w = 17, a = 30, c = 46, f = 33,
  ["1"] = 2, ["2"] = 3, ["3"] = 4, ["4"] = 5,
}

local COST = {
  [1] = {set = 1/64,  fill = 1/32,  copy = 1/16,  color = 1/32,  blt = 0.5},
  [2] = {set = 1/128, fill = 1/64,  copy = 1/32,  color = 1/64,  blt = 1.0},
  [3] = {set = 1/256, fill = 1/128, copy = 1/64,  color = 1/128, blt = 2.0},
}

local function copyTable(t)
  local r = {}
  for k, v in pairs(t) do r[k] = v end
  return r
end

local function newScreen(w, h)
  local s = {}
  for y = 1, h do
    s[y] = {}
    for x = 1, w do s[y][x] = " " end
  end
  return s
end

local function splitPath(path)
  local parts = {}
  for p in tostring(path):gmatch("[^/]+") do
    if p == ".." then
      table.remove(parts)
    elseif p ~= "." then
      parts[#parts + 1] = p
    end
  end
  return parts
end

function Mock.normalize(path)
  local abs = tostring(path):sub(1, 1) == "/"
  local parts = splitPath(path)
  local joined = table.concat(parts, "/")
  if abs then return "/" .. joined end
  return joined
end

function Mock.new(opts)
  opts = opts or {}
  local self = setmetatable({}, Mock)
  self.opts = opts
  self.maxW = opts.w or 80
  self.maxH = opts.h or 25
  self.w = self.maxW
  self.h = self.maxH
  self.maxDepth = opts.depth or 4
  self.depth = self.maxDepth
  self.tier = opts.tier or 2
  self.budget = opts.budget or (self.tier == 1 and 0.5 or self.tier == 2 and 1.0 or 1.5)
  self.ram = opts.ram or 384 * 1024
  self.free = self.ram
  self.now = 0
  self.dayStart = 0
  self.idle = 0
  self.maxIdle = opts.maxIdle or 60
  self.ctrl = false
  self.events = {}
  for _, e in ipairs(opts.events or {}) do self.events[#self.events + 1] = e end
  self.timers = {}
  self.timerSeq = 0
  self.listeners = {}
  self.ports = {}
  self.sent = {}
  self.output = {}
  self.errors = {}
  self.stats = {frameCost = 0, maxFrameCost = 0, frames = 0, calls = {}}
  self.screen = newScreen(self.maxW, self.maxH)
  self.fg, self.bg = 0xFFFFFF, 0x000000
  self.cursor = {1, 1}
  self.blink = true
  self.buffers = {}
  self.bufferSeq = 0
  self.active = 0
  self.files = {}
  self.cwd = opts.cwd or "/"
  self.dirs = {["/"] = true, ["/home"] = true, ["/tmp"] = true, ["/usr"] = true, ["/usr/bin"] = true, ["/etc"] = true}
  for path, content in pairs(opts.files or {}) do self:writeFile(path, content) end
  self.shutdownRequested = false
  return self
end

-- ---------------------------------------------------------------------------
-- 统计与屏幕工具
-- ---------------------------------------------------------------------------

function Mock:spend(kind, amount)
  if self.active ~= 0 then return end -- 离屏绘制不计调用预算
  local c = COST[self.tier][kind] or 0
  self.stats.frameCost = self.stats.frameCost + c * (amount or 1)
  self.stats.calls[kind] = (self.stats.calls[kind] or 0) + 1
end

function Mock:beginFrame()
  if self.stats.frameCost > 0 then
    if self.stats.frameCost > self.stats.maxFrameCost then
      self.stats.maxFrameCost = self.stats.frameCost
    end
    self.stats.frames = self.stats.frames + 1
    self.stats.frameCost = 0
  end
end

function Mock:finish()
  if self.stats.frameCost > 0 then
    if self.stats.frameCost > self.stats.maxFrameCost then
      self.stats.maxFrameCost = self.stats.frameCost
    end
    self.stats.frames = self.stats.frames + 1
    self.stats.frameCost = 0
  end
end

function Mock:screenText()
  local out = {}
  for y = 1, self.h do
    out[#out + 1] = table.concat(self.screen[y], "", 1, self.w)
  end
  return table.concat(out, "\n")
end

function Mock:screenRow(y)
  if not self.screen[y] then return "" end
  return table.concat(self.screen[y], "", 1, self.w)
end

function Mock:budgetOk(headroom)
  headroom = headroom or 0.5
  local limit = self.budget * (1 - headroom)
  return self.stats.maxFrameCost <= limit, string.format(
    "max frame cost %.4f / budget %.2f (limit %.4f)", self.stats.maxFrameCost, self.budget, limit)
end

function Mock:getCell(x, y)
  if not self.screen[y] or not self.screen[y][x] then return " " end
  return self.screen[y][x]
end

local function putChar(buf, x, y, ch)
  if buf[y] and buf[y][x] then buf[y][x] = ch end
end

-- ---------------------------------------------------------------------------
-- gpu
-- ---------------------------------------------------------------------------

local function targetScreen(self)
  if self.active == 0 then return self.screen, self.maxW, self.maxH end
  local b = self.buffers[self.active]
  if not b then return self.screen, self.maxW, self.maxH end
  return b.screen, b.w, b.h
end

function Mock:gpuProxy()
  local self_ = self
  local gpu = {}
  function gpu.getResolution() return self_.w, self_.h end
  function gpu.maxResolution() return self_.maxW, self_.maxH end
  function gpu.setResolution(w, h)
    w, h = math.max(1, math.min(tonumber(w) or self_.maxW, self_.maxW)),
            math.max(1, math.min(tonumber(h) or self_.maxH, self_.maxH))
    self_.w, self_.h = w, h
    return true
  end
  function gpu.getDepth() return self_.depth end
  function gpu.maxDepth() return self_.maxDepth end
  function gpu.setDepth(d)
    d = tonumber(d)
    if d and (d == 1 or d == 4 or d == 8) and d <= self_.maxDepth then self_.depth = d end
    return self_.depth
  end
  function gpu.setBackground(c) self_.bg = tonumber(c) or self_.bg; self_:spend("color"); return self_.bg end
  function gpu.setForeground(c) self_.fg = tonumber(c) or self_.fg; self_:spend("color"); return self_.fg end
  function gpu.getBackground() return self_.bg end
  function gpu.getForeground() return self_.fg end
  function gpu.bind(addr) self_.bound = addr; return true end
  function gpu.getScreen() return self_.bound or "screen1" end
  function gpu.set(x, y, value, vertical)
    x, y = tonumber(x), tonumber(y)
    local buf, bw, bh = targetScreen(self_)
    if not x or not y then return nil, "bad coordinates" end
    self_:spend("set")
    for i = 1, #tostring(value) do
      local ch = tostring(value):sub(i, i)
      if vertical then putChar(buf, x, y + i - 1, ch) else putChar(buf, x + i - 1, y, ch) end
    end
    return true
  end
  function gpu.fill(x, y, w, h, ch)
    x, y, w, h = tonumber(x), tonumber(y), tonumber(w), tonumber(h)
    local buf = targetScreen(self_)
    ch = tostring(ch or " "):sub(1, 1)
    if not x or not y or not w or not h then return nil, "bad args" end
    self_:spend("fill")
    for yy = y, y + h - 1 do
      for xx = x, x + w - 1 do putChar(buf, xx, yy, ch) end
    end
    return true
  end
  function gpu.copy(x, y, w, h, tx, ty)
    x, y, w, h, tx, ty = tonumber(x), tonumber(y), tonumber(w), tonumber(h), tonumber(tx), tonumber(ty)
    local buf = targetScreen(self_)
    self_:spend("copy")
    local snapshot = {}
    for yy = y, y + h - 1 do
      snapshot[yy] = {}
      for xx = x, x + w - 1 do snapshot[yy][xx] = buf[yy] and buf[yy][xx] or " " end
    end
    for yy = y, y + h - 1 do
      for xx = x, x + w - 1 do putChar(buf, xx + tx, yy + ty, snapshot[yy][xx]) end
    end
    return true
  end
  function gpu.get(x, y)
    local buf = targetScreen(self_)
    local ch = buf[tonumber(y)] and buf[tonumber(y)][tonumber(x)] or " "
    return ch, self_.fg, self_.bg
  end
  function gpu.allocateBuffer(w, h)
    w = tonumber(w) or self_.maxW
    h = tonumber(h) or self_.maxH
    local total = self_.maxW * self_.maxH * math.min(3, self_.tier)
    local used = 0
    for _, b in pairs(self_.buffers) do used = used + b.w * b.h end
    if used + w * h > total then return nil, "not enough video memory" end
    self_.bufferSeq = self_.bufferSeq + 1
    local idx = self_.bufferSeq
    self_.buffers[idx] = {w = w, h = h, screen = newScreen(w, h)}
    return idx
  end
  function gpu.setActiveBuffer(i) local prev = self_.active; self_.active = tonumber(i) or 0; return prev end
  function gpu.getActiveBuffer() return self_.active end
  function gpu.freeBuffer(i) local idx = tonumber(i) or self_.active; self_.buffers[idx] = nil; if self_.active == idx then self_.active = 0 end; return true end
  function gpu.freeAllBuffers() local n = 0; for k in pairs(self_.buffers) do self_.buffers[k] = nil; n = n + 1 end; self_.active = 0; return n end
  function gpu.getBufferSize(i) local b = self_.buffers[tonumber(i) or self_.active]; if not b then return nil, "invalid buffer index" end; return b.w, b.h end
  function gpu.totalMemory() return self_.maxW * self_.maxH * math.min(3, self_.tier) end
  function gpu.freeMemory() local used = 0; for _, b in pairs(self_.buffers) do used = used + b.w * b.h end; return gpu.totalMemory() - used end
  function gpu.bitblt(dst, col, row, w, h, src, fx, fy)
    dst, col, row, w, h, src, fx, fy = tonumber(dst) or 0, tonumber(col) or 1, tonumber(row) or 1,
      tonumber(w) or self_.w, tonumber(h) or self_.h, tonumber(src) or self_.active, tonumber(fx) or 1, tonumber(fy) or 1
    local dbuf = dst == 0 and self_.screen or (self_.buffers[dst] and self_.buffers[dst].screen)
    local sbuf = src == 0 and self_.screen or (self_.buffers[src] and self_.buffers[src].screen)
    if not dbuf or not sbuf then return nil, "invalid buffer index" end
    if dst == 0 and src ~= 0 then
      -- 与源码一致：按源页整页面积收费，而不是 blit 矩形
      local sb = self_.buffers[src]
      local srcArea = sb and (sb.w * sb.h) or (self_.maxW * self_.maxH)
      local cost = COST[self_.tier].blt * srcArea / (self_.maxW * self_.maxH)
      self.stats.frameCost = self.stats.frameCost + cost
      self.stats.calls.blt = (self.stats.calls.blt or 0) + 1
    end
    for yy = 0, h - 1 do
      for xx = 0, w - 1 do
        local ch = sbuf[fy + yy] and sbuf[fy + yy][fx + xx] or " "
        putChar(dbuf, col + xx, row + yy, ch)
      end
    end
    return true
  end
  return gpu
end

-- ---------------------------------------------------------------------------
-- modem / screen
-- ---------------------------------------------------------------------------

function Mock:modemProxy()
  local self_ = self
  local modem = {}
  function modem.open(port) self_.ports[tonumber(port)] = true; return true end
  function modem.close(port)
    if port == nil then self_.ports = {}; return true end
    local p = tonumber(port); local had = self_.ports[p]; self_.ports[p] = nil; return had and true or false
  end
  function modem.isOpen(port) return self_.ports[tonumber(port)] == true end
  function modem.isWireless() return true end
  function modem.isWired() return true end
  function modem.maxPacketSize() return 8192 end
  function modem.send(addr, port, ...)
    self_.sent[#self_.sent + 1] = {to = addr, port = tonumber(port), args = {...}}
    return true
  end
  function modem.broadcast(port, ...)
    self_.sent[#self_.sent + 1] = {to = "*", port = tonumber(port), args = {...}}
    return true
  end
  function modem.getStrength() return 400 end
  function modem.setStrength() return true end
  function modem.getWakeMessage() return nil end
  function modem.setWakeMessage() return true end
  return modem
end

function Mock:screenProxy()
  local screen = {}
  function screen.getAspectRatio() return 16, 9 end
  function screen.getKeyboards() return {"kb1"} end
  function screen.isOn() return true end
  function screen.turnOn() return true end
  function screen.turnOff() return true end
  function screen.isTouchModeInverted() return false end
  function screen.setTouchModeInverted() return false end
  return screen
end

-- ---------------------------------------------------------------------------
-- 文件系统
-- ---------------------------------------------------------------------------

function Mock:writeFile(path, content)
  path = Mock.normalize(path)
  self.files[path] = tostring(content)
  local parts = splitPath(path)
  local p = ""
  for i = 1, #parts - 1 do
    p = p .. "/" .. parts[i]
    self.dirs[p] = true
  end
end

function Mock:readFile(path) return self.files[Mock.normalize(path)] end

local function fsHandle(self, path, mode)
  local norm = Mock.normalize(path)
  local content = self.files[norm] or ""
  local handle = {path = norm, mode = mode, pos = 1, data = content}
  if mode == "w" or mode == "wb" then handle.data = ""; handle.pos = 1 end
  if mode == "a" or mode == "ab" then handle.pos = #handle.data + 1 end

  function handle:read(n)
    n = tonumber(n) or 2048
    if self.pos > #self.data then return nil end
    local chunk = self.data:sub(self.pos, self.pos + n - 1)
    self.pos = self.pos + #chunk
    return chunk
  end
  function handle:write(s)
    s = tostring(s)
    self.data = self.data:sub(1, self.pos - 1) .. s .. self.data:sub(self.pos + #s)
    self.pos = self.pos + #s
    return true
  end
  function handle:seek(whence, offset)
    whence = whence or "cur"; offset = tonumber(offset) or 0
    if whence == "set" then self.pos = 1 + offset
    elseif whence == "end" then self.pos = #self.data + 1 + offset
    else self.pos = self.pos + offset end
    if self.pos < 1 then self.pos = 1 end
    return self.pos
  end
  function handle:close()
    if self.mode ~= "r" and self.mode ~= "rb" then
      self.owner:writeFile(self.path, self.data)
    end
    return true
  end
  function handle:lines()
    return function()
      local line = self:read(2048)
      return line
    end
  end
  return handle
end

function Mock:fsProxy()
  local self_ = self
  local fs = {}
  local function norm(p) return Mock.normalize(p) end
  local function exists(p)
    p = norm(p)
    if p == "/" then return true end
    return self_.files[p] ~= nil or self_.dirs[p] == true
  end
  local function isDir(p)
    p = norm(p)
    if p == "/" then return true end
    if self_.dirs[p] then return true end
    for f in pairs(self_.files) do
      if f:sub(1, #p + 1) == p .. "/" then return true end
    end
    return false
  end
  function fs.canonical(p) return norm(p) end
  function fs.concat(...)
    local parts = {}
    for i = 1, select("#", ...) do parts[#parts + 1] = tostring((select(i, ...))) end
    return norm(table.concat(parts, "/"))
  end
  function fs.path(p) local n = norm(p); return n:match("^(.*/)[^/]*$") or "./" end
  function fs.name(p) local n = norm(p); return n:match("([^/]+)$") or n end
  function fs.segments(p) return splitPath(p) end
  function fs.exists(p) return exists(p) end
  function fs.isDirectory(p) return isDir(p) end
  function fs.size(p) local c = self_.files[norm(p)]; if c then return #c end; return nil, "no such file" end
  function fs.lastModified(p) return self_.now end
  function fs.makeDirectory(p)
    p = norm(p)
    local parts = splitPath(p); local cur = ""
    for _, part in ipairs(parts) do cur = cur .. "/" .. part; self_.dirs[cur] = true end
    return true
  end
  function fs.remove(p)
    p = norm(p)
    if self_.files[p] then self_.files[p] = nil; return true end
    if isDir(p) and p ~= "/" then self_.dirs[p] = nil; return true end
    return nil, "no such file"
  end
  function fs.rename(from, to)
    from, to = norm(from), norm(to)
    if self_.files[from] then
      self_:writeFile(to, self_.files[from]); self_.files[from] = nil; return true
    end
    return nil, "no such file"
  end
  function fs.copy(from, to)
    from, to = norm(from), norm(to)
    if self_.files[from] then self_:writeFile(to, self_.files[from]); return true end
    return nil, "no such file"
  end
  function fs.list(p)
    p = norm(p)
    local wants = {}
    local prefix = (p == "/") and "/" or (p .. "/")
    for f in pairs(self_.files) do
      if f:sub(1, #prefix) == prefix then
        local rest = f:sub(#prefix + 1)
        wants[rest:match("^[^/]+")] = true
      end
    end
    for d in pairs(self_.dirs) do
      if d ~= "/" and d:sub(1, #prefix) == prefix then
        local rest = d:sub(#prefix + 1)
        if rest ~= "" then wants[rest:match("^[^/]+")] = true end
      end
    end
    local items = {}
    for name in pairs(wants) do items[#items + 1] = name end
    table.sort(items)
    local i = 0
    return function()
      i = i + 1
      local name = items[i]
      if not name then return nil end
      if isDir(prefix .. name) then return name .. "/" end
      return name
    end
  end
  function fs.open(p, mode)
    p = norm(p)
    mode = mode or "r"
    if mode:sub(1, 1) == "r" and not self_.files[p] then return nil, "file not found" end
    local parent = fs.path(p)
    if not isDir(parent) then return nil, "no such directory" end
    local h = fsHandle(self_, p, mode)
    h.owner = self_
    self_.files[p] = self_.files[p] or ""
    self_.files[p] = nil -- ensure only handle writes persist
    if mode:sub(1, 1) == "r" then self_.files[p] = h.data end
    return h
  end
  function fs.get(p) return {spaceUsed = function() return 0 end, spaceTotal = function() return 1024 * 1024 end}, norm(p) end
  function fs.mount() return true end
  function fs.umount() return true end
  function fs.mounts() return function() return nil end end
  function fs.link() return true end
  function fs.isLink() return false end
  function fs.isAutorunEnabled() return true end
  function fs.setAutorunEnabled() return true end
  return fs
end

function Mock:shellProxy()
  local self_ = self
  local shell = {}
  function shell.getWorkingDirectory() return self_.cwd end
  function shell.setWorkingDirectory(p) self_.cwd = Mock.normalize(p); return true end
  function shell.getPath() return "/bin:/usr/bin:/home/bin:." end
  function shell.setPath() return true end
  function shell.resolve(p, ext)
    local full = p:sub(1, 1) == "/" and Mock.normalize(p) or Mock.normalize(self_.cwd .. "/" .. p)
    if ext and not full:match("%." .. ext .. "$") then full = full .. "." .. ext end
    return full
  end
  function shell.parse(...) return {...}, {} end
  function shell.execute() return false, "mock shell: execute disabled" end
  return shell
end

-- ---------------------------------------------------------------------------
-- event / computer / os / term
-- ---------------------------------------------------------------------------

function Mock:pullRaw(timeout, name, ...)
  self:beginFrame()
  timeout = tonumber(timeout) or math.huge
  local deadline = self.now + timeout
  local extra = {...}
  while true do
    local e = table.remove(self.events, 1)
    if e then
      if e._ctrl ~= nil then self.ctrl = e._ctrl end
      self.idle = 0
      local matched = true
      if name and not tostring(e[1]):match(name) then matched = false end
      if matched then
        for i = 1, #extra do
          if extra[i] ~= nil and e[i + 1] ~= extra[i] then matched = false; break end
        end
      end
      if matched then
        self:dispatch(e)
        return table.unpack(e)
      end
    else
      local nextAt = math.huge
      for _, t in ipairs(self.timers) do if t.at < nextAt then nextAt = t.at end end
      if nextAt <= deadline then
        self.now = nextAt
        self:fireTimers(self.now)
      elseif timeout == math.huge then
        return "interrupted"
      else
        self.now = deadline
        self.idle = self.idle + 1
        if self.idle > self.maxIdle then return "interrupted" end
        return nil
      end
    end
  end
end

function Mock:fireTimers(limit)
  local due = {}
  for i, t in ipairs(self.timers) do
    if t.at <= limit then due[#due + 1] = i end
  end
  for i = #due, 1, -1 do
    local t = table.remove(self.timers, due[i])
    local times = t.times or 1
    if times == math.huge then t.at = t.at + t.interval; self.timers[#self.timers + 1] = t end
    self.events[#self.events + 1] = {"timer", t.id}
  end
end

function Mock:dispatch(e)
  for _, h in ipairs(self.listeners[e[1]] or {}) do
    pcall(h, table.unpack(e))
  end
end

function Mock:eventProxy()
  local self_ = self
  local event = {}
  function event.pull(...)
    local n = select("#", ...)
    local args = {...}
    local timeout, name, extraStart
    if n == 0 then return self_:pullRaw(nil, nil)
    elseif type(args[1]) == "number" then timeout = args[1]; name = args[2]; extraStart = 3
    else name = args[1]; extraStart = 2 end
    local extra = {}
    for i = extraStart or (n + 1), n do extra[#extra + 1] = args[i] end
    return self_:pullRaw(timeout, name, table.unpack(extra))
  end
  function event.pullFiltered(...)
    local args = {...}
    if type(args[1]) == "function" then
      while true do
        local e = {self_:pullRaw(nil, nil)}
        if e[1] and args[1](table.unpack(e)) then return table.unpack(e) end
        if e[1] == "interrupted" then return table.unpack(e) end
      end
    end
    local timeout = args[1]
    local fn = args[2]
    local deadline = self_.now + (tonumber(timeout) or math.huge)
    while true do
      local wait = deadline - self_.now
      if wait < 0 then return nil end
      local e = {self_:pullRaw(wait, nil)}
      if e[1] and fn and fn(table.unpack(e)) then return table.unpack(e) end
      if not e[1] then return nil end
    end
  end
  function event.pullMultiple(...)
    local args = {...}
    local timeout = nil
    if type(args[1]) == "number" then timeout = args[1]; table.remove(args, 1) end
    local patterns = args
    while true do
      local e = {self_:pullRaw(timeout, nil)}
      if not e[1] then return nil end
      for _, p in ipairs(patterns) do
        if tostring(e[1]):match(p) then return table.unpack(e) end
      end
    end
  end
  function event.listen(name, cb)
    self_.listeners[name] = self_.listeners[name] or {}
    table.insert(self_.listeners[name], cb)
    return #self_.listeners[name]
  end
  function event.ignore(name, cb)
    local list = self_.listeners[name] or {}
    for i, f in ipairs(list) do if f == cb then table.remove(list, i); return true end end
    return false
  end
  function event.timer(interval, cb, times)
    self_.timerSeq = self_.timerSeq + 1
    self_.timers[#self_.timers + 1] = {
      id = self_.timerSeq, at = self_.now + (tonumber(interval) or 0),
      interval = tonumber(interval) or 0, cb = cb, times = times or 1,
    }
    return self_.timerSeq
  end
  function event.cancel(id)
    for i, t in ipairs(self_.timers) do
      if t.id == id then table.remove(self_.timers, i); return true end
    end
    return false
  end
  function event.push(name, ...) table.insert(self_.events, {name, ...}); return true end
  function event.onError(msg) self_.errors[#self_.errors + 1] = tostring(msg) end
  return event
end

function Mock:computerProxy()
  local self_ = self
  local computer = {}
  function computer.address() return "mock-computer" end
  function computer.tmpAddress() return "tmpfs" end
  function computer.uptime() return self_.now end
  function computer.realTime() return 1760000000 + self_.now end
  function computer.freeMemory() return self_.free end
  function computer.totalMemory() return self_.ram end
  function computer.energy() return math.huge end
  function computer.maxEnergy() return math.huge end
  function computer.pushSignal(name, ...) table.insert(self_.events, {name, ...}); return true end
  function computer.pullSignal(timeout) return self_:pullRaw(timeout, nil) end
  function computer.beep() return true end
  function computer.shutdown() self_.shutdownRequested = true; return true end
  function computer.getBootAddress() return "boot" end
  function computer.setBootAddress() return true end
  function computer.users() return "tester" end
  function computer.addUser() return true end
  function computer.removeUser() return true end
  function computer.isRobot() return false end
  return computer
end

function Mock:osProxy()
  local self_ = self
  local os_ = {}
  function os_.sleep(sec)
    sec = tonumber(sec) or 0
    self_.now = self_.now + sec
    self_.dayStart = self_.dayStart or 0
    self_:fireTimers(self_.now)
    return true
  end
  function os_.time() return 21600 + self_.now end
  function os_.date(fmt, t)
    fmt = fmt or "%H:%M:%S"
    return os.date(fmt, 1760000000 + (tonumber(t) or self_.now))
  end
  function os_.clock() return self_.now end
  function os_.getenv(name) return _G.os.getenv(name) end
  function os_.setenv(name, value) return _G.os.setenv(name, value) end
  return os_
end

function Mock:termProxy()
  local self_ = self
  local term = {}
  local function gpu() return self_:gpuProxy() end
  function term.write(v, wrap) gpu().set(self_.cursor[1], self_.cursor[2], tostring(v)) end
  function term.read()
    local line = self_.input and table.remove(self_.input, 1)
    if line then gpu().set(self_.cursor[1], self_.cursor[2], line) end
    return line
  end
  function term.clear() gpu().fill(1, 1, self_.w, self_.h, " "); self_.cursor = {1, 1} end
  function term.clearLine() gpu().fill(1, self_.cursor[2], self_.w, 1, " ") end
  function term.setCursor(x, y) self_.cursor = {tonumber(x) or 1, tonumber(y) or 1} end
  function term.getCursor() return self_.cursor[1], self_.cursor[2] end
  function term.setCursorBlink(b) self_.blink = b end
  function term.getCursorBlink() return self_.blink end
  function term.getViewport() return self_.w, self_.h, 0, 0 end
  function term.getGlobalArea() return 1, 1, self_.w, self_.h end
  function term.bind() return true end
  function term.pull(...) return self_:pullRaw(...) end
  return term
end

function Mock:keyboardProxy()
  local self_ = self
  return {
    keys = KEY,
    isAltDown = function() return false end,
    isControlDown = function() return self_.ctrl end,
    isShiftDown = function() return false end,
    isKeyDown = function() return false end,
    isControl = function() return false end,
  }
end

function Mock:unicodeProxy()
  local function uchar(ch)
    local len = utf8.len(ch)
    return len or 1
  end
  return {
    char = utf8.char,
    len = function(s) return utf8.len(s) or #s end,
    sub = function(s, i, j)
      local len = utf8.len(s) or #s
      i = math.max(1, i or 1); j = math.min(len, j or len)
      if i > j then return "" end
      local si = utf8.offset(s, i)
      local sj = utf8.offset(s, j + 1)
      return s:sub(si, (sj or #s + 1) - 1)
    end,
    lower = string.lower, upper = string.upper, reverse = string.reverse,
    charWidth = function(s) local first = s:sub(1, 1); return (#first > 0) and 1 or 1 end,
    isWide = function() return false end,
    wlen = function(s) return #s end,
    wtrunc = function(s, n) return s:sub(1, n) end,
  }
end

-- ---------------------------------------------------------------------------
-- 组件表与运行
-- ---------------------------------------------------------------------------

function Mock:buildComponents()
  local self_ = self
  local entries = {}
  entries["gpu1"] = {type = "gpu", proxy = self:gpuProxy(), addr = "gpu1"}
  entries["screen1"] = {type = "screen", proxy = self:screenProxy(), addr = "screen1"}
  entries["kb1"] = {type = "keyboard", proxy = self:keyboardProxy(), addr = "kb1"}
  if self.opts.modem ~= false then
    entries["modem1"] = {type = "modem", proxy = self:modemProxy(), addr = "modem1"}
  end
  local component = {}
  function component.list(filter, exact)
    local t = {}
    for addr, e in pairs(entries) do
      if not filter or (exact and e.type == filter) or (not exact and e.type:find(filter, 1, true)) then
        t[addr] = e.type
      end
    end
    local key = nil
    return setmetatable(t, {__call = function()
      key = next(t, key)
      if key then return key, t[key] end
    end})
  end
  function component.proxy(address)
    local e = entries[address]
    if not e then return nil, "no such component" end
    return e.proxy
  end
  function component.getPrimary(typ)
    for _, e in pairs(entries) do if e.type == typ then return e.proxy end end
    error("no primary '" .. tostring(typ) .. "' available")
  end
  function component.isAvailable(typ)
    for _, e in pairs(entries) do if e.type == typ then return true end end
    return false
  end
  function component.type(address) return entries[address] and entries[address].type or nil, "no such component" end
  function component.slot() return -1 end
  function component.methods(address)
    local e = entries[address]; if not e then return nil end
    local methods = {}
    for k in pairs(e.proxy) do methods[k] = {direct = true} end
    return methods
  end
  function component.fields() return {} end
  function component.doc() return "function" end
  function component.invoke(address, method, ...)
    local e = entries[address]; if not e or not e.proxy[method] then return nil, "no such method" end
    return pcall(e.proxy[method], ...)
  end
  function component.get(address) return address, nil end
  return setmetatable(component, {
    __index = function(_, key) return component.getPrimary(key) end,
  })
end

function Mock:env()
  local self_ = self
  local components = self:buildComponents()
  local libs = {
    component = components,
    event = self:eventProxy(),
    computer = self:computerProxy(),
    os = self:osProxy(),
    term = self:termProxy(),
    filesystem = self:fsProxy(),
    shell = self:shellProxy(),
    keyboard = self:keyboardProxy(),
    unicode = self:unicodeProxy(),
    sides = {bottom = 0, top = 1, back = 2, front = 3, right = 4, left = 5,
             down = 0, up = 1, north = 2, south = 3, west = 4, east = 5,
             [0] = "bottom", [1] = "top", [2] = "back", [3] = "front", [4] = "right", [5] = "left"},
    colors = {white = 0, orange = 1, magenta = 2, lightblue = 3, yellow = 4, lime = 5,
              pink = 6, gray = 7, silver = 8, cyan = 9, purple = 10, blue = 11,
              brown = 12, green = 13, red = 14, black = 15},
    text = {
      trim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end,
      padRight = function(s, n) return s .. string.rep(" ", math.max(0, n - #s)) end,
      padLeft = function(s, n) return string.rep(" ", math.max(0, n - #s)) .. s end,
    },
  }
  local env = {}
  for k, v in pairs(_G) do env[k] = v end
  env._G = env
  env.require = function(name)
    local lib = libs[name]
    if lib then return lib end
    error("module not found in mock: " .. tostring(name))
  end
  env.loadfile = function(path, mode)
    return loadfile(path, "t", env)
  end
  env.dofile = function(path)
    local fn, err = env.loadfile(path)
    if not fn then error(err, 0) end
    return fn()
  end
  env.print = function(...)
    local parts = {}
    for i = 1, select("#", ...) do parts[#parts + 1] = tostring((select(i, ...))) end
    self_.output[#self_.output + 1] = table.concat(parts, "\t")
  end
  env.io = {
    stdout = {write = function(_, ...) env.print(...) ; return true end, flush = function() end},
    stderr = {write = function(_, ...) self_.errors[#self_.errors + 1] = table.concat({...}); return true end},
  }
  env.os = libs.os
  env.term = libs.term
  return env
end

function Mock:run(programPath, args)
  local env = self:env()
  local chunk, err = loadfile(programPath, "t", env)
  if not chunk then return false, "load error: " .. tostring(err) end
  local ok, runErr = xpcall(function()
    return chunk(table.unpack(args or {}))
  end, function(e) return tostring(e) .. "\n" .. debug.traceback() end)
  self:finish()
  return ok, runErr
end

-- 场景辅助
function Mock:push(e) self.events[#self.events + 1] = e end
function Mock:key(char, code, ctrl)
  self:push({"key_down", "kb1", char, code, "tester", _ctrl = ctrl or false})
end
function Mock:touch(x, y, button) self:push({"touch", "screen1", x, y, button or 1, "tester"}) end
function Mock:scroll(x, y, delta) self:push({"scroll", "screen1", x, y, delta or 1, "tester"}) end
function Mock:modem(port, ...) self:push({"modem_message", "modem1", "remote1", port, 0, ...}) end
function Mock:interrupt() self:push({"interrupted"}) end
function Mock:setInput(lines) self.input = lines end

return Mock
