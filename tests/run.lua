-- Offline test runner (Lua 5.1 / LuaJIT, no dependencies). From the repo root:
--   luajit tests/run.lua
local testDir = (arg and arg[0] or ""):match("^(.*[/\\])") or "./"
local rootDir = testDir .. "../"

local T = { rootDir = rootDir, testDir = testDir }

function T.load(file, ns)
  ns = ns or {}
  local chunk = assert(loadfile(rootDir .. file))
  chunk("ArcaneBlastBar", ns)
  return ns
end

local failures, passed, current = 0, 0, nil
local print = print -- tests may replace the global print

function T.eq(actual, expected, msg)
  if actual ~= expected then
    error(string.format("%s: expected %s, got %s", msg or "eq", tostring(expected), tostring(actual)), 2)
  end
end

function T.near(actual, expected, msg)
  if type(actual) ~= "number" or math.abs(actual - expected) > 1e-6 then
    error(string.format("%s: expected %s, got %s", msg or "near", tostring(expected), tostring(actual)), 2)
  end
end

function T.test(name, fn)
  current = name
  local ok, err = pcall(fn)
  if ok then
    passed = passed + 1
  else
    failures = failures + 1
    print("FAIL " .. name .. "\n  " .. tostring(err))
  end
end

local files = { "test_tracker.lua", "test_reconcile.lua", "test_style.lua", "test_addon.lua" }
for _, f in ipairs(files) do
  local chunk = assert(loadfile(testDir .. f))
  chunk(T)
end

print(string.format("%d passed, %d failed", passed, failures))
os.exit(failures == 0 and 0 or 1)
