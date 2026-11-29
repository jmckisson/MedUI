-- The Companion Bar: a small bar hanging from the top edge of the screen with
-- one icon per installed companion package (MedDummyMeter, MedTrade, ...).
-- Clicking an icon opens or closes that package's window; a dot under an
-- icon means its window is open. The bar is only as wide as its icons, can
-- be dragged left and right, and collapses to a small tab. It floats over
-- the game text and reserves no border, so it takes no screen area.
--
-- A companion registers itself (see C.register). MedUI is a soft dependency
-- for them, so they guard the call and register again on the
-- "MedUICompanionBarReady" event, which this script raises when it loads:
--
--   local function addToCompanionBar()
--     if not (MedUI and MedUI.CompanionBar) then return end
--     MedUI.CompanionBar.register({
--       key = "medtrade", name = "MedTrade", package = "MedTrade",
--       icon = getMudletHomeDir() .. "/MedTrade/icons/trade.png",
--       toggle = function() Trade.UI.toggle() end,
--       isOpen = function() return Trade.UI.isOpen() end,
--     })
--   end
--   registerNamedEventHandler("MedTrade", "MedTradeCompanionBar", "MedUICompanionBarReady", addToCompanionBar)
--   addToCompanionBar()
--
-- and in the package's own uninstall (MedUI removes the icon itself, but the
-- handler would put it back on MedUI's next reinstall):
--
--   stopNamedEventHandler("MedTrade", "MedTradeCompanionBar")
--
-- Saved in MedUI.options: companionBar (shown, default on), companionBarX
-- (the bar's middle as a share of the window's width) and
-- companionBarCollapsed.

MedUI.CompanionBar = MedUI.CompanionBar or {}
local C = MedUI.CompanionBar

-- every registered companion, by key (kept when this script is recompiled)
C.apps = C.apps or {}

local ICON = 30        -- an icon's box
local GAP = 6          -- between icons
local PAD = 8          -- at each end, past the grip and the collapse arrow
local GRIP = 10        -- the drag grip on the left
local ARROW = 14       -- the collapse arrow on the right
local HEIGHT = ICON + 12
local TAB_W, TAB_H = 40, 14
local DRAG = 4         -- pixels the pointer must move before a press is a drag

local floor = math.floor

local function opts() return MedUI.options or {} end

