--[[
  MuxletBridge — optional integration with the Muxlet tmux-style window
  manager (https://github.com/tmtocloud/Muxlet).

  When Muxlet is installed, MedUI registers its surfaces (Map, Chat,
  Gauges & Buffs, MultiPlay) as Muxlet content types. Selecting one from a
  pane's right-click content menu moves the live Geyser widgets out of their
  floating AdjustableContainer into the pane (via Geyser:changeContainer),
  hides the now-empty container, and releases the screen border it occupied.
  Removing the content (or uninstalling either package) moves everything
  back and restores the floating layout.

  MedUI builds its windows lazily on first connection (gmcp.Char.Info), but
  Muxlet may re-apply persisted pane content before that. Those applies are
  parked in MedUI.Mux.pending and completed when Main.lua raises MedUIReady.
--]]

MedUI = MedUI or {}
MedUI.Mux = MedUI.Mux or {}
MedUI.Mux.hosted = MedUI.Mux.hosted or {}   -- key -> Muxlet target currently hosting that surface
MedUI.Mux.pending = MedUI.Mux.pending or {} -- key -> target waiting on MedUI initialization

-- Re-establish the right border after a surface returns home. Mirrors the
-- check MedUI.showAll uses: only when both map and chat are visible floats.
local function updateRightBorder()
  if MedUI.MedMap and MedChat and MedUI.MedMap.AdjCont and MedChat.AdjCont
     and not MedUI.MedMap.AdjCont.hidden and not MedChat.AdjCont.hidden then
    local w, _ = getMainWindowSize()
    setBorderRight(w/3.3)
  end
end

local function fillTarget(widgets)
  for _, w in ipairs(widgets) do
    w:move(0, 0)
    w:resize("100%", "100%")
  end
end

-- Mudlet re-wraps a MiniConsole's entire text buffer on every resizeWindow,
-- and Muxlet's divider drag calls organize()+reposition() on the whole split
-- for every mouse-move event — so dragging with consoles embedded crawls.
-- While a widget is embedded, replace its reposition with a trailing-only
-- debounce: as long as calls keep arriving (a drag in progress) nothing is
-- redrawn at all; one real reposition runs once they stop for the delay.
-- The widget keeps its pre-drag geometry until then, so it may briefly
-- overhang the divider mid-drag, snapping to fit on release.
local REPOSITION_DELAY = 0.2

local function throttleReposition(w)
  if w._muxOrigReposition then return end
  w._muxOrigReposition = w.reposition
  w.reposition = function(self)
    if self._muxRepositionTimer then
      killTimer(self._muxRepositionTimer)
    end
    self._muxRepositionTimer = tempTimer(REPOSITION_DELAY, function()
      self._muxRepositionTimer = nil
      self:_muxOrigReposition()
    end)
  end
end

local function unthrottleReposition(w)
  if not w._muxOrigReposition then return end
  if w._muxRepositionTimer then
    killTimer(w._muxRepositionTimer)
    w._muxRepositionTimer = nil
  end
  w.reposition = w._muxOrigReposition
  w._muxOrigReposition = nil
end

-- Title the hosting pane after the embedded surface, remembering the prior
-- name so it can be restored when the content is removed. Tab targets are
-- plain proxy tables without setName; skip those.
local function namePane(target, name)
  if type(target.setName) ~= "function" or target.noRename then return end
  if target._meduiPrevName == nil and target.name ~= name then
    target._meduiPrevName = target.name
  end
  target:setName(name)
end

local function unnamePane(target)
  if type(target.setName) ~= "function" then return end
  if target._meduiPrevName then
    target:setName(target._meduiPrevName)
    target._meduiPrevName = nil
  end
end

-- Hide the emptied AdjustableContainer the same way its X button does, so
-- AdjCont autoSave and applyUIVisibility's show(true) both treat it as
-- intentionally closed while its content lives in a pane.
local function detachAdjCont(home)
  if not home then return end
  home:hide()
  home:adjustBorder()
end

-- Move widgets back into the AdjCont's Inside container (where children
-- created with the AdjCont as parent actually live — Adjustable.Container:add
-- redirects there, but changeContainer goes through add2 which does not).
local function restoreToAdjCont(home, widgets)
  if not home or not home.Inside then return end
  for _, w in ipairs(widgets) do
    w:changeContainer(home.Inside)
  end
  fillTarget(widgets)
  if not (MedUI.options and MedUI.options.uiHidden) then
    home.hidden = false
    home.auto_hidden = false
    home:show()
    home:adjustBorder()
  end
