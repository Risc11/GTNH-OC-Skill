# 局域网多文件下载链路（可重复同步）

适用：一次部署多个文件、以后还要反复更新（脚本、库、配置）。单文件仍用 `transfer.md` 的 `wget`，不要为它搭这套。

## 拓扑

PC（静态 HTTP，只读） → OC `wget` → `/home/bin/`（PATH）→ 以后用 `dlink` 增量同步

- PC 端任何静态 HTTP 服务都行：`python -m http.server 8000`、`npx http-server`，或自写只读服务。
- OC 只需要 GET，不要设计上传接口。
- 单机同 PC 时回环流量不受 Windows 防火墙过滤；只有别的机器访问才要放行端口。

## 清单格式

服务器提供一个纯文本清单，一行一个文件：

    home/bin/foo.lua|1234
    home/lib/util.lua|567
    etc/foo.cfg|89

- 字段：`相对路径|字节数`；路径相对服务器根，安装到 `/`..路径。
- 由服务器按目录自动生成，避免手工维护大小。
- 客户端限制单次条数（如 200），防止失控。

## OC 端两段式

1. **引导脚本**（一次性，放 `/tmp`）：下载同步器到 `/home/bin/dlink.lua`，校验后运行。
2. **同步器**（常驻磁盘）：读清单 → 逐文件下载到 `<dest>.part` → 校验字节数 → rename 替换。

装到 `/home/bin`，不要放 `/home` 根：PATH 是 `/bin:/usr/bin:/home/bin:.`。

> `dlink` 不是 OpenOS 自带命令，是本文的同步器示例：安装到 `/home/bin/dlink.lua`，
> `/home/bin` 在 PATH 中，因此可以直接执行 `dlink`（`.lua` 后缀可省略）。
> 引导脚本建议使用 `/tmp/ocinstall.lua`，不要命名成 `/tmp/dlink.lua`，以免与
> `/home/bin/dlink.lua` 混淆。
> 若出现 `dlink: file not found`：确认引导脚本已成功执行、`ls /home/bin` 中存在
> `dlink.lua`，再运行 `dlink --list` 检查 PC 服务连接。

## 三个必须写对的细节

### 1. 用 wget 当函数拿真实错误

`shell.execute` 只返回布尔退出码；wget 用 `return nil, reason` 表示失败，会被映射成 exit code 0（成功）。

    local shell = require("shell")
    local function wget(url, dest)
      local p = shell.resolve("wget", "lua")
      if not p then return nil, "wget program not found" end
      local chunk = loadfile(p)
      if not chunk then return nil, "cannot load wget" end
      return chunk("-f", "-Q", url, dest)  -- true 或 nil, reason
    end

### 2. URL 路径要按段转义

清单路径直接拼 URL 时，空格、`#`、`%` 会坏：

    local function encode(rel)
      return (rel:gsub("([^%w%-%._~/])", function(c)
        return string.format("%%%02X", string.byte(c))
      end))
    end

### 3. 替换文件不要先删目标

- `fs.rename` 会覆盖已存在的目标；先 `fs.remove(dest)` 在目标为目录时会递归删除，且 rename 失败会丢旧文件。
- 正确顺序：写 `.part` → 校验 `fs.size` → 目标若是目录直接报错 → `fs.rename(part, dest)`；只有 rename 失败且目标存在时，才删目标重试一次。
- `fs.size` 对不存在的路径返回 0 不是 nil，判断存在用 `fs.exists`。

## 自检与验收

游戏内自检：`component.isAvailable("internet")`、`isHttpEnabled()` / `isTcpEnabled()`，再用 wget 拉一个 `/ping.txt`，打印真实 reason。

常见 reason：

- `address is not allowed`：配置没放行，或改完没完全重启游戏
- `internet access is unavailable`：联网被禁用，或过滤规则里有一条非法
- `connection refused` / `timed out`：服务没开，或 IP/端口错
- `no primary internet card`：没装因特网卡

## 交付清单

- [ ] 配置改动：allow 在 deny 前、备份、严格校验 IP、完全重启游戏
- [ ] 首次安装：引导脚本 + URL 两条命令
- [ ] 后续同步：`dlink` / `dlink --force` / `netcheck`
- [ ] 说明文件放置目录、清单格式、大小校验与失败策略
- [ ] 说明 IP 变化后要重跑配置脚本并重启游戏
