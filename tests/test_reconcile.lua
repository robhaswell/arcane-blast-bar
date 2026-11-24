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

T.test("a nil read right after a cast doesn't wipe the new stack", function()
  local t = Tracker.New()
  t:Reconcile(50, { applications = 1, expirationTime = 60 }, false, isSecret) -- readable earlier
  t:Reconcile(70, nil, false, isSecret)
  t:OnCast(100)
  t:Reconcile(100.02, nil, false, isSecret)
  T.eq((t:State(100.02)), 1, "kept within the grace")
  t:Reconcile(101, nil, false, isSecret)
  T.eq((t:State(101)), 0, "cleared after it")
end)

T.test("a secret aura table is never compared", function()
  local t = Tracker.New()
  t:OnCast(100)
  local cmp = setmetatable({}, { __eq = function() error("compared a secret") end })
  t:Reconcile(100, cmp, true, function(v) return v == nil and false or rawequal(v, cmp) end)
  T.eq((t:State(100)), 1, "kept")
end)
