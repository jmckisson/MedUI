--[[
  Gauges: the HP / Mana / MV / Breath gauges and the active buff icons, in one
  panel (MedBuffsNBars.Panel) that lays itself out to fit the space it is given.

  Where the panel lives:
    bottom      - (Mudlet 5.0+) in a section held by a strip attached to the
                  bottom border, left of whatever holds the right border (the
                  dock, or the classic w/3.3). At the bottom the section has a
                  slim bar with no title: its top edge resizes the strip, the
                  rest of it drags the section out (Adjustable's dragOut, like
                  the dock's sections) to float over the game text, titled
                  "Gauges & Buffs", and the strip hides, giving the bottom
                  border back. Right-click "Back to the bottom" (or `medui
                  redock`) puts it back.
    dock        - (docked layout, option gaugesInDock) a "Gauges & Buffs"
                  section of the MedUI dock, below MultiPlay, handed over with
                  MedUI.Layout.registerExternal. Right-click "Move to the
                  bottom" / "Move to the dock" switch between the two.
    older       - (before Mudlet 5.0) in a plain container where the gauges
                  have always been, with the bottom border sized to it.
    Muxlet      - MuxletBridge moves the panel into a pane and back (see
                  G.onMuxDetach / G.onMuxRestore).

  The panel works out its layout from its own size every time it is placed
  (G.computeLayout): four gauges in a row when it is short and wide, a 2x2
  grid in between, a column of four when it is tall and narrow, with the buff
  icons in the space left over. Gauge heights, icons and fonts scale with it.
--]]

MedUI = MedUI or {}
MedUI.Gauges = MedUI.Gauges or {}
MedBuffsNBars = MedBuffsNBars or {}
local G = MedUI.Gauges

G.stripName   = "MedUI Gauges Strip"
G.sectionName = "MedUI Gauges"
G.bandName    = "MedUI Gauges Band"
G.panelName   = "MedUI Gauges Panel"
G.title       = "Gauges & Buffs"

-- The strip: default height, and the least and most it can be dragged to
-- (the most as a share of the window). The section fills it; the section's
-- untitled bar and frame take ~13px of it.
G.defaultStripHeight = 75
G.minStripHeight     = 40
G.maxStripShare      = 0.5
G.gripHeight         = 0
G.barHeight          = 10

-- The gauges' key and share of the height in the MedUI dock (map and chat
-- are 4, MultiPlay 2)
G.dockKey    = "gauges"
G.dockWeight = 1.5

-- Column-major, so the 2x2 grid is HP over MP, MV over BR as it always was
G.gaugeDefs = {
  {key = "HP", icon = "hp.png",     color = "red"},
  {key = "MP", icon = "mana.png",   color = "blue"},
  {key = "MV", icon = "mv.png",     color = "yellow"},
  {key = "BR", icon = "breath.png", color = "green"},
}

---------------------------------------------------------------------------------
-- Layout (pure: sizes in, rectangles out)
---------------------------------------------------------------------------------

G.layoutConfig = {
  pad       = 3,    -- around the panel's edge
  gap       = 3,    -- between gauge cells, and between the gauges and the buffs
  buffGap   = 2,    -- between buff icons
  ghMin     = 14,   -- gauge row height
  ghMax     = 36,
  ghIdeal   = 28,   -- gauges taller than this score less for the extra height
  iconMin   = 14,   -- buff icon size
  iconMax   = 32,
  cellMinW  = 100,  -- room for a gauge's icon, number and bar
  aspect    = 5,    -- gauge cells narrower than this many heights score less
  sideShare = 0.32, -- share of the width the buffs take beside the gauges
  sideBias  = 0.85, -- buffs beside the gauges only when clearly better
}

local function clamp(v, lo, hi)
  return math.max(lo, math.min(hi, v))
end

local function floor(n)
  return math.floor(n)
end

-- Four gauge cells in a cols x rows grid filling (x, y, w, h), column-major
local function gaugeCells(x, y, w, h, cols, rows, gap)
  local cw = (w - gap * (cols - 1)) / cols
  local ch = (h - gap * (rows - 1)) / rows
  local list = {}
  for i = 0, 3 do
    local c, r = floor(i / rows), i % rows
    list[#list + 1] = {
      x = floor(x + c * (cw + gap)), y = floor(y + r * (ch + gap)),
      w = floor(cw), h = floor(ch),
    }
  end
  return list
end

-- The divider between the debuffs and the buffs: its share of an icon
local function dividerSize(s)
  return math.max(4, floor(s / 3))
end

-- Places for n icons of size s in the area, left to right and top to
-- bottom. After the first brk icons (the debuffs) and before the rest comes
-- a divider: upright between them on a row, or across the gap between two
-- rows when the debuffs end a row.
-- @return places (as many as fit, in order), divider rect or nil, and
--   whether all n fit
local function flowAt(area, n, s, brk, sp)
  local places, divider = {}, nil
  if area.w < s or area.h < s then return places, nil, n == 0 end
  local div = dividerSize(s)
  local x, y = 0, 0
  local pending
  for i = 1, n do
    if x > 0 and x + s > area.w then
      x, y = 0, y + s + sp
    end
    if y + s > area.h then return places, divider, false end
    places[i] = {x = area.x + x, y = area.y + y}
    if pending then divider, pending = pending, nil end
    x = x + s + sp
    if i == brk and brk < n then
      if x + div + sp + s <= area.w then
        pending = {x = area.x + x, y = area.y + y, w = div, h = s}
        x = x + div + sp
      else
        pending = {x = area.x, y = area.y + y + s + sp, w = x - sp, h = div}
        x, y = 0, y + s + sp + div + sp
      end
    end
  end
  return places, divider, true
end

-- The largest icon size up to sMax at which n icons (brk of them debuffs,
-- then a divider) fit in the area, never below iconMin; icons that still
-- don't fit are left out, buffs before debuffs since debuffs come first
local function flowIcons(area, n, sMax, cfg, brk)
  local sp = cfg.buffGap
  brk = brk or 0
  local s = floor(math.max(cfg.iconMin, math.min(sMax, area.h, area.w)))
  while s > cfg.iconMin do
    local _, _, all = flowAt(area, n, s, brk, sp)
    if all then break end
    s = s - 1
  end
  local places, divider = flowAt(area, n, s, brk, sp)
  return s, places, divider
end

local function score(gh, cw, cfg)
  local s = math.min(gh, cfg.ghIdeal) + 0.25 * math.max(0, gh - cfg.ghIdeal)
  return s * math.min(1, (cw / gh) / cfg.aspect)
end

