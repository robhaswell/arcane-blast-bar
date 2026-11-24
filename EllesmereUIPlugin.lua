-- Arcane Blast Bar: optional EllesmereUI integration, through EllesmereUI's public plugin API
-- (EllesmereUI.RegisterPlugin, see its PLUGINS_API.md), Unlock Mode registration and its
-- public media helpers. Every call is checked for existence first; without EllesmereUI, or if
-- a helper goes away, the bar keeps its own look and /abb unlock moves it.
--
-- Rules kept here (PLUGINS_API.md): our own sidebar section only, nothing of EllesmereUI's is
-- replaced or hooked, no "_" fields are read, and buildPage has no side effects during the
-- search pre-build. Tracking Bar presets are read from EllesmereUIDB and copied into our own
-- settings; nothing is ever written to EllesmereUI's data.
local ADDON, ns = ...

local S, Bar = ns.Settings, ns.Bar
local EUI = EllesmereUI
local UNLOCK_KEY = "ArcaneBlastBar"
local LABEL = "Arcane Blast Bar"

local function DB() return ns.DB() end

local function changed()
  ns.Refresh()
end

-- Media ---------------------------------------------------------------------

local texTable, texNames, texOrder

local function loadTextures()
  if texTable or not (EUI and EUI.BuildBarTextureTables) then return end
  texTable, texNames, texOrder = EUI.BuildBarTextureTables(false)
  if EUI.AppendSharedMediaTextures and texNames and texOrder then
    EUI.AppendSharedMediaTextures(texNames, texOrder, nil, texTable)
  end
end

local function useEUIMedia()
  if EUI.ResolveTexturePath and EUI.BuildBarTextureTables then
    ns.Media.Texture = function(key)
      loadTextures()
      return EUI.ResolveTexturePath(texTable, key, "Interface\\Buttons\\WHITE8x8")
        or "Interface\\Buttons\\WHITE8x8"
    end
  end
  if EUI.ApplyModuleFont then
    -- "cdm" is the Cooldown Manager's font setting, the one its Tracking Bars use.
    ns.Media.Font = function(fs, size) EUI.ApplyModuleFont(fs, nil, size, "cdm") end
  end
end

-- Unlock Mode ---------------------------------------------------------------

local function registerUnlock()
  if not EUI.RegisterUnlockElements then return end
  local opts = {
    key = UNLOCK_KEY, label = LABEL, group = LABEL, order = 900,
    getFrame = function() return Bar.frame end,
    getSize = function() local c = DB(); return c.width, c.height end,
    savePos = function(_, point, relPoint, x, y) ns.SavePosition(point, relPoint, x, y) end,
    loadPos = function()
      local c = DB()
      return { point = c.point, relPoint = c.relPoint, x = c.x, y = c.y }
    end,
    clearPos = function()
      local c, d = DB(), S.DEFAULTS
      c.point, c.relPoint, c.x, c.y = d.point, d.relPoint, d.x, d.y
    end,
    applyPos = function() ns.ApplyPosition() end,
    setWidth = function(_, w) DB().width = math.floor(w + 0.5); changed() end,
    setHeight = function(_, h) DB().height = math.floor(h + 0.5); changed() end,
    isHidden = function() return not DB().enabled end,
  }
  local elem = EUI.MakeUnlockElement and EUI.MakeUnlockElement(opts) or opts
  EUI:RegisterUnlockElements({ elem }, ADDON)
  if EUI.RegisterUnlockModeListener then
    EUI:RegisterUnlockModeListener(ADDON, function(active) ns.SetPreview("euiUnlock", active) end)
  end
  ns.IsAnchoredElsewhere = function()
    return EUI.IsUnlockAnchored and EUI.IsUnlockAnchored(UNLOCK_KEY) and true or false
  end
  table.insert(ns.refreshHooks, function()
    if EUI.PropagateAnchorChain then EUI.PropagateAnchorChain(UNLOCK_KEY) end
  end)
end

-- Preview -------------------------------------------------------------------
-- A live copy of the bar in the page header above the options (the plugin API's slot for
-- previews, as on the Unit Frames page), cycling through 1 to 4 stacks with the timer
-- running. EllesmereUI detaches the header's children when the page or the panel goes away;
-- the holder is re-attached on each build, and its OnUpdate only runs while it is visible.

