--[[
  Layout: decides where the Map, Chat and MultiPlay windows live.

  Two modes:
    classic - three free-standing Adjustable.Containers ("Medievia Map",
              "Medievia Chat", "MultiPlay Stats"), with map and chat glued to
              a w/3.3 right border. This is the pre-5.0 layout and the only one
              available on older Mudlet versions.
    dock    - (Mudlet 5.0+) one Adjustable.Container ("MedUI Dock") attached to
              the right border, holding a nested container per window
              ("MedUI Dock Map", "MedUI Dock Chat", "MedUI Dock MultiPlay").
              The nested containers use Adjustable's dragOut option, so
              dragging a section's title bar out of the dock floats it over the
              game text; the sections left behind share out the space. The
              right-click "Back to the dock" item (or `medui redock`) puts it back.
              Dragging the line between two docked sections resizes the pair;
              `medui dock reset` goes back to the default sizes.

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

-- The order the dock stacks its windows in, top to bottom. The user sets it
-- by dragging a section within the dock or with its Move up / Move down
-- menu items; it is saved as MedUI.options.dockOrder, which also keeps the
-- place of a window that is gone for now (an external one unregistered, the
-- gauges moved back to the bottom) so it comes back to the same slot.
-- Windows the saved order does not have yet go at the bottom, in allKeys order.
local function savedOrder()
  local saved = MedUI.options and MedUI.options.dockOrder
  return type(saved) == "table" and saved or {}
end

function L.dockOrder()
  local known, seen, order = {}, {}, {}
  local all = allKeys()
  for _, key in ipairs(all) do known[key] = true end
  for _, key in ipairs(savedOrder()) do
    if known[key] and not seen[key] then
      order[#order + 1] = key
      seen[key] = true
    end
  end
  for _, key in ipairs(all) do
    if not seen[key] then order[#order + 1] = key end
  end
  return order
end

-- Saves `order` (the windows there are now, in their new order), keeping the
-- slots of saved windows that are not there now
local function storeOrder(order)
  local inNew, seen, slots = {}, {}, {}
  for _, key in ipairs(order) do inNew[key] = true end
  for _, key in ipairs(savedOrder()) do
    if type(key) == "string" and not seen[key] then
      slots[#slots + 1] = key
      seen[key] = true
    end
  end
  for _, key in ipairs(order) do
    if not seen[key] then slots[#slots + 1] = key end
  end
  -- the slots of the windows there now take them in their new order
  local nextKey = 1
  for i, key in ipairs(slots) do
    if inNew[key] then
      slots[i] = order[nextKey]
      nextKey = nextKey + 1
    end
  end
  MedUI.options.dockOrder = slots
  MedUI.saveOptions(true)
end

--- Re-stacks the dock with its docked windows in `docked`'s order (the same
-- windows as L._docked, rearranged). Hidden and floating windows keep their
-- places in between.
function L.setDockedOrder(docked)
  local full, wanted, nextKey = L.dockOrder(), {}, 1
  for _, key in ipairs(docked) do wanted[key] = true end
  for i, key in ipairs(full) do
    if wanted[key] then
      full[i] = docked[nextKey]
      nextKey = nextKey + 1
    end
  end
  -- saving before the options are loaded would write the defaults over them
  if MedUI._optionsLoaded then storeOrder(full) end
  L.refresh()
end

--- Moves a docked window one place up (delta -1) or down (+1) the dock
function L.moveSection(key, delta)
  local list = {}
  for i, k in ipairs(L._docked or {}) do list[i] = k end
  local i = table.index_of(list, key)
  local j = i and i + delta
  if not (j and list[j]) then return false end
  list[i], list[j] = list[j], list[i]
  L.setDockedOrder(list)
  return true
end

-- Whether a docked window has a docked neighbour above (-1) or below (+1)
local function canMove(key, delta)
  if L.mode ~= "dock" or not L.isDocked(L.sections[key]) then return false end
  local list = L._docked or {}
  local i = table.index_of(list, key)
  return i ~= nil and list[i + delta] ~= nil
end

L.dockName = "MedUI Dock"
L.defaultDockWidth = "30.303%" -- the same w/3.3 the classic layout reserves
-- The strip down the dock's left edge left uncovered by the sections. All of
-- it is inside Adjustable's 10px left-edge resize zone, so a drag on it can
-- only resize the dock, never move it.
L.gripWidth = 6

-- The least height a docked section gets, from dragging the line between two
-- of them or from the stacking (L.refresh): the title row and a couple of
-- lines of text, so none of them ends up looking hidden
L.minSectionHeight = 70

-- Each section's default share of the dock when all are docked and visible;
-- dragging the line between two sections changes theirs (see L.weight).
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

local function saveWeights()
  if not L._weightsDirty then return end
  L._weightsDirty = nil
  -- saving before the options are loaded would write the defaults over them
  if MedUI._optionsLoaded then
    MedUI.options.dockWeights = table.deepcopy(weightsTable())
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

function L.ensureDock()
  if L.dock then return L.dock end
  local width = dockWidth()
  local dock = Adjustable.Container:new({
    name = L.dockName,
    x = "-" .. width, y = 0,
    width = width, height = "100%",
    attached = "right",
    titleText = "",
    adjLabelstyle = MedUI.themedAdjLabelStyle(),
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
    adjLabelstyle = MedUI.themedAdjLabelStyle(),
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
  L.addMenuItem(s, "Move up", function() L.moveSection(key, -1) end,
    function() return canMove(key, -1) end)
  L.addMenuItem(s, "Move down", function() L.moveSection(key, 1) end,
    function() return canMove(key, 1) end)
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

--- Each docked section's height in pixels, top to bottom: its share of the
-- dock by weight, but never under L.minSectionHeight, the others sharing what
-- is left by their weights. That way a section dragged small on a big screen,
-- or saved small, still shows its title and a couple of lines on a laptop.
-- nil when the dock has no height yet or no room for every minimum, and the
-- plain weight shares are used.
function L.sectionHeights(keys, insideHeight)
  local n, min = #keys, L.minSectionHeight
  if n == 0 or not insideHeight or insideHeight < n * min then return nil end
  local heights, held = {}, {}
  -- each pass holds at the minimum whatever fell under it; at most n of them
  for _ = 1, n + 1 do
    local free, freeWeight = insideHeight, 0
    for i, key in ipairs(keys) do
      if held[i] then free = free - min else freeWeight = freeWeight + L.weight(key) end
    end
    local more = false
    for i, key in ipairs(keys) do
      if held[i] then
        heights[i] = min
      else
        heights[i] = free * L.weight(key) / freeWeight
        if heights[i] < min then held[i], more = true, true end
      end
    end
    if not more then return heights end
  end
  return heights
end

-- Stacks the sections still in the dock, top to bottom (built-ins in L.order,
-- then external windows), sharing the dock's height by L.weight. Each section's
-- visibility is worked out from the options rather than read back from
-- Geyser's flags: showing the dock re-shows everything in it, MultiPlay
-- included even when it is disabled.
function L.refresh()
  if L.mode ~= "dock" or not L.dock then return end
  local dock = L.dock
  local keys = L.dockOrder()

  local docked, total = {}, 0
  for _, key in ipairs(keys) do
    local s = L.sections[key]
    if s and wanted(key) and not s.hidden and L.isDocked(s) then
      docked[#docked + 1] = key
      total = total + L.weight(key)
    end
  end
  -- top to bottom, for finding a dragged edge's neighbour
  L._docked = docked

  -- an empty dock gives its border back. Showing it re-shows every section
  -- in it, so the sections are sorted out after.
  setShown(dock, #docked > 0)

  for _, key in ipairs(keys) do
    local s = L.sections[key]
    if s then
      setShown(s, wanted(key))
      -- an earlier version of this file held docked sections still with
      -- noResize (Mudlet 5.1+); their edges are handled in L.onSectionMove now
      if s.noResize then s.noResize = false end
    end
  end

  local insideHeight = dock.Inside:get_height()
  local heights = L.sectionHeights(docked, insideHeight)
  local y = 0
  for i, key in ipairs(docked) do
    local share = heights and (heights[i] / insideHeight * 100) or (L.weight(key) / total * 100)
    local s = L.sections[key]
    s:move("0%", pct(y))
    s:resize("100%", pct(share))
    y = y + share
  end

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

-- A docked section's top or bottom edge is the line it shares with the section
-- above or below it. Dragging it moves that line: one section grows by what
-- the other gives up, the pair keeps its combined height, and every other
-- section stays where it is. Adjustable's own edge drag would resize the one
-- section alone (to snap back on the drop), so these handlers take a docked
-- section's edge grabs and pass everything else - moves, hovering for the
-- cursor, the right-click menu, sections floating outside the dock - on to it.

-- L._grab: {key, edge, pair, offset} from a left press on a docked section's
-- edge until its release. pair is the two sections the line divides (see
-- pairFor); offset is how far that line sat from the pointer at the press.

-- The same edge zones Adjustable uses, so a grab matches the cursor shown
local function edgeAt(s, event)
  local w, h = s.adjLabel:get_width(), s.adjLabel:get_height()
  local top, bottom = event.y <= 3, event.y >= h - 10
  if top and bottom then top = false end
  if top then return "top" end
  if bottom then return "bottom" end
  if event.x <= 10 or event.x >= w - 10 then return "side" end
  return nil
end

local function pointerY(s, event)
  local _, y = getMousePosition()
  if y then return y end
  return s.adjLabel:get_y() + event.y
end

local function round3(n)
  return math.floor(n * 1000 + 0.5) / 1000
end

-- Places a docked section at a pixel top (from the dock's inside) and height
local function place(s, top, height, insideHeight)
  s:move("0%", pct(top / insideHeight * 100))
  s:resize("100%", pct(height / insideHeight * 100))
end

-- Works out at the press which line a top/bottom grab moves and the span the
-- pair covers, so a drag only ever moves that line. nil for the dock's own
-- top and bottom (the first section's top, the last one's bottom).
local function pairFor(key, edge)
  local list = L._docked or {}
  local i = table.index_of(list, key)
  if not i then return nil end
  local other = list[edge == "bottom" and i + 1 or i - 1]
  if not other or not L.sections[other] then return nil end
  local upper, lower = key, other
  if edge == "top" then upper, lower = other, key end
  local a, b = L.sections[upper], L.sections[lower]
  local pairTop, pairBottom = a:get_y(), b:get_y() + b:get_height()
  if pairBottom - pairTop < 2 * L.minSectionHeight then return nil end
  return {upper = upper, lower = lower, top = pairTop, bottom = pairBottom,
          line = edge == "bottom" and pairTop + a:get_height() or b:get_y()}
end

local function dragEdge(s, grab, event)
  local p = grab.pair
  local a, b = L.sections[p.upper], L.sections[p.lower]
  if not (a and b) then return end
  local inside = L.dock.Inside
  local insideTop, insideHeight = inside:get_y(), inside:get_height()
  if insideHeight <= 0 then return end

  local min = L.minSectionHeight
  local line = pointerY(s, event) + grab.offset
  line = math.max(p.top + min, math.min(p.bottom - min, line))

  place(a, p.top - insideTop, line - p.top, insideHeight)
  place(b, line - insideTop, p.bottom - line, insideHeight)

  -- the pair's combined share is split as their heights now are
  local total = L.weight(p.upper) + L.weight(p.lower)
  local wa = round3(total * (line - p.top) / (p.bottom - p.top))
  local weights = weightsTable()
  weights[p.upper], weights[p.lower] = wa, round3(total - wa)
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
      local grab = {key = key, edge = edge}
      if edge ~= "side" then
        grab.pair = pairFor(key, edge)
        if grab.pair then grab.offset = grab.pair.line - pointerY(s, event) end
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
    -- a side grab, or the dock's own top or bottom, does nothing: a docked
    -- section is always the dock's width, and the dock is always full height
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

-- `medui dock reset`: the sections' default heights and order, and the
-- default dock width
function L.resetSizes()
  L.weights = {}
  L._weightsDirty = nil
  if MedUI._optionsLoaded then
    MedUI.options.dockWeights = nil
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
  cecho("\n<DeepSkyBlue>MedUI: the dock is back to its default width, section heights and order.\n")
end

-- The docked order a section moved within the dock asks for: it goes to the
-- slot its middle was dropped in, among the others where they still are.
-- nil if that is the order it had.
local function dropOrder(key, s)
  local list = L._docked or {}
  if not table.index_of(list, key) then return nil end
  local middle = s:get_y() + s:get_height() / 2
  local order, at = {}, 1
  for _, k in ipairs(list) do
    if k ~= key then
      order[#order + 1] = k
      local o = L.sections[k]
      if o and o:get_y() + o:get_height() / 2 < middle then at = at + 1 end
    end
  end
  table.insert(order, at, key)
  for i, k in ipairs(list) do
    if order[i] ~= k then return order end
  end
  return nil
end

-- A drop is where a section finished leaving the dock, being moved inside it
-- or having an edge dragged. One moved inside goes to the slot it was dropped
-- in; the dock re-stacks and the new state is saved straight away.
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
      local order = not edgeDrag and L.mode == "dock" and L.isDocked(s) and dropOrder(key, s)
      if order then
        L.setDockedOrder(order)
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
--   weight    share of the dock's height (default 2; map/chat are 4)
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
  L.weights, L._weightsDirty, L._grab, L._docked = nil, nil, nil, nil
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