-- the companions in bar order: `order`, then name
local function sortedApps()
  local list = {}
  for _, app in pairs(C.apps) do list[#list + 1] = app end
  table.sort(list, function(a, b)
    local oa, ob = tonumber(a.order) or 100, tonumber(b.order) or 100
    if oa ~= ob then return oa < ob end
    return a.name:lower() < b.name:lower()
  end)
  return list
end

local function wanted()
  local o = opts()
  return next(C.apps) ~= nil and o.companionBar ~= false and not o.uiHidden
end

local function barWidth(n)
  return PAD + GRIP + GAP + n * ICON + (n - 1) * GAP + GAP + ARROW + PAD
end

------------------------------------------------------------------------------
-- Styles
------------------------------------------------------------------------------

-- Qt draws a label's tooltip with the label's own style sheet (a tooltip
-- is a QLabel too), so every style here ends with MedUI's solid tooltip style
local function tipped(css)
  return css .. "\n" .. (MedUI.tooltipCSS or "") .. "\nQToolTip { margin: 0px; font-weight: normal; }"
end

local function barStyle()
  local t = MedUI.getTheme()
  return tipped(string.format([[
    QLabel {
      background-color: qlineargradient(x1:0, y1:0, x2:0, y2:1, stop:0 rgba(14,14,20,235), stop:1 rgba(30,30,38,235));
      border: 1px solid %s; border-top: none;
      border-bottom-left-radius: 10px; border-bottom-right-radius: 10px;
    }]], t.accent))
end

local function tabStyle()
  local t = MedUI.getTheme()
  return tipped(string.format([[
    QLabel {
      background-color: qlineargradient(x1:0, y1:0, x2:0, y2:1, stop:0 %s, stop:1 %s);
      border: 1px solid %s; border-top: none;
      border-bottom-left-radius: 7px; border-bottom-right-radius: 7px;
      color: #e8e8f0; font-size: 9px;
    }
    QLabel:hover { border-color: %s; }]], t.accentMid, t.accentDark, t.accent, t.hoverBorder))
end

local function iconStyle(path)
  -- the icon grows a little under the pointer (QLabel gets :hover from the
  -- style sheet itself)
  return tipped(string.format([[
    QLabel { border-image: url("%s"); margin: 2px; }
    QLabel:hover { margin: 0px; }]], (path:gsub("\\", "/"))))
end

-- an icon without a picture: the name's first letter on a tile
local function letterStyle()
  local t = MedUI.getTheme()
  return tipped(string.format([[
    QLabel { background-color: %s; border: 2px solid %s; border-radius: 7px; margin: 2px;
             color: #f0f0f0; font-weight: bold; font-size: 15px; }
    QLabel:hover { margin: 0px; border-color: %s; }]], t.accentDark, t.accent, t.hoverBorder))
end

local function glyphStyle()
  return tipped([[QLabel { background-color: rgba(0,0,0,0); color: #9a9aa8; font-size: 11px; }
           QLabel:hover { color: #ffffff; }]])
end

local function dotStyle()
  local t = MedUI.getTheme()
  return string.format("QLabel { background-color: %s; border-radius: 2px; }", t.hoverBorder)
end

------------------------------------------------------------------------------
-- Widgets
------------------------------------------------------------------------------

-- C.frame: a Geyser.Container (not a widget) holding the bar's labels, so
-- they are siblings and can be raised in order; C.tab: the collapsed bar
local function newLabel(name, cons, parent)
  cons.name = name
  return Geyser.Label:new(cons, parent)
end

local function hookPress(label, part)
  label:setClickCallback("MedUI.CompanionBar.onPress", part)
  label:setMoveCallback("MedUI.CompanionBar.onMove", part)
  label:setReleaseCallback("MedUI.CompanionBar.onRelease", part)
end

local function destroy()
  if C._dotTimer then killTimer(C._dotTimer) C._dotTimer = nil end
  -- deleting the frame deletes the labels in it
  for _, w in pairs({frame = C.frame, tab = C.tab}) do pcall(w.hide, w) pcall(w.delete, w) end
  C.widgets, C.icons, C.dots = {}, {}, {}
  C.frame, C.bg, C.tab, C._built = nil, nil, nil, nil
  C._drag = nil
end

local function build()
  destroy()
  local apps = sortedApps()
  local n = #apps
  if n == 0 then return end
  local w = barWidth(n)
  local list = C.widgets

  C.frame = Geyser.Container:new({name = "MedUI.CompanionBar", x = 0, y = 0, width = w, height = HEIGHT})
  list[#list + 1] = C.frame
  C.bg = newLabel("MedUI.CompanionBar.bg", {x = 0, y = 0, width = "100%", height = "100%"}, C.frame)
  C.bg:setStyleSheet(barStyle())
  hookPress(C.bg, "bar")
  list[#list + 1] = C.bg

  local grip = newLabel("MedUI.CompanionBar.grip", {x = PAD, y = 0, width = GRIP, height = HEIGHT - 4}, C.frame)
  grip:setStyleSheet(glyphStyle())
  grip:echo("<center>⋮</center>")
  grip:setToolTip("Drag to move the Companion Bar")
  pcall(grip.setCursor, grip, "OpenHand")
  hookPress(grip, "bar")
  list[#list + 1] = grip

  local x = PAD + GRIP + GAP
  for _, app in ipairs(apps) do
    local key = app.key
    local icon = newLabel("MedUI.CompanionBar.icon." .. key, {x = x, y = 3, width = ICON, height = ICON}, C.frame)
    if app.icon and io.exists(app.icon) then
      icon:setStyleSheet(iconStyle(app.icon))
    else
      icon:setStyleSheet(letterStyle())
      icon:echo("<center>" .. app.name:sub(1, 1):upper() .. "</center>")
    end
    icon:setToolTip(app.name .. "<br><i>Click to open or close</i>")
    pcall(icon.setCursor, icon, "PointingHand")
    hookPress(icon, key)
    C.icons[key] = icon
    list[#list + 1] = icon

    local dot = newLabel("MedUI.CompanionBar.dot." .. key, {x = x + floor(ICON / 2) - 2, y = ICON + 5, width = 5, height = 4}, C.frame)
    dot:setStyleSheet(dotStyle())
    pcall(dot.enableClickthrough, dot)
    dot:hide()
    C.dots[key] = dot
    list[#list + 1] = dot
    x = x + ICON + GAP
  end

  local arrow = newLabel("MedUI.CompanionBar.collapse", {x = w - PAD - ARROW, y = 0, width = ARROW, height = HEIGHT - 4}, C.frame)
  arrow:setStyleSheet(glyphStyle())
  arrow:echo("<center>▴</center>")
  arrow:setToolTip("Collapse the Companion Bar")
  pcall(arrow.setCursor, arrow, "PointingHand")
  hookPress(arrow, "collapse")
  list[#list + 1] = arrow

  C.tab = newLabel("MedUI.CompanionBar.tab", {x = 0, y = 0, width = TAB_W, height = TAB_H})
  C.tab:setStyleSheet(tabStyle())
  C.tab:echo("<center>▾</center>")
  C.tab:setToolTip("Show the Companion Bar")
  pcall(C.tab.setCursor, C.tab, "PointingHand")
  hookPress(C.tab, "expand")
  list[#list + 1] = C.tab

  C.width = w
  C._built = true
end

------------------------------------------------------------------------------
-- Placement
------------------------------------------------------------------------------

-- the bar's middle, in pixels, from the saved share of the window's width;
-- by default the middle of the game text (left of a right-hand border)
local function savedCenter(winW)
  local frac = tonumber(opts().companionBarX)
  if frac then return frac * winW end
  local right = (getBorderRight and getBorderRight()) or 0
  return (winW - right) / 2
end

local function clampCenter(cx, w, winW)
  local half = w / 2
  return math.max(half, math.min(winW - half, cx))
end

local function placeAt(cx)
  local winW = getMainWindowSize()
  if C.frame then
    local c = clampCenter(cx, C.width, winW)
    C.frame:move(floor(c - C.width / 2), 0)
  end
  if C.tab then
    local c = clampCenter(cx, TAB_W, winW)
    C.tab:move(floor(c - TAB_W / 2), 0)
  end
  C.center = clampCenter(cx, C.width or TAB_W, winW)
end

-- the frame's labels, raised in the order they were made so each sits above
-- the one before it (hidden ones too: a dot shown later must be above the bar)
local function raiseAll()
  for _, w in ipairs(C.widgets or {}) do
    if w ~= C.frame and w ~= C.tab then pcall(w.raise, w) end
  end
end

local function collapsed() return opts().companionBarCollapsed == true end

function C.refreshDots()
  local any = false
  for key, dot in pairs(C.dots or {}) do
    local app = C.apps[key]
    local open = false
    if app and app.isOpen then
      local ok, res = pcall(app.isOpen)
      open = ok and res and true or false
      any = true
    end
    if open then dot:show() else dot:hide() end
  end
  return any
end

-- shows the bar, the tab or neither to match the options; builds the
-- widgets first when the set of companions changed
local function apply()
  C._queued = nil
  if not wanted() then
    if C._built then destroy() end
    return
  end
  if not C._built or C._dirty then
    C._dirty = nil
    build()
  end
  if not C._built then return end
  local small = collapsed()
  if small then
    C.frame:hide()
    C.tab:show()
  else
    C.tab:hide()
    C.frame:show()
  end
  placeAt(savedCenter(getMainWindowSize()))
  if small then
    pcall(C.tab.raise, C.tab)
  else
    raiseAll()
  end
  for _, dot in pairs(C.dots) do dot:hide() end
  local polled = not small and C.refreshDots()
  if polled and not C._dotTimer then
    -- a companion's window can be closed with its own X, so look once a second
    C._dotTimer = tempTimer(1, function()
      if C._built and not collapsed() then C.refreshDots() end
    end, true)
  elseif not polled and C._dotTimer then
    killTimer(C._dotTimer)
    C._dotTimer = nil
  end
end

-- Coalesces every change into one apply on the next event-loop pass, which
-- also keeps label creation out of resetProfile's callback window (see
-- docs/resetProfile-label-callback-bug.md).
function C.refresh()
  if C._queued or C._removed then return end
  C._queued = tempTimer(0, function() apply() end)
end

------------------------------------------------------------------------------
-- Registration
------------------------------------------------------------------------------

--- Adds a companion's icon to the bar. Idempotent: registering a key again
-- replaces it.
-- @param spec table:
--   key       unique key (string)                                  [required]
--   name      shown in the icon's tooltip (string)                 [required]
--   toggle()  opens or closes the companion's window               [required]
--   package   owning package; its uninstall removes the icon       [recommended]
--   icon      full path to a square PNG; without one the bar shows the
--             name's first letter                                 [optional]
--   isOpen()  -> true while its window is showing (the dot)       [optional]
--   order     position on the bar, lowest first (default 100, then name)
function C.register(spec)
  assert(type(spec) == "table", "CompanionBar.register: spec must be a table")
  assert(type(spec.key) == "string" and spec.key ~= "", "CompanionBar.register: spec.key (string) required")
  assert(type(spec.name) == "string" and spec.name ~= "", "CompanionBar.register: spec.name (string) required")
  assert(type(spec.toggle) == "function", "CompanionBar.register: spec.toggle (function) required")
  -- MedUI was uninstalled: this table outlives it, but there is no bar
  if C._removed then return false end
  C.apps[spec.key] = spec
  C._dirty = true
  C.refresh()
  return true
end

function C.unregister(key)
  if not C.apps[key] then return false end
  C.apps[key] = nil
  C._dirty = true
  C.refresh()
  return true
end

function C.onPackageUninstalled(_, pkg)
  -- MedUI's own uninstall is handled by Main.lua (C.deleteAll)
  if pkg == "MedUI" then return end
  for key, app in pairs(C.apps) do
    if app.package == pkg then C.unregister(key) end
  end
end

-- MedUI's uninstall: the widgets, the timers and the registry. Until this
-- script loads again (a reinstall), register() and refresh() do nothing, so a
-- companion installed or reloaded meanwhile doesn't build an orphan bar.
function C.deleteAll()
  if C._queued then killTimer(C._queued) C._queued = nil end
  destroy()
  C.apps = {}
  C._removed = true
end

------------------------------------------------------------------------------
-- Mouse: a press anywhere on the bar can drag it left and right; a press
-- that doesn't move is a click
------------------------------------------------------------------------------

local function save()
  if not MedUI._optionsLoaded then return end
  MedUI.saveOptions(true)
end

function C.onPress(part, event)
  if event.button ~= "LeftButton" then return end
  C._drag = {part = part, x = event.globalX, center = C.center or savedCenter(getMainWindowSize()), moved = false}
end

function C.onMove(_, event)
  local d = C._drag
  if not d then return end
  local dx = event.globalX - d.x
  if not d.moved and math.abs(dx) < DRAG then return end
  d.moved = true
  placeAt(d.center + dx)
end

function C.onRelease(part, event)
  local d = C._drag
  C._drag = nil
  if not d or event.button ~= "LeftButton" then return end
  if d.moved then
    local winW = getMainWindowSize()
    if winW and winW > 0 and C.center then
      opts().companionBarX = C.center / winW
      save()
    end
    return
  end
  if d.part == "collapse" or d.part == "expand" then
    opts().companionBarCollapsed = d.part == "collapse"
    save()
    apply()
  elseif C.apps[d.part] then
    local ok, err = pcall(C.apps[d.part].toggle)
    if not ok then
      cecho(string.format("\n<red>MedUI: opening %s failed: %s\n", C.apps[d.part].name, tostring(err)))
    end
    -- the window may take a moment to show or hide
    tempTimer(0.2, function() if C._built then C.refreshDots() end end)
  end
end

function C.onWindowResize()
  if C._built then placeAt(savedCenter(getMainWindowSize())) end
end

-- `medui dock reset` and the like don't move it; this puts it back in the
-- middle and expands it
function C.resetPosition()
  opts().companionBarX = nil
  opts().companionBarCollapsed = nil
  save()
  C.refresh()
end

function C.restyle()
  if not C._built then return end
  C.bg:setStyleSheet(barStyle())
  C.tab:setStyleSheet(tabStyle())
  for key, icon in pairs(C.icons) do
    local app = C.apps[key]
    if not (app and app.icon and io.exists(app.icon)) then icon:setStyleSheet(letterStyle()) end
  end
  for _, dot in pairs(C.dots) do dot:setStyleSheet(dotStyle()) end
end

registerNamedEventHandler("MedUI", "MedCompanionUninstall", "sysUninstallPackage", "MedUI.CompanionBar.onPackageUninstalled")
registerNamedEventHandler("MedUI", "MedCompanionResize", "sysWindowResizeEvent", "MedUI.CompanionBar.onWindowResize")

-- Recompiling this script rebuilds the bar from the kept registry; then the
-- companions loaded before MedUI (or registered before a MedUI reinstall,
-- which cleared them) register now. Registering is idempotent.
C._built, C._queued, C._removed = nil, nil, nil
C.widgets, C.icons, C.dots = C.widgets or {}, C.icons or {}, C.dots or {}
destroy()
C.refresh()
raiseEvent("MedUICompanionBarReady")