end

local contentKeys = {"map", "chat", "gauges", "multiplay"}

local contentDefs = {
  map = {
    contentId = "medui_map",
    name = "Medievia Map",
    description = "The Medievia ASCII map console",
    ready = function()
      return (MedUI.MedMap and MedUI.MedMap.AdjCont and MedUI.MedMap.Console) and true or false
    end,
    widgets = function() return {MedUI.MedMap.Console} end,
    home = function() return MedUI.MedMap.AdjCont end,
  },

  chat = {
    contentId = "medui_chat",
    name = "Medievia Chat",
    description = "The Medievia tabbed chat window",
    ready = function()
      return (MedChat and MedChat.AdjCont and MedChat.EMCOConsole) and true or false
    end,
    widgets = function() return {MedChat.EMCOConsole} end,
    home = function() return MedChat.AdjCont end,
  },

  gauges = {
    contentId = "medui_gauges",
    name = "Medievia Gauges & Buffs",
    description = "HP/Mana/MV/BR gauges and active buff icons",
    ready = function()
      return (MedBuffsNBars and MedBuffsNBars.Bottom and MedBuffsNBars.BuffBox) and true or false
    end,
    widgets = function() return {MedBuffsNBars.BuffBox, MedBuffsNBars.Bottom} end,
    -- Buff icons across the top (30px icons at y=5px need 40px), gauges fill
    -- the rest of the pane.
    layout = function()
      MedBuffsNBars.BuffBox:move(0, 0)
      MedBuffsNBars.BuffBox:resize("100%", "40px")
      MedBuffsNBars.Bottom:move(0, "40px")
      MedBuffsNBars.Bottom:resize("100%", "-1px")
    end,
    afterDetach = function()
      -- The bottom screen border existed only to make room for the gauges.
      setBorderBottom(MedUI.oldBorderBottom or 0)
    end,
    restore = function()
      MedBuffsNBars.BuffBox:changeContainer("main")
      MedBuffsNBars.Bottom:changeContainer("main")
      -- Original floating geometry from MedUI.InitUI.
      MedBuffsNBars.Bottom:move(20, "-6%")
      MedBuffsNBars.Bottom:resize("50%", "6%")
      local bottomBoxHeight = MedBuffsNBars.Bottom:get_height()
      MedBuffsNBars.BuffBox:resize("25%", "35px")
      MedBuffsNBars.BuffBox:move("1%", -bottomBoxHeight - 35)
      if MedUI.options and MedUI.options.enableGauges and not MedUI.options.uiHidden then
        local totalHeight = math.ceil(tonumber(MedBuffsNBars.BuffBox:get_height()) + tonumber(MedBuffsNBars.Bottom:get_height()))
        setBorderBottom(totalHeight)
      end
    end,
  },

  multiplay = {
    contentId = "medui_multiplay",
    name = "Medievia MultiPlay",
    description = "MultiPlay party stats (text or gauge mode)",
    ready = function()
      return (MPWindow and MPWindow.window and MPWindow.console) and true or false
    end,
    -- Pre-create the gauge-mode container so a later display-mode toggle
    -- builds its frames inside the pane instead of the hidden AdjCont.
    widgets = function()
      if MPWindow.setupGaugeContainer then MPWindow.setupGaugeContainer() end
      local list = {MPWindow.console}
      if MPWindow.gaugeContainer then table.insert(list, MPWindow.gaugeContainer) end
      return list
    end,
    home = function() return MPWindow.window end,
  },
}

-- Fill in the default AdjCont-backed behavior for defs without custom hooks.
for _, key in ipairs(contentKeys) do
  local def = contentDefs[key]
  def.layout = def.layout or function() fillTarget(def.widgets()) end
  def.afterDetach = def.afterDetach or function() detachAdjCont(def.home()) end
  def.restore = def.restore or function()
    restoreToAdjCont(def.home(), def.widgets())
    updateRightBorder()
  end
end

