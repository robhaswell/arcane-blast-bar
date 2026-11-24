-- Arcane Blast Bar: the bar frame. Builds once, restyles from the settings, and draws a state.
local _, ns = ...

local Bar = {}
ns.Bar = Bar

local WHITE = "Interface\\Buttons\\WHITE8x8"
local SPARK = "Interface\\CastingBar\\UI-CastingBar-Spark"
local ICON_FALLBACK = "Interface\\Icons\\Spell_Arcane_Blast" -- if the spell texture can't be read

-- Media hooks: the EllesmereUI integration replaces these to use EUI's textures and fonts.
ns.Media = ns.Media or {}
function ns.Media.Texture(key) return WHITE end
function ns.Media.Font(fs, size)
  fs:SetFont(STANDARD_TEXT_FONT, size, "OUTLINE")
end

local main -- the bar on screen (Bar.frame); the options preview builds its own with Bar.New

local function newText(parent)
  local fs = parent:CreateFontString(nil, "OVERLAY")
  fs:SetWordWrap(false)
  return fs
end

-- The on-screen bar, built once.
function Bar.Create()
  if main then return main end
  main = Bar.New("ArcaneBlastBarFrame", UIParent)
  main:SetClampedToScreen(true)
  Bar.frame = main
  return main
end

-- Builds a bar: the frame, its fill, texts, icon, spark, dividers, border and stack blocks.
function Bar.New(name, parent)
  local f = CreateFrame("Frame", name, parent)
  f:Hide()

  f.bg = f:CreateTexture(nil, "BACKGROUND")

  f.bar = CreateFrame("StatusBar", nil, f)
  f.bar:SetMinMaxValues(0, 1)
  f.bar:SetValue(0)

  f.icon = f:CreateTexture(nil, "ARTWORK")
  f.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

  f.overlay = CreateFrame("Frame", nil, f)
  f.overlay:SetAllPoints(f)
  f.overlay:SetFrameLevel(f.bar:GetFrameLevel() + 3)

  f.spark = f.overlay:CreateTexture(nil, "OVERLAY")
  f.spark:SetTexture(SPARK)
  f.spark:SetBlendMode("ADD")

  f.dividers = {}
  for i = 1, 3 do
    f.dividers[i] = f.overlay:CreateTexture(nil, "OVERLAY")
  end

  f.border = {}
  for i = 1, 4 do
    f.border[i] = f.overlay:CreateTexture(nil, "OVERLAY")
  end

  f.nameText = newText(f.overlay)
  f.timerText = newText(f.overlay)
  f.stacksText = newText(f.overlay)

  -- Stack blocks: a row of squares beside the bar, like a class resource.
  f.pips = CreateFrame("Frame", nil, f)
  f.pips.bg = f.pips:CreateTexture(nil, "BACKGROUND")
  f.pips.bg:SetAllPoints(f.pips)
  f.pips.blocks = {}
  for i = 1, 4 do
    f.pips.blocks[i] = f.pips:CreateTexture(nil, "ARTWORK")
  end

  return f
end

local function placeText(fs, bar, pos, x, y)
  fs:ClearAllPoints()
  if pos == "none" then
    fs:Hide()
    return
  end
  fs:Show()
  x, y = x or 0, y or 0
  if pos == "left" then
    fs:SetPoint("LEFT", bar, "LEFT", 4 + x, y); fs:SetJustifyH("LEFT")
  elseif pos == "right" then
    fs:SetPoint("RIGHT", bar, "RIGHT", -4 + x, y); fs:SetJustifyH("RIGHT")
  elseif pos == "top" then
    fs:SetPoint("BOTTOM", bar, "TOP", x, 2 + y); fs:SetJustifyH("CENTER")
  elseif pos == "bottom" then
    fs:SetPoint("TOP", bar, "BOTTOM", x, -2 + y); fs:SetJustifyH("CENTER")
  else
    fs:SetPoint("CENTER", bar, "CENTER", x, y); fs:SetJustifyH("CENTER")
  end
end

-- Lays out the stack blocks beside the bar (Settings.PipLayout does the maths).
local function layoutPips(fr, cfg, maxStacks)
  local p = fr.pips
  local L = ns.Settings.PipLayout(cfg, maxStacks)
  if not L then
    p:Hide()
    return
  end
  p:Show()
  p:ClearAllPoints()
  p:SetSize(L.w, L.h)
  p:SetPoint(L.point, fr, L.relPoint, L.x, L.y)
  p.bg:SetColorTexture(cfg.pipBgR, cfg.pipBgG, cfg.pipBgB, cfg.pipBgA)
  local tex = ns.Media.Texture(cfg.texture)
  for i, block in ipairs(p.blocks) do
    block:ClearAllPoints()
    local b = L.blocks[i]
    if b then
      block:SetTexture(tex)
      block:SetSize(b.w, b.h)
      block:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", b.x, b.y)
      block:Show()
    else
      block:Hide()
    end
  end
