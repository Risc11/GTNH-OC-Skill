# {{NAME}}

OpenComputers / OpenOS 程序骨架，由 `opencomputers-lua` 技能脚手架生成。

## 结构

```text
{{NAME}}/
  init.lua         入口（debug.getinfo 定位自身目录，载入配置/工具）
  config.lua       默认配置
  lib/util.lua     日志与格式化工具（不依赖 GPU）
  install.lua      安装到 /usr/bin/{{NAME}}/ 并写启动器
  tests/           无 Minecraft 烟测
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

## 测试

```bash
lua53 tests/smoke.lua tests/app.lua
```

烟测使用模拟 OC 环境，检查启动、日志、屏幕操作预算；不替代游戏内实测。

## 性能提示

- 界面只在内容变化时重绘，避免整屏 `fill`；
- 日志写入有大小上限并轮转；
- 主循环用 `event.pull` 让出调度，满足 OC 的 5 秒超时约束。
