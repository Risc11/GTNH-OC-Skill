# OpenOS 文件系统、文件编辑与系统集成

## 1. 目录与 PATH

| 路径 | 用途 |
|---|---|
| `/` | 根文件系统（启动盘） |
| `/bin` | 系统命令（OpenOS 自带） |
| `/usr/bin` | 用户程序（**自己的程序放这里**） |
| `/home/bin` | 用户私有命令（PATH 中） |
| `/lib` | 系统库 |
| `/etc` | 配置（`/etc/rc.d`、`/etc/rc.cfg`、`/etc/filesystem.cfg`） |
| `/home` | 用户目录（`.shrc` 在这里） |
| `/mnt/<短地址>` | 其他磁盘挂载点，目录名以 `/` 结尾 |
| `/tmp` | 临时文件系统，约 64 KB，**重启清空** |

PATH 默认 `/bin:/usr/bin:/home/bin:.`。程序放 `/usr/bin/xxx` 后可直接输入 `xxx` 运行。

## 2. 文件系统 API 要点

```lua
local fs = require("filesystem")

-- 目录
fs.makeDirectory("/home/data")
for name in fs.list("/home/data") do
  -- 目录名以 "/" 结尾；文件是普通名字
end

-- 文件
local h, why = fs.open("/home/data/a.txt", "a")   -- r/rb/w/wb/a/ab
if not h then error(why) end
h:write("line\n")
h:close()
```

- `open` 没有 `"rw"`；读用 `r`/`rb`，覆盖用 `w`，追加用 `a`。
- `read(n)` 单次最多 2048 B；EOF 返回 `nil`；错误返回 `nil, reason`。
- 每个文件系统最多 16 个打开句柄；异常路径也要 `close`。
- `fs.size(path)`、`fs.lastModified(path)`、`fs.exists`、`fs.isDirectory` 可用。
- 磁盘剩余空间：`local proxy = fs.get(path)` 后 `proxy:spaceUsed()` / `proxy:spaceTotal()`。
- 移动/复制：`fs.rename(old, new)`、`fs.copy(from, to)`；跨文件系统 rename 可能失败，要处理返回值。

## 3. 读取大文件（流式）

```lua
local LIMIT = 256 * 1024                -- 硬上限，按内存收紧
local function readAll(path)
  local h, why = fs.open(path, "r")
  if not h then return nil, why end
  local chunks, total = {}, 0
  while true do
    local data = h:read(2048)
    if not data then break end
    total = total + #data
    if total > LIMIT then h:close(); return nil, "file too large" end
    chunks[#chunks + 1] = data
  end
  h:close()
  return table.concat(chunks)
end
```

查看器不要一次性把大文件全部展开成行表；先 `fs.size` 判断，超过阈值拒绝或只加载前 N KB。

## 4. 原子保存（断电安全）

```lua
local function save(path, text)
  local tmp = path .. ".tmp"
  local h, why = fs.open(tmp, "w")
  if not h then return nil, why end
  local ok, err = h:write(text)
  h:close()                                  -- 必须先关，确保落盘
  if not ok then fs.remove(tmp); return nil, err end

  if fs.exists(path) then fs.remove(path) end
  local renamed, rerr = fs.rename(tmp, path)
  if not renamed then
    -- 失败时保留 tmp，提示用户；不要静默丢数据
    return nil, rerr or "rename failed"
  end
  return true
end
```

要点：临时文件放同一目录（同文件系统）；先关闭再替换；失败时保留临时文件并报告；不要边写边改动原文件。

## 5. 命令行程序与安装器

### 参数

```lua
local args = {...}          -- 位置参数
local shell = require("shell")
local params, options = shell.parse(...)
```

### 安装器（`templates/app/install.lua` 模板）

注意：`shell.resolve` 只在 PATH 里找**文件**（会跳过目录），所以多文件程序不能只装成 `/usr/bin/<name>/`；要额外写一个启动器 `/usr/bin/<name>.lua`，这样输入 `name` 才能运行。

```lua
local fs = require("filesystem")
local shell = require("shell")
local args = {...}
local name = args[1] or "myapp"
local src = shell.getWorkingDirectory()
local dst = "/usr/bin/" .. name

fs.makeDirectory(dst)
for _, f in ipairs({"init.lua", "config.lua", "lib/util.lua"}) do
  local ok, err = fs.copy(fs.concat(src, f), fs.concat(dst, f))
  if not ok then print("安装失败: " .. f .. ": " .. tostring(err)); return end
end

-- 关键：启动器必须是文件，否则 shell 找不到 name
local launcher = "/usr/bin/" .. name .. ".lua"
local h = fs.open(launcher, "w")
h:write('dofile("' .. dst .. '/init.lua")\n')
h:close()
```

安装后提示用户运行 `name`，或把 `name` 追加到 `/home/.shrc` 实现开机自启（去重）。单文件程序直接放 `/usr/bin/<name>.lua` 即可，不需要目录和启动器。

### 开机自启的三种方式

| 方式 | 位置 | 说明 |
|---|---|---|
| `.shrc` | `/home/.shrc` | 每次打开 shell 执行；写程序名即可（**不要加 `&`**，OpenOS sh 不支持后台符号；需要后台/常驻就用 rc 服务） |
| rc 服务 | `/etc/rc.d/<name>.lua` + `/etc/rc.cfg` | 需导出 `start()`；适合系统服务 |
| 磁盘 autorun | 挂载盘根目录 `autorun.lua` 或 `.autorun.lua` | 挂载时自动执行；可在 `/etc/filesystem.cfg` 关闭 |

### EEPROM 启动

EEPROM 只放 4 KB 内的引导代码（默认 BIOS 跑 `init.lua`）。长时间运行的程序不要塞进 EEPROM，放磁盘 `/usr/bin`。

## 6. 日志与轮转

```lua
local LOG = "/home/myapp.log"
local MAX = 64 * 1024

local function log(msg)
  local ok, h = pcall(fs.open, LOG, "a")
  if not ok or not h then return end
  h:write(os.date("%H:%M:%S") .. " " .. tostring(msg) .. "\n")
  h:close()
  if (fs.size(LOG) or 0) > MAX then
    fs.remove(LOG .. ".1")
    fs.rename(LOG, LOG .. ".1")
  end
end
```

注意：每次 `size` 有开销；可每 N 次写检查一次；`/tmp` 只有 64 KB，日志放 `/home` 或数据盘。

## 7. 路径与安全

- 用户输入的路径先 `fs.canonical` 规范化，拒绝包含 `..` 逃逸出应用目录的路径；
- 下载/网络内容不直接 `load` 执行；先写临时文件、校验大小与来源；
- 写文件前检查目标是否为目录、磁盘空间是否足够（`spaceUsed/spaceTotal`）；
- 并发写同一文件用 `/tmp/<name>.lock` 加锁（创建失败即认为已有实例），退出时删除。

## 8. 多文件工程的层次

```text
myapp/
  init.lua          -- 入口：pcall + 配置 + 主循环
  config.lua        -- 默认配置（可被 /etc/myapp.cfg 覆盖）
  lib/util.lua      -- 日志、断言、路径、字符串
  lib/ui.lua        -- 屏幕布局与渲染
  lib/state.lua     -- 业务状态（纯数据，便于单独核对）
  install.lua       -- 安装到 /usr/bin
```

原则：**入口薄、逻辑纯、渲染独立**。`lib/state.lua` 不依赖 `gpu`，可以先在纸面/桌面核对逻辑；`lib/ui.lua` 只做"状态 → 屏幕"的映射。运行行为在游戏内实测。