local PAD = 16           -- space above and below the preview
local REDRAW = 0.033     -- seconds between redraws (about 30 a second)
local holder, previewBar
local stale = false      -- settings changed while the preview was hidden
local building = false   -- inside the header builder (it reports the height itself)
local sinceDraw = 0

-- Header height for the current settings.
local function previewHeight()
  local cfg = DB()
  local _, _, t, b = S.Extents(cfg, ns.Tracker.MAX_STACKS)
  return math.floor(cfg.height + t + b + PAD * 2 + 0.5)
end

local function drawPreview()
  local cfg = DB()
  local stacks, left, total = ns.PreviewState(GetTime())
  Bar.Draw(cfg, S.BarValues(cfg, stacks, left, total, ns.Tracker.MAX_STACKS), stacks, ns.DefaultName(), previewBar)
end

local function layoutPreview()
  local cfg = DB()
  Bar.ApplyStyle(cfg, ns.Tracker.MAX_STACKS, previewBar)
  -- ApplyStyle gives the bar its own Bar Strata; in the panel it must draw on the panel's.
  previewBar:SetFrameStrata(holder:GetFrameStrata())
  previewBar:SetFrameLevel(holder:GetFrameLevel() + 2)
  local l, r, t = S.Extents(cfg, ns.Tracker.MAX_STACKS)
  previewBar:ClearAllPoints()
  previewBar:SetPoint("TOP", holder, "TOP", (l - r) / 2, -(PAD + t))
  previewBar:Show()
  stale = false
  drawPreview()
end

-- Lays the preview out again and resizes the header to fit.
local function relayout()
  layoutPreview()
  if not building and EUI.UpdateContentHeaderHeight then
    EUI:UpdateContentHeaderHeight(previewHeight())
  end
end

local function buildHolder()
  if holder then return end
  holder = CreateFrame("Frame")
  previewBar = Bar.New(nil, holder)
  holder:SetScript("OnUpdate", function(_, elapsed)
    sinceDraw = sinceDraw + elapsed
    if sinceDraw < REDRAW then return end
    sinceDraw = 0
    drawPreview()
  end)
  -- Shown again from EllesmereUI's page cache: catch up on changes made meanwhile.
  holder:SetScript("OnShow", function()
    if stale then relayout() end
  end)
  table.insert(ns.refreshHooks, function()
    if holder:IsVisible() then relayout() else stale = true end
  end)
end

local function headerBuilder()
  return function(header)
    if EUI.IsSearchPrebuild and EUI.IsSearchPrebuild() then return 0 end
    buildHolder()
    holder:SetParent(header)
    holder:ClearAllPoints()
    holder:SetAllPoints(header)
    holder:SetFrameLevel(header:GetFrameLevel() + 1)
    building = true
    holder:Show()
    layoutPreview()
    building = false
    return previewHeight()
  end
end

-- Options page --------------------------------------------------------------

local POSITIONS = { none = "None", center = "Center", left = "Left", right = "Right", top = "Top", bottom = "Bottom" }
local POSITION_ORDER = { "none", "left", "center", "right", "top", "bottom" }
local ICONS = { none = "None", left = "Left (Top)", right = "Right (Bottom)" }
local ICON_ORDER = { "none", "left", "right" }
local FILL = { time = "Time Left (18 s)", stacks = "Stacks (of 4)" }
local FILL_ORDER = { "time", "stacks" }
local PIP_STYLES = { none = "None", modern = "Modern" }
local PIP_STYLE_ORDER = { "none", "modern" }
local PIP_POS_H = { top = "Top", bottom = "Bottom" }
local PIP_POS_V = { top = "Left", bottom = "Right" }
local PIP_POS_ORDER = { "top", "bottom" }
local STRATA_ORDER = { "BACKGROUND", "LOW", "MEDIUM", "HIGH", "DIALOG" }
local STRATA = { BACKGROUND = "Background", LOW = "Low", MEDIUM = "Medium", HIGH = "High", DIALOG = "Dialog" }

local function slider(text, key, min, max, step, tooltip)
  return { type = "slider", text = text, min = min, max = max, step = step, tooltip = tooltip,
    getValue = function() return DB()[key] end,
    setValue = function(v) DB()[key] = v; changed() end }
end

local function toggle(text, key, tooltip)
  return { type = "toggle", text = text, tooltip = tooltip,
    getValue = function() return DB()[key] and true or false end,
    setValue = function(v) DB()[key] = v and true or false; changed() end }
