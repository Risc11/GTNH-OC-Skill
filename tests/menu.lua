-- tests/menu.lua — 触摸/键盘菜单烟测
return function(Mock, skillDir)
  local m = Mock.new({ w = 80, h = 25, tier = 2 })
  m:key(nil, 208)          -- down
  m:key(nil, 208)          -- down
  m:touch(5, 3)            -- 点第 1 项
  m:key(nil, 205)          -- right：翻页
  m:key("q", 16)           -- 退出
  m:interrupt()

  local ok, err = m:run(skillDir .. "templates/screen-menu.lua")
  assert(ok, "menu crashed: " .. tostring(err))

  local text = m:screenText()
  assert(text:find("Files"), "换页后的标题未渲染")
  assert(m.stats.calls.set and m.stats.calls.set >= 5, "没有绘制调用")

  local budgetOk, msg = m:budgetOk(0.5)
  assert(budgetOk, "单帧预算超限: " .. msg)

  -- 单帧屏幕操作应远少于"整屏重画"的 25 次
  assert(m.stats.maxFrameCost < m.budget * 0.5, "每帧成本过高")
  return string.format("frames=%d maxCost=%.4f", m.stats.frames, m.stats.maxFrameCost)
end
