-- Arcane Blast Bar: events, the update loop, position, preview and the slash command.
-- Game API calls run on the main thread only (events, OnUpdate, C_Timer); no coroutines.
local ADDON, ns = ...

local Tracker, S, Bar, Debug = ns.Tracker, ns.Settings, ns.Bar, ns.Debug

local core = CreateFrame("Frame")
ns.core = core

local tracker = Tracker.New()
ns.tracker = tracker

local isMage = false
local inCombat = false
local previewOwners = {} -- reasons the preview is on (options page, Unlock Mode, /abb preview)
local defaultName = "Arcane Blast"

local function isSecret(v)
  return issecretvalue ~= nil and issecretvalue(v) or false
end

local function now() return GetTime() end

function ns.DB() return ArcaneBlastBarDB end
ns.refreshHooks = {} -- run after every restyle (EllesmereUI anchor chain, options preview)
ns.resetHooks = {}   -- run after a reset to defaults (rebuild an open options page)

-- Back to the defaults: restyle, re-place, and let the options page rebuild.
function ns.ResetAll()
  ns.Settings.Reset(ArcaneBlastBarDB)
  ns.Refresh()
  ns.ApplyPosition()
  for _, fn in ipairs(ns.resetHooks) do fn() end
end
function ns.IsMage() return isMage end

local function previewOn()
  return next(previewOwners) ~= nil
end

-- The preview loops an 18 s window, stepping through 1 to 4 stacks (a quarter of the window
-- each), so every stack count and colour, threshold included, shows in turn.
local function previewState(t)
  local elapsed = t % Tracker.DURATION
  local step = Tracker.DURATION / Tracker.MAX_STACKS
  local stacks = math.min(Tracker.MAX_STACKS, 1 + math.floor(elapsed / step))
  return stacks, Tracker.DURATION - elapsed, Tracker.DURATION
end

ns.PreviewState = previewState
function ns.DefaultName() return defaultName end

local textElapsed = 0
local function render(force)
  local cfg = ns.DB()
  if not cfg then return end
  local fr = Bar.frame
  if not fr then return end
  local t = now()
  local preview = previewOn()
  if not preview and tracker:Expire(t) then
    force = true
    if Debug.enabled then Debug.Event("model expired", tracker, t) end
  end
  local stacks, left, total
  if preview then
    stacks, left, total = previewState(t)
  else
    stacks, left, total = tracker:State(t)
  end
  local show = S.ShouldShow(cfg, isMage, stacks, inCombat, preview)
  if show ~= fr:IsShown() then
    if show then Bar.Forget() end -- appearing: no easing from a count drawn before it hid
    fr:SetShown(show)
  end
  if show then
    Bar.Draw(cfg, S.BarValues(cfg, stacks, left, total, Tracker.MAX_STACKS), stacks, defaultName)
  end
  -- Keep ticking only while something counts down.
  if show and (stacks > 0 or preview) then
    if not core:GetScript("OnUpdate") then core:SetScript("OnUpdate", ns.OnUpdate) end
  elseif core:GetScript("OnUpdate") then
    core:SetScript("OnUpdate", nil)
  end
end
ns.Render = render

function ns.OnUpdate(_, elapsed)
  textElapsed = textElapsed + elapsed
  -- The fill moves every frame; the rest (texts, visibility) is cheap enough to redraw too,
  -- but there is no need to do it more than ~30 times a second.
  if textElapsed < 0.033 then
    local fr = Bar.frame
    local cfg = ns.DB()
    if fr and fr:IsShown() and cfg and not cfg.stackBasedBar then
      local stacks, left = tracker:State(now())
      if previewOn() then stacks, left = previewState(now()) end
      if stacks > 0 then fr.bar:SetValue(left) end
    end
    return
  end
  textElapsed = 0
  render()
end

function ns.SetPreview(owner, on)
  previewOwners[owner] = on and true or nil
  render(true)
end

