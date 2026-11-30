-- Arcane Blast Bar: the stack and timer model. Pure Lua, no game API calls, unit-tested offline.
--
-- How Arcane Blast's stack aura behaves on WoW Forever (from combat logs, 2026-11-24, 244 casts):
--   * one aura (spell 400573, a harmful aura on the caster) for every stack and every cast rank;
--   * each successful cast adds one stack, in the same millisecond as the cast succeeds;
--   * at most 4 stacks; a cast at 4 adds nothing;
--   * it lasts 18 s from the FIRST stack: later stacks never extend it, although the game
--     "refreshes" it on the 3rd and 4th stack, which re-stamps the aura's duration as the time
--     left. A bar that uses the aura's own duration jumps back to full there, so this model
--     always uses a fixed 18 s total.
--
-- Three sources feed the model:
--   OnCast(now)       a successful Arcane Blast cast (always available);
--   OnAura(...)       the aura itself, when the client lets us read it (out of combat); when it
--                     is readable it is the truth and corrects the cast count;
--   OnAuraShape(...)  in combat, which parts of a player UNIT_AURA payload are present (their
--                     contents are secret): settles a cast at the very end of the window.

local _, ns = ...
ns = ns or {}

local Tracker = {}
Tracker.__index = Tracker

Tracker.AURA_ID = 400573
Tracker.CAST_IDS = { [400574] = true, [1239696] = true, [1239697] = true, [1239699] = true, [1239700] = true }
Tracker.DURATION = 18
Tracker.MAX_STACKS = 4

function Tracker.New(duration, maxStacks)
  return setmetatable({
    duration = duration or Tracker.DURATION,
    maxStacks = maxStacks or Tracker.MAX_STACKS,
    stacks = 0,
    expires = nil, -- GetTime() at which the stacks fall off
  }, Tracker)
end

-- A cast at the very end of the window is ambiguous. The client sees the window's end up to
-- ~0.1 s either side of the 18 s mark (across 256 windows in the combat logs, the aura's lifetime
-- as the client saw it ran 17.90-18.13 s), so the cast count can't tell "one more stack" from "a
-- fresh stack 1" there (2026-11-29 21:56:30: a cast at 17.948 s started a fresh aura and the bar
-- ran a stack behind for the whole next window). The aura is hidden in combat, but the shape of
-- the player's UNIT_AURA payloads in the cast's frame is not: a stack added shows as an updated
-- aura, a fresh aura as an added one with nothing updated (/abb debug log 2026-11-29, 7 of 7
-- casts; casts that stacked sometimes had an unrelated aura added too, so "added" alone doesn't
-- mean fresh). The payloads cover every player aura, so another aura updated in the very frame of
-- a fresh cast at the window's end would be misread as a stack; only edge casts are judged, which
-- keeps that rare.
--
-- The cast's frame is judged as a whole on the next frame (SettleEdge), so the order of the cast
-- and its aura events within the frame doesn't matter, and later events don't count.
Tracker.EDGE = 0.25 -- seconds either side of the window's end in which a cast is ambiguous

function Tracker:Clear()
  self.stacks = 0
  self.expires = nil
  self.endedAt = nil
  self.edge = nil
end

-- Drops the stacks once the window has run out. Returns true when that changed anything.
-- An edge cast waiting to be settled stays pending: the window can end before the next frame.
function Tracker:Expire(now)
  if self.expires and now >= self.expires then
    local ended, edge = self.expires, self.edge
    self:Clear()
    self.endedAt, self.edge = ended, edge
    return true
  end
  return false
end

function Tracker:OnCast(now)
  self.lastCast = now
  self:Expire(now)
  self.edge = nil
  if self.stacks > 0 and self.expires - now <= Tracker.EDGE then
    self.edge = { at = now, countedFresh = false }
  elseif self.stacks == 0 and self.endedAt and now - self.endedAt <= Tracker.EDGE then
    self.edge = { at = now, countedFresh = true }
  end
  if self.stacks == 0 then
    self.stacks = 1
    self.expires = now + self.duration
  elseif self.stacks < self.maxStacks then
    self.stacks = self.stacks + 1
  end
end

-- In combat: which parts of a player UNIT_AURA payload were present. updated: some aura was
-- updated in place; added: some aura was added. Payloads in the same frame (same GetTime) add up.
function Tracker:OnAuraShape(now, updated, added)
  local f = self.frameShape
  if not f or f.at ~= now then
    f = { at = now, updated = false, added = false }
    self.frameShape = f
  end
  f.updated = f.updated or updated and true or false
  f.added = f.added or added and true or false
end

-- On the frame after a cast: settles an ambiguous cast from its frame's aura payloads. Returns
-- what it decided (for the debug log), or nil when there was nothing to settle.
function Tracker:SettleEdge()
  local e, f = self.edge, self.frameShape
  if not e then return nil end
  self.edge = nil
  if not (f and f.at == e.at) then return "no aura event in the cast's frame: model kept" end
  if e.countedFresh and f.updated then
    -- It stacked onto the window that is ending: the stacks fall off with it.
    self:Clear()
    return "stacked on an ending window: cleared"
  elseif not e.countedFresh and f.added and not f.updated then
    self.stacks = 1
    self.expires = e.at + self.duration
    return "fresh aura: 1 stack, new window"
  end
  return "model kept"
end

-- present: the aura is up. applications: its stack count (a stackable aura at one stack may
-- report 0). expirationTime: when it ends, or nil if unknown. Only call this with readable
-- (non-secret) values.
function Tracker:OnAura(now, present, applications, expirationTime)
  if not present then
    self:Clear()
    return
  end
  local stacks = applications or 0
  if stacks < 1 then stacks = 1 end
  if stacks > self.maxStacks then stacks = self.maxStacks end
  self.stacks = stacks
  if expirationTime and expirationTime > 0 then
    self.expires = expirationTime
  elseif not self.expires or now >= self.expires then
    self.expires = now + self.duration
  end
end

-- Feeds one read of the aura (aura = what C_UnitAuras.GetPlayerAuraBySpellID returned, or nil).
-- isSecret(v) says whether the client hid a value. A readable aura is the truth. A nil read
-- is only trusted to mean "gone" once a readable aura has been seen and out of combat:
-- the client can also answer nil while a non-whitelisted aura is up, and in combat we can't
-- tell the two apart, so the cast window stands.
-- A nil read just after a cast is not trusted either: the aura update can arrive a frame or
-- two after the cast event.
Tracker.CAST_GRACE = 0.5

-- Returns true when it took in a readable aura.
function Tracker:Reconcile(now, aura, inCombat, isSecret)
  if isSecret(aura) then return end
  if aura ~= nil then
    local apps, exp = aura.applications, aura.expirationTime
    if isSecret(apps) or isSecret(exp) then return end
    self.auraReadable = true
    self.edge = nil
    self:OnAura(now, true, apps, exp)
    return true
  elseif self.auraReadable and not inCombat
      and not (self.lastCast and now - self.lastCast < Tracker.CAST_GRACE) then
    self:Clear()
  end
end

-- stacks, seconds left, total seconds (always the fixed duration).
function Tracker:State(now)
  if self.stacks == 0 or not self.expires or now >= self.expires then
    return 0, 0, self.duration
  end
  local left = self.expires - now
  if left > self.duration then left = self.duration end
  return self.stacks, left, self.duration
end

ns.Tracker = Tracker
return Tracker
