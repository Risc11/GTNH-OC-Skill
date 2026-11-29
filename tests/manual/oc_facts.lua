-- oc_facts.lua - manual in-game checks for facts documented in references/.
--
-- Run in an OpenOS shell:
--   oc_facts
--
-- It only reads the environment and writes temporary files under /tmp; every
-- temporary file is removed before exit. Expected last line:
--   RESULT: N passed, 0 failed
--
-- This file is for maintainers and is not included in release packages.

local fs = require("filesystem")
local shell = require("shell")
local computer = require("computer")

local OUT = "/tmp/ocfact_out.txt"
local RET = "/tmp/ocfact_ret.lua"
local NOGLOBAL = "/tmp/ocfact_noglobal.lua"

local pass, fail = 0, 0
local function check(name, ok, detail)
  if ok then
    pass = pass + 1
    print("PASS " .. name)
  else
    fail = fail + 1
    print("FAIL " .. name .. (detail and (" -> " .. tostring(detail)) or ""))
  end
end

local function capture(cmd)
  fs.remove(OUT)
  local ok = shell.execute(cmd .. " > " .. OUT .. " 2>&1")
  local size = fs.size(OUT) or 0
  local f = io.open(OUT, "rb")
  local text = f and f:read(2000) or ""
  if f then f:close() end
  fs.remove(OUT)
  return ok, size, text
end

local function runReturn(body)
  local f = io.open(RET, "w")
  f:write(body)
  f:close()
  local result = shell.execute(RET)
  fs.remove(RET)
  return result
end

print("== computer ==")
check("global_computer_is_nil", rawget(_G, "computer") == nil, tostring(rawget(_G, "computer")))
check("require_computer_is_table", type(computer) == "table", type(computer))
check("computer_address_is_function", type(computer.address) == "function", type(computer.address))
check("computer_uptime_is_function", type(computer.uptime) == "function", type(computer.uptime))
check("computer_shutdown_is_function", type(computer.shutdown) == "function", type(computer.shutdown))

local f = io.open(NOGLOBAL, "w")
f:write("return pcall(function() return computer.address() end)")
f:close()
local chunk = loadfile(NOGLOBAL)
local loaded, called, callErr = pcall(chunk)
fs.remove(NOGLOBAL)
check("computer_direct_call_fails", loaded and called == false and type(callErr) == "string", callErr)

print("== shell.execute ==")
check("return_nil_is_true", runReturn("return nil, 'x'") == true)
check("return_false_is_false", runReturn("return false") == false)
check("return_true_is_true", runReturn("return true") == true)
check("return_7_is_false", runReturn("return 7") == false)

local exitOk, size, text = capture("ls /definitely-missing")
check("capture_output_works", exitOk == false and size > 0 and #text > 0, "exit=" .. tostring(exitOk) .. " size=" .. tostring(size))

local eOk, eSize, eText = capture('lua -e "print(1)"')
local low = eText:lower()
check("lua_has_no_e", eOk == false and (low:find("file not found", 1, true) or low:find("could not open", 1, true)), eText)

print("== filesystem ==")
check("fs_size_missing_is_zero", fs.size("/definitely-missing") == 0, fs.size("/definitely-missing"))

fs.remove("/tmp/ocfact_a")
fs.remove("/tmp/ocfact_b")
local fa = io.open("/tmp/ocfact_a", "wb"); fa:write("AAA"); fa:close()
local fb = io.open("/tmp/ocfact_b", "wb"); fb:write("BBBBB"); fb:close()
local renamed = fs.rename("/tmp/ocfact_a", "/tmp/ocfact_b")
check("fs_rename_overwrites", renamed == true and fs.size("/tmp/ocfact_b") == 3 and not fs.exists("/tmp/ocfact_a"), tostring(renamed))
fs.remove("/tmp/ocfact_b")

fs.remove("/tmp/ocfact_dir")
fs.makeDirectory("/tmp/ocfact_dir")
local fc = io.open("/tmp/ocfact_dir/child.txt", "wb"); fc:write("x"); fc:close()
local removed = fs.remove("/tmp/ocfact_dir")
check("fs_remove_dir_recursive", removed == true and not fs.exists("/tmp/ocfact_dir"), tostring(removed))

print("== PATH ==")
local path = os.getenv("PATH") or ""
check("path_has_home_bin", path:find("/home/bin", 1, true) ~= nil, path)

print(string.format("RESULT: %d passed, %d failed", pass, fail))
if fail > 0 then return 1 end
return 0
