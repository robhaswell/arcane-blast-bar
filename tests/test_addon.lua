-- Loads the whole addon against stubbed game (and EllesmereUI) APIs and drives it through
-- events: catches Lua errors and checks the wiring, not pixels.
local T = ...

local function mock(kind)
  local o = { kind = kind, scripts = {}, events = {}, shown = kind ~= "frame", points = 0 }
  return setmetatable(o, { __index = function(self, k)
    -- Any widget method we don't model is a no-op; plain fields stay nil.
    if type(k) == "string" and k:match("^%u") then return function() end end
  end })
end

local function newObject(kind)
  local o = mock(kind)
  o.SetScript = function(self, k, fn) self.scripts[k] = fn end
  o.GetScript = function(self, k) return self.scripts[k] end
  o.HookScript = o.SetScript
  o.RegisterEvent = function(self, e) self.events[e] = true end
  o.RegisterUnitEvent = function(self, e) self.events[e] = true end
  o.Show = function(self)
    local was = self.shown
    self.shown = true
    if not was and self.scripts.OnShow then self.scripts.OnShow(self) end
  end
  o.Hide = function(self)
    local was = self.shown
    self.shown = false
    if was and self.scripts.OnHide then self.scripts.OnHide(self) end
  end
  o.SetParent = function(self, p) self.parent = p end
  o.GetParent = function(self) return self.parent end
  o.SetShown = function(self, v) self.shown = v and true or false end
  o.IsShown = function(self) return self.shown end
  o.IsVisible = function(self) return self.shown end
  o.CreateTexture = function() return newObject("texture") end
  o.CreateFontString = function()
    local fs = newObject("fontstring")
    fs.SetText = function(self, t) self.text = t end
    fs.SetFont = function(self, font, size) self.font, self.size = font, size end
    return fs
  end
  o.GetFrameLevel = function() return 1 end
  o.GetPoint = function() return "CENTER", nil, "CENTER", 0, 0 end
  o.SetMinMaxValues = function(self, a, b) self.min, self.max = a, b end
  o.SetValue = function(self, v) self.value = v end
  o.GetStatusBarTexture = function(self)
    self.fill = self.fill or newObject("texture")
    return self.fill
  end
  return o
end

local function setupGame(env)
  _G.UIParent = newObject("frame")
  _G.STANDARD_TEXT_FONT = "font"
  _G.CreateFrame = function(kind) return newObject(kind == "StatusBar" and "statusbar" or "frame") end
  _G.GetTime = function() return env.now end
  _G.UnitClass = function() return "Mage", env.class end
  _G.UnitAffectingCombat = function() return env.combat end
  _G.issecretvalue = function(v) return v == env.SECRET end
  _G.C_UnitAuras = {
    GetPlayerAuraBySpellID = function(id)
      T.eq(id, 400573, "aura id")
      return env.aura
    end,
    GetAuraDataByAuraInstanceID = function() error("Auras cannot be accessed when secret while tainted") end,
  }
  _G.C_Spell = {
    GetSpellName = function(id) return env.names[id] end,
    GetSpellTexture = function() return 135735 end,
  }
  env.timers = {}
  _G.C_Timer = { After = function(_, fn) env.timers[#env.timers + 1] = fn end }
  _G.Enum = { StatusBarInterpolation = { ExponentialEaseOut = 1 } }
  _G.SlashCmdList = {}
  _G.ArcaneBlastBarDB = nil
  _G.ArcaneBlastBarDebug = nil
  _G.date = os.date
  _G.EllesmereUI = nil
  _G.EllesmereUIDB = nil
  _G.print = function(...) env.printed[#env.printed + 1] = table.concat({ ... }, " ") end
end

local FILES = { "Tracker.lua", "Settings.lua", "Bar.lua", "Debug.lua", "Core.lua", "EllesmereUIPlugin.lua" }

local function boot(opts)
  local env = { now = 1000, class = opts.class or "MAGE", combat = false, names = { [400574] = "Arcane Blast", [1239700] = "Arcane Blast", [133] = "Fireball" }, SECRET = {}, printed = {} }
  setupGame(env)
  if opts.eui then _G.EllesmereUI = opts.eui end
  local ns = {}
  for _, f in ipairs(FILES) do T.load(f, ns) end
  env.ns = ns
  env.fire = function(event, ...)
    ns.core:GetScript("OnEvent")(ns.core, event, ...)
  end
  env.runTimers = function()
    local list = env.timers
    env.timers = {}
    for _, fn in ipairs(list) do fn() end
  end
  env.fire("PLAYER_LOGIN")
  env.fire("PLAYER_ENTERING_WORLD")
  return env
end

local realPrint = print

T.test("standalone: casts show the bar with stacks and time", function()
  local env = boot({})
  local fr = env.ns.Bar.frame
  T.eq(fr.shown, false, "hidden at 0 stacks")
  env.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 400574)
  env.runTimers()
  T.eq(fr.shown, true, "shown after a cast")
  T.eq(fr.stacksText.text, "1", "1 stack shows")
  env.now = 1001.5
  env.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 1239700)
  env.ns.OnUpdate(nil, 0.05)
  T.eq(fr.stacksText.text, "2", "2 stacks")
  T.eq(fr.bar.max, 18, "time fill max is 18")
  T.near(fr.bar.value, 16.5, "fill is time left")
  env.now = 1018
  env.ns.OnUpdate(nil, 0.05)
  T.eq(fr.shown, false, "gone at 18 s")
  T.eq(env.ns.core:GetScript("OnUpdate"), nil, "stops ticking")
  _G.print = realPrint
end)

T.test("standalone: other spells, other units and secret IDs are ignored", function()
  local env = boot({})
  env.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 133)
  env.fire("UNIT_SPELLCAST_SUCCEEDED", "target", "g", 400574)
  env.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", env.SECRET)
  T.eq(env.ns.tracker.stacks, 0, "no stacks")
  env.names[999] = "Arcane Blast"
  env.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 999)
  T.eq(env.ns.tracker.stacks, 1, "unknown rank matched by name")
  _G.print = realPrint
