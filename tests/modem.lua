-- tests/modem.lua — modem 服务烟测：ping/pong、日志、预算
return function(Mock, skillDir)
  local m = Mock.new({ w = 80, h = 25, tier = 2, modem = true })
  m:modem(9000, "ping")
  m:modem(9000, "get")
  m:interrupt()

  local ok, err = m:run(skillDir .. "templates/modem-service.lua")
  assert(ok, "service crashed: " .. tostring(err))

  local pong, status = false, false
  for _, s in ipairs(m.sent) do
    if s.port == 9000 and s.args[1] == "pong" then pong = true end
    if s.port == 9000 and s.args[1] == "status" then status = true end
  end
  assert(pong, "没有回复 pong")
  assert(status, "没有回复 status")
  assert(m:readFile("/home/modem-service.log"), "没有写日志")

  local budgetOk, msg = m:budgetOk(0.5)
  assert(budgetOk, "单帧预算超限: " .. msg)
  return string.format("sent=%d maxCost=%.4f", #m.sent, m.stats.maxFrameCost)
end