--- The panel's layout for a W x H panel showing n buff icons, the first
-- nDebuffs of them debuffs (followed by a divider).
-- The gauges' places depend only on W and H, so a buff coming or going never
-- moves them; n only decides how big the icons can be.
-- @return {cols, rows, mode ("band" or "side"), gh, gauges = {4 rects},
--   area = rect, icon = size, buffs = {n places, fewer if they don't fit},
--   divider = rect or nil}
function G.computeLayout(W, H, n, cfg, nDebuffs)
  cfg = cfg or G.layoutConfig
  n = n or 0
  local pad, gap = cfg.pad, cfg.gap
  local iw, ih = W - 2 * pad, H - 2 * pad
  local best

  local function consider(c)
    if not best or c.score > best.score then best = c end
  end

  for _, cols in ipairs({4, 2, 1}) do
    local rows = 4 / cols

    -- band: the buffs get a band the height of a gauge row (more when the
    -- gauges have reached their most), above the gauges or, for a single
    -- column, below them
    do
      local avail = ih - gap * (rows - 1) - gap
      local gh = math.min(cfg.ghMax, avail / (rows + 1))
      local gaugesH = rows * gh + gap * (rows - 1)
      local cw = (iw - gap * (cols - 1)) / cols
      local bandH = ih - gaugesH - gap
      local gy, area
      if cols > 1 then
        area = {x = pad, y = pad, w = iw, h = bandH}
        gy = pad + bandH + gap
      else
        gy = pad
        area = {x = pad, y = pad + gaugesH + gap, w = iw, h = bandH}
      end
      local c = {cols = cols, rows = rows, mode = "band", gh = gh, area = area,
                 gauges = gaugeCells(pad, gy, iw, gaugesH, cols, rows, gap),
                 iconMax = clamp(gh, cfg.iconMin, cfg.iconMax)}
      c.score = score(gh, cw, cfg)
      if gh < cfg.ghMin or cw < cfg.cellMinW or bandH < cfg.iconMin then
        c.score = c.score - 1000
      end
      consider(c)
    end

    -- side: the gauges take the full height and the buffs a share of the
    -- width beside them (a single line of gauges in a short strip)
    do
      local gh = math.min(cfg.ghMax, (ih - gap * (rows - 1)) / rows)
      local gaugesH = rows * gh + gap * (rows - 1)
      local buffW = floor(iw * cfg.sideShare)
      local gw = iw - buffW - gap
      local cw = (gw - gap * (cols - 1)) / cols
      local gy = pad + floor((ih - gaugesH) / 2)
      local c = {cols = cols, rows = rows, mode = "side", gh = gh,
                 area = {x = pad + gw + gap, y = gy, w = buffW, h = gaugesH},
                 gauges = gaugeCells(pad, gy, gw, gaugesH, cols, rows, gap),
                 iconMax = clamp(gh, cfg.iconMin, cfg.iconMax)}
      c.score = score(gh, cw, cfg) * cfg.sideBias
      if gh < cfg.ghMin or cw < cfg.cellMinW or buffW < cfg.iconMin then
        c.score = c.score - 1000
      end
      consider(c)
    end
  end

  best.area.h = math.max(0, floor(best.area.h))
  best.area.w = math.max(0, floor(best.area.w))
  best.area.y = floor(best.area.y)
  best.icon, best.buffs, best.divider = flowIcons(best.area, n, best.iconMax, cfg, nDebuffs)
  return best
end

-- Everything after this point needs Mudlet; the layout above is also loaded
-- on its own by tools/test_gauge_layout.lua.
if not Geyser then return end

---------------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------------

function G.supported()
  return MedUI.Layout ~= nil and MedUI.Layout.supported()
end

local function savedOption(key)
  if MedUI.Layout and MedUI.Layout.savedOption then
    return MedUI.Layout.savedOption(key)
  end
  return MedUI.options and MedUI.options[key]
end

local function hosted()
  return MedUI.muxHosted ~= nil and MedUI.muxHosted("gauges")
end

-- The MedUI dock's section holding the gauges, while they are in the dock
local function dockSection()
  local L = MedUI.Layout
  return L and L.externalHome and L.externalHome(G.dockKey) or nil
end

function G.inDock()
  return dockSection() ~= nil
end

-- The gauges' own container: the bottom section (5.0+) or the band
local function ownHome()
  if G.supported() then return G.section end
  return G.band
end

-- The container the panel goes home to: the dock's section while the gauges
-- are in the dock, otherwise their own
function G.home()
  return dockSection() or ownHome()
end

-- Whether the gauges' own container should be on screen (the dock's section
-- is Layout's to show). A home Muxlet emptied is hidden outright (its
-- `hidden` flag) until the panel comes back.
local function wanted()
  local opts = MedUI.options or {}
  if not opts.enableGauges or opts.uiHidden or hosted() or G.inDock() then return false end
  local home = ownHome()
  return home ~= nil and not home.hidden
end

-- Show/hide with the auto flag, only when the state changes (see Layout.lua)
local function setShown(cont, on)
  if not cont then return end
  if on then
    if cont.auto_hidden then cont:show(true) end
  elseif not cont.auto_hidden then
    cont:hide(true)
  end
end

local trimmedMenuItems = {"lockLabel", "minLabel", "saveLabel", "loadLabel", "lockStylesLabel"}

local function hideMenuItems(c)
  for _, item in ipairs(trimmedMenuItems) do
    pcall(c.adjLabel.hideMenuLabel, c.adjLabel, item)
  end
end

local function stripHeight()
  local h = tonumber(savedOption("gaugeStripHeight"))
  if h and h >= G.minStripHeight then return floor(h) end
  return G.defaultStripHeight
end

---------------------------------------------------------------------------------
-- The bottom strip and its section (Mudlet 5.0+)
---------------------------------------------------------------------------------

-- A stale strip (script state survived but its widgets did not) is rebuilt
if G.strip and G.strip:get_width() == 0 then
  G.strip, G.section, G.panel, G.band, G.bg, G.widgets = nil, nil, nil, nil, nil, nil
  G.divider, G.fxLabels, G.barLabels = nil, {}, {}
  MedBuffsNBars.Panel = nil
  if MedUI.buffIconTable then
    for _, v in pairs(MedUI.buffIconTable) do v.label = nil end
  end
end

local function applyStripPads(strip)
  strip.Inside:move(0, G.gripHeight)
  strip.Inside:resize("100%", G.gripHeight > 0 and ("100%-" .. G.gripHeight) or "100%")
end

