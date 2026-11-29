# PC → OC 文件传输（最简方案优先）

目标：把真实电脑上的文件送进游戏内的 OC 电脑，**优先用游戏自带命令，尽量少写 Lua，尽量不影响 OC 每 tick 性能**。

## 0. 默认不问，直接给完整方案

**不要**先问"装 internet 卡了吗 / 文件多大 / 磁盘剩多少"再等回答——玩家可能长时间不在。默认按"已装 internet 卡、文件不大、磁盘够用"给完整方案，同时附一段**自检片段**让玩家自己确认，缺什么按第 8 节降级。

## 1. 铁律：先试最简方案

| 顺序 | 方案 | 何时用 |
|---|---|---|
| 1 | **OpenOS 自带 `wget`** | 默认方案。机器有 internet 卡就直接用 |
| 2 | `pastebin put` / `pastebin get` | 只想随手传一个小文件、内容不敏感时（要求外网可达） |
| 3 | 手写 Lua 下载器（`require("internet")`） | 只有 `wget` 不存在 / 需要特殊头 / 需要断点续传时才考虑 |
| 4 | 换传输通道（软盘、另一台 OC 中转） | internet 卡不可用或包内禁用了 HTTP |

**不要一上来写 Lua 下载器**：`wget` 已经做了流式写盘、失败清理、静音模式，自己写只会更慢更容易踩坑。全部自带命令见 `references/commands.md`。

## 2. 首次使用：必须先改 OC 配置（关键，已核实）

**结论：GTNH 默认禁止 internet 卡访问一切局域网/私有地址**，所以不改配置，`wget` 直连你的 PC 一定报 `address is not allowed`。

### 配置文件位置

```text
<整合包实例根目录>/config/OpenComputers.cfg
```

- 就是实例目录下的 `config/`，**不是** `saves/<存档名>/`。
- 该文件是 HOCON 语法（`# OpenComputers configuration...`），GTNH 自带版本为 `version="1.11.12-GTNH"`。
- **改之前先退出游戏**：文件头部写明"每次启动游戏都会重写这个文件"，注释会丢失（值会保留）。

### 默认的 internet 段（GTNH 原样）

```hocon
internet {
  blacklist=[]                  # 已废弃，改用 filteringRules
  enableHttp=true
  enableHttpHeaders=true
  enableTcp=true
  filteringRules=[
    "deny ip:127.0.0.0/8",
    "deny ip:10.0.0.0/8",
    "deny ip:192.168.0.0/16",   # ← 你的 PC 就在这段里，被拒
    "deny ip:172.16.0.0/12",
    removeme,
    "deny private",
    "deny bogon",
    "allow default"
  ]
  maxTcpConnections=4
  requestTimeout=0
  threads=4
  whitelist=[]                  # 已废弃
}
```

### 规则语义（官方注释原文）

> 每个 HTTP 请求/TCP 连接的目标地址**按顺序逐条匹配，第一条命中的规则生效；一条都没命中则拒绝**。

所以要让 OC 访问你的 PC，**在 deny 之前插一条 allow** 即可，不要删掉整段 deny（保留默认安全层）：

```hocon
  filteringRules=[
    "allow ip:<你的PC局域网IP>",   # ← 加这一行，把占位换成 ipconfig 查到的实际地址；整段放行可写 "allow ip:192.168.0.0/16"
    "deny ip:127.0.0.0/8",
    "deny ip:10.0.0.0/8",
    "deny ip:192.168.0.0/16",
    "deny ip:172.16.0.0/12",
    removeme,
    "deny private",
    "deny bogon",
    "allow default"
  ]
```

> `<你的PC局域网IP>` 必须替换成真实地址（例如 `192.168.x.x` 里的你那台机器），带尖括号的占位直接写进去是无效的。
> 只放行单个 IP 最安全；`allow ip:192.168.0.0/16` 会放开整个局域网。

### 顺带建议

- `requestTimeout=0` 表示**永不超时**——服务器不回包时 `wget` 会一直挂着。建议改成 `requestTimeout=10`。
- `enableHttp` / `enableTcp` 默认都是 `true`，一般不用动；若被改成 `false` 会报 `http requests are unavailable`。
- 改完**重启游戏**生效，然后用第 7 节的错误文案确认。

## 3. 前提：internet 卡

- OC 电脑必须装 **Internet Card（因特网卡）**，它占用**二级（T2）卡槽**；T3 电脑的卡槽够用。
- 组件名是 `internet`（不是 `internet_card`）。
- 包内配置可能整体禁用或限制（错误文案见第 7 节）。
- 卡会**绑定第一个相邻的电脑**，之后只能这台电脑用；电脑关机/重启会关掉所有连接。

### 一次性自检片段（交给玩家在游戏内跑）

先按下面方式进入 Lua 模式，再粘这段（**不要**直接粘到 shell 命令行）：

```lua
-- 进入方式：先输入 lua 回车，逐行粘贴
local c = require("component")
print("internet card:", c.isAvailable("internet"))
if c.isAvailable("internet") then
  print("http:", c.internet.isHttpEnabled(), "tcp:", c.internet.isTcpEnabled())
end
local fs = require("filesystem")
local disk = fs.get("/home")
print("disk used/total:", disk.spaceUsed(), disk.spaceTotal())
```

## 4. 最简流程（wget）

### 步骤 1：在真实电脑上起一个 HTTP 服务

