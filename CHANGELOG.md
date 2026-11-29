# Changelog

## 1.0.1 — 2026-11-29

瘦身与去重 / Slimming and de-duplication。

- 删除多文件工程骨架（`templates/app/`）与 `scripts/new_app.ps1`：OC 程序以单文件为主，多文件+安装器属过度设计。
- 同步清理文档：README 去掉 `app/` 与"项目脚手架"条目；`references/openos-files.md` 的安装章节改为"单文件优先 + 启动器坑"，多文件章节改为"何时才值得拆文件"的判据（不再给目录模板）。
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
