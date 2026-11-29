-- ocagent.lua - 远端控制：PC 命令桥的 OC 端长轮询 agent（可选参考实现）
-- 一种可行写法，不是规定结构；协议、限长与安全见 references/remote-control.md。
-- 装到 /home/bin/ocagent.lua，然后 `ocagent http://<PC_IP>:8010 [token]`。
--
-- It polls a small command bridge running on the real PC, executes the command
-- it receives, and posts the result back. Commands are plain text, so the agent
-- itself can be installed with the normal OC DLink chain (manifest-sync.lua).
--
-- Usage (OpenOS shell):
--   ocagent http://<PC_IP>:8010 [token]     first run; saves URL and token
--   ocagent                                reuse /home/.ocagent/base
--
-- Command kinds (kind is the 2nd line of a queued command):
--   exec    <shell command>        run via OpenOS sh; stdout+stderr captured
--   lua     <lua code>             write code to /tmp and run `lua <file>`
--   read    <path>                 read a text file (max 8 KB)
--   write   <path>\n<content>      write a text file
--   list    <path>                 list a directory (default /home)
--   dl      <path>                 sync one path with dlink (manifest-sync.lua)
--   get     <url> [dest]           download any allowed URL with wget
--   status | ping | stop | reboot | shutdown
--
-- The agent prints almost nothing: screen writes are expensive. Errors go to
-- stderr, and only when the message changes. Ctrl+C stops the agent.

local component = require("component")
local computer = require("computer")
local fs = require("filesystem")
local shell = require("shell")

local STATE_DIR = "/home/.ocagent"
local BASE_FILE = STATE_DIR .. "/base"
local TOKEN_FILE = STATE_DIR .. "/token"
local CMD_FILE = "/tmp/ocagent-cmd.txt"
local OUT_FILE = "/tmp/ocagent-out.txt"
local SCRIPT_FILE = "/tmp/ocagent-code.lua"
local POLL_WAIT = 15
local MAX_OUT = 8000

local args = {...}
local base = args[1]
local token = args[2]

local function trim(s)
  return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function ensureDir(path)
  if fs.exists(path) then return fs.isDirectory(path) end
  local parent = path:match("^(.*)/[^/]+$")
  if parent and parent ~= "" and parent ~= "/" then
    if not ensureDir(parent) then return false end
  end
  local ok = fs.makeDirectory(path)
  return ok or fs.isDirectory(path)
end

local function readFile(path, max)
  local f = io.open(path, "rb")
  if not f then return nil end
  local data = f:read(max or MAX_OUT)
  f:close()
  return data
end

local function writeFile(path, data)
  local dir = path:match("^(.*)/[^/]+$")
  if dir and dir ~= "" and not ensureDir(dir) then
    return false, "cannot create directory " .. dir
  end
  local f = io.open(path, "wb")
  if not f then return false, "cannot open " .. path end
  local ok, reason = f:write(data)
  f:close()
  if not ok then return false, tostring(reason) end
  return true
end

-- ------------------------------------------------------------------ settings
if not base then base = readFile(BASE_FILE, 512) end
if base then base = trim(base) end
if token == nil then token = readFile(TOKEN_FILE, 256) end
if token then token = trim(token) end
if token == "" then token = nil end

if not base or base == "" then
  io.write("Usage: ocagent http://<PC_IP>:8010 [token]\n")
  return 1
end
base = base:gsub("/+$", "")
if not base:match("^https?://") then
  io.stderr:write("ocagent: base URL must start with http://\n")
  return 1
end
if not component.isAvailable("internet") then
  io.stderr:write("ocagent: no Internet Card found\n")
  return 1
end
if not ensureDir(STATE_DIR) then
  io.stderr:write("ocagent: cannot create " .. STATE_DIR .. "\n")
  return 1
end
writeFile(BASE_FILE, base .. "\n")
if token then writeFile(TOKEN_FILE, token .. "\n") end

