-- Arcane Blast Bar: settings, defaults, style import and display maths. Pure Lua, unit-tested.
--
-- Setting names follow EllesmereUI's Tracking Bar keys where one exists, so a Tracking Bar
-- preset (or a Tracking Bar's own style) can be copied across key for key. Nothing here
-- writes to EllesmereUI's data: presets are read, copied into our own settings, and that's all.

local _, ns = ...
ns = ns or {}

local S = {}

S.DEFAULTS = {
  enabled = true,
  -- layout
  width = 270, height = 24,
  verticalOrientation = false, reverseFill = false,
  texture = "none", strata = "MEDIUM",
  smoothBars = true,
  -- what the fill shows: false = time left of the 18 s window, true = stacks out of 4
  stackBasedBar = false,
  -- dividers between the stack segments (stack mode)
  chargeHashLines = true, chargeHashLineWidth = 2,
  chargeHashLineR = 0, chargeHashLineG = 0, chargeHashLineB = 0, chargeHashLineA = 1,
  -- colours (Arcane purple)
  fillR = 0.64, fillG = 0.25, fillB = 0.92, fillA = 1,
  bgR = 0, bgG = 0, bgB = 0, bgA = 0.4,
  opacity = 1,
  -- fill colour once the stacks reach a count
  stackThresholdEnabled = false, stackThreshold = 4,
  stackThresholdR = 0.8, stackThresholdG = 0.1, stackThresholdB = 0.1, stackThresholdA = 1,
  -- texts: positions are none, center, left, right, top, bottom
  showName = true, namePosition = "left", nameSize = 11, nameX = 0, nameY = 0,
  nameTextR = 1, nameTextG = 1, nameTextB = 1, nameTextA = 0.9,
  customName = nil,
  showTimer = true, timerPosition = "right", timerSize = 11, timerX = 0, timerY = 0,
  timerTextR = 1, timerTextG = 1, timerTextB = 1, timerTextA = 0.9,
  timerDecimalThreshold = 10,
  stacksPosition = "center", stacksSize = 11, stacksX = 0, stacksY = 0,
  stacksTextR = 1, stacksTextG = 1, stacksTextB = 1, stacksTextA = 0.9,
  -- icon: none, left, right; a square cut out of the bar's width
  iconDisplay = "none",
  showSpark = true,
  -- border
  borderSize = 0, borderR = 0, borderG = 0, borderB = 0, borderA = 1,
  -- stack blocks beside the bar, like the Unit Frames class resource ("none" or "modern")
  pipStyle = "modern",
  pipPosition = "top",      -- top or bottom; on a vertical bar top means left and bottom right
  pipSize = 0,              -- length of a block along the bar; 0 = fill the bar's length
  pipHeight = 6,            -- thickness of a block
  pipSpacing = 2,           -- gap between blocks
  pipOffset = 2,            -- gap between the blocks and the bar
  pipColorMode = "custom",  -- custom or class
  pipR = 0.64, pipG = 0.25, pipB = 0.92, pipA = 1,
  pipEmptyR = 0.2, pipEmptyG = 0.2, pipEmptyB = 0.2, pipEmptyA = 1,
  -- the blocks' own colour once the stacks reach the Stack Threshold (with Stack Color on)
  pipThresholdR = 0.8, pipThresholdG = 0.1, pipThresholdB = 0.1, pipThresholdA = 1,
  pipBgR = 0.082, pipBgG = 0.082, pipBgB = 0.082, pipBgA = 1,
  -- visibility
  hideWhenInactive = true, onlyInCombat = false,
  -- position (when not anchored through EllesmereUI's Unlock Mode)
  point = "CENTER", relPoint = "CENTER", x = 0, y = -180,
}

-- Keys copied from an EllesmereUI Tracking Bar preset or bar ("Apply to Bar"). Identity,
-- position and our own mode choices (stackBasedBar, stack threshold) are not style.
S.STYLE_KEYS = {
  "width", "height", "verticalOrientation", "reverseFill", "texture", "strata",
  "fillR", "fillG", "fillB", "fillA", "bgR", "bgG", "bgB", "bgA", "opacity",
  "namePosition", "nameSize", "nameX", "nameY",
  "nameTextR", "nameTextG", "nameTextB", "nameTextA",
  "timerPosition", "timerSize", "timerX", "timerY",
  "timerTextR", "timerTextG", "timerTextB", "timerTextA",
  "stacksPosition", "stacksSize", "stacksX", "stacksY",
  "stacksTextR", "stacksTextG", "stacksTextB", "stacksTextA",
  "iconDisplay", "showSpark",
  "chargeHashLineWidth", "chargeHashLineR", "chargeHashLineG", "chargeHashLineB", "chargeHashLineA",
  "borderSize", "borderR", "borderG", "borderB",
}

-- Fills missing keys with defaults. Returns the table.
function S.InitDB(db)
  db = type(db) == "table" and db or {}
  for k, v in pairs(S.DEFAULTS) do
    if db[k] == nil then db[k] = v end
  end
  return db
end

function S.Reset(db)
  for k in pairs(db) do db[k] = nil end
  return S.InitDB(db)
end

-- Copies a source's style into cfg, key for key: a style key the source doesn't set (or sets
-- to a value of the wrong type) goes back to our default, so the result looks like the
-- source rather than like the source layered over whatever was applied before.
-- Returns how many keys came from the source.
function S.ImportStyle(cfg, style)
  if type(style) ~= "table" then return 0 end
  local n = 0
  for _, k in ipairs(S.STYLE_KEYS) do
    local v = style[k]
    if v ~= nil and (S.DEFAULTS[k] == nil or type(v) == type(S.DEFAULTS[k])) then
      cfg[k] = v
      n = n + 1
    else
      cfg[k] = S.DEFAULTS[k]
    end
  end
  -- EllesmereUI hides a text with a show flag as well as a position. We keep only the
  -- position (the flag has no option of its own here), so a hidden text becomes "none".
  if style.showTimer == false then cfg.timerPosition = "none" end
  if style.showName == false then cfg.namePosition = "none" end
  cfg.showTimer, cfg.showName = true, true
  return n
end

local function sortedKeys(t)
  local keys = {}
  for k in pairs(t) do keys[#keys + 1] = k end
  table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
  return keys
end

-- Style sources in EllesmereUI's saved data (the global EllesmereUIDB), read only:
-- the Tracking Bar presets of the active profile, then every Tracking Bar of that profile.
-- Returns a list of { key, label, style }.
function S.ListStyleSources(euiDB)
  local out = {}
  if type(euiDB) ~= "table" then return out end
  local profileName = type(euiDB.activeProfile) == "string" and euiDB.activeProfile or "Default"

  local profiles = type(euiDB.profiles) == "table" and euiDB.profiles or nil
  local profile = profiles and profiles[profileName]
  local addons = type(profile) == "table" and type(profile.addons) == "table" and profile.addons or nil
  local cdm = addons and addons.EllesmereUICooldownManager
  local presets = type(cdm) == "table" and cdm.tbbStylePresets or nil
  if type(presets) == "table" then
    for i, p in ipairs(presets) do
      if type(p) == "table" and type(p.name) == "string" and type(p.style) == "table" then
        out[#out + 1] = { key = "preset:" .. i, label = "Preset: " .. p.name, style = p.style }
      end
    end
  end

  local sa = type(euiDB.spellAssignments) == "table" and euiDB.spellAssignments or nil
  local saProfiles = sa and type(sa.profiles) == "table" and sa.profiles or nil
  local saProfile = saProfiles and saProfiles[profileName]
  local specs = type(saProfile) == "table" and type(saProfile.specProfiles) == "table" and saProfile.specProfiles or nil
  if specs then
    local seen = {}
    for _, specKey in ipairs(sortedKeys(specs)) do
      local spec = specs[specKey]
      local tbb = type(spec) == "table" and spec.trackedBuffBars or nil
      local bars = type(tbb) == "table" and tbb.bars or nil
      if type(bars) == "table" then
        for i, bar in ipairs(bars) do
          if type(bar) == "table" then
            local name = (type(bar.customName) == "string" and bar.customName ~= "" and bar.customName)
              or (type(bar.name) == "string" and bar.name) or ("Bar " .. i)
            local label = "Tracking Bar: " .. name
            if seen[label] then label = label .. " (" .. tostring(specKey) .. ")" end
            seen[label] = true
            out[#out + 1] = { key = "bar:" .. tostring(specKey) .. ":" .. i, label = label, style = bar }
          end
        end
      end
    end
  end
  return out
end

-- Duration text: hours and minutes as whole units, whole seconds (rounded up) at or above
-- the decimal threshold, tenths below it.
function S.FormatTime(sec, decimalThreshold)
  if not sec or sec <= 0 then return "" end
  if sec >= 3600 then return string.format("%dh", math.floor(sec / 3600)) end
  if sec >= 60 then return string.format("%dm", math.floor(sec / 60)) end
  if sec >= (decimalThreshold or 10) then return string.format("%d", math.ceil(sec)) end
  return string.format("%.1f", sec)
end

-- The Mage class colour, for blocks in class colour mode (Core.lua sets the game's value).
S.classColor = { 0.25, 0.78, 0.92 }

-- Where the stack blocks go. Returns nil when they are off, else the row's size (w, h), its
-- anchor on the bar (point of the row, relPoint of the bar, x, y) and one rect per block
-- (x, y from the row's bottom left, w, h). The row is centred on the bar's edge.
function S.PipLayout(cfg, n)
  if cfg.pipStyle == "none" or n < 1 then return nil end
  local vertical = cfg.verticalOrientation
  local length = vertical and cfg.height or cfg.width
  -- The icon is a square cut out of one end; the blocks span the fill part only.
  local iconSide = cfg.iconDisplay
  local iconLen = vertical and cfg.width or cfg.height
  if iconSide == "left" or iconSide == "right" then length = length - iconLen end
  local gap = math.max(0, cfg.pipSpacing or 0)
  local thick = math.max(1, cfg.pipHeight or 1)
  local block = cfg.pipSize or 0
  if block <= 0 then
    block = math.floor((length - (n - 1) * gap) / n)
  end
  if block < 1 then block = 1 end
  local total = n * block + (n - 1) * gap
  local off = cfg.pipOffset or 0
  local L = { blocks = {} }
  local before = cfg.pipPosition ~= "bottom" -- top, or left on a vertical bar
  -- With an icon, centre the row on the fill part (the icon is a square at one end).
  local shift = (iconSide == "left" or iconSide == "right") and iconLen / 2 or 0
  if iconSide == "right" then shift = -shift end
  if vertical then
    L.w, L.h = thick, total
    -- On a vertical bar "left" puts the icon at the top: the fill part sits lower.
    if before then
      L.point, L.relPoint, L.x, L.y = "RIGHT", "LEFT", -off, -shift
    else
      L.point, L.relPoint, L.x, L.y = "LEFT", "RIGHT", off, -shift
    end
  else
    L.w, L.h = total, thick
    if before then
      L.point, L.relPoint, L.x, L.y = "BOTTOM", "TOP", shift, off
    else
      L.point, L.relPoint, L.x, L.y = "TOP", "BOTTOM", shift, -off
    end
  end
  for i = 1, n do
    -- Block 1 sits where the fill starts: left (bottom when vertical), or the far end with
    -- reverse fill.
    local slot = cfg.reverseFill and (n - i) or (i - 1)
    local along = slot * (block + gap)
    if vertical then
      L.blocks[i] = { x = 0, y = along, w = thick, h = block }
    else
      L.blocks[i] = { x = along, y = 0, w = block, h = thick }
    end
  end
  return L
end

-- Where a text is really drawn: "none" when its show flag is off, and no name on a vertical
-- bar (as Bar.ApplyStyle draws them).
function S.TextPositions(cfg)
  local name = (cfg.verticalOrientation or cfg.showName == false) and "none" or cfg.namePosition
  local timer = (cfg.showTimer == false) and "none" or cfg.timerPosition
  return name, timer, cfg.stacksPosition
end

S.TEXT_ROOM = 14 -- room for a text drawn above or below the bar

-- How far the bar's stack blocks and outside texts reach past each edge of the bar
-- (left, right, top, bottom; never negative).
function S.Extents(cfg, n)
  local l, r, t, b = 0, 0, 0, 0
  local L = S.PipLayout(cfg, n)
  if L then
    local reach = math.max(0, (cfg.pipOffset or 0) + (cfg.verticalOrientation and L.w or L.h))
    if cfg.verticalOrientation then
      if cfg.pipPosition == "bottom" then r = reach else l = reach end
    else
      if cfg.pipPosition == "bottom" then b = reach else t = reach end
    end
  end
  local name, timer, stacks = S.TextPositions(cfg)
  if name == "top" or timer == "top" or stacks == "top" then t = t + S.TEXT_ROOM end
  if name == "bottom" or timer == "bottom" or stacks == "bottom" then b = b + S.TEXT_ROOM end
  return l, r, t, b
end

-- What the bar shows for a state: fill range and value, fill colour, the three texts and
-- the colour of each stack block.
function S.BarValues(cfg, stacks, left, total, maxStacks)
  local v = {}
  if cfg.stackBasedBar then
    v.min, v.max, v.value = 0, maxStacks, stacks
  else
    v.min, v.max, v.value = 0, total, left
  end
  local atThreshold = cfg.stackThresholdEnabled and stacks > 0 and stacks >= (cfg.stackThreshold or maxStacks)
  if atThreshold then
    v.r, v.g, v.b, v.a = cfg.stackThresholdR, cfg.stackThresholdG, cfg.stackThresholdB, cfg.stackThresholdA
  else
    v.r, v.g, v.b, v.a = cfg.fillR, cfg.fillG, cfg.fillB, cfg.fillA
  end
  local filled
  if atThreshold then
    filled = { cfg.pipThresholdR, cfg.pipThresholdG, cfg.pipThresholdB, cfg.pipThresholdA }
  elseif cfg.pipColorMode == "class" then
    filled = { S.classColor[1], S.classColor[2], S.classColor[3], 1 }
  else
    filled = { cfg.pipR, cfg.pipG, cfg.pipB, cfg.pipA }
  end
  local empty = { cfg.pipEmptyR, cfg.pipEmptyG, cfg.pipEmptyB, cfg.pipEmptyA }
  v.pips = {}
  for i = 1, maxStacks do
    v.pips[i] = (i <= stacks) and filled or empty
  end
  v.timer = stacks > 0 and S.FormatTime(left, cfg.timerDecimalThreshold) or ""
  v.stacks = stacks > 0 and tostring(stacks) or ""
  v.name = (type(cfg.customName) == "string" and cfg.customName ~= "") and cfg.customName or nil
  return v
end

-- Whether the bar should be on screen.
function S.ShouldShow(cfg, isMage, stacks, inCombat, preview)
  if preview then return true end
  if not cfg.enabled or not isMage then return false end
  if cfg.onlyInCombat and not inCombat then return false end
  if cfg.hideWhenInactive and stacks == 0 then return false end
  return true
end

ns.Settings = S
return S
