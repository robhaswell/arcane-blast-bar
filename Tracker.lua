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
-- Two sources feed the model:
--   OnCast(now)    a successful Arcane Blast cast (always available);
--   OnAura(...)    the aura itself, when the client lets us read it (it may be secret in
--                  combat); when it is readable it is the truth and corrects the cast count.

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

function Tracker:Clear()
  self.stacks = 0
  self.expires = nil
end

-- Drops the stacks once the window has run out. Returns true when that changed anything.
function Tracker:Expire(now)
  if self.expires and now >= self.expires then
    self:Clear()
    return true
  end
  return false
end

function Tracker:OnCast(now)
  self.lastCast = now
  self:Expire(now)
  if self.stacks == 0 then
    self.stacks = 1
    self.expires = now + self.duration
  elseif self.stacks < self.maxStacks then
    self.stacks = self.stacks + 1
  end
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

function Tracker:Reconcile(now, aura, inCombat, isSecret)
  if isSecret(aura) then return end
  if aura ~= nil then
    local apps, exp = aura.applications, aura.expirationTime
    if isSecret(apps) or isSecret(exp) then return end
    self.auraReadable = true
    self:OnAura(now, true, apps, exp)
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
