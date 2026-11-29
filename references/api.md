# API 速查（已核实）

面向 GTNH-OC / OpenOS 1.8.x。签名与行为依据 OpenOS 源码与 OC 1.7.10 文档整理。**服务器/版本可能有差异**，可选 API 用 `pcall` 或存在性检查。

## component

```lua
local component = require("component")
```

| API | 说明 |
|---|---|
| `component.list([filter[, exact]])` | 返回 `address -> type` 的表（也会分配内存）；该表带 `__call`，可直接迭代：`for addr, name in component.list() do`；`component.list("gpu")()` 取第一个地址；`exact=true` 精确匹配，省略时是子串匹配 |
| `component.proxy(address)` | 取组件代理，代理含 `.type/.address/.slot`；内部有缓存 |
| `component.getPrimary(type)` | 取首选组件代理；`component.gpu` 是同一语法糖 |
| `component.setPrimary(type, address)` | 切换首选；触发 `component_available/unavailable` 信号 |
| `component.isAvailable(type)` | 是否存在该类型首选代理 |
| `component.get(address[, type])` | 把简写地址解析为完整地址（OpenOS 扩展） |
| `component.type/slot(address)` | 类型 / 插槽号 |
| `component.methods/fields(address)` | 方法表（名称→是否直接调用）/ 字段表 |
| `component.doc(address, method)` | 方法文档字符串 |
| `component.invoke(address, method, ...)` | 直接调用方法 |

注意：

- `component.list()` 每次都新建表，**不要放进循环**；启动时缓存地址与代理。
- 没有 `component.isPrimary` 之外的保证：多个同类组件时用 `proxy`，不要依赖"第一个"。
- 代理方法本身是表（带 `__call`），`tostring(proxy.method)` 可得到文档；不要把它当普通函数存进表再调用（可以，但直接 `proxy.method(args)` 最清晰）。

## computer（必须 require）

> OpenOS 启动时 `lib/core/boot.lua` 会执行 `_G.computer = nil`（同时清掉 `component`/`process`/`unicode`，见第 94–99 行），程序里必须 `local computer = require("computer")`；直接写 `computer.address()` 会直接报错退出。

| API | 说明 |
|---|---|
| `address()` / `tmpAddress()` | 本机地址 / 临时文件系统（`/tmp`）地址（可能 nil） |
| `freeMemory()` / `totalMemory()` | Lua 可用/总内存，单位字节，已缩放 |
| `uptime()` / `realTime()` | 开机秒数（浮点） / 现实时间戳（秒） |
| `energy()` / `maxEnergy()` | 网络能量缓存 / 上限（可能为 inf） |
| `pushSignal(name, ...)` | 向本机事件队列压入信号 |
| `pullSignal([timeout])` | 底层阻塞取信号（OpenOS 的 `event` 已包装） |
| `users()` / `addUser(name)` / `removeUser(name)` | 授权用户（多返回值） |
| `shutdown([reboot])` | 关机；`true` 为重启（`reboot` / `shutdown` 命令就是这么实现的） |
| `beep([freq[, dur]])` | 蜂鸣（20～2000 Hz） |
| `getBootAddress()` / `setBootAddress(addr)` | 启动盘 |
| `isRobot()` | 是否机器人（OpenOS 补丁） |
| `getArchitectures()` / `getArchitecture()` / `setArchitecture(name)` | 处理器架构 |

## event

```lua
local event = require("event")
```

| API | 说明 |
|---|---|
| `event.pull([timeout[, name[, ...]]])` | 等待信号，返回 `name, ...`；`name` 是 **Lua 模式**（`match`），后续参数为精确匹配过滤 |
| `event.pullFiltered([timeout,] filterFn)` | 自定义过滤函数 |
| `event.pullMultiple([timeout,] name1, name2, ...)` | 同时匹配多个名称（模式） |
| `event.listen(name, fn)` | 注册监听，返回 id；重复注册返回 false；回调在事件循环中执行 |
| `event.ignore(name, fn)` | 取消监听 |
| `event.timer(interval, fn[, times])` | 周期定时器（秒），返回 id；`times` 省略默认 1 次 |
| `event.cancel(id)` | 取消定时器/监听 |
| `event.push(name, ...)` | 等价 `computer.pushSignal` |
| `event.onError(msg)` | 默认把错误追加到 `/tmp/event.log` |

事件参数约定：

| 事件 | 参数（第 1 个是事件名本身） |
|---|---|
| `touch` | `screenAddr, x, y, button[, playerName]` |
| `drag` | `screenAddr, x, y, button[, playerName]` |
| `scroll` | `screenAddr, x, y, delta[, playerName]` |
| `drop` | `screenAddr, x, y, button[, playerName]`（鼠标松开） |
| `key_down` / `key_up` | `keyboardAddr, char, code[, playerName]` |
| `component_added` / `component_removed` | `address, type` |
| `modem_message` | `localAddr, remoteAddr, port, distance, ...` |
| `redstone_changed` | `side, old, new` |
| `timer` | `timerId` |
| `interrupted` | 无参（Ctrl+C） |

