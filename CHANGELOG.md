# Changelog

## 1.1.2 — 2026-11-30

computer / shell / internet 行为核实，远端控制可选模式，以及语言与自检规范。

- `references/api.md`：`computer` 段补"必须 `require("computer")`"：`lib/core/boot.lua` 启动时会 `_G.computer = nil`，直接写 `computer.address()` 报错；`shutdown([reboot])` 写明 `reboot` / `shutdown` 命令的实现方式。`shell` 段新增返回值到 exit code 的映射表（`false→1`、`nil`/`true→0`、数字原样）：`wget` 失败是 `return nil, reason`，因此仍返回 `true`；`ls` 失败 `return 1` 才是 `false`；新增"捕获命令输出"（重定向到 `/tmp` 再读、8 KB 上限）。`internet` 段改写为 `request` 数据非 nil 即 POST、分块迭代器与 `:close()`，并写明 `internet.requestTimeout` 只对 POST 生效。
- `references/commands.md`：`lua` 补四点：没有 `-e`（`-e` 会当文件名）、`lua FILE` 的读文件→`load`→`pcall`→`os.exit(false)` 流程与"不适合长期驻留"、交互式 `lua` 报错带整段 traceback 需限长、`lua FILE` 的参数会先经 `shell.parse`（`-` 开头参数被当选项，需写成 `lua FILE -- --list` 或直接执行脚本）；§9 常见问题同步。
- 新增 `references/remote-control.md`（**可选模式**）：长轮询协议、命令种类、PC 侧单线程桥与 inflight 重投、限长、安全、自检与交付清单；补充 agent 占用前台终端、桥绑定范围与 token 的边界说明。
- 新增 `templates/ocagent.lua`：agent 参考实现（363 行）；头部示例改通用 `<PC_IP>`，`dlink` 说明指向 `manifest-sync.lua`。
- `references/transfer-lan.md`：说明 `dlink` 是示例同步器而非 OpenOS 自带命令；引导脚本建议 `/tmp/ocinstall.lua`，并补 `dlink: file not found` 的排查步骤。
- 新增 `tests/manual/oc_facts.lua`：游戏内事实自检（computer / shell / fs / PATH 等），不随发布包分发。
- `SKILL.md`：适用判据加"computer API / 关机重启"与"PC 侧远程下指令"；参考资料加 `remote-control.md`。
- 语言规范：统一术语（因特网卡、配置项、实测、参考实现、可选），事实用陈述句，去掉口语化表述；README 增加"写作规范"。
- `README.md`：版本更新为 1.1.2，内容表同步新增文档、模板与 `tests/manual/`。

## 1.1.1 — 2026-11-30

局域网下载链路与 OC 事实修正。

- 新增 `references/transfer-lan.md`：局域网多文件可重复同步链路（清单格式、引导脚本 + 同步器 两段式、wget 当函数拿真实 reason、URL 按段转义、`.part` 替换、自检与交付清单）。
- 新增 `templates/manifest-sync.lua`（`dlink` 参考实现）与 `templates/netcheck.lua`（连通性自检）；头部示例改为通用 `<PC_IP>`，去掉实例专用脚本名。
- `SKILL.md`：frontmatter 增加"局域网下载链路"；适用判据合并为"文件导入 / 局域网下载链路"；参考资料加 `transfer-lan.md`；"工作方式"增加链路/部署类需求的三问分诊；验证补 `-LuaBin` / `$env:LUA_BIN`。
- `references/api.md`：补 `fs.size` 对不存在路径返回 0（不是 nil）、`fs.rename` 只返回布尔且会覆盖目标（不要先 remove）；`shell.execute` 只返回布尔退出码、程序 `return nil, reason` 会被映射成 exit 0，改用 `loadfile(shell.resolve(...))` 取真实 reason。
- `references/transfer.md`：版本号改为不写死（实测 1.12.68-GTNH）；`requestTimeout` 只对 POST 设读超时，wget 走 GET 不受约束；新增"改配置安全清单"；`internet access is unavailable` 补充"一条非法规则即全部禁用"；交付清单补 `/home/bin`、清单/校验/失败策略、必须完全重启游戏。
- `references/openos-files.md`：断电安全改为"直接 rename 覆盖，不要先 remove 目标"，与 `api.md` 一致。
- `README.md`：同步新增文档与模板。

## 1.1.0 — 2026-11-29

定位调整：技能只提供**事实、硬约束与可选项**，不再规定实现方向；删除"教怎么写代码"的处方与风格。

