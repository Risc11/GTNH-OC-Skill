-- netcheck.lua - 诊断 OC 电脑到局域网静态 HTTP 服务的连通性
-- 示例：从局域网静态 HTTP 服务同步文件
--   wget -f -q http://<PC_IP>:8000/install.lua /tmp/install.lua
--   /tmp/install.lua http://<PC_IP>:8000
--   dlink | dlink --force | dlink --list | netcheck
--
-- Usage:
--   netcheck
--   netcheck http://<PC_IP>:<port>
--
-- Prints Internet Card / HTTP / TCP status, the saved server URL, then tries
-- to download the tiny /ping.txt file with the built-in wget. Common failure
-- reasons are translated into a one-line hint.

local component = require("component")
local fs = require("filesystem")
local shell = require("shell")

local BASE_FILE = "/home/.dlink/base"
local PING_FILE = "/tmp/dlink-ping.txt"

local args = {...}
local base = args[1]
if base then
  base = base:gsub("/+$", "")
  if not base:match("^https?://") then
    io.stderr:write("Usage: netcheck [http://<PC_IP>:<port>]\n")
    return 1
  end
elseif fs.exists(BASE_FILE) then
  local f = io.open(BASE_FILE, "r")
  if f then
    base = f:read("*l")
    f:close()
  end
  if base then
    base = base:gsub("^%s+", ""):gsub("%s+$", "")
    if base == "" then base = nil end
  end
end

io.write("== dlink netcheck ==\n")

local hasCard = component.isAvailable("internet")
io.write("Internet Card   : " .. (hasCard and "yes" or "NO") .. "\n")

if hasCard then
  local ok1, http = pcall(function() return component.internet.isHttpEnabled() end)
  local ok2, tcp = pcall(function() return component.internet.isTcpEnabled() end)
  io.write("HTTP requests   : " .. (ok1 and tostring(http) or "unknown") .. "\n")
  io.write("TCP connections : " .. (ok2 and tostring(tcp) or "unknown") .. "\n")
end

io.write("Server URL      : " .. (base or "(none, run the install command first)") .. "\n")

local okDisk, disk = pcall(fs.get, "/home")
if okDisk and disk then
  local okUsed, used = pcall(function() return disk.spaceUsed() end)
  local okTotal, total = pcall(function() return disk.spaceTotal() end)
  if okUsed and okTotal and used and total then
    io.write(string.format("Disk /home      : %d KB free of %d KB\n",
      math.floor((total - used) / 1024), math.floor(total / 1024)))
  end
end

if not base then
  io.write("Probe           : skipped (no server URL)\n")
  return 1
end
if not hasCard then
  io.write("Probe           : skipped (no Internet Card)\n")
  return 1
end

fs.remove(PING_FILE)

-- Use OpenOS wget as a function so the exact error reason is available.
local function wget(url, dest)
  local wgetPath = shell.resolve("wget", "lua")
  if not wgetPath then return nil, "wget program not found" end
  local chunk = loadfile(wgetPath)
  if not chunk then return nil, "cannot load wget" end
  return chunk("-f", "-Q", url, dest)
end

local ok, reason = wget(base .. "/ping.txt", PING_FILE)

if ok and fs.exists(PING_FILE) and (fs.size(PING_FILE) or 0) > 0 then
  local f = io.open(PING_FILE, "r")
  local body = f and f:read("*a") or ""
  if f then f:close() end
  fs.remove(PING_FILE)
  body = body:gsub("%s+$", "")
  io.write("Probe           : OK (" .. body .. ")\n")
  io.write("Result          : link works. Use 'dlink' to sync files.\n")
  return 0
end

fs.remove(PING_FILE)
local msg = tostring(reason or "unknown error")
io.write("Probe           : FAILED\n")
io.write("Reason          : " .. msg .. "\n")

local low = msg:lower()
if low:find("address is not allowed", 1, true) then
  io.write("Hint            : game config blocks this address.\n")
  io.write("                  Add an allow rule before the first deny in internet.filteringRules,\n")
  io.write("                  then fully restart Minecraft (see references/transfer.md).\n")
elseif low:find("no primary internet card", 1, true) or low:find("requires an internet card", 1, true) then
  io.write("Hint            : install an Internet Card in this computer, then reboot.\n")
elseif low:find("http requests are unavailable", 1, true) then
  io.write("Hint            : internet.enableHttp is false in OpenComputers.cfg.\n")
elseif low:find("tcp connections are unavailable", 1, true) then
  io.write("Hint            : internet.enableTcp is false in OpenComputers.cfg.\n")
elseif low:find("internet access is unavailable", 1, true) then
  io.write("Hint            : internet access is disabled, or internet.filteringRules has an\n")
  io.write("                  invalid rule (bad IP/range) which disables ALL OC networking.\n")
  io.write("                  Check OpenComputers.cfg, then fully restart Minecraft.\n")
elseif low:find("refused", 1, true) or low:find("reset", 1, true) or
       low:find("timed out", 1, true) or low:find("unknown host", 1, true) or
       low:find("no route", 1, true) then
  io.write("Hint            : server not running, or wrong PC IP/port.\n")
  io.write("                  Start the static HTTP server on the PC and use its URL.\n")
end

return 1