end

local function dropdown(text, key, values, order, tooltip)
  return { type = "dropdown", text = text, values = values, order = order, tooltip = tooltip,
    getValue = function() return DB()[key] end,
    setValue = function(v) DB()[key] = v; changed() end }
end

-- A text position. Picking one also turns the text's show flag back on.
local function textPosition(text, key, flag)
  return { type = "dropdown", text = text, values = POSITIONS, order = POSITION_ORDER,
    getValue = function()
      local c = DB()
      if flag and c[flag] == false then return "none" end
      return c[key]
    end,
    setValue = function(v)
      local c = DB()
      c[key] = v
      if flag then c[flag] = true end
      changed()
    end }
end

local function color(text, prefix, hasAlpha)
  return { type = "colorpicker", text = text, hasAlpha = hasAlpha,
    getValue = function()
      local c = DB()
      return c[prefix .. "R"], c[prefix .. "G"], c[prefix .. "B"], c[prefix .. "A"]
    end,
    setValue = function(r, g, b, a)
      local c = DB()
      c[prefix .. "R"], c[prefix .. "G"], c[prefix .. "B"] = r, g, b
      if hasAlpha and a then c[prefix .. "A"] = a end
      changed()
    end }
end

local function textureChoices()
  loadTextures()
  local values, order = {}, {}
  if texNames and texOrder then
    for _, k in ipairs(texOrder) do
      if texNames[k] then values[k] = texNames[k]; order[#order + 1] = k end
    end
  end
  if not values.none then values.none = "None"; table.insert(order, 1, "none") end
  return values, order
end

-- Style sources: EllesmereUI's Tracking Bar presets and Tracking Bars, read when the page builds.
local selectedSource
local sourcesByKey = {}

local function sourceChoices()
  local values, order = {}, {}
  sourcesByKey = {}
  for _, src in ipairs(S.ListStyleSources(EllesmereUIDB)) do
    values[src.key] = src.label
    order[#order + 1] = src.key
    sourcesByKey[src.key] = src
  end
  if selectedSource and not sourcesByKey[selectedSource] then selectedSource = nil end
  if not selectedSource then selectedSource = order[1] end
  return values, order
end

local function refreshPage()
  if EUI.RefreshPage then EUI:RefreshPage(true) end
end

local function applySource()
  local src = selectedSource and sourcesByKey[selectedSource]
  if not src then
    print("Arcane Blast Bar: no Tracking Bar preset or bar to copy from.")
    return
  end
  local n = S.ImportStyle(DB(), src.style)
  DB().stylePresetName = src.label
  changed()
  refreshPage()
  print(string.format("Arcane Blast Bar: copied %d settings from %s.", n, src.label))
end

-- An empty half: EllesmereUI's blank cell when available (its pages never pass nil).
local function blank()
  return EUI.BlankRowCfg and EUI.BlankRowCfg() or { type = "spacer" }
end

-- Greys a row out, with the reason in its tooltip, while it has no effect.
local function onlyWhen(cfg, isOff, why)
  cfg.disabled = isOff
  cfg.disabledTooltip = why
  cfg.rawTooltip = true -- our own sentence, not EllesmereUI's "This option requires ..." wrapper
  return cfg
end

local function stacksOnly(cfg)
  return onlyWhen(cfg, function() return not DB().stackBasedBar end,
    "Only used when Fill Shows is set to Stacks.")
end

local function pipsOnly(cfg)
  return onlyWhen(cfg, function() return DB().pipStyle == "none" end,
    "Only used when Enable Stack Blocks is set to Modern.")
end

local function row(W, parent, y, left, right)
  local _, h = W:DualRow(parent, y, left, right or blank())
  return y - h
end

local function header(W, parent, y, text)
  local _, h = W:SectionHeader(parent, text, y)
  return y - h
end

local function buildPage(_, parent, yOffset)
  local W = EUI.Widgets
  local y = yOffset
  local vertical = DB().verticalOrientation

  -- The preview, in the page header. EllesmereUI's own pages set their header from the page builder, as
  -- here; getHeaderBuilder (below) only serves its other routes into a page, e.g. search.
  if not (EUI.IsSearchPrebuild and EUI.IsSearchPrebuild()) and EUI.SetContentHeader then
    EUI:SetContentHeader(headerBuilder())
  end

  y = header(W, parent, y, "PRESET STYLE")
  local srcValues, srcOrder = sourceChoices()
  if #srcOrder == 0 then
    srcValues, srcOrder = { none = "No Tracking Bar presets found" }, { "none" }
  end
  y = row(W, parent, y,
    { type = "dropdown", text = "Copy Style From", values = srcValues, order = srcOrder,
      tooltip = "A Cooldown Manager Tracking Bar preset, or one of your Tracking Bars. Copies its look into this bar; EllesmereUI's own settings are not changed.",
      getValue = function() return selectedSource or srcOrder[1] end,
      setValue = function(v) selectedSource = v end },
    { type = "toggle", text = "Enabled",
      getValue = function() return DB().enabled end,
      setValue = function(v) DB().enabled = v and true or false; changed() end })
  local _, h = W:WideButton(parent, "Apply to Bar", y, applySource)
  y = y - h

  y = header(W, parent, y, "BAR LAYOUT")
  y = row(W, parent, y, slider("Height", "height", 4, 80, 1), slider("Width", "width", 20, 600, 1))
  y = row(W, parent, y,
    -- The stack blocks' position names follow the orientation: rebuild the page.
    { type = "toggle", text = "Vertical Orientation",
      getValue = function() return DB().verticalOrientation end,
      setValue = function(v) DB().verticalOrientation = v and true or false; changed(); refreshPage() end },
    (function() local v, o = textureChoices(); return dropdown("Bar Texture", "texture", v, o) end)())
  y = row(W, parent, y, textPosition("Name Text", "namePosition", "showName"),
    textPosition("Duration Text", "timerPosition", "showTimer"))
  y = row(W, parent, y, textPosition("Stacks Text", "stacksPosition"),
    dropdown("Bar Strata", "strata", STRATA, STRATA_ORDER))
  y = row(W, parent, y,
    { type = "dropdown", text = "Fill Shows", values = FILL, order = FILL_ORDER,
      tooltip = "Time Left: the fill empties over the 18 s from the first stack. Stacks: one quarter per stack.",
      getValue = function() return DB().stackBasedBar and "stacks" or "time" end,
      setValue = function(v) DB().stackBasedBar = (v == "stacks"); changed(); refreshPage() end },
    toggle("Reverse Fill", "reverseFill"))
  y = row(W, parent, y,
    stacksOnly(toggle("Smooth Bars", "smoothBars", "Ease the fill from one stack count to the next.")),
    stacksOnly(toggle("Charge Hash Lines", "chargeHashLines", "Dividers between the four stacks on the fill.")))

  y = header(W, parent, y, "COLORS")
  y = row(W, parent, y, color("Fill Color", "fill", true), color("Background Color", "bg", true))
  y = row(W, parent, y,
    { type = "toggle", text = "Stack Color",
      tooltip = "Change the bar's fill colour, and the stack blocks' colour, at a stack count.",
      getValue = function() return DB().stackThresholdEnabled end,
      setValue = function(v) DB().stackThresholdEnabled = v and true or false; changed(); refreshPage() end },
    color("Stack Color At Threshold", "stackThreshold", true))
  y = row(W, parent, y, slider("Stack Threshold", "stackThreshold", 1, 4, 1),
    stacksOnly(color("Hash Line Color", "chargeHashLine", true)))

  y = header(W, parent, y, "STACK BLOCKS")
  y = row(W, parent, y,
    { type = "dropdown", text = "Enable Stack Blocks", values = PIP_STYLES, order = PIP_STYLE_ORDER,
      tooltip = "Four blocks beside the bar, one lit per stack, like the Unit Frames class resource.",
      getValue = function() return DB().pipStyle end,
      setValue = function(v) DB().pipStyle = v; changed(); refreshPage() end },
    pipsOnly({ type = "multiSwatch", text = "Fill Color", swatches = {
      { tooltip = "Empty Block Color", hasAlpha = true,
        getValue = function() local c = DB(); return c.pipEmptyR, c.pipEmptyG, c.pipEmptyB, c.pipEmptyA end,
        setValue = function(r, g, b, a)
          local c = DB(); c.pipEmptyR, c.pipEmptyG, c.pipEmptyB = r, g, b
          if a then c.pipEmptyA = a end
          changed()
        end },
      { tooltip = "Custom Colored",
        getValue = function() local c = DB(); return c.pipR, c.pipG, c.pipB, 1 end,
        setValue = function(r, g, b)
          local c = DB(); c.pipR, c.pipG, c.pipB = r, g, b; c.pipColorMode = "custom"
          changed(); refreshPage()
        end,
        refreshAlpha = function() return DB().pipColorMode == "class" and 0.3 or 1 end },
      { tooltip = "Class Colored",
        getValue = function() local cc = S.classColor; return cc[1], cc[2], cc[3], 1 end,
        setValue = function() end,
        onClick = function() DB().pipColorMode = "class"; changed(); refreshPage() end,
        refreshAlpha = function() return DB().pipColorMode == "class" and 1 or 0.3 end },
    } }))
  y = row(W, parent, y,
    pipsOnly({ type = "dropdown", text = "Position",
      values = vertical and PIP_POS_V or PIP_POS_H, order = PIP_POS_ORDER,
      getValue = function() return DB().pipPosition end,
      setValue = function(v) DB().pipPosition = v; changed() end }),
    pipsOnly(slider("Size", "pipSize", 0, 150, 1, "The length of each block. 0 fills the bar's length.")))
  y = row(W, parent, y,
    pipsOnly(slider("Bar Spacing", "pipSpacing", 0, 20, 1, "The gap between the blocks.")),
    pipsOnly(color("Background Color", "pipBg", true)))
  y = row(W, parent, y,
    pipsOnly(slider("Distance From Bar", "pipOffset", -20, 40, 1, "The gap between the blocks and the bar.")),
    pipsOnly(slider("Block Height", "pipHeight", 1, 40, 1, "The thickness of each block.")))
  y = row(W, parent, y,
    onlyWhen(color("Color At Threshold", "pipThreshold", true),
      function() local c = DB(); return c.pipStyle == "none" or not c.stackThresholdEnabled end,
      "Only used when Stack Color (under Colors) is on: the blocks change to this colour at its Stack Threshold."),
    nil)

  y = header(W, parent, y, "TEXT")
  y = row(W, parent, y, color("Name Text Color", "nameText", true), slider("Name Text Size", "nameSize", 6, 32, 1))
  y = row(W, parent, y, color("Duration Text Color", "timerText", true), slider("Duration Text Size", "timerSize", 6, 32, 1))
  y = row(W, parent, y, color("Stacks Text Color", "stacksText", true), slider("Stacks Text Size", "stacksSize", 6, 32, 1))
  y = row(W, parent, y, slider("Decimals Below (s)", "timerDecimalThreshold", 0, 18, 1,
    "The duration shows tenths of a second below this many seconds."), nil)

  y = header(W, parent, y, "DISPLAY")
  y = row(W, parent, y, toggle("Hide When Inactive", "hideWhenInactive"), toggle("Only In Combat", "onlyInCombat"))
  y = row(W, parent, y, dropdown("Show Icon", "iconDisplay", ICONS, ICON_ORDER), toggle("Show Spark", "showSpark"))
  y = row(W, parent, y, slider("Opacity", "opacity", 0, 1, 0.05), slider("Border Size", "borderSize", 0, 4, 1))
  y = row(W, parent, y, color("Border Color", "border", true), nil)

  -- Total content height from the page top, as EllesmereUI's own pages return it.
  return math.abs(y)
end

local function registerPlugin()
  if not EUI.RegisterPlugin then return end
  EUI.RegisterPlugin(ADDON, {
    label = LABEL,
    modules = {
      {
        key = "Bar",
        title = LABEL,
        description = "Arcane Blast stacks and their 18 s window, styled like a Tracking Bar.",
        pages = { "Bar" },
        buildPage = buildPage,
        getHeaderBuilder = headerBuilder,
        onReset = function() ns.ResetAll() end,
      },
    },
  })
  ns.OpenOptions = function() return EUI.OpenPlugin and EUI.OpenPlugin(ADDON) or false end
  -- A reset (footer button or /abb reset) also rebuilds an open options page.
  table.insert(ns.resetHooks, refreshPage)
end

-- Runs at PLAYER_LOGIN, before the first style is applied (Core.lua).
function ns.Integrate()
  if not EUI then return end
  useEUIMedia()
  -- Only a Mage gets a mover: on other classes the bar never shows.
  if ns.IsMage() then registerUnlock() end
end

-- The plugin itself registers from the main chunk; its pages only build once the panel opens.
if EUI then registerPlugin() end
