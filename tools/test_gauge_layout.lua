-- Exercises MedUI.Gauges.computeLayout outside Mudlet.
-- Usage (from the repo root): lua5.1 tools/test_gauge_layout.lua [W H n]
-- With no arguments it runs a set of sizes and checks every rectangle fits.

dofile("src/scripts/MedUI/Gauges.lua")
local G = MedUI.Gauges

local function show(W, H, n)
  local lay = G.computeLayout(W, H, n)
  print(string.format("%4dx%-4d n=%-2d  %dx%d %-4s gh=%-5.1f icon=%-2d shown=%d/%d",
    W, H, n, lay.cols, lay.rows, lay.mode, lay.gh, lay.icon, #lay.buffs, n))
  return lay
end

local failures = 0
local function check(W, H, n)
  local lay = show(W, H, n)
  local function inside(what, x, y, w, h)
    if x < 0 or y < 0 or x + w > W or y + h > H then
      failures = failures + 1
      print(string.format("   ! %s (%d,%d %dx%d) outside the panel", what, x, y, w, h))
    end
  end
  for i, r in ipairs(lay.gauges) do inside("gauge " .. i, r.x, r.y, r.w, r.h) end
  for i, p in ipairs(lay.buffs) do inside("buff " .. i, p.x, p.y, lay.icon, lay.icon) end
  -- gauges and buff icons must not overlap
  for i, r in ipairs(lay.gauges) do
    for j, p in ipairs(lay.buffs) do
      if p.x < r.x + r.w and p.x + lay.icon > r.x and p.y < r.y + r.h and p.y + lay.icon > r.y then
        failures = failures + 1
        print(string.format("   ! buff %d overlaps gauge %d", j, i))
      end
    end
  end
end

if arg[1] then
  local lay = show(tonumber(arg[1]), tonumber(arg[2]), tonumber(arg[3] or 0))
  for i, r in ipairs(lay.gauges) do print(string.format("  gauge %d: %d,%d %dx%d", i, r.x, r.y, r.w, r.h)) end
  local a = lay.area
  print(string.format("  buff area: %d,%d %dx%d", a.x, a.y, a.w, a.h))
  return
end

local sizes = {
  -- bottom strip, full width, various heights
  {1300, 30}, {1300, 40}, {1300, 50}, {1300, 62}, {1300, 80}, {1300, 120},
  -- half width
  {650, 40}, {650, 62}, {650, 100},
  -- right dock section
  {560, 120}, {560, 200}, {560, 400},
  -- tall and narrow
  {220, 300}, {220, 500}, {160, 400},
  -- too small for anything
  {120, 30}, {0, 0},
}
for _, s in ipairs(sizes) do
  for _, n in ipairs({0, 6, 24}) do check(s[1], s[2], n) end
end
print(failures == 0 and "all fit" or (failures .. " problems"))