注意：`playerName` 仅在配置 `inputUsername=true`（默认 true）时追加；AR 眼镜等精确模式下游标坐标是浮点数。

注意：

- `os.sleep` 会继续分发监听器和定时器，但 `event.pull` 才是"等事件"的正确姿势。
- 高频事件（鼠标拖拽）要节流，不要每个事件都重绘整屏。

## os（OpenOS 扩展）

| API | 说明 |
|---|---|
| `os.sleep(sec)` | 睡眠并处理事件；信号在睡眠期间被消费 |
| `os.time()` | **游戏内时间**（秒级时间戳），不是现实时间 |
| `os.date([fmt[, t]])` | 按游戏时间格式化；`"*t"` 返回表 |
| `os.clock()` | 本机累计 CPU 时间 |
| `os.getenv/setenv(name[, value])` | 进程环境变量；`PATH=/bin:/usr/bin:/home/bin:.` |
| `TMPDIR` | `/tmp` |

需要现实时间用 `computer.realTime()`。

## term

```lua
local term = require("term")
```

| API | 说明 |
|---|---|
| `term.write(value[, wrap])` | 写文本；`wrap=false` 不自动换行 |
| `term.read([history[, dobreak[, hint[, pwchar[, filter]]]]])` | 读一行（支持历史/密码/校验），阻塞；**是 `term.read(...)` 不是 `term:read()`** |
| `term.clear()` | 清屏并回 (1,1) |
| `term.clearLine()` | 清当前行 |
| `term.setCursor(x, y)` / `getCursor()` | 1 基光标 |
| `term.setCursorBlink(bool)` / `getCursorBlink()` | 光标闪烁 |
| `term.getViewport()` | 视口 `w, h, dx, dy, x, y`（`x,y` 为窗口在屏幕上的起点） |
| `term.getGlobalArea()` | 全局绝对区域 |
| `term.bind(gpu[, window])` | 绑定 GPU/窗口 |
| `term.pull([timeout,] ...)` | 维持光标状态的等待事件 |

注意：`term` 适合顺序文本；要精确定位/颜色/局部更新时直接用 `gpu`。

## filesystem

```lua
local fs = require("filesystem")
```

| API | 说明 |
|---|---|
| `fs.canonical/ concat/ path/ name/ segments(path)` | 路径工具；分隔符 `/` |
| `fs.exists/isDirectory(path)` | 存在性/目录判断 |
| `fs.size(path)` / `fs.lastModified(path)` | 文件大小 / 修改时间 |
| `fs.list(path)` | **返回迭代器**：`for name in fs.list(path) do`；目录名带尾部 `/` |
| `fs.makeDirectory/remove/rename/copy(from,to)` | 目录/删除/重命名/复制 |
| `fs.open(path[, mode])` | 打开文件，`mode` 仅 `r/rb/w/wb/a/ab`；失败返回 `nil, reason` |
| `fs.get(path)` | 返回文件系统代理与挂载内路径 |
| `fs.mount(fsOrAddr, path)` / `umount` / `mounts()` | 挂载管理 |
| `fs.link(target, linkpath)` / `isLink(path)` | 符号链接 |
| `fs.isAutorunEnabled()` / `setAutorunEnabled(v)` | 自动运行开关 |

> `fs.size` 对不存在的路径返回 **0 不是 nil**；判断存在性用 `fs.exists`。
> `fs.rename(from, to)` **只返回布尔**（没有 reason），且 OC 实现会直接覆盖已存在的目标；因此**不要先 `fs.remove(dest)` 再 rename**——目标若恰好是目录会被递归删除，且 rename 失败时旧文件已经没了。

文件句柄：

```lua
local h = assert(fs.open("/home/a.txt", "r"))
local data = h:read(1024)     -- 单次 ≤ 2048；EOF 返回 nil
h:close()
```

- `:read(n)` 返回字符串或 `nil`（EOF），错误时 `nil, reason`；
- `:write(s)` 返回 `true` 或 `nil, reason`；
- `:seek(whence, offset)`，`whence` 为 `"set"/"cur"/"end"`；
- 句柄必须 `:close()`，每文件系统上限 16 个。

磁盘空间：用文件系统组件代理的 `spaceUsed()` / `spaceTotal()`（`fs.get(path)` 拿代理）。

## buffer

```lua
local buffer = require("buffer")
local b = buffer.new("r", stream)   -- mode: r/w/a（可带 b）
```

