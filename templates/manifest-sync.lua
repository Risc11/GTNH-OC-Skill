-- manifest-sync.lua - 同步局域网静态 HTTP 服务上的多个文件（参考实现，装成 dlink 使用）
-- 示例：从局域网静态 HTTP 服务同步文件
--   wget -f -q http://<PC_IP>:8000/install.lua /tmp/install.lua
--   /tmp/install.lua http://<PC_IP>:8000
--   dlink | dlink --force | dlink --list | netcheck
--
-- Usage:
--   dlink                      sync everything (uses the saved server URL)
--   dlink http://IP:8000       set/save the server URL, then sync everything
--   dlink home/foo.lua         sync only paths matching this prefix
--   dlink --force              re-download everything even if sizes match
--   dlink --list               list the server manifest
--
-- Files are installed to "/" <> path, e.g. home/foo.lua -> /home/foo.lua.
-- Files that already exist with the expected size are skipped (unless --force).
-- Downloads go to "<dest>.part" first and are renamed only after the size check.

local fs = require("filesystem")
local shell = require("shell")

local BASE_FILE = "/home/.dlink/base"
local MANIFEST_FILE = "/tmp/dlink-manifest.txt"
local MAX_ENTRIES = 200
local ALLOWED_TOP = { home = true, usr = true, etc = true, lib = true, bin = true }

local base

local function trim(s)
  return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function readBase()
  if not fs.exists(BASE_FILE) then return nil end
  local f = io.open(BASE_FILE, "r")
  if not f then return nil end
  local line = f:read("*l")
  f:close()
  if not line then return nil end
  line = trim(line)
  if line == "" then return nil end
  return line
end

local function saveBase(url)
  local dir = "/home/.dlink"
  if not fs.exists(dir) then
    local ok = fs.makeDirectory(dir)
    if not ok and not fs.isDirectory(dir) then return false end
  end
  local f = io.open(BASE_FILE, "w")
  if not f then return false end
  f:write(url .. "\n")
  f:close()
  return true
end

local function mkdirp(dir)
  if fs.exists(dir) then return fs.isDirectory(dir) end
  local parent = dir:match("^(.*)/[^/]+$")
  if parent and parent ~= "" and parent ~= "/" then
    if not mkdirp(parent) then return false end
  end
  local ok = fs.makeDirectory(dir)
  return ok or fs.isDirectory(dir)
end

local function safeRel(rel)
  if not rel or rel == "" then return false end
  if rel:sub(1, 1) == "/" or rel:find("%.%.") then return false end
  local top = rel:match("^([^/]+)/")
  return top ~= nil and ALLOWED_TOP[top] == true
end

-- Use OpenOS wget as a function so we get the real error reason (address is
-- not allowed, connection refused, ...) instead of just an exit code.
local function wget(url, dest)
  local wgetPath = shell.resolve("wget", "lua")
  if not wgetPath then return nil, "wget program not found" end
  local chunk = loadfile(wgetPath)
  if not chunk then return nil, "cannot load wget" end
  return chunk("-f", "-Q", url, dest)
end

-- Percent-encode the URL path (leave "/" and safe characters alone), so file
-- names with spaces, '#', '%' etc. survive the HTTP request line.
local function urlEncodePath(rel)
  return (rel:gsub("([^%w%-%._~/])", function(c)
    return string.format("%%%02X", string.byte(c))
  end))
end

-- Replace dest with part. Do NOT remove dest first: OpenOS filesystems replace
-- an existing target on rename, and removing a directory would recurse.
local function renameInto(part, dest)
  if fs.isDirectory(dest) then
    return false, "destination is a directory: " .. dest
  end
  local renamed = fs.rename(part, dest)
  if renamed then return true end
  -- Fallback for a filesystem that refuses to overwrite: only now touch dest.
  if fs.exists(dest) then
    fs.remove(dest)
    renamed = fs.rename(part, dest)
  end
  if renamed then return true end
  return false, "rename failed: " .. part .. " -> " .. dest
end

local function downloadOnce(rel, dest, expected)
  local part = dest .. ".part"
  fs.remove(part)
  local ok, reason = wget(base .. "/" .. urlEncodePath(rel), part)
  if not ok then
    fs.remove(part)
    return false, false, tostring(reason or "wget failed")
  end
  if not fs.exists(part) then
    fs.remove(part)
    return false, true, "no file was written"
  end
  local got = fs.size(part)
  if expected and got ~= expected then
    fs.remove(part)
    return false, true, string.format("size %d, expected %d", got, expected)
  end
  local renamed, why = renameInto(part, dest)
  if not renamed then
    fs.remove(part)
    return false, false, why
  end
  return true