local function applyContent(key, target)
  local def = contentDefs[key]

  -- Same surface moved to a different pane: Muxlet only calls remove() when
  -- a target's content *changes*, so un-hide the old pane's placeholder.
  local old = MedUI.Mux.hosted[key]
  if old and old.id ~= target.id then
    if old.contentBg then old.contentBg:show() end
    unnamePane(old)
  end

  if not def.ready() then
    MedUI.Mux.pending[key] = target
    cecho(string.format(
      "\n<DeepSkyBlue>MedUI: '<yellow>%s<DeepSkyBlue>' will appear in pane '<yellow>%s<DeepSkyBlue>' once MedUI initializes.\n",
      def.name, tostring(target.name or target.id)))
    return
  end

  MedUI.Mux.pending[key] = nil
  for _, w in ipairs(def.widgets()) do
    w:changeContainer(target.content)
  end
  def.layout()
  -- Muxlet's pane chrome was created after MedUI's widgets, so it sits above
  -- them in Mudlet's z-order; lift the reparented widgets (and their
  -- children) above the pane background or they render dimmed/hidden.
  -- Throttle last, so the layout/raise above applied immediately.
  for _, w in ipairs(def.widgets()) do
    if w.raiseAll then w:raiseAll() end
    throttleReposition(w)
  end
  def.afterDetach()
  MedUI.Mux.hosted[key] = target
  if target.contentBg then target.contentBg:hide() end
  namePane(target, def.name)
end

local function removeContent(key, target)
  local def = contentDefs[key]

  local pending = MedUI.Mux.pending[key]
  if pending and pending.id == target.id then
    MedUI.Mux.pending[key] = nil
    return
  end

  local hosted = MedUI.Mux.hosted[key]
  if not hosted or hosted.id ~= target.id then return end
  MedUI.Mux.hosted[key] = nil
  unnamePane(hosted)
  if not def.ready() then return end
  for _, w in ipairs(def.widgets()) do
    unthrottleReposition(w)
  end
  def.restore()
end

-- Register (or re-register, e.g. after a script save) all MedUI content
-- types with Muxlet. Safe to call when Muxlet is absent.
function MedUI.Mux.register()
  if not (Mux and Mux.registerContent) then return false end
  for _, key in ipairs(contentKeys) do
    local def = contentDefs[key]
    Mux.registerContent(def.contentId, {
      name = def.name,
      description = def.description,
      apply = function(target) applyContent(key, target) end,
      remove = function(target) removeContent(key, target) end,
    })
  end
  return true
end

-- Pull every embedded surface back into its floating container. Called when
-- Muxlet is uninstalled and before MedUI tears its own windows down.
function MedUI.Mux.restoreAll()
  for _, key in ipairs(contentKeys) do
    local target = MedUI.Mux.hosted[key]
    if target then
      removeContent(key, target)
      if target.contentBg then target.contentBg:show() end
    end
    MedUI.Mux.pending[key] = nil
  end
end

-- Complete applies that arrived before MedUI built its windows. Fired by
-- the MedUIReady event raised at the end of MedUI.doConnectionSetup.
function MedUI.Mux.completePending()
  for _, key in ipairs(contentKeys) do
    local target = MedUI.Mux.pending[key]
    if target then applyContent(key, target) end
  end
end

-- `medui mux` — report integration state and where each surface lives.
function MedUI.Mux.status()
  if not (Mux and Mux.registerContent) then
    cecho("\n<DeepSkyBlue>MedUI: Muxlet not detected. Install Muxlet (https://github.com/tmtocloud/Muxlet) to embed MedUI windows in panes.\n")
    return
  end
  cecho("\n<DeepSkyBlue>MedUI: Muxlet integration active. Right-click a Muxlet pane to assign content:\n")
  for _, key in ipairs(contentKeys) do
    local def = contentDefs[key]
    local t = MedUI.Mux.hosted[key]
    local where = t and ("embedded in pane '" .. tostring(t.name or t.id) .. "'") or "floating (not embedded)"
    cecho(string.format("<DeepSkyBlue>  <yellow>%-24s<DeepSkyBlue> %s\n", def.name, where))
  end
end

registerNamedEventHandler("MedUI", "MedMuxLoad", "sysLoadEvent",
  function() MedUI.Mux.register() end)

-- Covers both installation orders: Muxlet installed after MedUI, and MedUI
-- (re)installed while Muxlet is already present.
registerNamedEventHandler("MedUI", "MedMuxInstall", "sysInstallPackage",
  function(_, pkg)
    if pkg == "Muxlet" or pkg == "MedUI" then MedUI.Mux.register() end
  end)

registerNamedEventHandler("MedUI", "MedMuxUninstall", "sysUninstallPackage",
  function(_, pkg)
    if pkg == "Muxlet" then MedUI.Mux.restoreAll() end
  end)

registerNamedEventHandler("MedUI", "MedMuxReady", "MedUIReady",
  function() MedUI.Mux.completePending() end)

MedUI.Mux.register()