- `SKILL.md`：新增"优先级"声明、"事实速记"、"最小配方（含升级时机）"；"工作流 0–7"改为按需取用的"工作方式"；"红线"改为"硬约束（后果）"，去掉实现要点里的风格要求。
- `references/patterns.md`：删除主程序/服务/命令行骨架、请求应答协议设计、配置、状态持久化、错误处理、日志轮转、测试与发布清单、代码风格；保留自动化/通信的事实、边界、常见场景与反模式。
- `references/ui.md`：删除布局方案、脏区重绘代码、刷新策略表、命中测试代码、自测清单；保留 term/gpu 选择依据、绘制/事件/成本事实、双缓冲成本规则与降级事实。
- `references/performance.md`：删除"优化手法"代码段与"测量方法"流程；保留四个预算、GPU 成本表、内存/磁盘/事件上限、量化对比与反模式，新增"超支信号"。
- `references/openos-files.md`、`hardware.md`、`components.md`、`transfer.md`、`integrations.md`：删除实现代码段与目录/文件结构建议，保留路径、API、限量、问题与错误文案。
- `templates/`：四个模板标注"一种可行写法，不是规定结构"。
- `README.md`：新增"设计原则"，同步内容表。
- 保留标准：删掉它会让模型更容易写错（事实）→ 保留；只是规定"怎么写"（处方/风格）→ 删除。分发内容仍不含 `api-docs/` 缓存。

## 1.0.1 — 2026-11-29

瘦身与去重 / Slimming and de-duplication。

- 删除多文件工程骨架（`templates/app/`）与 `scripts/new_app.ps1`：OC 程序以单文件为主，多文件+安装器属过度设计。
- 同步清理文档：README 去掉 `app/` 与"项目脚手架"条目；`references/openos-files.md` 的安装章节改为"单文件优先 + 启动器问题"，多文件章节改为"何时需要拆文件"的判据（不再给目录模板）。
- `references/automation.md` 并入 `references/patterns.md` §11（自动化轮询闭环），减少重复。
- `references/hardware.md` 去掉与 `performance.md` 重复的内存/硬盘/预算表，改为交叉引用。
- `references/patterns.md` 开头明确：骨架是**一种可行写法**，不是标准结构；结构按任务自行组织，只需满足红线。

## 1.0.0 — 2026-11-29

首个可用版本 / First usable release。

**定位 / Positioning**

- 明确游戏内 OC 的主用途是**简单自动化**；通信只做**最简实用**，重活放外部。
  Reframed: in-game OC is for simple automation; communication stays minimal, heavy lifting goes outside.

**新增 / Added**

- `references/commands.md`：OpenOS 自带命令速查（78 条，含真实语法；`wget`/`lua`/`edit`/`rc`/`oppm`/`components`…），并把"能命令行解决就不写 Lua"提升为铁律。
- `references/transfer.md`：PC → OC 文件传输。含 GTNH `config/OpenComputers.cfg` 的 `internet.filteringRules` 实测默认值（默认 deny 私有网段）、最小放行改法、低性能影响要点（`wget -Q`）、失败文案对照、降级通道。
- `references/patterns.md`：增加最小主程序骨架与自动化轮询闭环。
- `references/hardware.md`：增加完整探测片段（`freeMemory` / VRAM / 色深）。
- `references/api.md`：增加 API 文档镜像的同步/检索流程。
- `templates/automation.lua`：简单轮询自动化模板。
- `templates/modem-client.lua`：最简通信客户端模板。

**移除 / Removed**

- 删除文件编辑器模板（`templates/file-editor.lua`）——游戏自带 `edit` 命令即可覆盖该需求。
- 移除 mock 烟测（`scripts/mock_oc.lua`、`scripts/smoke.lua`、`tests/`、`run_tests.ps1`）：OC 的组件/事件/预算在模拟环境里不准，改为只做语法检查 + 游戏内实测。
- 新增 `scripts/run_checks.ps1`（脚本 ASCII + `luac` 语法检查）。

**精简 / Slimmed**

- `SKILL.md` 从 16.3 KB 精简到 ~6 KB（每次对话都加载的部分），细节下沉到 `references/`，只在需要时读取。单次对话的上下文成本约降低 65%。

## 0.1.0 — 2026-11-29

- 初始版本：OpenComputers / OpenOS / GTNH 的 Lua 开发技能。
- 性能优先工作流：每 tick 预算、GPU 成本、内存/磁盘上限、轻量化红线。
- 模板：屏幕菜单、轻量行编辑器、modem 常驻服务、多文件工程骨架。
- 无 Minecraft 烟测：`mock_oc.lua` + `smoke.lua` + `tests/`（T1/T2/T3 与回归）。
- API 索引：按需克隆 `GTNotLeisure/OpenComputers-API-Docs`（CC BY-NC-SA 4.0，不随仓库分发）。
