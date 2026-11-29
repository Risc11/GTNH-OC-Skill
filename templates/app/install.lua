-- install.lua — 把 {{NAME}} 安装到 OpenOS 的 /usr/bin
-- 用法：在项目目录执行 `install.lua`（或 `install.lua 自定义名`）
-- 多文件程序装到 /usr/bin/<name>/，并额外写启动器 /usr/bin/<name>.lua，
-- 否则 shell.resolve 只会找到目录、输入 name 无法运行。
local fs = require("filesystem")
local shell = require("shell")

local args = {...}
local name = args[1] or "{{NAME}}"
local src = shell.getWorkingDirectory()
local dst = "/usr/bin/" .. name

local files = {
  "init.lua",
  "config.lua",
  "lib/util.lua",
}

fs.makeDirectory(dst)
fs.makeDirectory(dst .. "/lib")

for _, rel in ipairs(files) do
  local from = fs.concat(src, rel)
  local to = fs.concat(dst, rel)
  local ok, err = fs.copy(from, to)
  if not ok then
    print("安装失败: " .. tostring(rel) .. " (" .. tostring(err) .. ")")
    return
  end
end

-- 启动器：必须是文件，shell 才能按名字找到
local launcher = "/usr/bin/" .. name .. ".lua"
local h, why = fs.open(launcher, "w")
if not h then
  print("启动器创建失败: " .. tostring(why))
  return
end
h:write('dofile("' .. dst .. '/init.lua")\n')
h:close()

print("已安装到 " .. dst)
print("启动器: " .. launcher)
print("运行: " .. name)
print("自启: 在 /home/.shrc 末尾追加一行 " .. name)
print("      注意 OpenOS shell 不支持 & 后台符号；常驻服务建议放 /etc/rc.d/")