end

-- Applies every style setting. Cheap enough to call on any settings change.
-- fr: the bar to style (the on-screen one when nil).
function Bar.ApplyStyle(cfg, maxStacks, fr)
  fr = fr or Bar.Create()
  local vertical = cfg.verticalOrientation
  local w, h = cfg.width, cfg.height
  fr:SetSize(w, h)
  fr:SetFrameStrata(cfg.strata or "MEDIUM")
  fr:SetAlpha(cfg.opacity or 1)

  -- Icon: a square cut out of the bar, on the left/top or right/bottom.
  local iconSide = cfg.iconDisplay
  local iconSize = vertical and w or h
  fr.icon:ClearAllPoints()
  fr.bar:ClearAllPoints()
  if iconSide == "left" or iconSide == "right" then
    local tex = C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(400574)
    fr.icon:SetTexture(tex or ICON_FALLBACK)
    fr.icon:SetSize(iconSize, iconSize)
    fr.icon:Show()
    if vertical then
      if iconSide == "left" then
        fr.icon:SetPoint("TOP", fr, "TOP")
        fr.bar:SetPoint("TOPLEFT", fr.icon, "BOTTOMLEFT"); fr.bar:SetPoint("BOTTOMRIGHT", fr, "BOTTOMRIGHT")
      else
        fr.icon:SetPoint("BOTTOM", fr, "BOTTOM")
        fr.bar:SetPoint("TOPLEFT", fr, "TOPLEFT"); fr.bar:SetPoint("BOTTOMRIGHT", fr.icon, "TOPRIGHT")
      end
    else
      if iconSide == "left" then
        fr.icon:SetPoint("LEFT", fr, "LEFT")
        fr.bar:SetPoint("TOPLEFT", fr.icon, "TOPRIGHT"); fr.bar:SetPoint("BOTTOMRIGHT", fr, "BOTTOMRIGHT")
      else
        fr.icon:SetPoint("RIGHT", fr, "RIGHT")
        fr.bar:SetPoint("TOPLEFT", fr, "TOPLEFT"); fr.bar:SetPoint("BOTTOMRIGHT", fr.icon, "BOTTOMLEFT")
      end
    end
  else
    fr.icon:Hide()
    fr.bar:SetAllPoints(fr)
  end

  fr.bg:ClearAllPoints()
  fr.bg:SetAllPoints(fr.bar)
  fr.bg:SetColorTexture(cfg.bgR, cfg.bgG, cfg.bgB, cfg.bgA)

  fr.bar:SetStatusBarTexture(ns.Media.Texture(cfg.texture))
  fr.bar:SetOrientation(vertical and "VERTICAL" or "HORIZONTAL")
  fr.bar:SetReverseFill(cfg.reverseFill and true or false)
  fr.bar:SetStatusBarColor(cfg.fillR, cfg.fillG, cfg.fillB, cfg.fillA)

  -- Spark on the moving edge of the fill.
  local fill = fr.bar:GetStatusBarTexture()
  fr.spark:ClearAllPoints()
  if vertical then
    fr.spark:SetSize(w * 2.2, 12)
    fr.spark:SetTexCoord(0, 1, 1, 1, 0, 0, 1, 0) -- the stock spark is vertical: turn it on its side
    fr.spark:SetPoint("CENTER", fill, cfg.reverseFill and "BOTTOM" or "TOP")
  else
    fr.spark:SetSize(12, h * 2.2)
    fr.spark:SetTexCoord(0, 1, 0, 1)
    fr.spark:SetPoint("CENTER", fill, cfg.reverseFill and "LEFT" or "RIGHT")
  end

  -- Stack dividers (stack mode only): at 1/4, 2/4, 3/4 of the bar.
  local showDividers = cfg.stackBasedBar and cfg.chargeHashLines
  local hasIcon = iconSide == "left" or iconSide == "right"
  local barW = (hasIcon and not vertical) and (w - iconSize) or w
  local barH = (hasIcon and vertical) and (h - iconSize) or h
  for i, d in ipairs(fr.dividers) do
    d:ClearAllPoints()
    if showDividers and i < maxStacks then
      local lw = cfg.chargeHashLineWidth or 2
      d:SetColorTexture(cfg.chargeHashLineR, cfg.chargeHashLineG, cfg.chargeHashLineB, cfg.chargeHashLineA)
      local frac = i / maxStacks
      if vertical then
        local off = (cfg.reverseFill and (1 - frac) or frac) * barH
        d:SetSize(w, lw)
        d:SetPoint("CENTER", fr.bar, "BOTTOM", 0, off)
      else
        local off = (cfg.reverseFill and (1 - frac) or frac) * barW
        d:SetSize(lw, h)
        d:SetPoint("CENTER", fr.bar, "LEFT", off, 0)
      end
      d:Show()
    else
      d:Hide()
    end
  end

  -- Border: four edges of borderSize pixels around the whole frame.
  local bs = cfg.borderSize or 0
  local b = fr.border
  for i = 1, 4 do b[i]:ClearAllPoints() end
  if bs > 0 then
    for i = 1, 4 do
      b[i]:SetColorTexture(cfg.borderR, cfg.borderG, cfg.borderB, cfg.borderA or 1)
      b[i]:Show()
    end
    b[1]:SetPoint("TOPLEFT", fr, "TOPLEFT", -bs, bs); b[1]:SetPoint("BOTTOMRIGHT", fr, "TOPRIGHT", bs, 0)
    b[2]:SetPoint("TOPLEFT", fr, "BOTTOMLEFT", -bs, 0); b[2]:SetPoint("BOTTOMRIGHT", fr, "BOTTOMRIGHT", bs, -bs)
    b[3]:SetPoint("TOPLEFT", fr, "TOPLEFT", -bs, 0); b[3]:SetPoint("BOTTOMRIGHT", fr, "BOTTOMLEFT", 0, 0)
    b[4]:SetPoint("TOPLEFT", fr, "TOPRIGHT", 0, 0); b[4]:SetPoint("BOTTOMRIGHT", fr, "BOTTOMRIGHT", bs, 0)
  else
    for i = 1, 4 do b[i]:Hide() end
  end

  -- Texts. Like EllesmereUI's bars, no name text on a vertical bar.
  ns.Media.Font(fr.nameText, cfg.nameSize)
  ns.Media.Font(fr.timerText, cfg.timerSize)
  ns.Media.Font(fr.stacksText, cfg.stacksSize)
  fr.nameText:SetTextColor(cfg.nameTextR, cfg.nameTextG, cfg.nameTextB, cfg.nameTextA)
  fr.timerText:SetTextColor(cfg.timerTextR, cfg.timerTextG, cfg.timerTextB, cfg.timerTextA)
  fr.stacksText:SetTextColor(cfg.stacksTextR, cfg.stacksTextG, cfg.stacksTextB, cfg.stacksTextA)
  local namePos, timerPos, stacksPos = ns.Settings.TextPositions(cfg)
  placeText(fr.nameText, fr.bar, namePos, cfg.nameX, cfg.nameY)
  placeText(fr.timerText, fr.bar, timerPos, cfg.timerX, cfg.timerY)
  placeText(fr.stacksText, fr.bar, stacksPos, cfg.stacksX, cfg.stacksY)

  layoutPips(fr, cfg, maxStacks)

  -- Keep the blocks and outside texts on screen too when the bar is clamped to it.
  local l, r, t, b = ns.Settings.Extents(cfg, maxStacks)
  fr:SetClampRectInsets(-l, r, t, -b)

  fr._lastMax, fr._lastStacks, fr._lastName = nil, nil, nil
