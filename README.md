# GTNH-OC-Skill · opencomputers-lua

[中文](#中文) · [English](#english)

OpenComputers / OpenOS / GTNH 的 Lua 开发技能（DSH skill）。
A DSH skill for OpenComputers / OpenOS / GTNH Lua development.

**当前版本 / Current version:** `1.1.2` — 发布包见 [Releases](https://github.com/Risc11/GTNH-OC-Skill/releases)，解压后把 `opencomputers-lua/` 放进 skill 目录即可。

---

## 中文

### 这是什么

**OpenComputers（OC / OpenOS / GTNH 整合包）Lua 开发技能**。

### 设计原则

- 只提供三类内容：**事实**（API、预算、命令、常见问题）、**硬约束**（违反会失败）、**可选项**（按需求升级）。
- 不规定实现方向：没有必须照抄的骨架、代码风格或目录结构；简单需求不需要状态机、配置层、日志轮转。
- 保留标准：删掉它会让模型更容易写错（事实）→ 保留；只是规定"怎么写"（处方/风格）→ 不收。

### 写作规范

- 术语统一：OpenComputers（OC）、OpenOS、GTNH、因特网卡（Internet Card）、配置项、实测、参考实现、可选。
- 句式：事实用陈述句；建议用“建议 / 可 / 宜”；避免第二人称和口语（坑、翻车、红屏、别、其实）。
- 格式：中英文之间加空格；命令、路径、API 用行内代码；每个 reference 只写事实与边界，不规定实现风格。
- 版本：README、CHANGELOG、release tag 三处保持一致。

### 内容

```text
SKILL.md              技能入口：优先级、事实速记、适用判据、最小配方、硬约束
references/           按需查阅的事实与边界
  commands.md         OpenOS 自带命令速查（78 条，wget/lua/edit/rc/oppm…）
  performance.md      四个预算、GPU 成本表、内存/磁盘/事件上限、反模式
  hardware.md         各档位参数、探测与降级事实
  api.md              API 签名与行为、版本差异
  transfer.md         PC → OC 传文件（wget、配置放行、错误文案）
  transfer-lan.md     局域网多文件链路（清单、两段式安装、URL 转义、`.part` 替换、自检）
  remote-control.md   远端控制（PC 命令桥 + OC agent，可选模式）
  patterns.md         自动化/通信的事实、边界、常见场景、反模式
  openos-files.md     文件系统 API、路径、自启、断电安全
  ui.md               GPU/term 事实、事件签名、成本与降级
  components.md       组件方法清单与开销
  integrations.md     AE2/GT/IC2 等第三方组件
templates/            可选示例（菜单、自动化、modem、局域网同步/自检、远端 agent）
scripts/              语法检查、API 文档同步与检索
tests/manual/         维护者自检（游戏内事实校验，不随发布包分发）
```

### 安装

提示词：

> 克隆 https://github.com/Risc11/GTNH-OC-Skill 并安装为 skill。

或从 [Releases](https://github.com/Risc11/GTNH-OC-Skill/releases) 下载发布包，解压后得到 `opencomputers-lua/` 目录，放进 skill 目录即可。

### 用法示例

- “用 OC 写一个屏幕三页触摸菜单，要求低负载。”
- “写一个简单自动化：检测红石输入，满足条件就驱动红石输出。”
- “把 PC 上的脚本导进 OC 电脑，越简单越好。”
- “两台 OC 电脑做最简 modem 通信，写服务端和客户端。”
- “这个 OC 程序卡顿/报错，帮我排查。”

### 检查

```powershell
powershell -File scripts/run_checks.ps1 -LuaBin <Lua5.3目录>
```

只做脚本 ASCII 与 Lua 语法检查；运行行为以游戏内实测为准。

维护者自检（需游戏内 OC）：

```lua
-- 把 tests/manual/oc_facts.lua 通过 wget 或 DLink 放进游戏内路径
oc_facts
```

期望输出 `RESULT: N passed, 0 failed`。该脚本用于校验 `references/` 中的关键事实，不随发布包分发。

### 许可

本仓库代码：[MIT](LICENSE)。第三方 API 文档（运行时按需克隆，不随仓库分发）：CC BY-NC-SA 4.0，见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。

---

## English

### What this is

A **DSH skill for OpenComputers (OC / OpenOS / GTNH) Lua development**.

### Design principles

- Only three kinds of content: **facts** (APIs, budgets, commands, common issues), **hard constraints** (violate them and the program fails), and **optional choices** (upgrade per need).
- No prescribed direction: no mandatory skeleton, code style, or directory layout; simple needs do not call for a state machine, config layer, or log rotation.
- Keep rule: if removing it makes the model more likely to write wrong code (a fact) → keep; if it only dictates *how* to write (a prescription/style) → drop.

### Writing conventions

- Terms: OpenComputers (OC), OpenOS, GTNH, Internet Card, config option, measured, reference implementation, optional.
- Sentences: state facts in the declarative form; use "should / can" for recommendations; avoid second person and colloquialisms.
- Format: space between CJK and Latin text; code for commands, paths, and APIs; each reference contains facts and boundaries only.
- Version: keep README, CHANGELOG, and the release tag in sync.

### Contents

```text
SKILL.md              Entry: priorities, quick facts, task routing, minimal recipes, hard constraints
references/           Facts and boundaries, read on demand
  commands.md         Built-in OpenOS commands (78: wget/lua/edit/rc/oppm…)
  performance.md      Four budgets, GPU cost tables, memory/disk/event limits, anti-patterns
  hardware.md         Hardware tiers, probing, degradation facts
  api.md              API signatures and behavior, version differences
  transfer.md         PC → OC file transfer (wget, config allow-list, error messages)
  transfer-lan.md     LAN multi-file sync (manifest, two-stage install, URL escaping, .part replace, self-check)
  remote-control.md   Remote control (PC command bridge + OC agent, optional)
  patterns.md         Automation/communication facts, boundaries, scenarios, anti-patterns
  openos-files.md     Filesystem API, paths, autostart, power-loss safety
  ui.md               GPU/term facts, event signatures, cost and degradation
  components.md       Component methods and costs
  integrations.md     3rd-party mods (AE2/GT/IC2/…)
templates/            Optional examples (menu, automation, modem, LAN sync/self-check, remote agent)
scripts/              Syntax check, API doc sync and search
tests/manual/         Maintainer in-game fact checks (not included in release packages)
```

### Install

Prompt:

> Clone https://github.com/Risc11/GTNH-OC-Skill and install it as a skill.

Or download the release package from [Releases](https://github.com/Risc11/GTNH-OC-Skill/releases), extract it, and drop the resulting `opencomputers-lua/` folder into the skills directory.

### Example prompts

- “Write a low-overhead three-page touch menu for OC.”
- “Write a simple automation: watch redstone input, drive redstone output.”
- “Copy a file from my PC into an OC computer, as simply as possible.”
- “Build the simplest possible modem link between two OC computers.”
- “This OC program lags or reports errors — help me debug it.”

### Checks

```powershell
powershell -File scripts/run_checks.ps1 -LuaBin <Lua5.3 dir>
```

Script hygiene (ASCII) plus `luac` syntax check only — runtime behavior is verified in-game.

Maintainer check (requires an in-game OC):

```lua
-- Copy tests/manual/oc_facts.lua into the game via wget or DLink
oc_facts
```

Expected output: `RESULT: N passed, 0 failed`. The script checks key facts in `references/` and is not included in release packages.

### License

Repository code: [MIT](LICENSE). Third-party API docs (cloned on demand at runtime, never redistributed): CC BY-NC-SA 4.0, see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
