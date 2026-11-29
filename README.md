# GTNH-OC-Skill · opencomputers-lua

[中文](#中文) · [English](#english)

OpenComputers / OpenOS / GTNH 的 Lua 开发技能（DSH skill）。
A DSH skill for OpenComputers / OpenOS / GTNH Lua development.

**当前版本 / Current version:** `1.0.0` — 见 [Releases](https://github.com/Risc11/GTNH-OC-Skill/releases) 下载 `OCskill-v1.0.0.zip`。

---

## 中文

### 这是什么

给 AI 用的 **OpenComputers（OC / OpenOS / GTNH 整合包）Lua 开发技能**。核心原则是**先按性能预算选实现，再写代码**，并且**能用游戏自带命令解决就不写 Lua**。

### 内容

```text
SKILL.md              技能入口（每次对话加载，已精简到 ~6 KB）
references/           按需查阅的完整参考
  commands.md         OpenOS 自带命令速查（78 条，wget/lua/edit/rc/oppm…）
  performance.md      每 tick 预算、GPU 成本、优化手法
  hardware.md         各档位硬件参数、探测与降级
  api.md              API 签名 + API 文档同步/检索流程
  transfer.md         PC → OC 传文件（wget、配置放行、失败文案）
  automation.md       自动化约束（状态机、返回检查、退避、看门狗）
  patterns.md         主循环/服务骨架、协议、配置、日志、错误处理
  openos-files.md     文件系统、流、原子保存、安装与自启
  ui.md               GPU/term 绘制、触摸、脏区重绘、双缓冲
  components.md       组件能力与开销
  integrations.md     AE2/GT/IC2 等第三方组件
templates/            可直接用的模板
  screen-menu.lua     触摸菜单（脏区重绘）
  automation.lua      简单轮询自动化（红石/机器/AE）
  modem-service.lua   modem 服务端
  modem-client.lua    modem 最简客户端
  app/                多文件工程骨架（含安装器）
scripts/              语法检查、项目脚手架、API 文档同步与检索
```

### 安装

提示词：

> 克隆 [Risc11/GTNH-OC-Skill](https://github.com/Risc11/GTNH-OC-Skill) 并安装为 skill。

或从 [Releases](https://github.com/Risc11/GTNH-OC-Skill/releases) 下载压缩包：

| 包 | 内容 | 用途 |
|---|---|---|
| `opencomputers-lua.zip` | **纯 skill 包**：`SKILL.md` + `references/` + `templates/` + `scripts/` | 解压到 skill 目录即可用（推荐） |
| `OCskill-v1.0.0.zip` | 完整发布包：上述内容 + `README.md` / `CHANGELOG.md` / `LICENSE` / 第三方声明 | 想一起看文档、许可证时用 |

解压后目录名为 `opencomputers-lua/`，直接放进 skill 目录即可。

### 用法示例

- “用 OC 写一个屏幕三页触摸菜单，要求低负载。”
- “写一个简单自动化：检测红石输入，满足条件就驱动红石输出。”
- “把 PC 上的脚本导进 OC 电脑，越简单越好。”
- “两台 OC 电脑做最简 modem 通信，写服务端和客户端。”
- “这个 OC 程序卡顿/红屏，帮我排查。”

### 检查

```powershell
powershell -File scripts/run_checks.ps1 -LuaBin <Lua5.3目录>
```

只做脚本 ASCII 与 Lua 语法检查；**不做 mock/烟测**，运行行为以游戏内实测为准。

### 许可

本仓库代码：[MIT](LICENSE)。第三方 API 文档（运行时按需克隆，不随仓库分发）：CC BY-NC-SA 4.0，见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。

---

## English

### What this is

A **DSH skill for OpenComputers (OC / OpenOS / GTNH) Lua development**. Its core rule is **pick the implementation from the performance budget first, then write code** — and **prefer the in-game built-in commands over writing Lua**.

OC computers are resource-constrained: a per-tick call budget, KB-scale RAM, MB-scale disks, a limited number of screen operations per tick, and a hard 5-second watchdog. This skill encodes those limits as checklists, red lines, and ready-to-adapt templates.

### Contents

```text
SKILL.md              Skill entry point (loaded every turn, slimmed to ~6 KB)
references/           Full references, read on demand
  commands.md         Built-in OpenOS commands (78: wget/lua/edit/rc/oppm…) 
  performance.md      Per-tick budget, GPU cost model, optimization
  hardware.md         Hardware tiers, probing, graceful degradation
  api.md              Verified API signatures + API doc sync/search flow
  transfer.md         PC → OC file transfer (wget, config allow-list, errors)
  automation.md       Automation constraints (state machine, return checks, backoff)
  patterns.md         Main-loop/service skeletons, protocol, config, logging
  openos-files.md     Filesystem, streams, atomic save, install, autostart
  ui.md               GPU/term drawing, touch, dirty-region redraw, double buffering
  components.md       Component capabilities and costs
  integrations.md     3rd-party mods (AE2/GT/IC2/…)
templates/            Ready-to-use templates
  screen-menu.lua     Touch menu with dirty-region redraw
  automation.lua      Simple polling automation (redstone/machine/AE)
  modem-service.lua   Modem server
  modem-client.lua    Minimal modem client
  app/                Multi-file project skeleton (with installer)
scripts/              Syntax check, scaffolding, API doc sync and search
```

### Install

Prompt:

> Clone [Risc11/GTNH-OC-Skill](https://github.com/Risc11/GTNH-OC-Skill) and install it as a skill.

Or download a package from [Releases](https://github.com/Risc11/GTNH-OC-Skill/releases):

| Package | Contents | Use |
|---|---|---|
| `opencomputers-lua.zip` | **Skill-only**: `SKILL.md` + `references/` + `templates/` + `scripts/` | Extract into your skills dir (recommended) |
| `OCskill-v1.0.0.zip` | Full release: the above plus `README.md` / `CHANGELOG.md` / `LICENSE` / third-party notices | When you also want the docs and license |

Both extract to a top-level `opencomputers-lua/` folder — drop it into your skills directory.

### Example prompts

- “Write a low-overhead three-page touch menu for OC.”
- “Write a simple automation: watch redstone input, drive redstone output.”
- “Copy a file from my PC into an OC computer, as simply as possible.”
- “Build the simplest possible modem link between two OC computers.”
- “This OC program lags / red-screens — help me debug it.”

### Checks

```powershell
powershell -File scripts/run_checks.ps1 -LuaBin <Lua5.3 dir>
```

Script hygiene (ASCII) plus `luac` syntax check only. There is **no mock/smoke test layer** — runtime behavior is verified in-game.

### License

Repository code: [MIT](LICENSE). Third-party API docs (cloned on demand at runtime, never redistributed): CC BY-NC-SA 4.0, see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
