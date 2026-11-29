-- tests/editor.lua — 文件编辑器烟测：插入、Ctrl+S 保存、Ctrl+Q 退出
return function(Mock, skillDir)
  local m = Mock.new({
    w = 80, h = 25, tier = 2,
    files = { ["/home/note.txt"] = "hello\nworld\n" },
  })
  m:key("!", 0)            -- 在 1:1 插入
  m:key(nil, 31, true)     -- Ctrl+S
  m:key(nil, 16, true)     -- Ctrl+Q（已保存，直接退出）
  m:interrupt()

  local ok, err = m:run(skillDir .. "templates/file-editor.lua")
  assert(ok, "editor crashed: " .. tostring(err))

  local saved = m:readFile("/home/note.txt")
  assert(saved == "!hello\nworld", "保存内容不符: " .. tostring(saved))
  assert(not m:readFile("/home/note.txt.tmp"), "临时文件未清理")

  local budgetOk, msg = m:budgetOk(0.5)
  assert(budgetOk, "单帧预算超限: " .. msg)
  return string.format("frames=%d maxCost=%.4f", m.stats.frames, m.stats.maxFrameCost)
end
