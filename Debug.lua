-- Arcane Blast Bar: a diagnostic log, off unless switched on with /abb debug.
--
-- It records what the client lets an addon see around Arcane Blast: each cast, each player
-- UNIT_AURA payload (in combat, or when it touches the stack aura), each read of the stack aura,
-- and what the model makes of it. The point is to learn which values are readable and which are
-- secret in combat, so the lines can be matched against the combat log by their wall-clock time.
--
-- Addons can't write files: the log lives in the ArcaneBlastBarDebug SavedVariable, which the
-- game writes to WTF\Account\<account>\SavedVariables\ArcaneBlastBar.lua on /reload or logout.
--
-- A secret value is never formatted, compared or used as a key: it is written as S.
local _, ns = ...

local Debug = { enabled = false }
ns.Debug = Debug

local MAX_LINES = 5000
local TRIM_TO = 4000
local AURA_ID = 400573
local RECENT_CAST = 1 -- seconds after a cast in which every player aura event is logged

local store       -- the SavedVariable table
local known = {}  -- aura instance IDs seen carrying the stack aura (never secret ones)
local lastCast = -math.huge

local function isSecret(v)
  return issecretvalue ~= nil and issecretvalue(v) or false
end

-- A table we may index: not secret and not locked.
local function readable(t)
  if isSecret(t) or type(t) ~= "table" then return false end
  if canaccesstable and not canaccesstable(t) then return false end
  return true
end

local function show(v)
  if isSecret(v) then return "S" end
  if v == nil then return "nil" end
  if type(v) == "number" and v ~= math.floor(v) then return string.format("%.3f", v) end
  return tostring(v)
end

local function remember(id)
  if not isSecret(id) and id ~= nil then known[id] = true end
end

-- A payload list that can't be read: S when the list itself is secret, L when it is locked.
local function hidden(list)
  return isSecret(list) and "S" or "L"
end

local function log(fmt, ...)
  if not store then Debug.Init() end
  local lines = store.lines
  lines[#lines + 1] = string.format("%.3f %s ", GetTime(), date("%H:%M:%S")) .. string.format(fmt, ...)
  if #lines > MAX_LINES then
    local kept = {}
    for i = #lines - TRIM_TO + 1, #lines do kept[#kept + 1] = lines[i] end
    store.lines = kept
  end
end

local function model(tracker, now)
  local stacks, left = tracker:State(now)
  return string.format("model %d %.2fs", stacks, left)
end

local function header()
  local version = GetBuildInfo and select(1, GetBuildInfo()) or "?"
  log("== session %s, client %s", date("%Y-%m-%d"), show(version))
end

-- Called at PLAYER_LOGIN, once SavedVariables are loaded.
function Debug.Init()
  if type(ArcaneBlastBarDebug) ~= "table" then ArcaneBlastBarDebug = {} end
  store = ArcaneBlastBarDebug
  if type(store.lines) ~= "table" then store.lines = {} end
  Debug.enabled = store.on == true
  if Debug.enabled then header() end
end

function Debug.SetEnabled(on)
  if not store then Debug.Init() end
  store.on = on and true or false
  Debug.enabled = store.on
  if on then header() else log("== off") end
end

function Debug.Clear()
  if not store then Debug.Init() end
  store.lines = {}
  if Debug.enabled then header() end
end

function Debug.Count() return store and #store.lines or 0 end

function Debug.Event(name, tracker, now)
  log("%s | %s", name, model(tracker, now))
end

function Debug.Cast(spellID, before, inCombat, tracker, now)
  lastCast = now
  log("CAST %s combat=%s | before %d, %s%s", show(spellID), inCombat and 1 or 0, before, model(tracker, now),
    tracker.edge and (tracker.edge.countedFresh and " edge:counted fresh" or " edge:counted stack") or "")
end

-- IDs in a removed/updated list, as #count:ids; * marks one known to carry the stack aura.
local function idList(list)
  if isSecret(list) then return "S", true end
  if list == nil then return nil, false end
  if not readable(list) then return hidden(list), true end
  local out, hit = {}, false
  for i = 1, #list do
    local id = list[i]
    local s = show(id)
    if not isSecret(id) and known[id] then s, hit = s .. "*", true end
    out[#out + 1] = s
  end
  return "#" .. #list .. ":" .. table.concat(out, ","), hit
end

-- Added auras: the stack aura, and any whose spell is hidden (it may be ours); others counted.
local function addedList(list)
  if isSecret(list) then return "S", true end
  if list == nil then return nil, false end
  if not readable(list) then return hidden(list), true end
  local out, hit, other = {}, false, 0
  for i = 1, #list do
    local a = list[i]
    if not readable(a) then
      out[#out + 1] = "S"
      hit = true
    else
      local sp = a.spellId
      local ours = not isSecret(sp) and sp == AURA_ID
      if ours then remember(a.auraInstanceID) end
      if ours or isSecret(sp) then
        hit = true
        out[#out + 1] = string.format("{sp=%s id=%s n=%s exp=%s dur=%s}", show(sp), show(a.auraInstanceID),
          show(a.applications), show(a.expirationTime), show(a.duration))
      else
        other = other + 1
      end
    end
  end
  if other > 0 then out[#out + 1] = "+" .. other .. " other" end
  return "#" .. #list .. ":" .. table.concat(out, " "), hit
end

-- A player UNIT_AURA. Returns true when it was logged (the read that follows is logged too).
function Debug.AuraEvent(info, inCombat, now)
  local line, hit
  if isSecret(info) then
    line, hit = "info=S", true
  elseif info == nil then
    line, hit = "info=nil", false
  elseif not readable(info) then
    line, hit = "info=" .. hidden(info), true
  else
    local added, h1 = addedList(info.addedAuras)
    local updated, h2 = idList(info.updatedAuraInstanceIDs)
    local removed, h3 = idList(info.removedAuraInstanceIDs)
    local full = info.isFullUpdate
    hit = h1 or h2 or h3 or isSecret(full) or full == true
    local parts = { "full=" .. show(full) }
    if added then parts[#parts + 1] = "add=[" .. added .. "]" end
    if updated then parts[#parts + 1] = "upd=[" .. updated .. "]" end
    if removed then parts[#parts + 1] = "rem=[" .. removed .. "]" end
    line = table.concat(parts, " ")
  end
  if not (hit or inCombat or now - lastCast <= RECENT_CAST) then return false end
  log("UNIT_AURA combat=%s %s", inCombat and 1 or 0, line)
  return true
end

-- A read of the stack aura (GetPlayerAuraBySpellID), after the model has taken it in. (In combat it
-- answers nil. Looking the aura up by instance ID instead raises an error there: "Auras cannot be
-- accessed when secret while tainted", so this doesn't.)
function Debug.AuraRead(tag, aura, tracker, now)
  local s
  if isSecret(aura) then
    s = "S"
  elseif aura == nil then
    s = "nil"
  elseif not readable(aura) then
    s = "S"
  else
    remember(aura.auraInstanceID)
    s = string.format("id=%s n=%s exp=%s dur=%s", show(aura.auraInstanceID), show(aura.applications),
      show(aura.expirationTime), show(aura.duration))
  end
  log("%s read %s | %s", tag, s, model(tracker, now))
end

return Debug
