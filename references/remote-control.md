# 远端控制（命令桥 + OC agent）— 可选模式

不是默认路径；只有"PC 侧要反复给 OC 下指令 / 取结果"时才用。传文件、装程序仍走 `references/transfer-lan.md`，本模式只是在它上面加一个常驻长轮询进程。

## 何时用

- 用：调试期要反复改文件、跑命令、取输出，不想每次进游戏手动敲。
- 不用：一次性传文件（`wget` / `dlink` 就够）；OC 内自洽的自动化（不需要外部下指令）。
- 代价：OC 上常驻一个进程 + 每轮一次 HTTP 长轮询；命令执行等同于任意代码执行，只应在局域网使用。
- 运行方式：agent 占用当前 shell，前台常驻；需要同时操作同一台电脑时，使用 `rc` 服务或第二台 OC。

## 协议（事实）

- OC 端是长轮询程序：`GET /cmd?wait=15`，没有命令时桥挂起到超时。
- 命令格式：`<id>\n<kind>\n<payload>`——id、kind 各占一行，payload 是余下全部内容。
- 执行完用 `internet.request(url, body)` 回传；`data` 非 nil 即 POST（见 `references/api.md` 的 internet 段）。
- 命令执行仍受"单次不让出超过 5 秒会被杀"限制：耗时命令拆小，或写成会 `os.sleep` / `event.pull` 让出的程序。
- 限长：单条命令 ≤ 8192 字节，回传输出截断到 8 KB；`/tmp` 总容量只有 64 KB，读文件同样要设上限。
- 程序放 `/home/bin`（PATH 里含 `/home/bin`），装成命令名即可直接调用。
- `shell.execute` 只拿退出码：要输出得让 `sh` 重定向到 `/tmp` 文件再读（写法见 `references/api.md` 的"捕获命令输出"）。
- 报错长度：`lua FILE` 只有一行 message，交互式 `lua` 是整段 traceback；远程回传必须限长，否则可能占满屏幕或内存。

## 命令种类（参考实现）

| kind | payload | 说明 |
|---|---|---|
| `exec` | shell 命令 | 经 OpenOS `sh` 执行，stdout+stderr 重定向捕获 |
| `lua` | Lua 代码 | 先写 `/tmp/*.lua` 再 `lua <file>`（`lua` 没有 `-e`） |
| `read` | 路径 | 读文本文件，≤ 8 KB |
| `write` | 第一行目标路径，余下为内容 | 写文本文件 |
| `list` | 路径 | 列目录，≤ 200 条 |
| `dl` | 路径 | 交给同步器（`dlink`，见 `references/transfer-lan.md`） |
| `get` | `URL [dest]` | 直接 `wget` 到 `.part` 再 rename |
| `status` | 空 | 地址、uptime、base、token、网卡、`/home` 占用 |
| `ping` / `stop` / `reboot` / `shutdown` | 空 | 本机控制；后两个对应 `computer.shutdown([true])` |

## PC 侧桥的硬约束

1. **单线程长轮询会互锁**：桥在 `GET /cmd?wait=15` 等待期间不能处理其它请求。要么桥本身多线程/异步，要么保证"结果 POST 发生在下一次 GET 之前"，否则结果会丢。
2. **inflight 重投**：命令出队时记 inflight（id + 时间 + 原文）；收到 `/result` 才删。agent 崩溃/断线后按超时（如 5 分钟）原样重投，否则命令永久丢失。
3. **限长**：单条命令 ≤ 8192 B，超出 agent 直接拒收并回 `err`；回传 ≤ 8 KB。
4. **token**：局域网也建议携带 token（query 或 header）；桥应只绑定内网地址，若实现绑定 `0.0.0.0`，需用防火墙与 token 限制来源。

## 安全

- 能执行命令等于任意代码执行：桥只给局域网、带 token、不暴露公网。
- OC 端能访问的 URL 仍受 `config/OpenComputers.cfg` 的 `internet.filteringRules` 限制（见 `references/transfer.md`）。
- 回传内容只当数据，不执行；`write` / `dl` 会落盘，不要将写入路径配到 `/lib`、`/boot` 这类系统目录。

## 自检与验收

游戏内自检：

- `ocagent http://<PC_IP>:8010 <token>` 启动，屏幕只打印一行 base URL（屏幕写操作很贵）。
- `status` 回 `computer=<地址>`、`internet=yes`。
- `ping` → `pong`；`exec ls /home` 能取回输出；`read /home/xxx` 能取回内容。
- 拔网/关桥后 agent 不崩：同类错误只打印一次（去重），重连后继续。
- `stop` 让 agent 自行退出；Ctrl+C 也能退。

## 交付清单

- [ ] 说明 agent 装到 `/home/bin`、启动命令与 token
- [ ] 说明桥的 `/cmd`、`/result`、`/alive` 三个端点与命令格式
- [ ] 明确限长（命令 8 KB、回传 8 KB、`/tmp` 64 KB）
- [ ] 说明 inflight 重投策略与断线行为
- [ ] 说明"只给局域网 + token"、命令执行风险自担
- [ ] 模板：`templates/ocagent.lua`（PC 侧桥不在本技能范围内）
