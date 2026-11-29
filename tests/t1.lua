-- tests/t1.lua — T1（50x16、2 色、预算 0.5）回归：模板必须可跑且不超预算
return function(Mock, skillDir)
  -- 菜单：T1 下无颜色降级，首帧成本应低于半个 tick
  local m = Mock.new({ w = 50, h = 16, tier = 1, depth = 1 })
  m:key(nil, 208)
  m:key("q", 16)
  m:interrupt()
  local ok, err = m:run(skillDir .. "templates/screen-menu.lua")
  assert(ok, "menu T1 crashed: " .. tostring(err))
  local budgetOk, msg = m:budgetOk(0.5)
  assert(budgetOk, "menu T1 budget: " .. msg)

  -- 编辑器：小文件首帧 + 保存
  local e = Mock.new({
    w = 50, h = 16, tier = 1, depth = 1,
    files = { ["/home/note.txt"] = "a\nb\n" },
  })
  e:key("x", 0)
  e:key(nil, 31, true)   -- Ctrl+S
  e:key(nil, 16, true)   -- Ctrl+Q
  e:interrupt()
  local ok2, err2 = e:run(skillDir .. "templates/file-editor.lua")
  assert(ok2, "editor T1 crashed: " .. tostring(err2))
  assert(e:readFile("/home/note.txt") == "xa\nb", "editor T1 save mismatch")
  local budgetOk2, msg2 = e:budgetOk(0.5)
  assert(budgetOk2, "editor T1 budget: " .. msg2)

  -- 满屏文件：首帧一次性写满一屏，但绝不能超过 1 个 tick 预算
  local big = {}
  for i = 1, 30 do big[i] = "line " .. i end
  local f = Mock.new({
    w = 50, h = 16, tier = 1, depth = 1,
    files = { ["/home/big.txt"] = table.concat(big, "\n") },
  })
  f:key(nil, 16, true)
  f:interrupt()
  local ok3, err3 = f:run(skillDir .. "templates/file-editor.lua", { "/home/big.txt" })
  assert(ok3, "editor T1 big crashed: " .. tostring(err3))
  assert(f.stats.maxFrameCost <= f.budget, "editor T1 big exceeded tick budget: " .. f.stats.maxFrameCost)

  return string.format("menu=%.3f editor=%.3f big=%.3f",
    m.stats.maxFrameCost, e.stats.maxFrameCost, f.stats.maxFrameCost)
end
