-- tests/regressions.lua — 复核问题的回归测试：
-- 新建文件、keys.back、Ctrl+Q 二次确认、安装器启动器、bitblt 按源页计费。
return function(Mock, skillDir)
  -- 1) 编辑器打开不存在的文件：必须能创建并保存
  local e = Mock.new({ files = {} })
  e:key("h", 0)
  e:key("i", 0)
  e:key(nil, 31, true)   -- Ctrl+S
  e:key(nil, 16, true)   -- Ctrl+Q
  e:interrupt()
  local ok1, err1 = e:run(skillDir .. "templates/file-editor.lua", { "/home/new.txt" })
  assert(ok1, "editor new-file crashed: " .. tostring(err1))
  assert(e:readFile("/home/new.txt") == "hi", "new file not saved: " .. tostring(e:readFile("/home/new.txt")))

  -- 2) 退格键名是 keys.back（0x0E）
  local b = Mock.new({ files = { ["/home/note.txt"] = "abc" } })
  b:key("x", 0)
  b:key(nil, 14)         -- back
  b:key(nil, 31, true)
  b:key(nil, 16, true)
  b:interrupt()
  local ok2, err2 = b:run(skillDir .. "templates/file-editor.lua")
  assert(ok2, "editor backspace crashed: " .. tostring(err2))
  assert(b:readFile("/home/note.txt") == "abc", "backspace did not remove x: " .. tostring(b:readFile("/home/note.txt")))

  -- 3) 脏文件按两次 Ctrl+Q：第二次必须退出且不保存
  local d = Mock.new({ files = { ["/home/note.txt"] = "keep" } })
  d:key("z", 0)
  d:key(nil, 16, true)   -- 第一次：提示未保存
  d:key(nil, 16, true)   -- 第二次：放弃退出
  d:key("q", 16)         -- 退出后的事件不应被处理
  d:interrupt()
  local ok3, err3 = d:run(skillDir .. "templates/file-editor.lua")
  assert(ok3, "editor quit crashed: " .. tostring(err3))
  assert(d:readFile("/home/note.txt") == "keep", "discard should not modify file")

  -- 4) 安装器：多文件工程必须写文件启动器 /usr/bin/<name>.lua
  local inst = Mock.new({
    cwd = "/opt/app",
    files = {
      ["/opt/app/init.lua"] = "-- app",
      ["/opt/app/config.lua"] = "return {}",
      ["/opt/app/lib/util.lua"] = "return {}",
    },
  })
  local ok4, err4 = inst:run(skillDir .. "templates/app/install.lua", { "demo" })
  assert(ok4, "install crashed: " .. tostring(err4))
  local launcher = inst:readFile("/usr/bin/demo.lua")
  assert(launcher, "launcher missing")
  assert(launcher:find('dofile%("/usr/bin/demo/init.lua"%)'), "launcher content: " .. tostring(launcher))
  assert(inst:readFile("/usr/bin/demo/init.lua"), "installed init.lua missing")

  -- 5) bitblt 收费按源页整页面积，而不是 blit 矩形
  local g = Mock.new({ tier = 2 })
  local gpu = g:gpuProxy()
  local page = assert(gpu.allocateBuffer(80, 25))
  gpu.setActiveBuffer(page)
  gpu.fill(1, 1, 80, 25, "#")
  gpu.setActiveBuffer(0)
  gpu.bitblt(0, 1, 1, 5, 2, page, 1, 1)   -- 只复制 5x2，但仍应≈整页成本 1.0
  assert(g.stats.frameCost > 0.9, "bitblt cost should use full source page: " .. tostring(g.stats.frameCost))

  return "regressions ok"
end
