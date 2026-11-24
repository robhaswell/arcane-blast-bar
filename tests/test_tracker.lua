local T = ...
local Tracker = T.load("Tracker.lua").Tracker

T.test("first cast starts an 18 s window at 1 stack", function()
  local t = Tracker.New()
  t:OnCast(100)
  local s, left, total = t:State(100)
  T.eq(s, 1, "stacks"); T.near(left, 18, "left"); T.eq(total, 18, "total")
end)

T.test("later casts add stacks without extending the window", function()
  local t = Tracker.New()
  t:OnCast(100); t:OnCast(101.5); t:OnCast(110)
  local s, left = t:State(110)
  T.eq(s, 3, "stacks"); T.near(left, 8, "left")
end)

T.test("stacks cap at 4", function()
  local t = Tracker.New()
  for i = 0, 5 do t:OnCast(100 + i) end
  T.eq((t:State(106)), 4, "stacks")
end)

T.test("stacks fall off 18 s after the first cast", function()
  local t = Tracker.New()
  t:OnCast(100); t:OnCast(110)
  T.eq((t:State(117.99)), 2, "just before")
  T.eq((t:State(118)), 0, "at expiry")
  T.eq(t:Expire(118), true, "expire reports a change")
  T.eq(t.stacks, 0, "cleared")
end)

T.test("a cast after expiry starts a new window", function()
  local t = Tracker.New()
  t:OnCast(100); t:OnCast(101)
  t:OnCast(120)
  local s, left = t:State(120)
  T.eq(s, 1, "stacks"); T.near(left, 18, "left")
end)

T.test("a readable aura corrects the cast count and expiry", function()
  local t = Tracker.New()
  t:OnCast(100); t:OnCast(101); t:OnCast(102)
  t:OnAura(103, true, 2, 117.5)
  local s, left = t:State(103)
  T.eq(s, 2, "stacks"); T.near(left, 14.5, "left")
end)

T.test("an aura at one stack may report 0 applications", function()
  local t = Tracker.New()
  t:OnAura(100, true, 0, 118)
  T.eq((t:State(100)), 1, "stacks")
end)

T.test("the aura's re-stamped duration doesn't matter: total stays 18", function()
  local t = Tracker.New()
  t:OnCast(100); t:OnCast(102); t:OnCast(110) -- 3rd stack: the game re-stamps the duration
  t:OnAura(110, true, 3, 118)                -- expiry unchanged
  local s, left, total = t:State(110)
  T.eq(s, 3, "stacks"); T.near(left, 8, "left"); T.eq(total, 18, "total")
end)

T.test("the aura gone clears the stacks", function()
  local t = Tracker.New()
  t:OnCast(100); t:OnCast(101)
  t:OnAura(105, false)
  T.eq((t:State(105)), 0, "stacks")
end)

T.test("an aura without an expiry keeps the cast window", function()
  local t = Tracker.New()
  t:OnCast(100)
  t:OnAura(101, true, 2, nil)
  local s, left = t:State(101)
  T.eq(s, 2, "stacks"); T.near(left, 17, "left")
end)