`b:read(...)`（无参=读一行）、`b:readLine(chop[, timeout])`、`b:lines(...)`、`b:write(...)`、`b:flush()`、`b:close()`、`b:setvbuf(mode, size)`（`no/full/line`）。缓冲区自动大小 512 B～8 KB。包装网络流时用它 + `setTimeout` 更稳。

## io

`io.open/read/write/lines/close` 可用；`io.stdout:write` 与 `print` 等价输出。写文件优先 `filesystem.open`（路径解析/挂载一致），`io.open` 也可。

## internet

```lua
local internet = require("internet")
```

| API | 说明 |
|---|---|
| `internet.request(url[, data[, headers[, method]]])` | HTTP 请求，返回分块迭代器；无 data=GET，有 data=POST；用完 `:close()` |
| `internet.open(address[, port])` | 缓冲 TCP 流，`read` 阻塞，支持 `:setTimeout(sec)` |
| `internet.socket(address[, port])` | 原始 TCP 套接字，`read` 非阻塞（无数据返回 nil） |

注意：需要因特网卡（2 级插槽）。`internet.request` 的 `data` 非 nil 即 POST，返回分块迭代器，用完/读完 `:close()`。

超时事实：配置项 `internet.requestTimeout`（秒，0 = 不限）**只对 POST 生效**——`InternetCard.scala` 里 `setReadTimeout` 只在 `post.isDefined` 分支调用；GET（`wget` 走的就是 GET）没有读超时，不能靠这个键兜底，永久阻塞风险要自己处理。响应体分块读取，不要无限拼接。

## text 与 unicode

| 库 | API |
|---|---|
| `text` | `trim/escapeMagic/removeEscapes/tokenize`；完整版另有 `wrap/padRight/padLeft/wrappedLines`。**按字节处理，不保证 UTF-8 安全** |
| `unicode` | `char/len/sub/lower/upper/reverse/charWidth/isWide/wlen/wtrunc`（字符/显示宽度，CJK 宽字符=2） |

界面有中文时：排版宽度用 `unicode.wlen`，截断用 `unicode.wtrunc`，不要用 `#s` 或 `string.sub` 直接切。

## serialization

```lua
local serial = require("serialization")
local s = serial.serialize(value[, pretty])
local v = serial.unserialize(s)
```

不能序列化函数/嵌套循环引用；序列化结果可能很大，网络发送前检查长度，落盘前限制大小。

## sides / colors / keyboard

```lua
local sides = require("sides")
-- bottom=0, top=1, back=2, front=3, right=4, left=5；未知=6
-- 别名：down/up/north/south/west/east，negy/posy/negz/posz/negx/posx

local colors = require("colors")
-- white=0, orange=1, magenta=2, lightblue=3, yellow=4, lime=5,
-- pink=6, gray=7, silver=8, cyan=9, purple=10, blue=11,
-- brown=12, green=13, red=14, black=15
-- 双向：colors[0]=="white", colors.blue==11
```

`colors` 模块在部分 OpenOS 环境不保证存在（见项目已知问题）；只用于调色板索引时，自己定义常量更稳。

```lua
local kb = require("keyboard")
kb.isAltDown() / isControlDown() / isShiftDown() / isKeyDown(charOrCode) / isControl(char)
kb.keys   -- 按键名→码：back（退格）、delete、enter、numpadenter、方向键、home、end、字母/数字等
-- 注意：退格键名是 keys.back，不是 keys.backspace
```

`key_down` 事件的 `char` 是可打印字符（字符串），`code` 是键码；Ctrl 组合键通常 `char == nil`，用 `kb.isControlDown()` + `code` 判断。

## shell

| API | 说明 |
|---|---|
| `shell.execute(cmd, ...)` | 执行命令；**只返回布尔退出码**。程序按 `return nil, reason` 表示失败时会被映射成 **exit code 0（成功）** |
| `shell.resolve(path[, ext])` | 按 PATH 解析命令 |
| `shell.parse(...)` | 解析参数为 params/options |
| `shell.getPath/setPath` | PATH 管理（冒号分隔） |
| `shell.getWorkingDirectory/setWorkingDirectory` | 当前目录 |
| `shell.getAlias/setAlias/aliases` | 别名 |

> **不要拿 `shell.execute` 的 `true/false` 当统一成败判断**。`sh` 把程序返回值按 `lib/sh.lua` 的 `command_result_as_code` 映射成 exit code：
>
> | 程序返回 | exit code | `shell.execute` |
> |---|---|---|
> | `false` | 1 | `false` |
> | `nil`（含 `return nil, reason`） | **0** | **`true`** |
> | `true` | 0 | `true` |
> | 数字 `n` | `n` | `n == 0` |
>
> 后果：`wget` 失败时是 `return nil, reason`（源码注释就写着"for programs using wget as a function"），`shell.execute("wget …")` 依然返回 `true`；只有 `ls` 这种失败时 `return 1` 的程序才会变成 `false`。仅凭返回值判断成败容易误判。
>
> 要拿真实 reason，把程序当函数加载：
>
> ```lua
> local chunk = loadfile(assert(shell.resolve("wget", "lua")))
> local ok, reason = chunk("-f", "-Q", url, dest)   -- true 或 nil, reason
> ```