end

local function downloadFile(rel, expected)
  local dest = "/" .. rel
  local dir = dest:match("^(.*)/[^/]+$")
  if dir and not mkdirp(dir) then
    return false, "cannot create directory " .. dir
  end
  -- One retry, but only for transient/truncated downloads. Network and config
  -- errors are reported immediately (retrying would just waste time/energy).
  local ok, retryable, why = downloadOnce(rel, dest, expected)
  if ok then return true end
  if retryable then
    local ok2, _, why2 = downloadOnce(rel, dest, expected)
    if ok2 then return true end
    return false, why2 or why
  end
  return false, why
end

local function fetchManifest()
  fs.remove(MANIFEST_FILE)
  local ok, reason = wget(base .. "/manifest.txt", MANIFEST_FILE)
  if not ok then
    fs.remove(MANIFEST_FILE)
    return nil, tostring(reason or "wget failed")
  end
  local f = io.open(MANIFEST_FILE, "r")
  if not f then
    fs.remove(MANIFEST_FILE)
    return nil, "cannot read the downloaded manifest"
  end
  local entries = {}
  for line in f:lines() do
    line = trim(line)
    local rel, size = line:match("^([^|]+)%|(%d+)$")
    if rel and safeRel(rel) then
      entries[#entries + 1] = { path = rel, size = tonumber(size) }
      if #entries >= MAX_ENTRIES then break end
    end
  end
  f:close()
  fs.remove(MANIFEST_FILE)
  if #entries == 0 then
    return nil, "manifest is empty or invalid (server running? files under payload/home?)"
  end
  return entries
end

-- Parse arguments after the helpers, so the file reads top-down.
local args = {...}
local filters = {}
local listOnly = false
local force = false
for i = 1, #args do
  local a = args[i]
  if a == "--list" or a == "-l" then
    listOnly = true
  elseif a == "--force" or a == "-f" then
    force = true
  elseif a:match("^https?://") then
    base = a
  else
    filters[#filters + 1] = a
  end
end

if base then
  base = base:gsub("/+$", "")
  saveBase(base)
else
  base = readBase()
end

if not base then
  io.write("No server URL saved yet.\n")
  io.write("Usage: dlink http://<PC_IP>:<port>   (first run, saves the URL)\n")
  io.write("       dlink                            (sync all)\n")
  io.write("       dlink home/foo.lua               (sync paths with this prefix)\n")
  io.write("       dlink --force                    (re-download everything)\n")
  io.write("       dlink --list                     (show the server manifest)\n")
  return 1
end

local entries, err = fetchManifest()
if not entries then
  io.stderr:write("Cannot fetch manifest: " .. tostring(err) .. "\n")
  io.stderr:write("Server URL: " .. base .. "\n")
  return 1
end

if listOnly then
  io.write("Server: " .. base .. "\n")
  for i = 1, #entries do
    io.write(string.format("%8d  %s\n", entries[i].size, entries[i].path))
  end
  io.write(string.format("%d file(s)\n", #entries))
  return 0
end

local function matches(rel)
  if #filters == 0 then return true end
  for i = 1, #filters do
    local f = filters[i]:gsub("^%./", ""):gsub("^/", "")
    if rel == f or rel:sub(1, #f + 1) == f .. "/" then return true end
  end
  return false
end

local installed, skipped, failed, totalBytes = 0, 0, 0, 0
local errors = {}

io.write("Server: " .. base .. "\n")
for i = 1, #entries do
  local e = entries[i]
  if matches(e.path) then
    local dest = "/" .. e.path
    local current = nil
    if fs.exists(dest) then current = fs.size(dest) end
    if not force and current == e.size then
      skipped = skipped + 1
    else
      local ok, why = downloadFile(e.path, e.size)
      if ok then
        installed = installed + 1
        totalBytes = totalBytes + e.size
        io.write("  + " .. e.path .. "\n")
      else
        failed = failed + 1
        if #errors < 10 then errors[#errors + 1] = e.path .. ": " .. why end
        io.write("  ! " .. e.path .. " (" .. why .. ")\n")
      end
    end
  end
end

io.write(string.format("Done: %d updated, %d up-to-date, %d failed, %d bytes.\n", installed, skipped, failed, totalBytes))
if #errors > 0 then
  io.stderr:write("Failures:\n")
  for i = 1, #errors do io.stderr:write("  " .. errors[i] .. "\n") end
  return 1
end
return 0
