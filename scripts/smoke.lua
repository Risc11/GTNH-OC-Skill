-- smoke.lua — 在桌面 Lua 5.3 上跑 mock 烟测
-- 用法：lua53 scripts/smoke.lua tests/menu.lua
-- 测试文件返回 function(Mock, skillDir) ... end

local scriptPath = arg and arg[0] or "scripts/smoke.lua"
local scriptDir = scriptPath:match("^(.*[\\/])") or ""
package.path = scriptDir .. "?.lua;" .. package.path

local Mock = require("mock_oc")
local testPath = arg and arg[1]
if not testPath then
  io.stderr:write("usage: lua53 scripts/smoke.lua tests/<case>.lua\n")
  os.exit(2)
end

-- 技能根目录：scripts/ 的上一级
local skillDir = scriptDir:gsub("scripts[\\/]$", "")
if skillDir == "" then skillDir = "./" end

local chunk, loadErr = loadfile(testPath)
if not chunk then
  io.stderr:write("cannot load test: " .. tostring(loadErr) .. "\n")
  os.exit(2)
end

local ok, result = xpcall(function() return chunk()(Mock, skillDir) end, function(e)
  return tostring(e) .. "\n" .. debug.traceback()
end)

if not ok then
  io.stderr:write("SMOKE FAIL " .. testPath .. "\n" .. tostring(result) .. "\n")
  os.exit(1)
end

print("SMOKE OK   " .. testPath .. (type(result) == "string" and ("  (" .. result .. ")") or ""))
