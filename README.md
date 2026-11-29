# opencomputers-lua

OpenComputers / OpenOS / GTNH 的 Lua 开发技能（DSH skill）：先按机器性能选型，再写轻量、低负载的 OC 程序。

## 安装

提示词：

> 克隆 [Risc11/GTNH-OC-Skill](https://github.com/Risc11/GTNH-OC-Skill) 并安装为 skill。

装好后直接对话即可。

## 用法

直接描述需求：

- “用 OC 写一个屏幕三页触摸菜单，要求低负载。”
- “写一个 OpenOS 轻量文件编辑器，Ctrl+S 保存。”
- “两台 OC 电脑做 modem 心跳，写服务端和客户端。”
- “这个 OC 程序卡顿/红屏，帮我排查。”

## 其他

默认按**满配 T3 OC 机器**设计与写文件；若是低配或其他组件，请在提示词中写明。

## 目录结构

```text
SKILL.md       技能入口（工作流 / 性能 / 红线）
references/    性能、硬件、API、文件、UI、组件、集成参考
templates/     菜单、编辑器、modem 服务、工程骨架
scripts/       Lua 检查、mock 烟测、脚手架、API 同步与检索
tests/         烟测（T1/T2/T3、bug 回归）
```

## 测试

```powershell
powershell -File scripts/run_tests.ps1 -LuaBin <Lua5.3目录>
```

覆盖 T1/T2/T3 模板、编辑器、modem 服务与回归用例。

## API 文档

首次查 API 会自动克隆 [GTNotLeisure/OpenComputers-API-Docs](https://github.com/GTNotLeisure/OpenComputers-API-Docs) 到 `api-docs/`，之后本地查询；该目录不提交。

该文档采用 **CC BY-NC-SA 4.0**：本仓库只按需克隆、不打包/不分发；使用或转载其内容需**署名**、**非商业**、**相同方式共享**。

## 许可证

- 本仓库代码：[MIT](LICENSE)。
- 第三方 API 文档：CC BY-NC-SA 4.0，详见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)；本仓库不分发其内容。