-- Places the strip along the bottom, from the left border to the right one
-- (the dock, or classic's w/3.3), at height h
local function placeStrip(h)
  local strip = G.strip
  if not strip then return end
  local winW = getMainWindowSize()
  local left, right = getBorderLeft(), getBorderRight()
  local w = math.max(100, winW - left - right)
  h = h or strip:get_height()
  if G._placed and G._placed[1] == left and G._placed[2] == w and G._placed[3] == h then
    return
  end
  G._placed = {left, w, h}
  strip.x, strip.y = left .. "px", "-" .. h .. "px"
  strip.width, strip.height = w .. "px", h .. "px"
  strip:set_constraints(strip)
  if strip.attached then strip:adjustBorder() end
end

function G.fitWidth()
  placeStrip()
end

function G.onWindowResize(_, _, _, windowName)
  if windowName == nil or windowName == "main" then placeStrip() end
end

local function ensureStrip()
  if G.strip then return G.strip end
  local h = stripHeight()
  local strip = Adjustable.Container:new({
    name = G.stripName,
    x = 0, y = "-" .. h .. "px",
    width = "100%", height = h .. "px",
    attached = "bottom",
    attachedMargin = 0,
    titleText = "",
    adjLabelstyle = MedUI.themedAdjLabelStyle(),
    -- derived every refresh; the height is kept in MedUI's options
    autoLoad = false,
    autoSave = false,
  })
  G.strip = strip
  function strip:unlockContainer()
    Adjustable.Container.unlockContainer(self)
    self.exitLabel:hide()
    self.minimizeLabel:hide()
    applyStripPads(self)
  end
  if strip.locked then strip:unlockContainer() end
  strip.exitLabel:hide()
  strip.minimizeLabel:hide()
  hideMenuItems(strip)
  applyStripPads(strip)
  -- the grip only ever resizes; Adjustable's own drag would move the strip
  -- off the border
  strip.adjLabel:setClickCallback("MedUI.Gauges.onGripClick")
  strip.adjLabel:setMoveCallback("MedUI.Gauges.onGripMove")
  strip.adjLabel:setReleaseCallback("MedUI.Gauges.onGripRelease")
  pcall(strip.adjLabel.setCursor, strip.adjLabel, "ResizeVertical")
  pcall(strip.adjLabel.setToolTip, strip.adjLabel, "Drag to resize the gauges")
  G._placed = nil
  placeStrip(h)
  return strip
end

local function pointerY(label, event)
  local _, y = getMousePosition()
  if y then return y end
  return label:get_y() + event.y
end

-- G._grip: {y, h} from a left press on the strip's top edge until its release
local function startGrip(label, event)
  G._grip = {y = pointerY(label, event), h = G.strip:get_height()}
end

local function dragGrip(label, event)
  local grip = G._grip
  if not grip or not G.strip then return end
  local _, winH = getMainWindowSize()
  local maxH = math.max(G.minStripHeight, floor(winH * G.maxStripShare))
  local h = clamp(grip.h + (grip.y - pointerY(label, event)), G.minStripHeight, maxH)
  placeStrip(floor(h))
end

local function endGrip()
  if not G._grip then return end
  G._grip = nil
  -- saving before the options are loaded would write the defaults over them
  if MedUI._optionsLoaded and G.strip then
    local h = G.strip:get_height()
    if MedUI.options.gaugeStripHeight ~= h then
      MedUI.options.gaugeStripHeight = h
      MedUI.saveOptions(true)
    end
  end
end

function G.onGripClick(event)
  if event.button == "LeftButton" and G.strip then
    startGrip(G.strip.adjLabel, event)
  end
end

function G.onGripMove(event)
  if G.strip then dragGrip(G.strip.adjLabel, event) end
end

function G.onGripRelease(event)
  if event.button == "LeftButton" then endGrip() end
end

-- `medui dock reset`: the default strip height
function G.resetSize()
  if MedUI._optionsLoaded and MedUI.options.gaugeStripHeight ~= nil then
    MedUI.options.gaugeStripHeight = nil
    MedUI.saveOptions(true)
  end
  if G.strip then placeStrip(G.defaultStripHeight) end
end

function G.isDocked()
  return G.section ~= nil and G.strip ~= nil and not G.section.draggedOut
end

-- The section, unlocked so dragOut works: in the strip, a slim bar with no
-- title; floating, MedUI's title row and the "Gauges & Buffs" title
local function applySectionPads(s)
  local inStrip = s == G.section and G.isDocked()
  local titled = not inStrip
  s.topPad = inStrip and G.barHeight or MedUI.defaultTopPad
  if s._titled ~= titled then
    s._titled = titled
    s:setTitle(titled and G.title or "")
  end
  local side = s.sidePad or MedUI.defaultSidePad
  s.Inside:resize("-" .. side, "-" .. side)
  s.Inside:move(side, s.topPad)
end

local function trimSection(s)
  if s.locked then s:unlockContainer() end
  if s.minimized then s:restore() end
  s.minimizeLabel:hide()
  -- the gauges are turned off with `medui gauges`, not closed
  s.exitLabel:hide()
  hideMenuItems(s)
  applySectionPads(s)
end

-- Right-click menu, without Adjustable's "Attach to border" (Layout.lua)
local function openMenu(s, event)
  if MedUI.Layout and MedUI.Layout.openMenu then
    MedUI.Layout.openMenu(s, event)
  else
    Adjustable.Container.onClick(s, s.adjLabel, event)
  end
end

-- The same edge zones Adjustable uses (see Layout.lua)
local function edgeAt(s, event)
  local w, h = s.adjLabel:get_width(), s.adjLabel:get_height()
  local top, bottom = event.y <= 3, event.y >= h - 10
  if top and bottom then top = false end
  if top then return "top" end
  if bottom then return "bottom" end
  if event.x <= 10 or event.x >= w - 10 then return "side" end
  return nil
end

-- While in the strip, the section's top edge resizes the strip and its other
-- edges do nothing (the section always fills the strip); moves (which is how
-- it is dragged out) and a floating section's edges go on to Adjustable, and
-- right-clicks to the menu.
function G.onSectionClick(event)
  local s = G.section
  if not s then return end
  G._sectionGrab = nil
  if event.button == "RightButton" then
    openMenu(s, event)
    return
  end
  if event.button == "LeftButton" and G.isDocked() then
    local edge = edgeAt(s, event)
    if edge then
      G._sectionGrab = edge
      if edge == "top" then startGrip(s.adjLabel, event) end
      return
    end
  end
  Adjustable.Container.onClick(s, s.adjLabel, event)
end

function G.onSectionMove(event)
  local s = G.section
  if not s then return end
  if G._sectionGrab then
    if G._sectionGrab == "top" then dragGrip(s.adjLabel, event) end
    return
  end
  Adjustable.Container.onMove(s, s.adjLabel, event)
end

function G.onSectionRelease(event)
  local s = G.section
  if not s then return end
  if G._sectionGrab then
    if event.button == "LeftButton" then
      G._sectionGrab = nil
      endGrip()
    end
    return
  end
  Adjustable.Container.onRelease(s, s.adjLabel, event)
end

-- Geyser has no dragging back into a parent, so this is the way back
function G.redock()
  local s = G.section
  if not s or not G.strip or G.isDocked() then return false end
  if s.attached then s:detach() end
  s:changeContainer(G.strip.Inside)
  if not G.isDocked() then return false end
  G.refresh()
  s:save()
  return true
end

local function ensureSection()
  if G.section then return G.section end
  local strip = ensureStrip()
  local s = Adjustable.Container:new({
    name = G.sectionName,
    x = 0, y = 0, width = "100%", height = "100%",
    dragOut = true,
    titleText = G.title,
    adjLabelstyle = MedUI.themedAdjLabelStyle(),
    -- loaded by hand below; saved on exit and on every drop
    autoLoad = false,
    autoSave = true,
  }, strip)
  G.section = s
  s.sidePad, s.topPad = MedUI.defaultSidePad, MedUI.defaultTopPad
  function s:unlockContainer()
    Adjustable.Container.unlockContainer(self)
    self.minimizeLabel:hide()
    self.exitLabel:hide()
    applySectionPads(self)
  end
  s.adjLabel:setClickCallback("MedUI.Gauges.onSectionClick")
  s.adjLabel:setMoveCallback("MedUI.Gauges.onSectionMove")
  s.adjLabel:setReleaseCallback("MedUI.Gauges.onSectionRelease")
  local L = MedUI.Layout
  L.addMenuItem(s, "Back to the bottom", function() G.redock() end,
    function() return not G.isDocked() end)
  L.addMenuItem(s, "Move to the dock", function() G.setInDock(true) end,
    function() return L.isDockMode() and not G.inDock() end)

  -- a save file Geyser cannot apply is dropped and the section goes back in
  trimSection(s)
  local ok, applied = pcall(s.load, s)
  if not ok or applied == false then
    pcall(s.deleteSaveFile, s)
    s:changeContainer(strip.Inside)
    cecho("\n<DeepSkyBlue>MedUI: could not restore where you left the gauges, so they are back at the bottom.\n")
  elseif MedUI.Layout and MedUI.Layout.dropBorderAttachment
      and MedUI.Layout.dropBorderAttachment(s, strip.Inside) then
    cecho("\n<DeepSkyBlue>MedUI: the gauges were attached to a screen border, so they are back at the bottom.\n")
  end
  trimSection(s)
  -- saved while Muxlet held the panel: Muxlet hides it again if it still does
  if s.hidden then
    s.hidden = false
    s.auto_hidden = true
  end
  if G.isDocked() then
    s:move(0, 0)
    s:resize("100%", "100%")
  end
  return s
end

-- A drop is where the section finished leaving the strip or being moved
-- inside it: refresh snaps a docked one back to filling the strip.
function G.onDropped(_, name)
  if G.section and name == G.sectionName then
    G.refresh()
    G.section:save()
  end
end

---------------------------------------------------------------------------------
-- The band (Mudlet before 5.0)
---------------------------------------------------------------------------------

local function bandHeight()
  local _, winH = getMainWindowSize()
  return floor(winH * 0.06) + 35
end

local function ensureBand()
  if G.band then return G.band end
  local h = bandHeight()
  G.band = Geyser.Container:new({
    name = G.bandName,
    x = 20, y = "-" .. h .. "px",
    width = "50%", height = h .. "px",
  })
  return G.band
end

---------------------------------------------------------------------------------
-- The panel
---------------------------------------------------------------------------------

local function gaugeCSS(color, radius)
  local grad = {
    red    = {"#ff0000", "#ff9999"},
    blue   = {"#0047b3", "#b3d1ff"},
    yellow = {"#ffff00", "#ffff66"},
    green  = {"#98f041", "#66cc00"},
    back   = {"#666666", "#cccccc"},
  }
  local g = grad[color] or grad.back
  return string.format([[
    background-color: QLinearGradient( x1: 0, y1: 0, x2: 0, y2: 1, stop: 0 %s, stop: 1 %s);
    border-style: solid;
    border-color: white;
    border-width: 1px;
    border-radius: %dpx;
  ]], g[1], g[2], radius)
end

G.values = G.values or {}

local function numberText(key)
  return string.format("<center><b><span style='font-size:%dpx; color:white'>%s</span></b></center>",
    G._font or 14, tostring(G.values[key] or "???"))
end

local function gaugeText(key)
  return string.format("<span style='font-size:%dpx; color:black'>%s</span>",
    G._barFont or 11, key)
end

local function buildGauges(panel)
  G.widgets = {}
  local iconDir = getMudletHomeDir() .. (MedUI.iconLocation or "/MedUI") .. "/icons/"
  for _, def in ipairs(G.gaugeDefs) do
    local key = def.key
    local cell = Geyser.Container:new({
      name = "MedUI Gauge " .. key, x = 0, y = 0, width = 100, height = 20,
    }, panel)
    local icon = Geyser.Label:new({
      name = key .. "_icon", x = 0, y = 0, width = 20, height = 20, color = "black",
    }, cell)
    icon:setStyleSheet(string.format("border-image:url(%s);", iconDir .. def.icon))
    local number = Geyser.Label:new({
      name = key .. "_label", x = 22, y = 0, width = 40, height = 20, color = "black",
    }, cell)
    local gauge = Geyser.Gauge:new({
      name = key .. "_gauge", x = 64, y = 0, width = 36, height = 20,
    }, cell)
    gauge:setValue(math.random(100), 100)
    for _, l in ipairs({icon, number, gauge.back, gauge.front, gauge.text}) do G.hookMenu(l) end
    G.widgets[key] = {cell = cell, icon = icon, number = number, gauge = gauge, color = def.color}
  end
  G._radius, G._font, G._barFont = nil, nil, nil
end

local function applyGauges(lay)
  local font = clamp(floor(lay.gh * 0.55 + 0.5), 8, 20)
  local numW = floor(font * 2.8) + 4
  local restyle, refont = false, font ~= G._font
  G._font = font
  for i, def in ipairs(G.gaugeDefs) do
    local w, r = G.widgets[def.key], lay.gauges[i]
    local h = r.h
    local icon = math.max(8, h - 2)
    local m = math.max(1, floor(h * 0.1 + 0.5))
    local bx = icon + 2 + numW + 2
    local barH = math.max(6, h - 2 * m)
    w.cell:move(r.x, r.y)
    w.cell:resize(r.w, h)
    w.icon:move(0, floor((h - icon) / 2))
    w.icon:resize(icon, icon)
    w.number:move(icon + 2, 0)
    w.number:resize(numW, h)
    w.gauge:move(bx, m)
    w.gauge:resize(math.max(10, r.w - bx), barH)
    if i == 1 then
      local radius = math.max(2, floor(barH * 0.25))
      local barFont = clamp(floor(barH * 0.6), 7, 16)
      restyle = radius ~= G._radius
      refont = refont or barFont ~= G._barFont
      G._radius, G._barFont = radius, barFont
    end
  end
  for _, def in ipairs(G.gaugeDefs) do
    local w = G.widgets[def.key]
    if restyle then
      w.gauge.front:setStyleSheet(gaugeCSS(w.color, G._radius))
      w.gauge.back:setStyleSheet(gaugeCSS("back", G._radius))
    end
    if refont then
      w.number:echo(numberText(def.key))
      w.gauge.front:echo(gaugeText(def.key))
    end
  end
end

--- A right-click on the panel (its background, a gauge, a buff icon) opens
-- the menu of the window holding it, as a right-click on its title bar does
function G.openPanelMenu(label, event)
  if hosted() or not (MedUI.Layout and MedUI.Layout.openMenu) then return end
  local home = G.home()
  if not (home and home.adjLabel) then return end
  local adj = home.adjLabel
  MedUI.Layout.openMenu(home, {
    button = "RightButton",
    x = label:get_x() + event.x - adj:get_x(),
    y = label:get_y() + event.y - adj:get_y(),
    globalX = event.globalX, globalY = event.globalY,
  })
end

function G.hookMenu(label)
  if not label then return end
  label:setClickCallback(function(event)
    if event.button == "RightButton" then G.openPanelMenu(label, event) end
  end)
end

-- The game's name for a buff icon's spell (an affTable key), or nil for a
-- debuff
local function spellFor(v)
  if v.buffType == "debuff" then return nil end
  for name, short in pairs(MedUI.affTable or {}) do
    if MedUI.buffIconTable[short] == v then return name end
  end
end
G.spellFor = spellFor

--- Casts a buff's spell on yourself again (a click on its icon); a second
-- click within two seconds is ignored
function G.recast(v)
  local spell = spellFor(v)
  if not spell then return end
  local now = getEpoch()
  if v._castAt and now - v._castAt < 2 then return end
  v._castAt = now
  -- the game matches the spell's words itself: no quotes ("cast <spell> me")
  send("cast " .. spell:lower() .. " me")
end

--- A buff icon: a left click recasts it, a right click opens the menu
function G.hookBuff(v)
  if not (v and v.label) then return end
  local label = v.label
  label:setClickCallback(function(event)
    if event.button == "RightButton" then
      G.openPanelMenu(label, event)
    elseif event.button == "LeftButton" then
      G.recast(v)
    end
  end)
end

--- Sets a gauge's reading (used by MedUI.updateVitals)
function G.setVital(key, current, max)
  local w = G.widgets and G.widgets[key]
  if not w then return end
  w.gauge:setValue(current, max)
  G.values[key] = current
  w.number:echo(numberText(key))
end

-- Where an icon sorts: the second its affect wears off, or math.huge for
-- one that doesn't run out or whose time left isn't known. An icon fading
-- out after its buff was lost (v.fading) keeps the place it had.
local function sortKey(v)
  if v.fading then return v._sortKey or 0 end
  local ends = G.buffExpiry and G.buffExpiry(v)
  -- whole seconds, so affects that end on the same tick tie
  v._sortKey = ends and floor(ends) or math.huge
  return v._sortKey
end

-- Most time left first, so the ones running out end up on the right;
-- ties keep buff-table order
local function byTimeLeft(a, b)
  local ka, kb = a._key, b._key
  if ka ~= kb then return ka > kb end
  return (a.v.order or 0) < (b.v.order or 0)
end

local function sortByTimeLeft(group)
  local keyed = {}
  for i, v in ipairs(group) do keyed[i] = {v = v, _key = sortKey(v)} end
  table.sort(keyed, byTimeLeft)
  for i, k in ipairs(keyed) do group[i] = k.v end
end

-- The icons to show, debuffs first, each group by time left, and how many
-- of them are debuffs
local function activeBuffs()
  local debuffs, buffs = {}, {}
  local sorted = MedBuffsNBars.sortedBuffTable or (MedUI.sortedBuffsTable and MedUI.sortedBuffsTable()) or {}
  for _, v in ipairs(sorted) do
    if (v.active or v.fading) and v.label then
      local group = v.buffType == "debuff" and debuffs or buffs
      group[#group + 1] = v
    end
  end
  sortByTimeLeft(debuffs)
  sortByTimeLeft(buffs)
  local nDebuffs = #debuffs
  for _, v in ipairs(buffs) do debuffs[#debuffs + 1] = v end
  return debuffs, nDebuffs
end

-- The thin red line between the debuffs and the buffs
local function dividerLabel()
  if not G.divider then
    G.divider = Geyser.Label:new({
      name = "MedUI Buff Divider", x = 0, y = 0, width = 2, height = 10,
    }, G.panel)
    G.divider:setStyleSheet("background-color: rgba(225, 55, 55, 220); border-radius: 1px;")
    G.hookMenu(G.divider)
  end
  return G.divider
end

local function placeDivider(lay)
  local d = lay.divider
  if not d then
    if G.divider then G.divider:hide() end
    return
  end
  local line = math.max(2, floor(lay.icon / 12))
  local x, y, w, h
  if d.h >= d.w then
    -- upright, between two icons on a row
    h = floor(lay.icon * 0.8)
    x, y, w = d.x + floor((d.w - line) / 2), d.y + floor((d.h - h) / 2), line
  else
    -- across, between two rows
    w = floor(d.w * 0.9)
    x, y, h = d.x + floor((d.w - w) / 2), d.y + floor((d.h - line) / 2), line
  end
  local l = dividerLabel()
  l:move(x, y)
  l:resize(w, h)
  l:show()
end

-- Buff icons go where the layout says; those it has no room for are hidden.
-- show() is safe while the panel is hidden: Geyser only clears the flag then.
-- Each placed icon remembers its slot for the gain/loss effects.
local function placeBuffs(lay, buffs)
  G._placedOrder = buffs
  for i, v in ipairs(buffs) do
    local p = lay.buffs[i]
    if p then
      v.slot = {x = p.x, y = p.y, s = lay.icon}
      v.label:move(p.x, p.y)
      v.label:resize(lay.icon, lay.icon)
      v.label:show()
    else
      v.slot = nil
      v.label:hide()
    end
  end
  placeDivider(lay)
  -- the time-left bars follow their icons
  if G.refreshTimeLeft then G.refreshTimeLeft() end
end

local function panelSize()
  local p = G.panel
  if not p then return 0, 0 end
  return p:get_width(), p:get_height()
end

--- Lays the panel out again if its size changed (or always, with force)
function G.relayout(force)
  if not (G.panel and G.widgets) then return end
  local W, H = panelSize()
  if W <= 0 or H <= 0 then return end
  if not force and W == G._w and H == G._h then return end
  G._w, G._h = W, H
  local buffs, nDebuffs = activeBuffs()
  local lay = G.computeLayout(W, H, #buffs, nil, nDebuffs)
  applyGauges(lay)
  if MedUI.options and MedUI.options.enableGauges and not MedUI.options.uiHidden then
    placeBuffs(lay, buffs)
  end
end

--- Shows the active buff icons (used by MedUI.buildAffects)
function G.placeBuffs()
  if not G.panel then return end
  local W, H = panelSize()
  if W <= 0 or H <= 0 then return end
  local buffs, nDebuffs = activeBuffs()
  placeBuffs(G.computeLayout(W, H, #buffs, nil, nDebuffs), buffs)
end

--- Lays the icons out again if their order by time left has changed (a
-- buff recast, or the game's tick learned). Waits while an icon is in a
-- gain or loss effect, which is drawn over the place the icon had.
function G.reorderBuffs()
  local placed = G._placedOrder
  if not (placed and G.panel and MedUI.options and MedUI.options.enableGauges) then return end
  if MedUI.options.uiHidden then return end
  local buffs = activeBuffs()
  local same = #buffs == #placed
  for i, v in ipairs(buffs) do
    if v.fx or v.fading then return end
    if placed[i] ~= v then same = false end
  end
  if not same then G.placeBuffs() end
end

---------------------------------------------------------------------------------
-- Gain and loss effects
--
-- A label laid over an icon (click-through, so its tooltip and menu still
-- work) draws a ring and a dimming, stepped by tempTimers:
--   buff gained     the icon pops larger and back; a gold ring fades out
--   debuff gained   the same pop; a red ring pulses three times, then fades
--   buff lost       the icon dims under a gray x for 2s, then the rest close up
--   debuff lost     the same dimming under a fading green ring
-- A full list (Char.Afflictions.List, at login) updates quietly.
---------------------------------------------------------------------------------

G.fxLabels = G.fxLabels or {}

local FX_STEP = 0.075
local GOLD, RED, GREEN, GRAY = {240, 190, 60}, {255, 50, 50}, {70, 215, 100}, {200, 200, 210}

local function overlayFor(v)
  local l = G.fxLabels[v.labelName]
  if not l then
    l = Geyser.Label:new({
      name = v.labelName .. "_fx", x = 0, y = 0, width = 10, height = 10,
    }, G.panel)
    pcall(l.enableClickthrough, l)
    G.fxLabels[v.labelName] = l
  end
  return l
end

-- The icon at k times its size, about its slot's center
local function scaleIcon(v, k)
  local sl = v.slot
  if not (sl and v.label) then return end
  local s2 = floor(sl.s * k + 0.5)
  local off = floor((s2 - sl.s) / 2)
  v.label:move(sl.x - off, sl.y - off)
  v.label:resize(s2, s2)
end

-- The overlay over the icon's slot: a ring of the given color and opacity
-- (0..1), the icon dimmed by dim (0..1), and an optional mark in the middle
local function drawOverlay(v, ring, alpha, dim, mark)
  local sl = v.slot
  if not sl then return end
  local l = overlayFor(v)
  local grow = math.max(1, floor(sl.s / 10))
  local width = math.max(2, floor(sl.s / 10))
  l:move(sl.x - grow, sl.y - grow)
  l:resize(sl.s + 2 * grow, sl.s + 2 * grow)
  l:setStyleSheet(string.format(
    "background-color: rgba(18, 18, 22, %d); border: %dpx solid rgba(%d, %d, %d, %d); border-radius: %dpx;",
    floor(dim * 255), width, ring[1], ring[2], ring[3], floor(alpha * 255), floor(sl.s / 5)))
  if mark then
    l:echo(string.format("<center><span style='color: rgba(%d,%d,%d,%d); font-size: %dpx; font-weight: bold;'>%s</span></center>",
      GRAY[1], GRAY[2], GRAY[3], floor(math.min(1, dim * 1.6) * 255), floor(sl.s * 0.7), mark))
  else
    l:echo("")
  end
  l:show()
  l:raise()
end

--- Stops an icon's effect: its timers, its overlay, its size; and ends a
-- fade-out (without laying the icons out again)
function G.cancelFx(v)
  local fx = v.fx
  if fx then
    for _, id in ipairs(fx.timers) do killTimer(id) end
    v.fx = nil
  end
  v.fading = nil
  local l = G.fxLabels[v.labelName]
  if l then l:hide() end
  if v.slot and v.label then scaleIcon(v, 1) end
end

function G.cancelAllFx()
  for _, v in pairs(MedUI.buffIconTable or {}) do
    if v.fx or v.fading then G.cancelFx(v) end
  end
end

-- Runs frame(t) every FX_STEP seconds for `duration` seconds, then done()
local function animate(v, duration, frame, done)
  local fx = {timers = {}}
  v.fx = fx
  local steps = math.ceil(duration / FX_STEP)
  for i = 0, steps do
    local t = math.min(duration, i * FX_STEP)
    fx.timers[#fx.timers + 1] = tempTimer(t, function()
      if v.fx ~= fx then return end
      frame(t)
      if i == steps then
        v.fx = nil
        if done then done() end
      end
    end)
  end
end

local function effectsShown()
  return G.panel ~= nil and MedUI.options ~= nil and MedUI.options.enableGauges
    and not MedUI.options.uiHidden
end

--- A buff or debuff was gained; call after laying the icons out, so the
-- icon has its slot
function G.buffGained(v)
  if not effectsShown() or not v.slot then return end
  local debuff = v.buffType == "debuff"
  local ring = debuff and RED or GOLD
  local duration = debuff and 2.1 or 1.5
  if v.label then v.label:raise() end
  -- its time-left bar stays on top of it
  local bar = G.barLabels and G.barLabels[v.labelName]
  if bar and not bar.hidden then bar:raise() end
  animate(v, duration, function(t)
    -- pop: 125% back to 100% over the first 0.3s
    scaleIcon(v, t < 0.3 and (1.25 - 0.25 * (t / 0.3)) or 1)
    local alpha
    if debuff then
      -- three pulses over 1.8s, fading out to the end
      local pulse = 0.55 + 0.45 * math.cos(2 * math.pi * 3 * t / 1.8)
      alpha = pulse * math.max(0, 1 - math.max(0, t - 1.2) / (duration - 1.2))
    else
      alpha = 1 - t / duration
    end
    drawOverlay(v, ring, alpha, 0)
  end, function()
    G.cancelFx(v)
  end)
end

--- A buff or debuff was lost: the icon keeps its place, dimming, for 2s,
-- then the icons are laid out without it
function G.buffLost(v)
  if not effectsShown() or not v.slot then
    v.fading = nil
    return
  end
  local debuff = v.buffType == "debuff"
  v.fading = true
  animate(v, 2.0, function(t)
    local f = t / 2.0
    if debuff then
      drawOverlay(v, GREEN, 1 - f, 0.25 + 0.55 * f)
    else
      drawOverlay(v, GRAY, 0.5 * (1 - f), 0.25 + 0.55 * f, "&#10005;")
    end
  end, function()
    G.cancelFx(v)
    if MedUI.updateAffects then MedUI.updateAffects() end
  end)
end

---------------------------------------------------------------------------------
-- Time left
--
-- The game counts buffs down in ticks, on one clock for everyone: every 31
-- seconds (affect_update in the server's game loop) each buff loses a tick,
-- and one already at 0 wears off. So a buff reported with N ticks wears off
-- on the N+1th tick from then: N ticks plus the wait for the next one.
-- A buff that wears off on its own shows when a tick fell (G.tickAt), and
-- from then on the times are good to a second. Until then the next tick is
-- taken to be half a tick away, and the times are approximate.
--
-- A timed icon shows a bar along its bottom, its time left in its tooltip,
-- and (a buff, not a debuff) pulses amber through its last tick.
---------------------------------------------------------------------------------

local TICK = 31
local AMBER = {255, 170, 40}
G.barLabels = G.barLabels or {}

--- Records the time left the game reported for an icon: a number of ticks
-- (-1 for a permanent affect), a string ("From Equipment"), or nil.
-- keepFull keeps the bar's full length when the count is no larger.
function G.setTicks(v, ticks, keepFull)
  v.ticksAt = getEpoch()
  if type(ticks) == "number" and ticks >= 0 then
    v.ticks, v.permanent = ticks, nil
    if not (keepFull and v.fullTicks and v.fullTicks >= ticks) then v.fullTicks = ticks end
    G.startTimeLeft()
  else
    v.ticks, v.fullTicks = nil, nil
    v.permanent = (type(ticks) == "string" and ticks) or (type(ticks) == "number" and "permanent") or nil
  end
end

-- When the icon's affect wears off (epoch seconds), and whether that is
-- known to the second
local function expiry(v)
  if not (v.ticks and v.ticksAt) then return nil end
  local len = G.tickLen or TICK
  if G.tickAt then
    local nextTick = G.tickAt + (math.floor((v.ticksAt - G.tickAt) / len) + 1) * len
    return nextTick + v.ticks * len, true
  end
  return v.ticksAt + v.ticks * len + len / 2, false
end
G.buffExpiry = expiry

--- Whether an affect the game reports now with `ticks` (see G.setTicks)
-- lasts longer than the one an icon shows: one that doesn't run out over
-- any other, and any known time over an unknown one
function G.outlasts(v, ticks)
  if v.permanent then return false end
  if type(ticks) == "string" then return true end
  if type(ticks) ~= "number" then return false end
  if ticks < 0 then return true end
  local ends = expiry(v)
  return not ends or expiry({ticks = ticks, ticksAt = getEpoch()}) >= ends
end

-- Seconds left (never below 0), whether exact, and whether the affect is
-- well past its time (counting stopped: a social zone, a donation token)
local function timeLeft(v)
  local ends, exact = expiry(v)
  if not ends then return nil end
  local left = ends - getEpoch()
  -- (half a tick of grace either way: the game's loop can run slow)
  local overdue = left < -(TICK / 2 + 3)
  return math.max(0, left), exact, overdue
end

local function leftText(left, exact)
  local ticks = math.max(0, math.ceil(left / TICK) - 1)
  local about = exact and "" or "about "
  local s
  if left >= 120 then
    s = string.format("%s%d min left", about, floor(left / 60 + 0.5))
  elseif left >= 5 then
    local step = exact and 5 or 10
    s = string.format("%s%d s left", about, math.max(step, floor(left / step + 0.5) * step))
  else
    return "wearing off"
  end
  return string.format("%s (%d %s)", s, ticks, ticks == 1 and "tick" or "ticks")
end

local function barFor(v)
  local l = G.barLabels[v.labelName]
  if not l then
    l = Geyser.Label:new({
      name = v.labelName .. "_bar", x = 0, y = 0, width = 10, height = 2,
    }, G.panel)
    pcall(l.enableClickthrough, l)
    G.barLabels[v.labelName] = l
    v._barKey = nil
  end
  return l
end

local function hideBar(v)
  local l = G.barLabels[v.labelName]
  if l and not l.hidden then l:hide() end
  v._barKey = nil
end

-- green, then amber under half, then red under a fifth
local function barColor(f)
  if f > 0.5 then return 95, 205, 95 end
  if f > 0.2 then return 235, 175, 50 end
  return 235, 70, 55
end

-- A bar inside the icon's bottom edge, filled to f (0..1)
local function drawBar(v, f)
  local sl = v.slot
  local h = math.max(2, floor(sl.s / 9))
  local inset = math.max(2, floor(sl.s / 7))
  local x, y = sl.x + inset, sl.y + sl.s - h - math.max(1, floor(sl.s / 14))
  local w = sl.s - 2 * inset
  -- a whole step of the bar's width, so it's redrawn only when it moves
  local fill = math.max(1, floor(f * w + 0.5))
  local key = table.concat({x, y, w, h, fill, barColor(f)}, ",")
  local l = barFor(v)
  if key ~= v._barKey then
    v._barKey = key
    l:move(x, y)
    l:resize(w, h)
    local r, g, b = barColor(f)
    local stop = math.min(0.999, fill / w)
    l:setStyleSheet(string.format(
      "background: qlineargradient(x1:0, y1:0, x2:1, y2:0, stop:0 rgb(%d,%d,%d), stop:%.3f rgb(%d,%d,%d), "
      .. "stop:%.3f rgba(0,0,0,170), stop:1 rgba(0,0,0,170)); border-radius: %dpx;",
      r, g, b, stop, r, g, b, stop + 0.001, floor(h / 2)))
  end
  if l.hidden then l:show() end
  l:raise()
end

local function stopTimer(key)
  if G[key] then killTimer(G[key]) G[key] = nil end
end

-- The amber pulse over buffs in their last tick, a frame every 0.1s
local function pulseFrame()
  local a = 0.3 + 0.6 * (0.5 + 0.5 * math.sin(2 * math.pi * getEpoch() / 1.2))
  local any = false
  for _, v in pairs(MedUI.buffIconTable or {}) do
    if v.expiring then
      any = true
      -- a gain or loss effect has the overlay to itself
      if v.slot and not v.fx and not v.fading then drawOverlay(v, AMBER, a, 0) end
    end
  end
  if not any then stopTimer("_pulseTimer") end
end

-- Ends an icon's last-tick pulse
local function endPulse(v)
  if not v.expiring then return end
  v.expiring = nil
  local l = G.fxLabels[v.labelName]
  if l and not v.fx then l:hide() end
end

--- Brings every icon's bar, tooltip and pulse up to date; runs once a
-- second while a timed icon is shown
function G.refreshTimeLeft()
  local shown = effectsShown()
  local timed, pulsing = false, false
  for _, v in pairs(MedUI.buffIconTable or {}) do
    local left, exact, overdue
    if v.active and not v.fading then left, exact, overdue = timeLeft(v) end
    if left then timed = true end

    if v.name and v.label then
      local tip = v.name
      if left and overdue then
        tip = v.name .. "<br>time left unknown"
      elseif left then
        tip = v.name .. "<br>" .. leftText(left, exact)
      elseif v.active and v.permanent then
        tip = v.name .. "<br>" .. (v.permanent == "From Equipment" and "from equipment" or "permanent")
      end
      -- a buff that runs out can be cast again from its icon
      if left and spellFor(v) then tip = tip .. "<br><i>Click to recast</i>" end
      if tip ~= v._tip then
        v._tip = tip
        pcall(v.label.setToolTip, v.label, tip)
      end
    end

    local onScreen = shown and left and not overdue and v.slot and v.label and not v.label.hidden
    if onScreen then
      local full = (v.fullTicks or v.ticks) * TICK + (exact and TICK or TICK / 2)
      drawBar(v, math.min(1, left / full))
    else
      hideBar(v)
    end

    if onScreen and v.buffType ~= "debuff" and left <= TICK then
      v.expiring = true
      pulsing = true
    else
      endPulse(v)
    end
  end

  if timed then G.startTimeLeft() else stopTimer("_leftTimer") end
  if pulsing and not G._pulseTimer then
    G._pulseTimer = tempTimer(0.1, pulseFrame, true)
  elseif not pulsing then
    stopTimer("_pulseTimer")
  end
end

function G.startTimeLeft()
  if not G._leftTimer then
    G._leftTimer = tempTimer(1, function()
      MedUI.Gauges.refreshTimeLeft()
      -- (placing them again refreshes the bars too, which is harmless)
      MedUI.Gauges.reorderBuffs()
    end, true)
  end
end

-- Whether two times are a whole number of ticks apart, to 1.5s, and how many
local function tickApart(a, b)
  local len = G.tickLen or TICK
  local gap = math.abs(a - b)
  local k = floor(gap / len + 0.5)
  return math.abs(gap - k * len) <= 1.5, k
end

-- A time a buff seemed to wear off on its own. A cure or a dispel in a
-- buff's last tick looks the same, so the clock is set only by one that
-- agrees with the last such time, a tick or more before it (two buffs
-- dispelled together agree too), or with the clock as it stands. The
-- game's loop runs a shade slow (it never makes up lost time), so the
-- span since the first of them (ten ticks or more) also measures how long
-- its tick really is.
local function tickSeen(t)
  local prev = G._tickSeen
  G._tickSeen = t
  local onClock = G.tickAt and tickApart(t, G.tickAt)
  if not onClock and prev then
    local agrees, k = tickApart(t, prev)
    onClock = agrees and k >= 1
  end
  if not onClock then return end
  G.tickAt = t
  local base = G._tickBase
  if not base then
    G._tickBase = t
    return
  end
  local k = floor((t - base) / (G.tickLen or TICK) + 0.5)
  if k >= 10 then
    local len = (t - base) / k
    if len >= TICK - 0.2 and len <= TICK + 1.5 then G.tickLen = len end
  end
end

--- An icon's affect ended. One that wore off on its own (its time was up,
-- and it isn't back a moment later, as a recast one is) marks a tick.
function G.buffEnded(v)
  local ticks, at = v.ticks, v.ticksAt
  v.ticks, v.fullTicks, v.permanent = nil, nil, nil
  endPulse(v)
  hideBar(v)
  if not (ticks and at) then return end
  local t = getEpoch()
  -- the game's loop can run a little slow under load, never fast
  local span = (ticks + 1) * (G.tickLen or TICK)
  if t < at + span - (G.tickLen or TICK) - 2 or t > at + span * 1.03 + 3 then return end
  tempTimer(1, function()
    if not v.active then
      tickSeen(t)
      G.refreshTimeLeft()
    end
  end)
end

--- Stops the time-left timers and hides the bars and pulses
function G.hideTimeLeft()
  stopTimer("_leftTimer")
  stopTimer("_pulseTimer")
  for _, v in pairs(MedUI.buffIconTable or {}) do
    endPulse(v)
    hideBar(v)
  end
end

--- Hides the divider and every effect (the buffs being hidden or redrawn
-- from scratch)
function G.hideBuffExtras()
  G.cancelAllFx()
  G.hideTimeLeft()
  if G.divider then G.divider:hide() end
end

--- Builds the panel and its home; safe to call again
function G.build()
  if G.panel then return G.panel end
  local home = G.supported() and ensureSection() or ensureBand()
  local panel = Geyser.Container:new({
    name = G.panelName, x = 0, y = 0, width = "100%", height = "100%",
  }, home)
  G.panel = panel
  MedBuffsNBars.Panel = panel
  G.bg = Geyser.Label:new({
    name = "MedUI Gauges Bg", x = 0, y = 0, width = "100%", height = "100%",
  }, panel)
  G.bg:setStyleSheet("background-color: black;")
  G.hookMenu(G.bg)
  buildGauges(panel)
  -- every placing of the panel (its home resized, dragged, moved into a
  -- Muxlet pane) lays it out again
  function panel:reposition(skipChildren)
    Geyser.Container.reposition(self, skipChildren)
    MedUI.Gauges.relayout()
  end
  G._w, G._h = nil, nil
  G.relayout(true)
  return panel
end

---------------------------------------------------------------------------------
-- Visibility
---------------------------------------------------------------------------------

--- Brings the gauges in line with the options: shown or hidden, the strip
-- shown only while the section is in it, the band's bottom border
function G.refresh()
  if not G.panel then return end
  local want = wanted()
  if not G.supported() then
    -- coming back after being turned off: remember the border to give back
    local band = G.band
    if want and (band.hidden or band.auto_hidden) and not hosted() then
      MedUI.oldBorderBottom = getBorderBottom()
    end
    setShown(band, want)
    if want then
      setBorderBottom(G.band:get_height())
    elseif not hosted() then
      setBorderBottom(MedUI.oldBorderBottom or 0)
    end
    return
  end
  local s = G.section
  setShown(s, want)
  setShown(G.strip, want and G.isDocked())
  if G.isDocked() then
    s:move(0, 0)
    s:resize("100%", "100%")
  end
  applySectionPads(s)
  placeStrip()
end

---------------------------------------------------------------------------------
-- In the dock or at the bottom
---------------------------------------------------------------------------------

-- Hands the panel to the MedUI dock, or takes it back, to match the docked
-- layout and the gaugesInDock option. Run at the end of Layout.sync() (so on
-- every reconfigure) and when the option changes.
function G.syncPlacement()
  local L = MedUI.Layout
  if not (L and L.registerExternal and G.section and G.panel) then return end
  local want = L.isDockMode() and MedUI.options ~= nil and MedUI.options.gaugesInDock == true
  local registered = L.externals[G.dockKey] ~= nil
  if want and not registered then
    -- a floating bottom section goes back in its strip first, so that coming
    -- back from the dock lands in the strip rather than a stray floating window
    if not G.isDocked() then G.redock() end
    L.registerExternal({
      key = G.dockKey,
      title = G.title,
      weight = G.dockWeight,
      widgets = function() return {G.panel} end,
      home = function() return G.section end,
      wanted = function() return MedUI.options ~= nil and MedUI.options.enableGauges end,
    })
    local s = L.sections[G.dockKey]
    if s then
      -- the gauges are turned off with `medui gauges`, not closed
      s.exitLabel:hide()
      L.addMenuItem(s, "Move to the bottom", function() G.setInDock(false) end)
    end
  elseif not want and registered then
    L.unregisterExternal(G.dockKey)
  else
    return
  end
  G.refresh()
  if L.refresh then L.refresh() end
  G.relayout(true)
  if MedUI.updateAffects and MedUI.options and MedUI.options.enableGauges and not MedUI.options.uiHidden then
    MedUI.updateAffects()
  end
end

--- Puts the gauges in the dock (true) or at the bottom (false), and saves it
function G.setInDock(on)
  local L = MedUI.Layout
  if not MedUI.options then return end
  if on and not (L and L.isDockMode()) then
    cecho("\n<DeepSkyBlue>MedUI: the gauges can go in the dock once the docked layout is on (<yellow>medui dock<DeepSkyBlue>).\n")
    return
  end
  MedUI.options.gaugesInDock = on and true or false
  if MedUI._optionsLoaded then MedUI.saveOptions(true) end
  G.syncPlacement()
  local D = MedUI.OptionsDialog
  if D and D.isOpen and D.rows and D.refreshRow then D.refreshRow("gaugesInDock") end
  if MedUI.Commands and MedUI.Commands.sync then MedUI.Commands.sync() end
end

-- MuxletBridge: the panel has gone into a pane. Its home is hidden outright
-- until it comes back, so nothing re-shows an empty frame.
function G.onMuxDetach()
  local home = G.home()
  if home then home:hide() end
  if MedUI.refreshLayout then MedUI.refreshLayout() else G.refresh() end
end

-- MuxletBridge: the panel is out of its pane; back into its home
function G.onMuxRestore()
  local home = G.home()
  local panel = G.panel
  if not (home and panel) then return end
  panel:changeContainer(home.Inside or home)
  panel:move(0, 0)
  panel:resize("100%", "100%")
  if panel.raiseAll then panel:raiseAll() end
  -- shown again through the auto flag, so refresh decides
  home.hidden = false
  home.auto_hidden = true
  if MedUI.refreshLayout then MedUI.refreshLayout() else G.refresh() end
  G.relayout(true)
  if MedUI.updateAffects then MedUI.updateAffects() end
end

-- For theming
function G.allContainers()
  local list = {}
  if G.section then list[#list + 1] = G.section end
  if G.strip then list[#list + 1] = G.strip end
  return list
end

-- Uninstall. A dragged-out section is no longer in the strip, so each is
-- deleted on its own.
function G.deleteAll()
  stopNamedEventHandler("MedUI", "MedGaugesDrop")
  stopNamedEventHandler("MedUI", "MedGaugesResize")
  G.hideTimeLeft()
  if G.panel then pcall(G.panel.delete, G.panel) end
  if G.section then pcall(G.section.delete, G.section) end
  if G.strip then pcall(G.strip.delete, G.strip) end
  if G.band then pcall(G.band.delete, G.band) end
  G.panel, G.section, G.strip, G.band, G.bg, G.widgets = nil, nil, nil, nil, nil, nil
  G.divider, G.fxLabels, G.barLabels = nil, {}, {}
  G._placed, G._grip, G._sectionGrab, G._w, G._h = nil, nil, nil, nil, nil
  MedBuffsNBars.Panel = nil
end

registerNamedEventHandler("MedUI", "MedGaugesDrop", "AdjustableContainerRepositionFinish", "MedUI.Gauges.onDropped")
registerNamedEventHandler("MedUI", "MedGaugesResize", "sysWindowResizeEvent", "MedUI.Gauges.onWindowResize")
