--[[
  Layout: decides where the Map, Chat and MultiPlay windows live.

  Two modes:
    classic - three free-standing Adjustable.Containers ("Medievia Map",
              "Medievia Chat", "MultiPlay Stats"), with map and chat glued to
              a w/3.3 right border. This is the pre-5.0 layout and the only one
              available on older Mudlet versions.
    dock    - (Mudlet 5.0+) one Adjustable.Container ("MedUI Dock") attached to
              the right border, holding a nested container per window
              ("MedUI Dock Map", "MedUI Dock Chat", "MedUI Dock MultiPlay"),
              laid out in rows: top to bottom, each row holding one section
              or several side by side.
              The nested containers use Adjustable's dragOut option, so
              dragging a section's title bar out of the dock floats it over the
              game text; the sections left behind share out the space. The
              right-click "Back to the dock" item (or `medui redock`) puts it back.
              Dragging a section within the dock (or its right-click menu)
              moves it to another row or beside another section. Dragging the
              line between two rows, or between two sections side by side,
              resizes the pair; `medui dock reset` goes back to the default
              sizes, one section per row.

  The rest of MedUI only ever talks to MedUI.MedMap.AdjCont, MedChat.AdjCont
  and MPWindow.window. Those pointers name whichever container is home in the
  active mode, and switching modes moves the live widgets across with
  changeContainer (nothing is rebuilt, so chat history survives) and swaps the
  pointers.

  Containers are made on demand, the first time a window asks for its home.
  Chat and MultiPlay ask before the options file is loaded (at login), so the
  mode is read straight from the saved options until then.
--]]

MedUI = MedUI or {}
MedUI.Layout = MedUI.Layout or {}
local L = MedUI.Layout

L.builders = L.builders or {} -- key -> function building the classic container
L.classic  = L.classic  or {} -- key -> classic container, once built
L.sections = L.sections or {} -- key -> dock section, once built
-- L.mode: "dock" or "classic" once the first container is built; nil before.
-- L.dock: the dock container once built.

L.order = {"map", "chat", "multiplay"}

-- Windows other packages hand to the dock (see L.registerExternal). They
-- stack below the built-ins, in registration order.
L.externals = L.externals or {}         -- key -> spec
L.externalOrder = L.externalOrder or {} -- keys, in registration order

