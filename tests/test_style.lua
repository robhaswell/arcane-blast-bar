local T = ...
local S = T.load("Settings.lua").Settings

T.test("InitDB fills defaults and keeps saved values", function()
  local db = S.InitDB({ width = 100 })
  T.eq(db.width, 100, "kept")
  T.eq(db.height, 24, "default")
  T.eq(S.InitDB(nil).enabled, true, "nil db")
end)

T.test("Reset restores defaults", function()
  local db = S.InitDB({ width = 100, junk = 1 })
  S.Reset(db)
  T.eq(db.width, 270, "width"); T.eq(db.junk, nil, "junk gone")
end)

T.test("ImportStyle copies style keys of the right type only", function()
  local db = S.InitDB({})
  local n = S.ImportStyle(db, { width = 300, height = "big", fillR = 0.5, spellID = 400588, stackBasedBar = true, texture = "sm:Flat" })
  T.eq(db.width, 300, "width"); T.eq(db.height, 24, "wrong type ignored")
  T.eq(db.fillR, 0.5, "colour"); T.eq(db.spellID, nil, "identity not copied")
  T.eq(db.stackBasedBar, false, "mode not copied"); T.eq(db.texture, "sm:Flat", "texture")
  T.eq(n, 3, "count")
end)

T.test("ImportStyle maps hidden texts without positions", function()
  local db = S.InitDB({})
  S.ImportStyle(db, { showTimer = false, showName = false })
  T.eq(db.timerPosition, "none", "timer"); T.eq(db.namePosition, "none", "name")
end)

local euiDB = {
  activeProfile = "Main",
  profiles = { Main = { addons = { EllesmereUICooldownManager = {
    tbbStylePresets = { { name = "Bar", style = { width = 250 } }, { name = "bad" } },
  } } } },
  spellAssignments = { profiles = { Main = { specProfiles = {
    ["65"] = { trackedBuffBars = { bars = { { name = "Missile Barrage", width = 270 }, { customName = "Custom" } } } },
    ["62"] = { trackedBuffBars = { bars = { { name = "Missile Barrage" } } } },
  } } } },
}