end)

T.test("standalone: a readable aura corrects the count on the next frame", function()
  local env = boot({})
  env.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 400574)
  env.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 400574)
  env.aura = { applications = 1, expirationTime = 1018 }
  env.runTimers()
  T.eq(env.ns.tracker.stacks, 1, "aura wins")
  env.aura = nil
  env.now = env.now + 1 -- past the cast grace
  env.fire("UNIT_AURA", "player")
  T.eq(env.ns.tracker.stacks, 0, "aura gone out of combat")
  _G.print = realPrint
end)

T.test("standalone: death clears, non-mage stays idle", function()
  local env = boot({})
  env.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 400574)
  env.fire("PLAYER_DEAD")
  T.eq(env.ns.tracker.stacks, 0, "cleared")
  local w = boot({ class = "WARRIOR" })
  T.eq(w.ns.core.events.UNIT_SPELLCAST_SUCCEEDED, nil, "no cast events for a warrior")
  _G.print = realPrint
end)

T.test("standalone: slash commands", function()
  local env = boot({})
  SlashCmdList.ARCANEBLASTBAR("preview")
  T.eq(env.ns.Bar.frame.shown, true, "preview shows")
  T.eq(env.ns.Bar.frame.stacksText.text, "3", "preview stacks")
  SlashCmdList.ARCANEBLASTBAR("preview")
  T.eq(env.ns.Bar.frame.shown, false, "preview off")
  ArcaneBlastBarDB.width = 50
  SlashCmdList.ARCANEBLASTBAR("reset")
  T.eq(ArcaneBlastBarDB.width, 270, "reset")
  SlashCmdList.ARCANEBLASTBAR("")
  T.eq(#env.printed > 0, true, "usage printed without EllesmereUI")
  _G.print = realPrint
end)

local function euiStub(state)
  local W = {}
  function W:SectionHeader(_, text) state.rows[#state.rows + 1] = { header = text }; return newObject("frame"), 40 end
  function W:DualRow(_, _, l, r) state.rows[#state.rows + 1] = { l, r }; return newObject("frame"), 50 end
  function W:WideButton(_, text, _, onClick) state.buttons[text] = onClick; return newObject("frame"), 40 end
  local E = {
    Widgets = W,
    RegisterPlugin = function(id, spec) state.pluginId, state.spec = id, spec; return true end,
    OpenPlugin = function(id) state.opened = id; return true end,
    IsSearchPrebuild = function() return state.prebuild end,
    MakeUnlockElement = function(o) return o end,
    IsUnlockAnchored = function() return state.anchored end,
    BuildBarTextureTables = function() return { flat = "flat.tga" }, { none = "None", flat = "Flat" }, { "none", "flat" } end,
    AppendSharedMediaTextures = function() end,
    ResolveTexturePath = function(t, k, fb) return t[k] or fb end,
    ApplyModuleFont = function(fs, _, size, key) fs:SetFont("eui-" .. key, size) end,
    BlankRowCfg = function() return { type = "label", text = "" } end,
    RefreshPage = function() state.refreshed = (state.refreshed or 0) + 1 end,
  }
  function E:RegisterUnlockElements(elems, folder) state.unlock, state.folder = elems, folder end
  function E:RegisterUnlockModeListener(_, fn) state.unlockListener = fn end
  -- Like the panel: a shown header frame, built by the page's builder.
  function E:SetContentHeader(fn)
    local hdr = newObject("frame")
    hdr.shown = true
    state.header, state.headerH = hdr, fn(hdr, 600)
  end
  return E
end

T.test("EllesmereUI: plugin, unlock element, media", function()
  local state = { rows = {}, buttons = {} }
  local env = boot({ eui = euiStub(state) })
  T.eq(state.pluginId, "ArcaneBlastBar", "plugin id is the folder name")
  T.eq(state.spec.label, "Arcane Blast Bar", "label")
  T.eq(state.folder, "ArcaneBlastBar", "unlock folder")
  local elem = state.unlock[1]
  T.eq(elem.key, "ArcaneBlastBar", "unlock key")
  local w, h = elem.getSize()
  T.eq(w, 270, "size w"); T.eq(h, 24, "size h")
  elem.savePos("ArcaneBlastBar", "TOP", "TOP", 5, -10)
  T.eq(elem.loadPos().x, 5, "position saved")
  elem.setWidth("ArcaneBlastBar", 199.6)
  T.eq(ArcaneBlastBarDB.width, 200, "width set")
  T.eq(env.ns.Bar.frame.timerText.font, "eui-cdm", "Tracking Bar font")
  state.unlockListener(true)
  T.eq(env.ns.Bar.frame.shown, true, "unlock mode previews")
  state.unlockListener(false)
  SlashCmdList.ARCANEBLASTBAR("")
  T.eq(state.opened, "ArcaneBlastBar", "slash opens the plugin")
  _G.print = realPrint
end)

T.test("EllesmereUI: every option reads and writes without errors", function()
  local state = { rows = {}, buttons = {} }
  local env = boot({ eui = euiStub(state) })
  local parent = newObject("frame")
  parent.shown = true
  local height = state.spec.modules[1].buildPage("Bar", parent, -10)
  T.eq(height > 0, true, "height")
  local n, disabled = 0, 0
  local function exercise(c)
    if c.disabled then c.disabled(); disabled = disabled + 1 end
    if c.refreshAlpha then c.refreshAlpha() end
    if c.onClick then c.onClick() end
    if not c.getValue then return end
    n = n + 1
    local v = c.getValue()
    if c.type == "slider" then c.setValue(c.max)
    elseif c.type == "toggle" then c.setValue(not v)
    elseif c.type == "dropdown" then c.setValue(c.order[#c.order])
    else c.setValue(0.1, 0.2, 0.3, 0.4) end -- colour pickers and swatches
  end
  for _, r in ipairs(state.rows) do
    for i = 1, 2 do
      local c = r[i]
      T.eq(r.header == nil and c == nil, false, "no nil half")
      if c then
        exercise(c)
        for _, sw in ipairs(c.swatches or {}) do exercise(sw) end
      end
    end
  end
  T.eq(n >= 40, true, "options found: " .. n)
  T.eq(disabled >= 10, true, "options that grey out: " .. disabled)
  T.eq(ArcaneBlastBarDB.nameTextR, 0.1, "colour written")
  state.spec.modules[1].onReset()
  T.eq(ArcaneBlastBarDB.height, 24, "reset")
  _G.print = realPrint
end)

T.test("EllesmereUI: Apply to Bar copies a Tracking Bar preset", function()
  local state = { rows = {}, buttons = {} }
  local env = boot({ eui = euiStub(state) })
  _G.EllesmereUIDB = { activeProfile = "Default", profiles = { Default = { addons = { EllesmereUICooldownManager = {
    tbbStylePresets = { { name = "Bar", style = { width = 222, fillR = 0.3, texture = "flat" } } } } } } } }
  state.spec.modules[1].buildPage("Bar", newObject("frame"), 0)
  state.buttons["Apply to Bar"]()
  T.eq(ArcaneBlastBarDB.width, 222, "width copied")
  T.eq(ArcaneBlastBarDB.texture, "flat", "texture copied")
  T.eq(state.refreshed >= 1, true, "page refreshed")
  T.eq(EllesmereUIDB.profiles.Default.addons.EllesmereUICooldownManager.tbbStylePresets[1].style.width, 222, "EUI data untouched")
  _G.print = realPrint
end)

T.test("EllesmereUI: search pre-build has no side effects", function()
  local state = { rows = {}, buttons = {}, prebuild = true }
  local env = boot({ eui = euiStub(state) })
  local parent = newObject("frame"); parent.shown = true
  state.spec.modules[1].buildPage("Bar", parent, 0)
  T.eq(env.ns.Bar.frame.shown, false, "no preview during pre-build")
  _G.print = realPrint
end)

T.test("EllesmereUI: an anchored bar keeps EUI's placement", function()
  local state = { rows = {}, buttons = {}, anchored = true }
  local env = boot({ eui = euiStub(state) })
  local calls = 0
  env.ns.Bar.frame.SetPoint = function() calls = calls + 1 end
  env.ns.ApplyPosition()
  T.eq(calls, 0, "not moved")
  _G.print = realPrint
end)

T.test("stacks fill: a new window snaps to 1 instead of easing from the old count", function()
  local env = boot({})
  ArcaneBlastBarDB.stackBasedBar = true
  env.ns.Refresh()
  local bar = env.ns.Bar.frame.bar
  local lastInterp
  bar.SetValue = function(self, v, interp) self.value, lastInterp = v, interp end
  for _ = 1, 4 do env.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 400574) end
  T.eq(bar.value, 4, "4 stacks"); T.eq(lastInterp, 1, "eased between counts")
  env.now = env.now + 19
  env.ns.OnUpdate(nil, 0.05)
  T.eq(env.ns.Bar.frame.shown, false, "hidden")
  env.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 400574)
  T.eq(bar.value, 1, "1 stack"); T.eq(lastInterp, nil, "snapped")
  _G.print = realPrint
end)

T.test("EllesmereUI: the preview sits in the page header", function()
  local state = { rows = {}, buttons = {} }
  local created = {}
  local env = boot({ eui = euiStub(state) })
  local realCreate = CreateFrame
  _G.CreateFrame = function(kind, name, parent)
    local o = realCreate(kind, name, parent)
    created[#created + 1] = o
    return o
  end
  local resized
  EllesmereUI.UpdateContentHeaderHeight = function(_, h) resized = h end
  -- Opening the page sets the header from the page builder, with the preview in it.
  state.spec.modules[1].buildPage("Bar", newObject("frame"), -6)
  T.eq(state.headerH, 24 + 6 + 2 + 32, "header height: bar, blocks above it, padding")
  local holder
  for _, o in ipairs(created) do if o.scripts.OnUpdate then holder = o end end
  T.eq(holder ~= nil and holder.shown, true, "preview shown")
  T.eq(holder.parent, state.header, "in the header")
  holder.scripts.OnUpdate(holder, 0.016)
  T.eq(env.ns.Bar.frame.shown, false, "the real bar stays hidden")
  -- A setting change restyles the preview and resizes the header.
  ArcaneBlastBarDB.height = 40
  env.ns.Refresh()
  T.eq(resized, 40 + 6 + 2 + 32, "header resized")
  -- Its other route in (getHeaderBuilder) re-attaches the same preview.
  local header = newObject("frame"); header.shown = true
  ArcaneBlastBarDB.pipStyle = "none"
  T.eq(state.spec.modules[1].getHeaderBuilder("Bar")(header), 40 + 32, "no blocks: bar and padding")
  T.eq(holder.parent, header, "re-attached")
  _G.CreateFrame = realCreate
  _G.print = realPrint
end)

T.test("preview steps through 1 to 4 stacks over the window", function()
  local env = boot({})
  local seen = {}
  for t = 0, 17.9, 0.5 do
    local s, left = env.ns.PreviewState(1800 + t) -- 1800 is a multiple of 18
    seen[s] = true
    T.near(left, 18 - t, "time left")
  end
  for s = 1, 4 do T.eq(seen[s], true, "stack " .. s) end
  T.eq((env.ns.PreviewState(1800 + 4.4)), 1, "first quarter: 1")
  T.eq((env.ns.PreviewState(1800 + 13.6)), 4, "last quarter: 4")
  _G.print = realPrint
end)

T.test("EllesmereUI: greyed-out options explain themselves in full", function()
  local state = { rows = {}, buttons = {} }
  boot({ eui = euiStub(state) })
  state.spec.modules[1].buildPage("Bar", newObject("frame"), -6)
  local n = 0
  for _, r in ipairs(state.rows) do
    for i = 1, 2 do
      local c = r[i]
      if c and c.disabled then
        n = n + 1
        T.eq(c.rawTooltip, true, "raw tooltip: " .. tostring(c.text))
        T.eq(c.disabledTooltip:match("^Only used when ") ~= nil, true, "reads as a sentence: " .. tostring(c.text))
      end
    end
  end
  T.eq(n >= 10, true, "disabled options: " .. n)
  _G.print = realPrint
end)

T.test("EllesmereUI: resets rebuild the page; a hidden preview catches up when shown", function()
  local state = { rows = {}, buttons = {} }
  local created = {}
  local env = boot({ eui = euiStub(state) })
  local realCreate = CreateFrame
  _G.CreateFrame = function(kind, name, parent)
    local o = realCreate(kind, name, parent)
    created[#created + 1] = o
    return o
  end
  local resized
  EllesmereUI.UpdateContentHeaderHeight = function(_, h) resized = h end
  state.spec.modules[1].buildPage("Bar", newObject("frame"), -6)
  local before = state.refreshed or 0
  SlashCmdList.ARCANEBLASTBAR("reset")
  T.eq((state.refreshed or 0) > before, true, "/abb reset rebuilt the page")
  local holder
  for _, o in ipairs(created) do if o.scripts.OnUpdate then holder = o end end
  -- The page is cached away (the preview hides) and a setting changes meanwhile.
  holder:Hide()
  resized = nil
  ArcaneBlastBarDB.height = 50
  env.ns.Refresh()
  T.eq(resized, nil, "hidden: not laid out")
  holder:Show()
  T.eq(resized, 50 + 8 + 32, "shown again: laid out and the header resized")
  _G.CreateFrame = realCreate
  _G.print = realPrint
end)

T.test("debug log: off by default, records casts and aura payloads, never formats a secret", function()
  local env = boot({})
  T.eq(env.ns.Debug.enabled, false, "off by default")
  env.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 400574)
  T.eq(#ArcaneBlastBarDebug.lines, 0, "nothing logged while off")

  SlashCmdList.ARCANEBLASTBAR("debug")
  T.eq(ArcaneBlastBarDebug.on, true, "switched on and saved")
  local S = env.SECRET
  -- Out of combat: the aura is readable, so its instance ID becomes known.
  env.aura = { applications = 2, expirationTime = 1018, duration = 18, auraInstanceID = 77 }
  env.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 400574)
  env.runTimers()
  env.fire("PLAYER_REGEN_DISABLED")
  env.combat = true
  -- In combat: a secret read, a payload with a hidden spell, a known removal, and a locked payload.
  env.aura = { applications = S, expirationTime = S, duration = S, auraInstanceID = S }
  env.now = 1005
  env.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 400574)
  env.fire("UNIT_AURA", "player", { isFullUpdate = false, removedAuraInstanceIDs = { 77, S },
    addedAuras = { { spellId = S, auraInstanceID = 78, applications = S, expirationTime = S, duration = S },
                   { spellId = 1459, auraInstanceID = 5 }, S } })
  env.fire("UNIT_AURA", "player", S)
  env.runTimers()

  local text = table.concat(ArcaneBlastBarDebug.lines, "\n")
  local function has(pat, what) T.eq(text:find(pat) ~= nil, true, what .. " in:\n" .. text) end
  has("== session", "session header")
  has("CAST 400574 combat=0 | before 1, model 2", "out-of-combat cast")
  has("next frame read id=77 n=2 exp=1018 dur=18 | model 2", "readable read")
  has("combat on", "combat start")
  has("CAST 400574 combat=1", "in-combat cast")
  has("rem=%[#2:77%*,S%]", "known instance ID marked, secret ID hidden")
  has("add=%[#3:{sp=S id=78 n=S exp=S dur=S} S %+1 other%]", "hidden-spell aura shown, other spells counted")
  has("UNIT_AURA combat=1 info=S", "locked payload")
  has("read id=S n=S exp=S dur=S", "secret read")
  T.eq(text:find("table:") == nil, true, "no secret was formatted")

  SlashCmdList.ARCANEBLASTBAR("debug")
  T.eq(ArcaneBlastBarDebug.on, false, "switched off")
  local n = #ArcaneBlastBarDebug.lines
  env.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 400574)
  T.eq(#ArcaneBlastBarDebug.lines, n, "nothing more while off")
  SlashCmdList.ARCANEBLASTBAR("debug clear")
  T.eq(#ArcaneBlastBarDebug.lines, 0, "cleared")
  _G.print = realPrint
end)

T.test("debug log: out of combat, unrelated aura events are skipped and the log is capped", function()
  local env = boot({})
  SlashCmdList.ARCANEBLASTBAR("debug")
  local n = #ArcaneBlastBarDebug.lines
  env.now = 2000
  env.fire("UNIT_AURA", "player", { isFullUpdate = false, addedAuras = { { spellId = 1459, auraInstanceID = 5 } } })
  T.eq(#ArcaneBlastBarDebug.lines, n, "an unrelated buff out of combat is not logged")
  for _ = 1, 6000 do env.ns.Debug.Event("x", env.ns.tracker, env.now) end
  T.eq(#ArcaneBlastBarDebug.lines <= 5000, true, "capped")
  _G.print = realPrint
end)

T.test("in combat: a cast at the window's end that started a fresh aura is settled by the aura event", function()
  -- 2026-11-29 21:56, with the aura hidden in combat (reads nil, payload fields secret).
  local env = boot({})
  SlashCmdList.ARCANEBLASTBAR("debug")
  local S = env.SECRET
  env.fire("PLAYER_REGEN_DISABLED"); env.combat = true
  local function cast(at, shape)
    env.now = at
    env.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 400574)
    env.fire("UNIT_AURA", "player", shape)
    env.runTimers()
  end
  cast(1012.901, { isFullUpdate = S, addedAuras = S })
  cast(1029.513, { isFullUpdate = S, updatedAuraInstanceIDs = S })
  cast(1030.848, { isFullUpdate = S, removedAuraInstanceIDs = S, addedAuras = S })
  T.eq(env.ns.tracker.stacks, 1, "fresh stack 1")
  cast(1032.435, { isFullUpdate = S, updatedAuraInstanceIDs = S })
  env.now = 1040
  env.ns.OnUpdate(nil, 0.05)
  T.eq(env.ns.Bar.frame.stacksText.text, "2", "2 stacks, like the debuff")
  T.near(env.ns.Bar.frame.bar.value, 1030.848 + 18 - 1040, "time left from the fresh aura")
  local text = table.concat(ArcaneBlastBarDebug.lines, "\n")
  T.eq(text:find("edge:counted stack") ~= nil, true, "ambiguous cast logged")
  T.eq(text:find("EDGE fresh aura") ~= nil, true, "verdict logged")
  T.eq(text:find("rem=%[S%] add") == nil and text:find("add=%[S%]") ~= nil, true, "secret lists logged as S")
  _G.print = realPrint
end)