local function api(path, extra)
  local parts = {}
  if token then parts[#parts + 1] = "token=" .. token end
  if extra and extra ~= "" then parts[#parts + 1] = extra end
  if #parts == 0 then return base .. path end
  return base .. path .. "?" .. table.concat(parts, "&")
end

-- -------------------------------------------------------------------- HTTP
local internet = require("internet")

-- wget as a function: shell.execute would turn "return nil, reason" into exit
-- code 0. This gives the real failure reason.
local function wget(url, dest)
  local wgetPath = shell.resolve("wget", "lua")
  if not wgetPath then return nil, "wget program not found" end
  local chunk = loadfile(wgetPath)
  if not chunk then return nil, "cannot load wget" end
  return chunk("-f", "-Q", url, dest)
end

local function httpPost(path, body)
  local ok, handle = pcall(internet.request, api(path), body)
  if not ok then return false, tostring(handle) end
  local ok2, reason = pcall(function()
    for _ in handle do end
  end)
  if not ok2 then return false, tostring(reason) end
  return true
end

local function poll()
  fs.remove(CMD_FILE)
  local ok, reason = wget(api("/cmd", "wait=" .. POLL_WAIT), CMD_FILE)
  if not ok then
    fs.remove(CMD_FILE)
    return nil, tostring(reason or "poll failed")
  end
  if not fs.exists(CMD_FILE) or fs.size(CMD_FILE) == 0 then
    fs.remove(CMD_FILE)
    return nil, nil
  end
  if fs.size(CMD_FILE) > 8192 then
    fs.remove(CMD_FILE)
    return nil, "command too large (max 8192 bytes)"
  end
  local data = readFile(CMD_FILE, 8192) or ""
  fs.remove(CMD_FILE)
  local id, rest = data:match("^([^\r\n]+)\r?\n(.*)$")
  if not id then return nil, "bad command header" end
  local kind, payload = rest:match("^([^\r\n]+)\r?\n?(.*)$")
  if not kind then
    kind = rest
    payload = ""
  end
  return { id = trim(id), kind = trim(kind), payload = payload or "" }
end

-- ---------------------------------------------------------------- commands
local function runShell(command)
  command = trim(command or "")
  if command == "" then return false, "empty command" end
  local oneLine = command:gsub("\r?\n", " ; ")
  fs.remove(OUT_FILE)
  local ok, err = pcall(shell.execute, oneLine .. " > " .. OUT_FILE .. " 2>&1")
  local text = ""
  if fs.exists(OUT_FILE) then
    local size = fs.size(OUT_FILE) or 0
    text = readFile(OUT_FILE, MAX_OUT) or ""
    fs.remove(OUT_FILE)
    if size > MAX_OUT then text = text .. "\n[truncated, output " .. tostring(size) .. " bytes]" end
  end
  if not ok then return false, "shell error: " .. tostring(err) .. "\n" .. text end
  return true, text  -- shell.execute only tells us exit code 0 vs non-zero
end

local function runLua(code)
  code = code or ""
  if trim(code) == "" then return false, "empty lua code" end
  local ok, err = writeFile(SCRIPT_FILE, code)
  if not ok then return false, tostring(err) end
  local res, out = runShell("lua " .. SCRIPT_FILE)
  fs.remove(SCRIPT_FILE)
  return res, out
end

local function cmdRead(path)
  path = trim(path or "")
  if path == "" then return false, "read: missing path" end
  if not fs.exists(path) then return false, "not found: " .. path end
  if fs.isDirectory(path) then return false, "is a directory: " .. path end
  local size = fs.size(path) or 0
  local data = readFile(path, MAX_OUT) or ""
  if size > MAX_OUT then data = data .. "\n[truncated, " .. tostring(size) .. " bytes]" end
  return true, data
end

local function cmdWrite(payload)
  local path, content = (payload or ""):match("^([^\r\n]+)\r?\n(.*)$")
  if not path then return false, "write: first line must be the target path" end
  local ok, err = writeFile(trim(path), content)
  if not ok then return false, tostring(err) end
  return true, "written " .. trim(path) .. " (" .. tostring(#content) .. " bytes)"
end

local function cmdList(payload)
  local path = trim(payload or "")
  if path == "" then path = "/home" end
  if not fs.exists(path) then return false, "not found: " .. path end
  if not fs.isDirectory(path) then return false, "not a directory: " .. path end
  local lines = {}
  for name in fs.list(path) do
    local clean = name:gsub("/$", "")
    local full = fs.concat(path, clean)
    local isDir = fs.isDirectory(full)
    local line
    if isDir then
      line = string.format("dir           %s", clean)
    else
      line = string.format("file %8d %s", fs.size(full) or 0, clean)
    end
    lines[#lines + 1] = line
    if #lines >= 200 then
      lines[#lines + 1] = "[truncated]"
      break
    end
  end
  return true, table.concat(lines, "\n")
end

local function cmdDl(payload)
  payload = trim(payload or "")
  if payload == "" then return false, "dl: missing path (e.g. home/bin/foo.lua)" end
  return runShell("dlink " .. payload)
end

-- Download any allowed URL directly (subject to OpenComputers filteringRules).
local function cmdGet(payload)
  local url, dest = (payload or ""):match("^(%S+)%s*(%S*)$")
  if not url then return false, "get: missing URL" end
  if not url:match("^https?://") then return false, "get: URL must start with http:// or https://" end
  if dest == nil or dest == "" then
    dest = "/" .. (url:match("/([^/]+)$") or "download.lua")
  elseif dest:sub(1, 1) ~= "/" then
    dest = "/" .. dest
  end
  local dir = dest:match("^(.*)/[^/]+$")
  if dir and dir ~= "" and not ensureDir(dir) then
    return false, "get: cannot create directory " .. dir
  end
  if fs.isDirectory(dest) then return false, "get: destination is a directory: " .. dest end
  local part = dest .. ".part"
  fs.remove(part)
  local ok, reason = wget(url, part)
  if not ok then
    fs.remove(part)
    return false, tostring(reason or "download failed")
  end
  if not fs.exists(part) or (fs.size(part) or 0) == 0 then
    fs.remove(part)
    return false, "get: empty response"
  end
  local size = fs.size(part) or 0
  local renamed = fs.rename(part, dest)
  if not renamed and fs.exists(dest) then
    fs.remove(dest)
    renamed = fs.rename(part, dest)
  end
  if not renamed then
    fs.remove(part)
    return false, "get: rename failed -> " .. dest
  end
  return true, string.format("saved %s (%d bytes)", dest, size)
end

local function cmdStatus()
  local lines = {
    "agent=ocagent",
    "computer=" .. tostring(computer.address()),
    "uptime=" .. string.format("%.0f", computer.uptime()) .. "s",
    "base=" .. base,
    "token=" .. (token and "set" or "none"),
    "internet=" .. (component.isAvailable("internet") and "yes" or "no"),
  }
  local disk = fs.get("/home")
  if disk then
    local okUsed, used = pcall(function() return disk.spaceUsed() end)
    local okTotal, total = pcall(function() return disk.spaceTotal() end)
    if okUsed and okTotal and used and total then
      lines[#lines + 1] = string.format("home=%d/%d bytes", used, total)
    end
  end
  return true, table.concat(lines, "\n")
end

local function dispatch(cmd)
  local kind = cmd.kind
  local payload = cmd.payload or ""
  if kind == "exec" then return runShell(payload) end
  if kind == "lua" then return runLua(payload) end
  if kind == "read" then return cmdRead(payload) end
  if kind == "write" then return cmdWrite(payload) end
  if kind == "list" then return cmdList(payload) end
  if kind == "dl" then return cmdDl(payload) end
  if kind == "get" then return cmdGet(payload) end
  if kind == "status" then return cmdStatus() end
  if kind == "ping" then return true, "pong" end
  if kind == "stop" then return true, "stopping" end
  if kind == "reboot" then return true, "rebooting" end
  if kind == "shutdown" then return true, "shutting down" end
  return false, "unknown kind: " .. tostring(kind)
end

-- -------------------------------------------------------------------- loop
io.write("ocagent: " .. base .. "\n")
local lastPollError
local emptyPolls = 0

while true do
  local cmd, err = poll()
  if err then
    local low = tostring(err):lower()
    if low:find("interrupt", 1, true) or low:find("terminated", 1, true) then
      break
    end
    if err ~= lastPollError then
      io.stderr:write("ocagent poll: " .. tostring(err) .. "\n")
      lastPollError = err
    end
    os.sleep(2)
  elseif cmd then
    lastPollError = nil
    emptyPolls = 0
    local ok, output = dispatch(cmd)
    local postOk, postErr = httpPost("/result", cmd.id .. "\n" .. (ok and "ok" or "err") .. "\n" .. (output or ""))
    if not postOk then
      io.stderr:write("ocagent result: " .. tostring(postErr) .. "\n")
    end
    if cmd.kind == "stop" then break end
    if cmd.kind == "reboot" then
      os.sleep(1)
      computer.shutdown(true)
      break
    end
    if cmd.kind == "shutdown" then
      os.sleep(1)
      computer.shutdown()
      break
    end
  else
    emptyPolls = emptyPolls + 1
    if emptyPolls % 4 == 0 then
      pcall(httpPost, "/alive", "ocagent|" .. string.format("%.0f", computer.uptime()))
    end
    os.sleep(0.2)
  end
end

io.write("ocagent: stopped\n")
return 0