T.test("ListStyleSources finds presets then tracking bars of the active profile", function()
  local list = S.ListStyleSources(euiDB)
  T.eq(#list, 4, "count")
  T.eq(list[1].label, "Preset: Bar", "preset")
  T.eq(list[1].style.width, 250, "preset style")
  T.eq(list[2].label, "Tracking Bar: Missile Barrage", "first bar (spec 62 sorts first)")
  T.eq(list[3].label, "Tracking Bar: Missile Barrage (65)", "duplicate name gets its spec")
  T.eq(list[4].label, "Tracking Bar: Custom", "custom name")
end)

T.test("ListStyleSources survives missing or odd data", function()
  T.eq(#S.ListStyleSources(nil), 0, "nil")
  T.eq(#S.ListStyleSources({ profiles = 5 }), 0, "odd")
  T.eq(#S.ListStyleSources({ profiles = { Default = {} } }), 0, "empty default")
end)

T.test("FormatTime", function()
  T.eq(S.FormatTime(0), "", "zero")
  T.eq(S.FormatTime(17.2), "18", "whole seconds rounded up")
  T.eq(S.FormatTime(9.94), "9.9", "tenths below 10")
  T.eq(S.FormatTime(4.2, 3), "5", "custom threshold")
  T.eq(S.FormatTime(75), "1m", "minutes")
end)

T.test("BarValues in time and stack modes", function()
  local cfg = S.InitDB({})
  local v = S.BarValues(cfg, 2, 9.5, 18, 4)
  T.eq(v.max, 18, "time max"); T.eq(v.value, 9.5, "time value")
  T.eq(v.stacks, "2", "stacks text"); T.eq(v.timer, "9.5", "timer text")
  cfg.stackBasedBar = true
  v = S.BarValues(cfg, 3, 9.5, 18, 4)
  T.eq(v.max, 4, "stack max"); T.eq(v.value, 3, "stack value")
  v = S.BarValues(cfg, 0, 0, 18, 4)
  T.eq(v.timer, "", "no timer at 0"); T.eq(v.stacks, "", "no stacks at 0")
end)

T.test("stack threshold colour", function()
  local cfg = S.InitDB({ stackThresholdEnabled = true, stackThreshold = 4 })
  T.eq(S.BarValues(cfg, 3, 5, 18, 4).r, cfg.fillR, "below")
  T.eq(S.BarValues(cfg, 4, 5, 18, 4).r, cfg.stackThresholdR, "at")
end)

T.test("ShouldShow", function()
  local cfg = S.InitDB({})
  T.eq(S.ShouldShow(cfg, true, 0, false, false), false, "inactive hidden")
  T.eq(S.ShouldShow(cfg, true, 1, false, false), true, "active")
  T.eq(S.ShouldShow(cfg, false, 1, false, false), false, "not a mage")
  T.eq(S.ShouldShow(cfg, false, 0, false, true), true, "preview")
  cfg.onlyInCombat = true
  T.eq(S.ShouldShow(cfg, true, 1, false, false), false, "out of combat")
  T.eq(S.ShouldShow(cfg, true, 1, true, false), true, "in combat")
  cfg.onlyInCombat, cfg.hideWhenInactive = false, false
  T.eq(S.ShouldShow(cfg, true, 0, false, false), true, "always shown")
end)

T.test("ImportStyle resets keys the source leaves unset", function()
  local db = S.InitDB({})
  S.ImportStyle(db, { borderSize = 2, borderR = 1 })
  S.ImportStyle(db, { width = 200 })
  T.eq(db.borderSize, 0, "border from the earlier preset gone")
  T.eq(db.borderR, 0, "border colour reset")
  T.eq(db.width, 200, "width")
end)

T.test("ImportStyle turns hidden texts into position none, flags stay on", function()
  local db = S.InitDB({})
  S.ImportStyle(db, { showTimer = false, timerPosition = "right" })
  T.eq(db.timerPosition, "none", "timer none"); T.eq(db.showTimer, true, "flag on")
end)

T.test("PipLayout: off, fill the bar's length, fixed size", function()
  local cfg = S.InitDB({})
  cfg.pipStyle = "none"
  T.eq(S.PipLayout(cfg, 4), nil, "off")
  cfg.pipStyle = "modern"
  local L = S.PipLayout(cfg, 4) -- width 270, gap 2 -> blocks of 66
  T.eq(L.blocks[1].w, 66, "fill width"); T.eq(L.w, 270, "row width")
  T.eq(L.blocks[4].x, 204, "4th block x")
  T.eq(L.point, "BOTTOM", "above the bar"); T.eq(L.y, 2, "distance")
  cfg.pipSize, cfg.pipPosition = 20, "bottom"
  L = S.PipLayout(cfg, 4)
  T.eq(L.w, 86, "fixed size row"); T.eq(L.point, "TOP", "below"); T.eq(L.y, -2, "below distance")
end)

T.test("PipLayout: reverse fill and vertical", function()
  local cfg = S.InitDB({ reverseFill = true })
  local L = S.PipLayout(cfg, 4)
  T.eq(L.blocks[1].x, 204, "first block at the far end")
  cfg.reverseFill, cfg.verticalOrientation, cfg.width, cfg.height = false, true, 24, 200
  L = S.PipLayout(cfg, 4)
  T.eq(L.point, "RIGHT", "left of the bar"); T.eq(L.x, -2, "distance")
  T.eq(L.w, 6, "row thickness"); T.eq(L.blocks[2].y, 50, "2nd block up (blocks of 48, gap 2)")
  cfg.pipPosition = "bottom"
  T.eq(S.PipLayout(cfg, 4).point, "LEFT", "right of the bar")
end)

T.test("BarValues: block colours", function()
  local cfg = S.InitDB({})
  local v = S.BarValues(cfg, 2, 10, 18, 4)
  T.eq(v.pips[2][1], cfg.pipR, "lit"); T.eq(v.pips[3][1], cfg.pipEmptyR, "empty")
  cfg.pipColorMode = "class"
  T.eq(S.BarValues(cfg, 1, 10, 18, 4).pips[1][1], S.classColor[1], "class colour")
  cfg.stackThresholdEnabled = true
  cfg.pipThresholdR = 0.5
  T.eq(S.BarValues(cfg, 4, 10, 18, 4).pips[4][1], 0.5, "blocks use their own threshold colour")
  T.eq(S.BarValues(cfg, 4, 10, 18, 4).r, cfg.stackThresholdR, "bar keeps its threshold colour")
  T.eq(S.BarValues(cfg, 3, 10, 18, 4).pips[1][1], S.classColor[1], "below the threshold")
end)

T.test("PipLayout: with an icon the blocks span and centre on the fill part", function()
  local cfg = S.InitDB({ iconDisplay = "left" }) -- 270 x 24, icon 24 on the left
  local L = S.PipLayout(cfg, 4)
  T.eq(L.w, 246, "row spans the fill part (246 = 4 x 60 + 3 x 2)")
  T.eq(L.x, 12, "shifted right by half the icon")
  cfg.iconDisplay = "right"
  T.eq(S.PipLayout(cfg, 4).x, -12, "shifted left")
  cfg.verticalOrientation, cfg.width, cfg.height, cfg.iconDisplay = true, 24, 200, "left"
  T.eq(S.PipLayout(cfg, 4).y, -12, "vertical: icon on top, row lower")
end)

T.test("Extents: blocks, texts that are drawn, never negative", function()
  local cfg = S.InitDB({})
  local l, r, t, b = S.Extents(cfg, 4)
  T.eq(t, 8, "blocks above: 6 + 2"); T.eq(b, 0, "nothing below"); T.eq(l + r, 0, "no sides")
  cfg.pipOffset = -20
  l, r, t, b = S.Extents(cfg, 4)
  T.eq(t, 0, "overlapping blocks reach nothing")
  cfg.pipStyle, cfg.timerPosition, cfg.showTimer = "none", "bottom", false
  l, r, t, b = S.Extents(cfg, 4)
  T.eq(b, 0, "hidden timer takes no room")
  cfg.verticalOrientation, cfg.namePosition = true, "top"
  l, r, t, b = S.Extents(cfg, 4)
  T.eq(t, 0, "no name on a vertical bar")
  cfg.stacksPosition = "top"
  l, r, t, b = S.Extents(cfg, 4)
  T.eq(t, S.TEXT_ROOM, "stacks above take room")
end)