-- Position: ours, unless EllesmereUI's Unlock Mode has anchored the bar to something.
function ns.ApplyPosition()
  local cfg, fr = ns.DB(), Bar.frame
  if not cfg or not fr then return end
  if ns.IsAnchoredElsewhere and ns.IsAnchoredElsewhere() then return end
  fr:ClearAllPoints()
  fr:SetPoint(cfg.point or "CENTER", UIParent, cfg.relPoint or "CENTER", cfg.x or 0, cfg.y or 0)
end

function ns.SavePosition(point, relPoint, x, y)
  local cfg = ns.DB()
  cfg.point, cfg.relPoint, cfg.x, cfg.y = point, relPoint, x, y
  ns.ApplyPosition()
end

-- Restyle after any settings change.
function ns.Refresh()
  local cfg = ns.DB()
  if not cfg then return end
  Bar.ApplyStyle(cfg, Tracker.MAX_STACKS)
  render(true)
  for _, fn in ipairs(ns.refreshHooks) do fn() end
end

-- tag: when set and the debug log is on, the read is logged under that name.
-- Returns true when the aura was readable (and so the truth).
local function readAura(tag)
  if not (C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID) then return end
  local aura = C_UnitAuras.GetPlayerAuraBySpellID(Tracker.AURA_ID)
  local took = tracker:Reconcile(now(), aura, inCombat, isSecret)
  if tag and Debug.enabled then Debug.AuraRead(tag, aura, tracker, now()) end
  return took
end

-- Whether a UNIT_AURA payload field is there. In combat the fields are secret, but a secret is
-- never nil, so presence is all we learn (and all we need). Secrets are never compared.
local function present(v)
  if isSecret(v) then return true end
  if v == nil then return false end
  if type(v) == "table" and (not canaccesstable or canaccesstable(v)) then return #v > 0 end
  return true
end

-- updated, added: whether the payload updated some aura in place, added some aura. nil when the
-- payload itself can't be read.
local function auraShape(info)
  if isSecret(info) or type(info) ~= "table" then return nil end
  if canaccesstable and not canaccesstable(info) then return nil end
  return present(info.updatedAuraInstanceIDs), present(info.addedAuras)
end

local function reconcileSoon()
  -- The aura changes in the same instant as the cast; read it on the next frame so a
  -- cast counted after an aura read is corrected by the read that follows.
  -- An unreadable aura (combat) leaves a cast at the window's end to its frame's aura payloads.
  C_Timer.After(0, function()
    if not readAura("next frame") then
      local verdict = tracker:SettleEdge()
      if verdict and Debug.enabled then Debug.Event("EDGE " .. verdict, tracker, now()) end
    end
    render(true)
  end)
end

-- The localized spell name. Spell data may not be loaded at login, so retry until it is.
local nameResolved = false
local function resolveName()
  if nameResolved then return end
  local n = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(400574)
  if not isSecret(n) and type(n) == "string" and n ~= "" then
    defaultName = n
    nameResolved = true
  end
end

local function isArcaneBlast(spellID)
  if isSecret(spellID) or spellID == nil then return false end
  if Tracker.CAST_IDS[spellID] then return true end
  -- A rank this list doesn't know yet: match by the localized name.
  resolveName()
  if not nameResolved then return false end
  local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(spellID)
  if isSecret(name) then return false end
  return name == defaultName
end

local handlers = {}

function handlers.UNIT_SPELLCAST_SUCCEEDED(unit, _, spellID)
  if unit ~= "player" or not isArcaneBlast(spellID) then return end
  local before = tracker.stacks
  tracker:OnCast(now())
  if Debug.enabled then Debug.Cast(spellID, before, inCombat, tracker, now()) end
  render(true)
  reconcileSoon()
end

function handlers.UNIT_AURA(unit, info)
  if unit ~= "player" then return end
  local logged = Debug.enabled and Debug.AuraEvent(info, inCombat, now())
  if not readAura(logged and "aura" or nil) then
    local updated, added = auraShape(info)
    if updated ~= nil then tracker:OnAuraShape(now(), updated, added) end
  end
  render(true)
end