end

-- Forgets the last drawn stack count, so the next draw snaps instead of easing from it.
function Bar.Forget(fr)
  fr = fr or main
  if fr then fr._lastStacks = nil end
end

-- Draws one state. v comes from Settings.BarValues. fr: the bar (the on-screen one when nil).
function Bar.Draw(cfg, v, stacks, defaultName, fr)
  fr = fr or main
  if not fr then return end
  if fr._lastMax ~= v.max then
    fr.bar:SetMinMaxValues(v.min, v.max)
    fr._lastMax = v.max
  end
  local interp = Enum and Enum.StatusBarInterpolation and Enum.StatusBarInterpolation.ExponentialEaseOut
  -- Ease only between counts the player saw; a bar that just appeared snaps (Bar.Forget).
  if cfg.stackBasedBar and cfg.smoothBars and interp and fr._lastStacks ~= nil then
    if fr._lastStacks ~= stacks then fr.bar:SetValue(v.value, interp) end
  else
    fr.bar:SetValue(v.value)
  end
  fr._lastStacks = stacks
  fr.bar:SetStatusBarColor(v.r, v.g, v.b, v.a)
  fr.timerText:SetText(v.timer)
  fr.stacksText:SetText(v.stacks)
  local name = v.name or defaultName
  if fr._lastName ~= name then
    fr.nameText:SetText(name)
    fr._lastName = name
  end
  fr.spark:SetShown(cfg.showSpark and stacks > 0 and v.value > v.min and v.value < v.max)
  if fr.pips:IsShown() then
    for i, block in ipairs(fr.pips.blocks) do
      local c = v.pips[i]
      if c then block:SetVertexColor(c[1], c[2], c[3], c[4]) end
    end
  end
end
