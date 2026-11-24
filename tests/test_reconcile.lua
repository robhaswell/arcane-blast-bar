local T = ...
local Tracker = T.load("Tracker.lua").Tracker

local SECRET = setmetatable({}, { __tostring = function() return "secret" end })
local function isSecret(v) return v == SECRET end

T.test("a readable aura is the truth and marks the aura readable", function()
  local t = Tracker.New()
  t:OnCast(100); t:OnCast(101); t:OnCast(102) -- cast counted after the aura had 2
  t:Reconcile(102, { applications = 2, expirationTime = 118 }, true, isSecret)
  T.eq((t:State(102)), 2, "stacks"); T.eq(t.auraReadable, true, "readable")
end)

T.test("secret values leave the cast count alone", function()
  local t = Tracker.New()
  t:OnCast(100); t:OnCast(101)
  t:Reconcile(101, { applications = SECRET, expirationTime = SECRET }, true, isSecret)
  t:Reconcile(101, SECRET, true, isSecret)
  T.eq((t:State(101)), 2, "stacks"); T.eq(t.auraReadable, nil, "not readable")
end)

T.test("nil read: ignored until the aura has been readable, and in combat", function()
  local t = Tracker.New()
  t:OnCast(100)
  t:Reconcile(100, nil, false, isSecret)
  T.eq((t:State(100)), 1, "never readable: kept")
  t:Reconcile(100.1, { applications = 1, expirationTime = 118 }, false, isSecret)
  t:Reconcile(101, nil, true, isSecret)
  T.eq((t:State(101)), 1, "in combat: kept")
  t:Reconcile(102, nil, false, isSecret)
  T.eq((t:State(102)), 0, "out of combat: gone")
end)
