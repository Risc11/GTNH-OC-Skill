-- lib/util.lua — 日志/格式化小工具（无 GPU 依赖，便于分离测试）
local fs = require("filesystem")

local util = {}

local LOG = "/home/{{NAME}}.log"
local LOG_MAX = 64 * 1024
local LOG_CHECK_EVERY = 20   -- 每 N 次写才检查一次大小，省 fs.size 开销
local logWrites = 0

function util.log(msg)
  local h = fs.open(LOG, "a")
  if not h then return end
  h:write(os.date("%H:%M:%S") .. " " .. tostring(msg) .. "\n")
  h:close()
  logWrites = logWrites + 1
  if logWrites % LOG_CHECK_EVERY == 0 and (fs.size(LOG) or 0) > LOG_MAX then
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