```powershell
cd C:\path\to\files
python -m http.server 8000          # 或 npx http-server -p 8000
```

- 用 `ipconfig` 查**局域网 IP**（形如 `192.168.x.x`），下文的 `<PC_IP>` 都要换成它。OC 里的 `localhost` 指的是它自己，不是你的 PC。
- Windows 防火墙弹窗要允许，或手动放行该端口。

### 步骤 2：在 OC 上直接下载

```lua
wget -Q http://<PC_IP>:8000/foo.lua /home/foo.lua
```

- `-f`：目标已存在时覆盖；**不加 `-f` 遇到同名文件会拒绝**。
- `-q`：安静（隐藏进度）；`-Q`：**超级安静（进度和错误都不打印）**。
- 不写目标路径时，文件名从 URL 推导。

### 步骤 3：校验

```lua
-- lua 模式：
local fs = require("filesystem")
print(fs.size("/home/foo.lua"))
```

```lua
-- shell 命令行（直接输，不需要 lua 模式）：
sha256sum /home/foo.lua
```

- 与 PC 上文件大小/摘要对比。
- **`sha256sum` 会把整个文件读进内存**：只对小文件（< 几十 KB）用；大文件只比大小。

## 5. 低性能影响要点（重要）

游戏内 OC 的性能瓶颈是**每 tick 调用预算**和**屏幕操作**，不是网络本身。

1. **下载时用 `-Q` 静音**：`wget` 默认会打印进度，每一行输出都是一次屏幕写操作；静音后整个过程几乎不碰 `gpu`。
2. **一次性命令，不要做成常驻循环**：下载完就退出；不要 `while true` 轮询 URL。
3. **一次传一个文件**：不要并发多连接（`too many open connections`），也不要边下载边做别的重活。
4. **优先在空闲时下载**：下载期间别同时跑界面刷新/机器人动作，避免撞预算。
5. **文件放磁盘，不要放 `/tmp`**：`/tmp` 只有 64 KB 且重启清空。
6. **大文件先估容量**：`fs.size` 之外还要看磁盘剩余；T3 硬盘只有 4 MB，别一次塞满。
7. **不要自己逐块 `gpu` 打印进度**：这是最典型的"下载很卡"原因。

## 6. 需要自定义时（次选）

只有以下情况才自己写：

- 需要带自定义请求头 / POST；
- 需要边下边解析（不落盘）；
- 需要断点续传（`wget` 不支持）。

写法仍遵守技能红线：

```lua
local internet = require("internet")
local fs = require("filesystem")

local function fetch(url, path, limit)
  local req, why = internet.request(url)
  if not req then return nil, why end
  while not req.finishConnect() do os.sleep(0.05) end      -- 必须轮询，不能忙等
  local code = select(1, req.response())
  if code ~= 200 then req.close(); return nil, "HTTP " .. tostring(code) end
  local tmp = path .. ".part"
  local h = assert(fs.open(tmp, "w"))
  local total = 0
  while true do
    local chunk = req.read(2048)                            -- 单次读取上限由 maxReadBuffer 决定
    if not chunk then break end
    if #chunk > 0 then
      total = total + #chunk
      if total > limit then h:close(); fs.remove(tmp); req.close(); return nil, "too large" end
      h:write(chunk)
    else
      os.sleep(0.05)                                        -- 没数据时让出，不要空转
    end
  end
  h:close(); req.close()
  if fs.exists(path) then fs.remove(path) end
  return fs.rename(tmp, path)
end
```

要点：`finishConnect()` 轮询 + 每次 `os.sleep`、`read(2048)` 分块、**总大小上限**、先写 `.part` 再原子 rename、所有错误路径 `close`。

## 7. 失败原因对照（internet 组件）

| 错误文案 | 含义 | 处理 |
|---|---|---|
| `internet access is unavailable` | 包内完全禁用了互联网 | 只能换通道（软盘/OC 中转） |
| `http requests are unavailable` | HTTP 被禁用 | 换通道，或改用 `internet.connect`（若 TCP 开着） |
| `tcp connections are unavailable` | TCP 被禁用 | 换通道 |
| `http request headers are unavailable` | 不许自定义头 | 去掉 headers 参数 |
| `address is not allowed` | 命中地址白/黑名单 | 换 IP/主机名，或用允许的地址；看服务端配置 |
| `too many open connections` | 打开句柄超限 | 逐个下载，确保 `close` |
| `can only be used by the owning computer` | 卡被别的电脑占用 | 用绑定它的那台电脑，或拆装一次 |
| `unknown host: ...` | DNS 解析失败 | 改用局域网 IP |

## 8. 降级通道（internet 不可用时）

- **软盘**：`drive` + 挂载后 `fs.copy`，但文件仍需先进入游戏内（不能凭空从 PC 拷进软盘），只适合 OC↔OC 搬运。
- **另一台 OC 中转**：一台能联网的 OC 下载后，用 modem 分片发给封闭网络里的机器（慢、要自己实现分片，非必要不用）。
- **手动录入**：小配置文件直接在 OC 上用自带的 `edit /home/x.lua` 手打，往往比搭一套传输更快。

## 9. 交付时必须写清

- 首次使用要先改 OC 配置（第 2 节），以及改哪个文件、改完要重启；
- 用的是 `wget`（最简）还是自写下载器，为什么；
- 下载期间对性能的影响（是否静音、是否一次性）；
- 附上自检片段，让玩家能自己确认卡/配置/磁盘，而不是反复来回问。