-- Built-in windows first, then the external ones
local function allKeys()
  local keys = {}
  for _, key in ipairs(L.order) do keys[#keys + 1] = key end
  for _, key in ipairs(L.externalOrder) do keys[#keys + 1] = key end
  return keys
end

-- How the dock arranges its windows: rows, top to bottom, each holding one
-- window or several side by side, left to right. The user arranges them by
-- dragging a section within the dock or with its Move up / down / left /
-- right and Join the row above menu items. They are saved as
-- MedUI.options.dockOrder, e.g. {{"map", "vframes"}, {"chat"}, {"multiplay"}},
-- which also keeps the place of a window that is gone for now (closed,
-- floating, an external one unregistered, the gauges moved back to the
-- bottom) so it comes back to the same spot. A saved order from before rows,
-- a plain list of keys, reads as one window per row.
local function savedRows()
  local saved = L.savedOption("dockOrder")
  local rows, seen = {}, {}
  if type(saved) ~= "table" then return rows end
  for _, entry in ipairs(saved) do
    local row = {}
    for _, key in ipairs(type(entry) == "table" and entry or {entry}) do
      if type(key) == "string" and not seen[key] then
        row[#row + 1] = key
        seen[key] = true
      end
    end
    if #row > 0 then rows[#rows + 1] = row end
  end
  return rows
end

--- The dock's rows, as saved: every window there is or was, shown in the
-- dock or not. Windows the saved rows do not have yet each get a row at the
-- bottom, in allKeys order. A new table every call, free to change.
function L.dockRows()
  local rows, seen = savedRows(), {}
  for _, row in ipairs(rows) do
    for _, key in ipairs(row) do seen[key] = true end
  end
  for _, key in ipairs(allKeys()) do
    if not seen[key] then rows[#rows + 1] = {key} end
  end
  return rows
end

--- Re-lays the dock with `rows` (L.dockRows(), rearranged) and saves them
function L.setDockRows(rows)
  -- saving before the options are loaded would write the defaults over them
  if MedUI._optionsLoaded then
    MedUI.options.dockOrder = table.deepcopy(rows)
    MedUI.saveOptions(true)
  end
  L.refresh()
end

L.dockName = "MedUI Dock"
L.defaultDockWidth = "30.303%" -- the same w/3.3 the classic layout reserves
-- The strip down the dock's left edge left uncovered by the sections. All of
-- it is inside Adjustable's 10px left-edge resize zone, so a drag on it can
-- only resize the dock, never move it.
L.gripWidth = 6

-- The least height a dock row gets, from dragging the line between two of
-- them or from the layout (L.refresh): the title row and a couple of lines of
-- text, so none of them ends up looking hidden
L.minSectionHeight = 70
-- The least width a section gets beside others in a row, the same way
L.minSectionWidth = 100

-- Dropping a section on this outer fraction of another docked section's
-- width, either side, puts it beside that one (see dropRows)
L.besideZone = 0.25

-- Each section's default share of the dock's height when all are docked and
-- visible; a row takes the largest share of the sections in it. Dragging the
-- line between two rows changes theirs (see L.weight).
L.sectionDefs = {
  map       = {name = "MedUI Dock Map",       title = "Medievia Map",    weight = 4},
  chat      = {name = "MedUI Dock Chat",      title = "Medievia Chat",   weight = 4},
  multiplay = {name = "MedUI Dock MultiPlay", title = "MultiPlay Stats", weight = 2},
}

-- L.sectionDefs is rebuilt above on every load of this script while the
-- external registrations survive it, so their entries are put back
for key, spec in pairs(L.externals) do
  L.sectionDefs[key] = {
    name = "MedUI Dock " .. spec.title,
    title = spec.title,
    weight = tonumber(spec.weight) or 2,
  }
end

---------------------------------------------------------------------------------
-- Capability and mode
---------------------------------------------------------------------------------

-- Mudlet 5.0 is the first version whose Adjustable.Container has dragOut.
-- Checking for the function too keeps a build without it on the classic path.
function L.supported()
  local ok, v = pcall(getMudletVersion)
  local major = ok and type(v) == "table" and tonumber(v.major) or 0
  return major >= 5
    and Adjustable ~= nil and Adjustable.Container ~= nil
    and type(Adjustable.Container.dragOutOfParent) == "function"
end

-- An option's value, read from the saved options file until loadOptions()
-- has run (the dock can be built before that, at script load)
local function savedOption(key)
  if MedUI._optionsLoaded then
    return MedUI.options and MedUI.options[key]
  end
  if not L._peekedOptions then
    local t = {}
    local path = getMudletHomeDir() .. "/medui_" .. string.lower(getProfileName()) .. ".lua"
    if io.exists(path) then
      pcall(table.load, path, t)
    end
    L._peekedOptions = type(t.options) == "table" and t.options or {}
  end
  return L._peekedOptions[key]
end
-- Gauges.lua builds its strip before the options are loaded too
L.savedOption = savedOption

-- Docked by default wherever it is supported
function L.wantDock()
  return L.supported() and savedOption("useDock") ~= false
end

-- The width the user last dragged the dock to, if it is one Geyser can use
local function dockWidth()
  local w = savedOption("dockWidth")
  if type(w) == "string" and (w:match("^%d+%.?%d*%%$") or w:match("^%d+px$")) then
    return w
  end
  return L.defaultDockWidth
end

function L.isDockMode()
  return L.mode == "dock"
end

-- The shares the user has dragged the sections to, by key. Kept here as the
-- drag changes them and written to MedUI.options.dockWeights on the drop.
local function weightsTable()
  if not L.weights then
    local saved = savedOption("dockWeights")
    L.weights = type(saved) == "table" and table.deepcopy(saved) or {}
  end
  return L.weights
end

-- A section's share of the dock's height: the one it was dragged to, or its default
function L.weight(key)
  local w = tonumber(weightsTable()[key])
  if w and w > 0 then return w end
  return L.sectionDefs[key].weight
end

-- The shares of their rows' width the user has dragged sections to, by key,
-- kept and saved (as MedUI.options.dockWidths) the same way
local function widthsTable()
  if not L.widths then
    local saved = savedOption("dockWidths")
    L.widths = type(saved) == "table" and table.deepcopy(saved) or {}
  end
  return L.widths
end

-- A section's share of its row's width: the one it was dragged to, or an
-- even share
function L.widthWeight(key)
  local w = tonumber(widthsTable()[key])
  if w and w > 0 then return w end
  return 1
end

local function saveWeights()
  if not L._weightsDirty then return end
  L._weightsDirty = nil
  -- saving before the options are loaded would write the defaults over them
  if MedUI._optionsLoaded then
    MedUI.options.dockWeights = table.deepcopy(weightsTable())
    MedUI.options.dockWidths = table.deepcopy(widthsTable())
    MedUI.saveOptions(true)
  end
end

---------------------------------------------------------------------------------
-- Pointers and the widgets that move between homes
---------------------------------------------------------------------------------

local function pointer(key)
  if key == "map" then return MedUI.MedMap and MedUI.MedMap.AdjCont end
  if key == "chat" then return MedChat and MedChat.AdjCont end
  if key == "multiplay" then return MPWindow and MPWindow.window end
end

local function setPointer(key, cont)
  if key == "map" then
    MedUI.MedMap = MedUI.MedMap or {}
    MedUI.MedMap.AdjCont = cont
  elseif key == "chat" then
    MedChat = MedChat or {}
    MedChat.AdjCont = cont
  elseif key == "multiplay" then
    MPWindow = MPWindow or {}
    MPWindow.window = cont
  end
end

local function widgets(key)
  local list = {}
  local function add(w) if w then list[#list + 1] = w end end
  if key == "map" then
    add(MedUI.MedMap and MedUI.MedMap.Console)
  elseif key == "chat" then
    add(MedChat and MedChat.EMCOConsole)
  elseif key == "multiplay" then
    add(MPWindow and MPWindow.console)
    add(MPWindow and MPWindow.gaugeContainer)
  elseif L.externals[key] then
    -- another package's code: a failure there must not break MedUI's layout
    local ok, theirs = pcall(L.externals[key].widgets)
    if ok and type(theirs) == "table" then
      for _, w in ipairs(theirs) do add(w) end
    end
  end
  return list
end

-- An external package's own container for its window
local function externalOwnHome(key)
  local spec = L.externals[key]
  if not spec then return nil end
  local ok, home = pcall(spec.home)
  return ok and home or nil
end

local function hosted(key)
  return MedUI.muxHosted ~= nil and MedUI.muxHosted(key)
end

-- Whether a window should be on screen at all, leaving aside the user having
-- X-closed it (that is the container's own `hidden` flag, which show(true)
-- respects).
local function wanted(key)
  local opts = MedUI.options or {}
  if opts.uiHidden then return false end
  if hosted(key) then return false end
  if key == "multiplay" and not opts.enableMultiPlay then return false end
  -- an external window can say when it is wanted (MedUI's gauges: while
  -- they are turned on)
  local spec = L.externals[key]
  if spec and spec.wanted then
    local ok, on = pcall(spec.wanted)
    if ok and not on then return false end
  end
  return true
end

-- Drop cached containers for a window whose container went stale (the
-- callers' existing get_width() == 0 check).
function L.forget(key)
  L.classic[key] = nil
  L.sections[key] = nil
end

function L.isSection(cont)
  if not cont then return false end
  for _, s in pairs(L.sections) do
    if s == cont then return true end
  end
  return false
end

-- Adjustable sets draggedOut when a drag takes a section out of its parent,
-- and changeContainer clears it when the section goes back in.
function L.isDocked(section)
  return L.dock ~= nil and section ~= nil and not section.draggedOut
end

-- Show/hide with the auto flag, leaving the user's X-close (`hidden`) alone,
-- and only when the state actually changes: a show() cascades show(true) to
-- every child, and a dock that re-showed on every refresh would flash its
-- unwanted sections on before they are hidden again.
local function setShown(cont, on)
  if on then
    if cont.auto_hidden then cont:show(true) end
  elseif not cont.auto_hidden then
    cont:hide(true)
  end
end

-- Every container Layout has built, for theming and uninstall
function L.allContainers()
  local list = {}
  for _, key in ipairs(allKeys()) do
    if L.sections[key] then list[#list + 1] = L.sections[key] end
    if L.classic[key] then list[#list + 1] = L.classic[key] end
  end
  if L.dock then list[#list + 1] = L.dock end
  return list
end

---------------------------------------------------------------------------------
-- Rows
---------------------------------------------------------------------------------

-- Whether a window is in the dock and showing there
local function isShownDocked(key)
  local s = L.sections[key]
  return s ~= nil and wanted(key) and not s.hidden and L.isDocked(s)
end

local function shownIn(row)
  local n = 0
  for _, key in ipairs(row) do
    if isShownDocked(key) then n = n + 1 end
  end
  return n
end

--- The rows the dock shows: `rows` (default L.dockRows()) with only the
-- windows showing in the dock, and no empty rows
function L.shownRows(rows)
  local shown = {}
  for _, row in ipairs(rows or L.dockRows()) do
    local r = {}
    for _, key in ipairs(row) do
      if isShownDocked(key) then r[#r + 1] = key end
    end
    if #r > 0 then shown[#shown + 1] = r end
  end
  return shown
end

-- Where a window is in `rows`: its row's index and its place in that row
local function locate(rows, key)
  for r, row in ipairs(rows) do
    for c, k in ipairs(row) do
      if k == key then return r, c end
    end
  end
end

-- Takes a window out of `rows`, and its row with it if that leaves it empty
local function removeKey(rows, key)
  local r, c = locate(rows, key)
  if not r then return end
  table.remove(rows[r], c)
  if #rows[r] == 0 then table.remove(rows, r) end
end

local function sameRows(a, b)
  if #a ~= #b then return false end
  for i, row in ipairs(a) do
    if #row ~= #b[i] then return false end
    for j, key in ipairs(row) do
      if b[i][j] ~= key then return false end
    end
  end
  return true
end

-- Moves a docked window within `rows` (changing it), as its right-click menu
-- asks:
--   up / down    alone in its row: the row changes places with the row above
--                or below. Sharing its row: it goes on a row of its own just
--                above or below that row.
--   left / right it changes places with the window beside it
--   beside       it goes to the right end of the row above
-- Windows not showing in the dock are stepped over and keep their places.
-- @return true if anything moved
local function applyMove(rows, key, dir)
  if not isShownDocked(key) then return false end
  local r, c = locate(rows, key)
  if not r then return false end
  local row = rows[r]
  if dir == "left" or dir == "right" then
    local step = dir == "left" and -1 or 1
    local j = c + step
    while row[j] and not isShownDocked(row[j]) do j = j + step end
    if not row[j] then return false end
    row[c], row[j] = row[j], row[c]
    return true
  end
  -- the nearest row above (below for down) with a window showing
  local step = dir == "down" and 1 or -1
  local t = r + step
  while rows[t] and shownIn(rows[t]) == 0 do t = t + step end
  if dir == "beside" then
    if not rows[t] then return false end
    table.insert(rows[t], key)
    table.remove(row, c)
    if #row == 0 then table.remove(rows, r) end
    return true
  end
  if shownIn(row) > 1 then
    table.remove(row, c)
    table.insert(rows, dir == "down" and r + 1 or r, {key})
    return true
  end
  if not rows[t] then return false end
  rows[r], rows[t] = rows[t], rows[r]
  return true
end

--- Moves a docked window "up", "down", "left", "right" or "beside" (the row
-- above); see applyMove
function L.moveSection(key, dir)
  local rows = L.dockRows()
  if not applyMove(rows, key, dir) then return false end
  L.setDockRows(rows)
  return true
end

-- Whether L.moveSection(key, dir) would move anything
local function canMove(key, dir)
  return L.mode == "dock" and applyMove(L.dockRows(), key, dir)
end

-- The right-click menu items for moving a docked window
local moveItems = {
  {"Move up", "up"},
  {"Move down", "down"},
  {"Move left", "left"},
  {"Move right", "right"},
  {"Join the row above", "beside"},
}

---------------------------------------------------------------------------------
-- The dock and its sections
---------------------------------------------------------------------------------

-- A stale dock (script state survived but its widgets did not) is rebuilt
if L.dock and L.dock:get_width() == 0 then
  L.dock = nil
  L.sections = {}
end

-- Adjustable menu items that would leave a container somewhere with no
-- obvious way back (locked in place, collapsed) or are meaningless here
local trimmedMenuItems = {"lockLabel", "minLabel", "saveLabel", "loadLabel", "lockStylesLabel"}

local function hideMenuItems(c)
  for _, item in ipairs(trimmedMenuItems) do
    pcall(c.adjLabel.hideMenuLabel, c.adjLabel, item)
  end
end

--- Adds an item to a MedUI window's right-click menu. It goes at the top
-- level rather than in Adjustable's "Custom" submenu (newCustomItem), which
-- Geyser shows but does not open for these windows. Shown only while
-- visible() (optional) is true; the action runs just after the click, so it
-- may delete the window whose menu it was.
function L.addMenuItem(c, name, func, visible)
  c._meduiMenu = c._meduiMenu or {}
  for _, item in ipairs(c._meduiMenu) do
    if item.name == name then
      item.func, item.visible = func, visible
      return true
    end
  end
  local label = c.adjLabel
  local ok, added = pcall(label.addMenuLabel, label, name)
  if not ok or not added then return false end
  local item = {name = name, func = func, visible = visible}
  c._meduiMenu[#c._meduiMenu + 1] = item
  label:findMenuElement(name):echo(name, "nocolor")
  label:setMenuAction(name, function()
    closeAllLevels(c.rCLabel)
    tempTimer(0, function() item.func() end)
  end)
  return true
end

--- Opens a MedUI window's right-click menu: MedUI's own items (L.addMenuItem)
-- that apply right now, and without Adjustable's "Attach to border", which
-- Adjustable puts back on every right-click while a container is floating.
-- Attaching a dock section (or the gauges) to a border leaves the main
-- console squeezed with no way back; the dock is where they attach. With
-- nothing to offer, no menu opens.
function L.openMenu(c, event)
  local label = c.adjLabel
  if not (label and label.rightClickMenu) then return end
  if c.rCLabel and table.index_of(c.rCLabel.nestedLabels, c.attLabel) then
    label:hideMenuLabel("attLabel")
  end
  if c.customItemsLabel then pcall(label.hideMenuLabel, label, "customItemsLabel") end
  for _, item in ipairs(c._meduiMenu or {}) do
    local show = true
    if item.visible then
      local ok, on = pcall(item.visible)
      show = ok and on and true or false
    end
    if show then label:showMenuLabel(item.name) else label:hideMenuLabel(item.name) end
  end
  local items = label.rightClickMenu.nestedLabels
  if not (items and items[1]) then return end
  label:onRightClick(event)
end

-- Menu items a window (map, chat, multiplay) asks for, put on every home it
-- gets: its dock section and its classic container, built now or later
L.windowMenus = L.windowMenus or {} -- key -> {{name, func, visible}, ...}

function L.applyWindowMenu(key, c)
  if not c then return end
  for _, item in ipairs(L.windowMenus[key] or {}) do
    L.addMenuItem(c, item.name, item.func, item.visible)
  end
end

--- Adds an item to a window's right-click menu, wherever the window lives
-- (see L.addMenuItem for `visible`)
function L.addWindowMenuItem(key, name, func, visible)
  local list = L.windowMenus[key] or {}
  L.windowMenus[key] = list
  local found
  for _, item in ipairs(list) do
    if item.name == name then
      item.func, item.visible, found = func, visible, true
    end
  end
  if not found then list[#list + 1] = {name = name, func = func, visible = visible} end
  L.applyWindowMenu(key, L.sections[key])
  L.applyWindowMenu(key, L.classic[key])
end

--- Undoes a border attachment a save file brought back (Adjustable's load
-- re-attaches, and saves from before L.openMenu could hold one): the
-- container lets go of the border and goes back into `inside`.
-- @return true if there was one
function L.dropBorderAttachment(c, inside)
  if not (c.attached or c.hiddenAttached or c.connectedToBorder) then return false end
  if c.attached then c:detach() end
  c.hiddenAttached = nil
  c.connectedToBorder = nil
  if inside then c:changeContainer(inside) end
  pcall(c.save, c)
  return true
end

-- The dock is left unlocked so its left edge can be dragged, with no title
-- row and no frame but the grip strip: the sections cover everything else,
-- so the strip is the only part of the dock a press can land on.
local function applyDockPads(dock)
  dock.Inside:move(L.gripWidth, 0)
  dock.Inside:resize("100%-" .. L.gripWidth, "100%")
end

local function trimDock(dock)
  if dock.locked then dock:unlockContainer() end
  dock.exitLabel:hide()
  dock.minimizeLabel:hide()
  hideMenuItems(dock)
  applyDockPads(dock)
end

-- The frame style a dock container is built with. The dock is on screen,
-- empty, from script load until the profile has loaded. Black until then: the
-- theme isn't known yet, and the bare dock would be one big block of the
-- default color. reconfigure() applies the theme to every container here right
-- after the options are loaded. (Not in MedUI.themedAdjLabelStyle: companion
-- packages use that too, and only re-apply it when the accent changes.)
local function frameStyle()
  if MedUI._optionsLoaded then return MedUI.themedAdjLabelStyle() end
  return [[
    background-color: black;
    border: 1px solid black;
    padding: 1px; qproperty-alignment: 'AlignLeft | AlignTop';]]
end

function L.ensureDock()
  if L.dock then return L.dock end
  local width = dockWidth()
  local dock = Adjustable.Container:new({
    name = L.dockName,
    x = "-" .. width, y = 0,
    width = width, height = "100%",
    attached = "right",
    titleText = "",
    adjLabelstyle = frameStyle(),
    -- the dock's state is derived every refresh and its width is kept in
    -- MedUI's options, so there is nothing else worth restoring - and a
    -- restored hidden/detached dock is hard to bring back
    autoLoad = false,
    autoSave = false,
  })
  L.dock = dock
  -- Geyser's unlock puts the inside back at (padding, padding*2) and shows
  -- the buttons again
  function dock:unlockContainer()
    Adjustable.Container.unlockContainer(self)
    self.exitLabel:hide()
    self.minimizeLabel:hide()
    applyDockPads(self)
  end
  trimDock(dock)
  -- its menu without "Attach to border" (see L.openMenu)
  dock.adjLabel:setClickCallback(function(event)
    if event.button == "RightButton" then
      L.openMenu(dock, event)
    else
      Adjustable.Container.onClick(dock, dock.adjLabel, event)
    end
  end)
  pcall(dock.adjLabel.setToolTip, dock.adjLabel, "Drag to resize the MedUI dock")
  return dock
end

-- A drag on the grip strip changes the dock's width; anything else it changed
-- (the strip's top few pixels also count as the top edge) is put back, the
-- dock is kept on the right border, and the width is remembered.
function L.onDockResized()
  local dock = L.dock
  if not dock then return end
  local width = dock.width
  dock.x, dock.y, dock.height = "-" .. width, 0, "100%"
  dock:set_constraints(dock)
  if dock.attached then
    dock:adjustBorder()
  elseif not (dock.hidden or dock.auto_hidden) then
    dock:attachToBorder("right")
  end
  -- saving before the options are loaded would write the defaults over them
  if MedUI._optionsLoaded and MedUI.options.dockWidth ~= width then
    MedUI.options.dockWidth = width
    MedUI.saveOptions(true)
  end
  L.refresh()
end

-- Sections keep MedUI's title-row geometry (MedUI.defaultTopPad above the
-- contents, MedUI.defaultSidePad at the sides) but must stay unlocked: a
-- locked Adjustable.Container cannot be dragged, which would make dragOut dead.
local function applyPads(s)
  local side = s.sidePad or MedUI.defaultSidePad
  local top  = s.topPad  or MedUI.defaultTopPad
  s.Inside:resize("-" .. side, "-" .. side)
  s.Inside:move(side, top)
end

local function patchSection(s)
  if s._meduiSectionPatched then return end
  s._meduiSectionPatched = true
  -- Geyser's unlock puts the inside back at (padding, padding*2) and shows
  -- the minimize button again
  function s:unlockContainer()
    Adjustable.Container.unlockContainer(self)
    self.minimizeLabel:hide()
    applyPads(self)
  end
end

-- Takes away what would leave a section somewhere with no obvious way back
-- (locked in place, collapsed), and puts the inside container where MedUI
-- wants it. Run again after a load, which re-applies whatever the save file
-- says about lock state, minimize and geometry.
local function trimSection(s)
  if s.locked then s:unlockContainer() end
  if s.minimized then s:restore() end
  s.minimizeLabel:hide()
  hideMenuItems(s)
  applyPads(s)
end

-- A save file Geyser cannot apply is dropped rather than obeyed, and the
-- section goes back into the dock.
local function loadSection(key, s)
  trimSection(s)
  local ok, applied = pcall(s.load, s)
  if not ok or applied == false then
    pcall(s.deleteSaveFile, s)
    s:changeContainer(L.dock.Inside)
    cecho(string.format("\n<DeepSkyBlue>MedUI: could not restore where you left the %s window, so it is back in the dock.\n",
      L.sectionDefs[key].title))
  elseif L.dropBorderAttachment(s, L.dock.Inside) then
    cecho(string.format("\n<DeepSkyBlue>MedUI: the %s window was attached to a screen border, so it is back in the dock.\n",
      L.sectionDefs[key].title))
  end
  trimSection(s)
end

function L.ensureSection(key)
  if L.sections[key] then return L.sections[key] end
  local def = L.sectionDefs[key]
  local dock = L.ensureDock()
  local s = Adjustable.Container:new({
    name = def.name,
    -- refresh() gives it its real place
    x = 0, y = 0, width = "100%", height = "30%",
    dragOut = true,
    titleText = def.title,
    adjLabelstyle = frameStyle(),
    -- loaded by hand below; saved on exit and on every drop
    autoLoad = false,
    autoSave = true,
  }, dock)
  L.sections[key] = s
  s.sidePad, s.topPad = MedUI.defaultSidePad, MedUI.defaultTopPad
  patchSection(s)
  -- a docked section's top and bottom edges move the line it shares with its
  -- neighbour (see L.onSectionMove); everything else goes on to Adjustable
  s.adjLabel:setClickCallback("MedUI.Layout.onSectionClick", key)
  s.adjLabel:setReleaseCallback("MedUI.Layout.onSectionRelease", key)
  s.adjLabel:setMoveCallback("MedUI.Layout.onSectionMove", key)
  L.addMenuItem(s, "Back to the dock", function() L.dockSection(key) end,
    function() return L.mode == "dock" and not L.isDocked(s) end)
  for _, item in ipairs(moveItems) do
    local name, dir = item[1], item[2]
    L.addMenuItem(s, name, function() L.moveSection(key, dir) end,
      function() return canMove(key, dir) end)
  end
  L.applyWindowMenu(key, s)
  s.exitLabel:setClickCallback(function()
    s:hide()
    s:save()
    L.refresh()
  end)
  loadSection(key, s)
  L.queueRefresh()
  return s
end

---------------------------------------------------------------------------------
-- Homes
---------------------------------------------------------------------------------

-- Each window registers how to build its classic container; Layout calls it
-- when the classic home is first needed (at startup or on a mode switch).
function L.register(key, builder)
  L.builders[key] = builder
end

-- The container a window lives in for the active mode, built if need be.
function L.homeFor(key)
  if not L.mode then
    L.mode = L.wantDock() and "dock" or "classic"
  end
  if L.mode == "dock" then
    return L.ensureSection(key)
  end
  if not L.classic[key] then
    local builder = L.builders[key]
    if not builder then return nil end
    L.classic[key] = builder()
    L.applyWindowMenu(key, L.classic[key])
  end
  return L.classic[key]
end

---------------------------------------------------------------------------------
-- Dock layout
---------------------------------------------------------------------------------

local function pct(n)
  return string.format("%.4f%%", n)
end

--- Splits `total` pixels between shares in proportion to `weights`, but never
-- gives one under `min`, the others sharing what is left by their weights.
-- That way a section dragged small on a big screen, or saved small, still
-- shows its title and a couple of lines on a laptop. Returns each share as a
-- fraction of the total; the plain weight fractions when there is no size yet
-- or no room for every minimum.
function L.fitShares(weights, total, min)
  local n, sum, out = #weights, 0, {}
  for _, w in ipairs(weights) do sum = sum + w end
  if n == 0 or sum <= 0 then return out end
  if not total or total <= 0 or total < n * min then
    for i, w in ipairs(weights) do out[i] = w / sum end
    return out
  end
  local held = {}
  -- each pass holds at the minimum whatever fell under it; at most n of them
  for _ = 1, n + 1 do
    local free, freeWeight = total, 0
    for i, w in ipairs(weights) do
      if held[i] then free = free - min else freeWeight = freeWeight + w end
    end
    local more = false
    for i, w in ipairs(weights) do
      if held[i] then
        out[i] = min
      else
        out[i] = free * w / freeWeight
        if out[i] < min then held[i], more = true, true end
      end
    end
    if not more then break end
  end
  for i, px in ipairs(out) do out[i] = px / total end
  return out
end

-- A row's share of the dock's height: the largest of its sections'
local function rowWeight(row)
  local w = 0
  for _, key in ipairs(row) do w = math.max(w, L.weight(key)) end
  return w
end

--- Where each section of `rows` goes in a dock whose inside is `width` x
-- `height` pixels: the rows share the height by rowWeight, never under
-- L.minSectionHeight, and the sections of a row share its width by
-- L.widthWeight, never under L.minSectionWidth.
-- @return key -> {x, y, w, h}, as fractions of the dock's inside
function L.layoutRows(rows, width, height)
  local rowWeights = {}
  for i, row in ipairs(rows) do rowWeights[i] = rowWeight(row) end
  local heights = L.fitShares(rowWeights, height, L.minSectionHeight)
  local places, y = {}, 0
  for i, row in ipairs(rows) do
    local widthWeights = {}
    for j, key in ipairs(row) do widthWeights[j] = L.widthWeight(key) end
    local widths = L.fitShares(widthWeights, width, L.minSectionWidth)
    local x = 0
    for j, key in ipairs(row) do
      places[key] = {x = x, y = y, w = widths[j], h = heights[i]}
      x = x + widths[j]
    end
    y = y + heights[i]
  end
  return places
end

-- Puts a docked section at its place (fractions of the dock's inside)
local function place(s, f)
  s:move(pct(f.x * 100), pct(f.y * 100))
  s:resize(pct(f.w * 100), pct(f.h * 100))
end

-- Lays out the sections still in the dock by their rows (see L.layoutRows).
-- Each section's visibility is worked out from the options rather than read
-- back from Geyser's flags: showing the dock re-shows everything in it,
-- MultiPlay included even when it is disabled.
function L.refresh()
  if L.mode ~= "dock" or not L.dock then return end
  local dock = L.dock
  local rows = L.dockRows()
  local shown = L.shownRows(rows)
  -- for finding a dragged edge's neighbors and where a drop lands
  L._rows = shown

  -- an empty dock gives its border back. Showing it re-shows every section
  -- in it, so the sections are sorted out after.
  setShown(dock, #shown > 0)

  for _, row in ipairs(rows) do
    for _, key in ipairs(row) do
      local s = L.sections[key]
      if s then
        setShown(s, wanted(key))
        -- an earlier version of this file held docked sections still with
        -- noResize (Mudlet 5.1+); their edges are handled in L.onSectionMove now
        if s.noResize then s.noResize = false end
      end
    end
  end

  local inside = dock.Inside
  L._places = L.layoutRows(shown, inside:get_width(), inside:get_height())
  for key, f in pairs(L._places) do place(L.sections[key], f) end

  if MedUI.MedMap and MedUI.MedMap.fitMapFont then
    MedUI.MedMap.fitMapFont()
  end
end

-- Several sections are made within one script pass; lay them out once after
function L.queueRefresh()
  if L._refreshTimer then return end
  L._refreshTimer = tempTimer(0, function()
    L._refreshTimer = nil
    L.refresh()
  end)
end

-- Geyser has no dragging back into a parent, so this is the way back
function L.dockSection(key)
  local s = L.sections[key]
  if not s or not L.dock or L.isDocked(s) then return false end
  if s.attached then s:detach() end
  s:changeContainer(L.dock.Inside)
  if not L.isDocked(s) then return false end
  L.refresh()
  s:save()
  return true
end

function L.redockAll()
  -- the gauges' bottom strip is there in either layout
  local gauges = MedUI.Gauges and MedUI.Gauges.redock and MedUI.Gauges.redock()
  if L.mode ~= "dock" then
    if gauges then
      cecho("\n<DeepSkyBlue>MedUI: put the gauges back at the bottom.\n")
    else
      cecho("\n<DeepSkyBlue>MedUI: the docked layout is not active (<yellow>medui dock<DeepSkyBlue> turns it on).\n")
    end
    return
  end
  local docked = gauges and 1 or 0
  for _, key in ipairs(allKeys()) do
    if L.dockSection(key) then docked = docked + 1 end
  end
  cecho(string.format("\n<DeepSkyBlue>MedUI: put %d window%s back in the dock.\n",
    docked, docked == 1 and "" or "s"))
end

---------------------------------------------------------------------------------
-- Resizing docked sections
---------------------------------------------------------------------------------

-- A docked section's top or bottom edge is the line between its row and the
-- row above or below; its left or right edge is the line between it and the
-- section beside it. Dragging an edge moves that line: one side grows by what
-- the other gives up, the two keep their combined size, and everything else
-- stays where it is. A line between rows resizes every section in both rows.
-- Adjustable's own edge drag would resize the one section alone (to snap
-- back on the drop), so these handlers take a docked section's edge grabs
-- and pass everything else - moves, hovering for the cursor, the right-click
-- menu, sections floating outside the dock - on to it.

-- L._grab: {key, edge, pair, offset} from a left press on a docked section's
-- edge until its release. pair is what the line divides (see pairFor);
-- offset is how far that line sat from the pointer at the press.

-- The same edge zones Adjustable uses, so a grab matches the cursor shown
local function edgeAt(s, event)
  local w, h = s.adjLabel:get_width(), s.adjLabel:get_height()
  local top, bottom = event.y <= 3, event.y >= h - 10
  if top and bottom then top = false end
  if top then return "top" end
  if bottom then return "bottom" end
  local left, right = event.x <= 10, event.x >= w - 10
  if left and right then left = false end
  if left then return "left" end
  if right then return "right" end
  return nil
end

-- The pointer's position along `axis` ("x" or "y")
local function pointerAt(s, event, axis)
  local x, y = getMousePosition()
  if axis == "x" then return x or (s.adjLabel:get_x() + event.x) end
  return y or (s.adjLabel:get_y() + event.y)
end

local function round3(n)
  return math.floor(n * 1000 + 0.5) / 1000
end

-- Works out at the press which line an edge grab moves, the sections either
-- side of it (first: above or left; second: below or right) and the span
-- they cover, so a drag only ever moves that line. nil for the dock's own
-- edges (the first row's top, the last row's bottom, a row's outer sides).
local function pairFor(key, edge)
  local rows = L._rows or {}
  local r, c = locate(rows, key)
  if not r then return nil end
  local p
  if edge == "top" or edge == "bottom" then
    local o = edge == "bottom" and r + 1 or r - 1
    if not rows[o] then return nil end
    local upper, lower = rows[math.min(r, o)], rows[math.max(r, o)]
    local a, b = L.sections[upper[1]], L.sections[lower[1]]
    if not (a and b) then return nil end
    p = {axis = "y", first = upper, second = lower, min = L.minSectionHeight,
         start = a:get_y(), line = b:get_y(), finish = b:get_y() + b:get_height(),
         total = rowWeight(upper) + rowWeight(lower)}
  else
    local row = rows[r]
    local o = edge == "right" and c + 1 or c - 1
    if not row[o] then return nil end
    local left, right = row[math.min(c, o)], row[math.max(c, o)]
    local a, b = L.sections[left], L.sections[right]
    if not (a and b) then return nil end
    p = {axis = "x", first = {left}, second = {right}, min = L.minSectionWidth,
         start = a:get_x(), line = b:get_x(), finish = b:get_x() + b:get_width(),
         total = L.widthWeight(left) + L.widthWeight(right)}
  end
  if p.finish - p.start < 2 * p.min then return nil end
  return p
end

-- Puts a docked section's span along `axis` at pixel `from` (from the dock's
-- inside) and `size`, leaving the other axis as it is
local function placeSpan(key, axis, from, size, insideSize)
  local s, f = L.sections[key], L._places and L._places[key]
  if not (s and f) then return end
  if axis == "y" then
    f.y, f.h = from / insideSize, size / insideSize
  else
    f.x, f.w = from / insideSize, size / insideSize
  end
  place(s, f)
end

local function dragEdge(s, grab, event)
  local p = grab.pair
  local inside = L.dock.Inside
  local insideStart, insideSize
  if p.axis == "y" then
    insideStart, insideSize = inside:get_y(), inside:get_height()
  else
    insideStart, insideSize = inside:get_x(), inside:get_width()
  end
  if insideSize <= 0 then return end

  local line = pointerAt(s, event, p.axis) + grab.offset
  line = math.max(p.start + p.min, math.min(p.finish - p.min, line))

  for _, key in ipairs(p.first) do
    placeSpan(key, p.axis, p.start - insideStart, line - p.start, insideSize)
  end
  for _, key in ipairs(p.second) do
    placeSpan(key, p.axis, line - insideStart, p.finish - line, insideSize)
  end

  -- the pair's combined share is split as their sizes now are; every
  -- section of a row gets its row's share
  local wa = round3(p.total * (line - p.start) / (p.finish - p.start))
  local wb = round3(p.total - wa)
  local weights = p.axis == "y" and weightsTable() or widthsTable()
  for _, key in ipairs(p.first) do weights[key] = wa end
  for _, key in ipairs(p.second) do weights[key] = wb end
  L._weightsDirty = true
end

function L.onSectionClick(key, event)
  local s = L.sections[key]
  if not s then return end
  L._grab, L._lastGrab = nil, nil
  if event.button == "RightButton" then
    L.openMenu(s, event)
    return
  end
  if event.button == "LeftButton" and L.mode == "dock" and L.isDocked(s) then
    local edge = edgeAt(s, event)
    if edge then
      local grab = {key = key, edge = edge, pair = pairFor(key, edge)}
      if grab.pair then
        grab.offset = grab.pair.line - pointerAt(s, event, grab.pair.axis)
      end
      L._grab = grab
    end
  end
  Adjustable.Container.onClick(s, s.adjLabel, event)
end

function L.onSectionMove(key, event)
  local s = L.sections[key]
  if not s then return end
  local grab = L._grab
  if grab and grab.key == key then
    -- a grab on the dock's own edge does nothing: the rows always fill the
    -- dock, and the dock is always full height
    if grab.pair and L.mode == "dock" and L.isDocked(s) then
      dragEdge(s, grab, event)
    end
    return
  end
  Adjustable.Container.onMove(s, s.adjLabel, event)
end

function L.onSectionRelease(key, event)
  local s = L.sections[key]
  if not s then return end
  if event.button == "LeftButton" then
    -- L.onDropped tells an edge drag (resizing) from a move (reordering) by it
    L._lastGrab = L._grab
    L._grab = nil
  end
  -- raises AdjustableContainerRepositionFinish, which ends in L.onDropped
  Adjustable.Container.onRelease(s, s.adjLabel, event)
end

-- `medui dock reset`: the default dock width, and the sections back in their
-- default order, one per row, at their default heights
function L.resetSizes()
  L.weights, L.widths = {}, {}
  L._weightsDirty = nil
  if MedUI._optionsLoaded then
    MedUI.options.dockWeights = nil
    MedUI.options.dockWidths = nil
    MedUI.options.dockWidth = nil
    MedUI.options.dockOrder = nil
    MedUI.saveOptions(true)
  end
  if L.mode == "dock" and L.dock then
    L.dock.width = L.defaultDockWidth
    L.onDockResized()
    L.refresh()
  end
  if MedUI.Gauges and MedUI.Gauges.resetSize then MedUI.Gauges.resetSize() end
  cecho("\n<DeepSkyBlue>MedUI: the dock is back to its default width, with each window on a row of its own at its default height.\n")
end

local function within(px, py, x, y, w, h)
  return px >= x and px < x + w and py >= y and py < y + h
end

-- The rows a section moved within the dock asks for, from where it was let go:
--   the pointer over the outer L.besideZone of another docked section's
--   width: beside that section, on that side;
--   otherwise on a row of its own, above the first row whose middle is below
--   the section's middle (at the bottom if none is). A section sharing a row
--   stays put if the pointer is still over its own place (a wiggle, a click).
-- The others stay where they are. nil if that is where it was.
local function dropRows(key, s)
  if not isShownDocked(key) then return nil end
  local middle = s:get_y() + s:get_height() / 2
  local px, py = getMousePosition()
  if not (px and py) then
    px, py = s:get_x() + s:get_width() / 2, middle
  end

  local rows, before = L.dockRows(), L.dockRows()
  local shown = L.shownRows(rows)

  -- a section alone in its row comes back to the same place by itself
  local shared = false
  for _, row in ipairs(shown) do
    if #row > 1 and table.contains(row, key) then shared = true end
  end
  local inside, own = L.dock.Inside, L._places and L._places[key]
  local iw, ih = inside:get_width(), inside:get_height()
  if shared and own and iw > 0 and ih > 0
      and within(px, py, inside:get_x() + own.x * iw, inside:get_y() + own.y * ih,
                 own.w * iw, own.h * ih) then
    return nil
  end

  for _, row in ipairs(shown) do
    for _, k in ipairs(row) do
      local o = L.sections[k]
      if k ~= key and o then
        local x, y, w, h = o:get_x(), o:get_y(), o:get_width(), o:get_height()
        if within(px, py, x, y, w, h) then
          local side = (px < x + w * L.besideZone and "left")
                    or (px >= x + w * (1 - L.besideZone) and "right") or nil
          if side then
            removeKey(rows, key)
            local r, c = locate(rows, k)
            table.insert(rows[r], side == "left" and c or c + 1, key)
            return not sameRows(rows, before) and rows or nil
          end
        end
      end
    end
  end

  -- a row of its own. Each row is judged by a section in it other than this
  -- one, so a row this one is leaving still counts.
  local target, last
  for _, row in ipairs(shown) do
    local k = row[1] ~= key and row[1] or row[2]
    local o = k and L.sections[k]
    if o then
      last = k
      if not target and middle < o:get_y() + o:get_height() / 2 then target = k end
    end
  end
  if not last then return nil end
  removeKey(rows, key)
  if target then
    table.insert(rows, (locate(rows, target)), {key})
  else
    table.insert(rows, (locate(rows, last)) + 1, {key})
  end
  return not sameRows(rows, before) and rows or nil
end

-- A drop is where a section finished leaving the dock, being moved inside it
-- or having an edge dragged. One moved inside goes where it was dropped (see
-- dropRows); the dock is laid out again and the new state saved straight away.
function L.onDropped(_, name)
  if name == L.dockName then
    L.onDockResized()
    return
  end
  for _, key in ipairs(allKeys()) do
    local s = L.sections[key]
    if s and s.name == name then
      local edgeDrag = L._lastGrab ~= nil
      L._grab, L._lastGrab = nil, nil
      saveWeights()
      local rows = not edgeDrag and L.mode == "dock" and L.isDocked(s) and dropRows(key, s)
      if rows then
        L.setDockRows(rows)
      else
        L.refresh()
      end
      s:save()
      return
    end
  end
end

---------------------------------------------------------------------------------
-- Border
---------------------------------------------------------------------------------

-- The one place MedUI reserves the right border. The dock is attached to it,
-- so Adjustable keeps it sized; classic keeps the w/3.3 border while both the
-- map and chat windows are open.
function L.updateRightBorder()
  if L.mode == "dock" then
    -- Adjustable keeps an attached dock's border sized by itself; only take
    -- the border back if the dock somehow let go of it while visible
    local dock = L.dock
    if dock and not (dock.hidden or dock.auto_hidden) and not dock.attached then
      dock:attachToBorder("right")
    end
    return
  end
  local map, chat = pointer("map"), pointer("chat")
  if map and chat and not map.hidden and not chat.hidden then
    local w = getMainWindowSize()
    setBorderRight(w / 3.3)
  end
end

---------------------------------------------------------------------------------
-- Switching modes
---------------------------------------------------------------------------------

local function moveWidgets(key, to)
  for _, w in ipairs(widgets(key)) do
    w:changeContainer(to.Inside)
    w:move(0, 0)
    w:resize("100%", "100%")
    -- the new home may have been built just now, after the widget, which
    -- puts its background label above the widget in Mudlet's z-order
    if w.raiseAll then w:raiseAll() end
  end
end

---------------------------------------------------------------------------------
-- External windows (other packages)
---------------------------------------------------------------------------------

-- Brings one external window in line with the mode. Docked: its widgets move
-- into a dock section and the package's own container is auto-hidden.
-- Classic: they go back to the package's own container, which is shown again
-- (unless the user X-closed it). A window in a Muxlet pane stays there; only
-- where it goes home to changes.
local function adoptExternal(key)
  if not L.externals[key] then return end
  local own = externalOwnHome(key)
  -- While Muxlet hosts the window, MuxletBridge has hard-hidden whichever
  -- home it embedded from and will only un-hide the one it restores to, so
  -- that mark is moved to the new home along with the window.
  if L.mode == "dock" then
    local s = L.ensureSection(key)
    if not hosted(key) then
      moveWidgets(key, s)
    elseif own and own.hidden then
      own.hidden = false
      s:hide()
    end
    if own then setShown(own, false) end
    L.queueRefresh()
  elseif L.sections[key] then
    local s = L.sections[key]
    if not hosted(key) then
      if own then moveWidgets(key, own) end
    elseif own and s.hidden then
      s.hidden = false
      own:hide()
    end
    setShown(s, false)
    if own then setShown(own, wanted(key)) end
  end
end

-- The dock section holding an external window, while the docked layout is
-- active; nil otherwise (its home is then the package's own container).
-- MuxletBridge sends a window here when it comes out of a Muxlet pane.
function L.externalHome(key)
  if key and L.externals[key] and L.mode == "dock" then
    return L.sections[key]
  end
  return nil
end

--- Public API: hand another package's window to the MedUI dock.
-- While the docked layout is on, the window's widgets live in a dock section
-- (stacked below MedUI's own, draggable out like them) and the package's own
-- container is hidden; in the classic layout they stay in the package's own
-- container. Idempotent: re-registering a key replaces its spec. Safe to call
-- before MedUI's own windows exist. MedUI raises "MedUIDockReady" when this
-- API (re)loads, so a package loaded before MedUI can register then.
-- @param spec table:
--   key       unique key (string); use the same key as for
--             MedUI.Mux.registerExternal so the two cooperate     [required]
--   title     section title (string)                               [required]
--   widgets() -> { Geyser widgets to move into the dock }          [required]
--   home()    -> the package's own Adjustable.Container            [required]
--   package   owning package name; its uninstall unregisters it    [recommended]
--   weight    share of the dock's height (default 2; map/chat are 4); a row
--             of windows side by side takes the largest of theirs
--   wanted()  -> false while the window should not be shown at all  [optional]
function L.registerExternal(spec)
  assert(type(spec) == "table", "registerExternal: spec must be a table")
  local key = spec.key
  assert(type(key) == "string" and key ~= "", "registerExternal: spec.key (string) required")
  assert(type(spec.title) == "string" and spec.title ~= "", "registerExternal: spec.title (string) required")
  assert(type(spec.widgets) == "function", "registerExternal: spec.widgets (function) required")
  assert(type(spec.home) == "function", "registerExternal: spec.home (function) required")
  if table.contains(L.order, key) then
    cecho(string.format("\n<red>MedUI: '<yellow>%s<red>' is a built-in dock window; external registration ignored.\n", key))
    return false
  end

  if not L.externals[key] then
    L.externalOrder[#L.externalOrder + 1] = key
  end
  L.externals[key] = spec
  L.sectionDefs[key] = {
    name = "MedUI Dock " .. spec.title,
    title = spec.title,
    weight = tonumber(spec.weight) or 2,
  }
  if not L.mode then
    L.mode = L.wantDock() and "dock" or "classic"
  end
  adoptExternal(key)
  return true
end

-- Gives an external window back to its package's own container (shown again)
-- and deletes its dock section. Runs when the owning package is uninstalled
-- and, for every external window, when MedUI is.
function L.unregisterExternal(key)
  if not L.externals[key] then return false end
  local own = externalOwnHome(key)
  local s = L.sections[key]
  if s then
    if own and not hosted(key) then pcall(moveWidgets, key, own) end
    pcall(s.delete, s)
    L.sections[key] = nil
  end
  if own and not hosted(key) then pcall(setShown, own, true) end
  L.externals[key] = nil
  L.sectionDefs[key] = nil
  for i, k in ipairs(L.externalOrder) do
    if k == key then table.remove(L.externalOrder, i) break end
  end
  L.queueRefresh()
  return true
end

-- `medui showall` for external windows in the dock (the built-ins go through
-- their pointers in MedUI.showAll)
function L.forceShowExternals()
  if L.mode ~= "dock" then return end
  for _, key in ipairs(L.externalOrder) do
    local s = L.sections[key]
    if s and not hosted(key) then MedUI.forceShowAdjContainer(s) end
  end
end

function L.onPackageUninstalled(_, pkg)
  -- MedUI's own uninstall is handled by Main.lua (via L.deleteAll)
  if pkg == "MedUI" then return end
  local toRemove = {}
  for key, spec in pairs(L.externals) do
    if spec.package == pkg then toRemove[#toRemove + 1] = key end
  end
  for _, key in ipairs(toRemove) do L.unregisterExternal(key) end
end

-- Idempotent: does nothing but re-lay the dock when already in `mode`.
function L.setMode(mode)
  if mode == "dock" and not L.supported() then mode = "classic" end
  if not L.mode then
    L.mode = mode
    return
  end
  if L.mode == mode then
    L.refresh()
    return
  end

  L.mode = mode
  if mode == "dock" then
    -- the classic w/3.3 border would otherwise stay behind under the dock
    setBorderRight(0)
  end

  for _, key in ipairs(L.order) do
    local from = pointer(key)
    if from then
      local to = L.homeFor(key)
      if to and to ~= from then
        -- a window in a Muxlet pane stays there; only where it goes home to changes
        if not hosted(key) then
          moveWidgets(key, to)
        elseif from.hidden then
          -- MuxletBridge hard-hid the home it embedded from and only un-hides
          -- the home it restores to, so the mark moves with the home
          from.hidden = false
          to:hide()
        end
        setShown(from, false)
        from:adjustBorder()
        setPointer(key, to)
        if mode == "classic" then
          setShown(to, wanted(key))
        end
      end
    end
  end

  for _, key in ipairs(L.externalOrder) do
    adoptExternal(key)
  end

  if mode == "classic" and L.dock then
    setShown(L.dock, false)
  end

  L.updateRightBorder()
  L.refresh()
  if MedUI.MedMap and MedUI.MedMap.fitMapFont then
    MedUI.MedMap.fitMapFont()
  end
  if MPWindow and MPWindow.Update then
    pcall(MPWindow.Update)
  end
end

-- Brings the layout in line with the options; called at the end of reconfigure()
function L.sync()
  L.setMode(L.wantDock() and "dock" or "classic")
  -- the gauges go in the dock or at the bottom (Gauges.lua)
  if MedUI.Gauges and MedUI.Gauges.syncPlacement then MedUI.Gauges.syncPlacement() end
end

---------------------------------------------------------------------------------
-- Uninstall
---------------------------------------------------------------------------------

-- A dragged-out section is no longer a child of the dock, so each container
-- is deleted on its own, sections before the dock they may still sit in.
-- Other packages' windows are handed back to them first, or their widgets
-- would be deleted along with MedUI's sections.
function L.deleteAll()
  local externals = {}
  for i, key in ipairs(L.externalOrder) do externals[i] = key end
  for _, key in ipairs(externals) do L.unregisterExternal(key) end
  for _, key in ipairs(L.order) do
    if L.sections[key] then pcall(L.sections[key].delete, L.sections[key]) end
    if L.classic[key] then pcall(L.classic[key].delete, L.classic[key]) end
  end
  if L.dock then pcall(L.dock.delete, L.dock) end
  L.sections, L.classic, L.dock, L.mode = {}, {}, nil, nil
  L.weights, L.widths, L._weightsDirty, L._grab = nil, nil, nil, nil
  L._rows, L._places = nil, nil
  if L._refreshTimer then
    killTimer(L._refreshTimer)
    L._refreshTimer = nil
  end
  return true
end

registerNamedEventHandler("MedUI", "MedDockDrop", "AdjustableContainerRepositionFinish", "MedUI.Layout.onDropped")
registerNamedEventHandler("MedUI", "MedDockPkgUninstall", "sysUninstallPackage", "MedUI.Layout.onPackageUninstalled")

-- L.registerExternal is live: packages loaded before MedUI register now, and
-- ones that registered before a MedUI reinstall (which unregistered them)
-- register again. Registering is idempotent, so a redundant fire is harmless.
raiseEvent("MedUIDockReady")
