# {{NAME}}

OpenComputers / OpenOS 程序骨架，由 `opencomputers-lua` 技能脚手架生成。

## 结构

```text
{{NAME}}/
  init.lua         入口（debug.getinfo 定位自身目录，载入配置/工具）
  config.lua       默认配置
  lib/util.lua     日志与格式化工具（不依赖 GPU）
  install.lua      安装到 /usr/bin/{{NAME}}/ 并写启动器
```

## 安装与运行

在项目目录（含 `install.lua` 的目录）执行：

```lua
install.lua
```

安装结果：

- 程序目录：`/usr/bin/{{NAME}}/`；
- 启动器：`/usr/bin/{{NAME}}.lua`（shell 按名字查找的是文件，不能只装目录）。

然后运行：

```lua
{{NAME}}
```

开机自启：在 `/home/.shrc` 追加一行 `{{NAME}}`（OpenOS shell 不支持 `&` 后台符号；需要常驻服务时改用 `/etc/rc.d/`）。

## 检查

```powershell
powershell -File scripts/check_lua.ps1 -Path <本项目目录>
```

只做 Lua 语法检查；运行行为在游戏内实测（本技能不提供 mock/烟测）。

## 如何运行 Lua 片段

OpenOS 的 shell 是命令解释器，不能直接粘 Lua 语句。先输入 `lua` 进入交互模式，或把片段写成 `.lua` 文件再执行。

## 性能提示

- 界面只在内容变化时重绘，避免整屏 `fill`；
- 日志写入有大小上限并轮转；
- 主循环用 `event.pull` 让出调度，满足 OC 的 5 秒超时约束。
