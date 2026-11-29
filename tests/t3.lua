-- tests/t3.lua — 默认满配 T3（160x50/256 色、预算 1.5）回归
return function(Mock, skillDir)
  -- 菜单：应使用满分辨率，且成本在预算内
  local m = Mock.new({ w = 160, h = 50, tier = 3, depth = 8 })
  m:key(nil, 208)
  m:key(nil, 205)          -- 翻页 1 -> 2
  m:key(nil, 205)          -- 翻页 2 -> 3
  m:key("q", 16)
  m:interrupt()
  local ok, err = m:run(skillDir .. "templates/screen-menu.lua")
  assert(ok, "menu T3 crashed: " .. tostring(err))
  assert(#m:screenRow(1) == 160, "menu should use full 160 columns")
  assert(m:screenText():find("Network"), "page title missing")
  local budgetOk, msg = m:budgetOk(0.5)
  assert(budgetOk, "menu T3 budget: " .. msg)

  -- 编辑器：满分辨率下首帧与编辑、保存
  local e = Mock.new({
    w = 160, h = 50, tier = 3, depth = 8,
    files = { ["/home/note.txt"] = "alpha\nbeta\n" },
  })
  e:key("!", 0)
  e:key(nil, 31, true)     -- Ctrl+S
  e:key(nil, 16, true)     -- Ctrl+Q
  e:interrupt()
  local ok2, err2 = e:run(skillDir .. "templates/file-editor.lua")
  assert(ok2, "editor T3 crashed: " .. tostring(err2))
  assert(e:readFile("/home/note.txt") == "!alpha\nbeta", "editor T3 save mismatch")
  assert(#e:screenRow(1) == 160, "editor should use full 160 columns")
  local budgetOk2, msg2 = e:budgetOk(0.5)
  assert(budgetOk2, "editor T3 budget: " .. msg2)
  assert(e.stats.maxFrameCost < e.budget, "editor T3 exceeded one tick")

  return string.format("menu=%.3f editor=%.3f", m.stats.maxFrameCost, e.stats.maxFrameCost)
end
