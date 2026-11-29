-- lib/util.lua — 日志/格式化小工具（无 GPU 依赖，方便烟测）
local fs = require("filesystem")

local util = {}

local LOG = "/home/{{NAME}}.log"
local LOG_MAX = 64 * 1024

function util.log(msg)
  local h = fs.open(LOG, "a")
  if not h then return end
  h:write(os.date("%H:%M:%S") .. " " .. tostring(msg) .. "\n")
  h:close()
  if (fs.size(LOG) or 0) > LOG_MAX then
    fs.remove(LOG .. ".1")
    fs.rename(LOG, LOG .. ".1")
  end
end

function util.clamp(v, lo, hi)
  if v < lo then return lo end
  if v > hi then return hi end
  return v
end

function util.pad(s, n)
  s = tostring(s)
  if #s >= n then return s:sub(1, n) end
  return s .. string.rep(" ", n - #s)
end

return util