function handlers.PLAYER_REGEN_DISABLED()
  inCombat = true
  if Debug.enabled then Debug.Event("combat on", tracker, now()) end
  render(true)
end

function handlers.PLAYER_REGEN_ENABLED()
  inCombat = false
  if Debug.enabled then Debug.Event("combat off", tracker, now()) end
  readAura("combat off")
  render(true)
end

function handlers.PLAYER_DEAD()
  tracker:Clear()
  if Debug.enabled then Debug.Event("dead", tracker, now()) end
  render(true)
end

function handlers.PLAYER_ENTERING_WORLD()
  inCombat = UnitAffectingCombat("player") and true or false
  readAura("entering world")
  render(true)
end

local function registerGameEvents()
  core:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
  core:RegisterUnitEvent("UNIT_AURA", "player")
  core:RegisterEvent("PLAYER_REGEN_DISABLED")
  core:RegisterEvent("PLAYER_REGEN_ENABLED")
  core:RegisterEvent("PLAYER_DEAD")
  core:RegisterEvent("PLAYER_ENTERING_WORLD")
end

function handlers.PLAYER_LOGIN()
  ArcaneBlastBarDB = S.InitDB(ArcaneBlastBarDB)
  Debug.Init()
  local _, class = UnitClass("player")
  isMage = class == "MAGE"
  local cc = RAID_CLASS_COLORS and RAID_CLASS_COLORS.MAGE
  if cc then S.classColor = { cc.r, cc.g, cc.b } end
  resolveName()
  Bar.Create()
  if ns.Integrate then ns.Integrate() end
  ns.Refresh()
  ns.ApplyPosition()
  -- Only a Mage needs the game events; other classes keep the addon idle.
  if isMage then registerGameEvents() end
end

core:SetScript("OnEvent", function(_, event, ...)
  local h = handlers[event]
  if h then h(...) end
end)
core:RegisterEvent("PLAYER_LOGIN")

-- Standalone moving (without EllesmereUI's Unlock Mode).
local function setDraggable(on)
  local fr = Bar.frame
  if not fr then return end
  fr:SetMovable(on)
  fr:EnableMouse(on)
  if on then
    fr:RegisterForDrag("LeftButton")
    fr:SetScript("OnDragStart", fr.StartMoving)
    fr:SetScript("OnDragStop", function(self)
      self:StopMovingOrSizing()
      local point, _, relPoint, x, y = self:GetPoint(1)
      ns.SavePosition(point, relPoint, math.floor(x + 0.5), math.floor(y + 0.5))
    end)
  else
    fr:SetScript("OnDragStart", nil)
    fr:SetScript("OnDragStop", nil)
  end
  ns.SetPreview("unlock", on)
end

SLASH_ARCANEBLASTBAR1 = "/abb"
SLASH_ARCANEBLASTBAR2 = "/arcaneblastbar"
SlashCmdList.ARCANEBLASTBAR = function(msg)
  msg = (msg or ""):lower():match("^%s*(.-)%s*$")
  if msg == "unlock" or msg == "move" then
    setDraggable(true)
    print("Arcane Blast Bar: drag the bar, then /abb lock.")
  elseif msg == "lock" then
    setDraggable(false)
  elseif msg == "preview" then
    ns.SetPreview("slash", not previewOwners.slash)
  elseif msg == "debug" then
    Debug.SetEnabled(not Debug.enabled)
    print(Debug.enabled
      and "Arcane Blast Bar: debug log on. It is saved to disk on /reload or logout (/abb debug again to stop)."
      or "Arcane Blast Bar: debug log off (" .. Debug.Count() .. " lines kept; /abb debug clear empties it).")
  elseif msg == "debug clear" then
    Debug.Clear()
    print("Arcane Blast Bar: debug log cleared.")
  elseif msg == "reset" then
    ns.ResetAll()
    print("Arcane Blast Bar: settings reset.")
  elseif ns.OpenOptions and ns.OpenOptions() then
    -- opened EllesmereUI's options on our section
  else
    print("Arcane Blast Bar: /abb unlock | lock | preview | reset | debug | debug clear")
  end
end