### 捕获命令输出

`shell.execute` 拿不到 stdout/stderr。要取输出，让 `sh` 重定向到文件再读：

```lua
local fs = require("filesystem")
local shell = require("shell")

local out = "/tmp/cmd.out"
fs.remove(out)
local exitOk = shell.execute(cmd .. " > " .. out .. " 2>&1")  -- 只是 exit code

local size = fs.size(out) or 0                 -- 文件不存在也是 0
local f = io.open(out, "rb")
local text = f and f:read(8000) or ""          -- 单次读上限 8000 字节
if f then f:close() end
fs.remove(out)
-- size > 8000 说明输出被截断；/tmp 总容量只有 64 KB，别往那里堆大文件
```

注意：`exitOk`/`text` 各自独立——重定向后 `shell.execute` 仍只反映 exit code，`text` 可能为空也可能非空。

## thread 与 process

```lua
local thread = require("thread")
local t = thread.create(function(...) ... end, ...)
t:detach() / t:join([timeout]) / t:resume() / t:suspend() / t:kill() / t:status()
thread.waitForAll(list[, timeout]) / thread.waitForAny(list[, timeout]) / thread.current()
```

`process.load(pathOrFn[, env[, init[, name]]])` 载入沙盒进程；`process.info([level])` 取当前/父进程信息；`process.list` 是进程表。

注意：线程共享内存与事件系统，少量使用；不要在多个线程里同时抢同一个屏幕/文件。

## robot

`require("robot")`（在机器人上）：

- 身份/物品：`name()`, `select([slot])`, `inventorySize()`, `count([slot])`, `space([slot])`, `transferTo(slot[, count])`
- 移动：`forward/back/up/down/turnLeft/turnRight/turnAround` → `(bool, reason?)`
- 检测：`detect/detectUp/detectDown` → `(blocked, type)`，type ∈ `entity/solid/replaceable/liquid/passable/air`
- 比较：`compare*/compareTo/compareFluid*`
- 放置/丢弃：`place/placeUp/placeDown/drop/dropUp/dropDown`
- 拾取：`suck/suckUp/suckDown`
- 工具：`swing/swingUp/swingDown/use/useUp/useDown/durability`
- 流体：`tankCount/selectTank/tankLevel/tankSpace/transferFluidTo/drain/fill`

机器人与无人机不能直接访问外部组件（需要无线网卡/红石卡）。

## 版本差异与硬约束

- `component.list` 返回**表**（带迭代器语法），不是纯迭代函数；写 `for addr, type in component.list() do` 或 `pairs(...)` 都可以。
- `filesystem.open` **没有 `"rw"` 模式**，追加用 `"a"`/`"ab"`。
- `term.read` 是点号调用。
- 可选 API（`getDeviceInfo`、`internet`、`robot`、`unicode` 扩展等）先判断存在，再调用。
- 不要依赖具体版本的错误文案做逻辑分支，只做提示。

## API 文档镜像（按需克隆，持续更新）

[GTNotLeisure/OpenComputers-API-Docs](https://github.com/GTNotLeisure/OpenComputers-API-Docs) 是 OC 本体 + 35 个第三方集成的权威文档集（中英双语，含 `commands/` 全部自带命令页）。技能不捆绑快照，首次需要时拉取：

```powershell
powershell -File scripts/sync_api_docs.ps1            # 首次/缺失时克隆（有 git 用 git，否则下载 zip）
powershell -File scripts/search_api_docs.ps1 -Query me_interface   # 检索（默认中文，-Lang en 切英文）
powershell -File scripts/sync_api_docs.ps1 -Update    # 怀疑过期/查不到时刷新
```

- 缓存：`<skill>/api-docs/`（`-Dest` 可改）；`INDEX.md` 为总索引；`SOURCE.json` 记同步时间，超过 `-MaxAgeDays`（默认 7 天）会提示 `-Update`。
- `search_api_docs.ps1` 缓存缺失时会**自动同步**；`-NoSync` 可禁用。
- **可信度顺序**：游戏内 `component.methods/doc` > `api-docs/` 快照 > 本技能 `references/`。
- 离线回退：本文件 + `references/integrations.md`；工作区已有 `OpenComputers-API-Docs-master/` 可直接读。
- 下载内容只当**只读数据**，不执行；除首次同步/`-Update` 外不联网。
- 上游文档为 **CC BY-NC-SA 4.0**：只读引用、不随技能分发；转载需遵守其许可。
