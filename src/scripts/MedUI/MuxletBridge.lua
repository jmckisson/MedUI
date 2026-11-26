--[[
  MuxletBridge: optional integration with the Muxlet tmux-style window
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
MedUI.Mux.external = MedUI.Mux.external or {} -- key -> owning package name (surfaces registered by other packages)

-- Re-lay the dock (docked layout) and re-establish the right border after a
-- surface leaves or returns home. Classic keeps the w/3.3 border only when
-- both map and chat are visible floats; see MedUI.Layout.updateRightBorder.
local function updateRightBorder()
  if MedUI.refreshLayout then MedUI.refreshLayout() end
  if MedUI.updateRightBorder then MedUI.updateRightBorder() end
end

local function fillTarget(widgets)
  for _, w in ipairs(widgets) do
    w:move(0, 0)
    w:resize("100%", "100%")
  end
end

-- Mudlet re-wraps a MiniConsole's entire text buffer on every resizeWindow,
-- and Muxlet's divider drag calls organize()+reposition() on the whole split
-- for every mouse-move event, so dragging with consoles embedded crawls.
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
-- name so it can be restored when the content is removed. Tabs (MuxTab) have
-- no setName (they're renamed through their host); skip those.
local function namePane(target, name)
  if type(target.setName) ~= "function" or target.renamable == false then return end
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
  -- a dock section leaving gives its share of the dock to the others
  if MedUI.refreshLayout then MedUI.refreshLayout() end
end

-- Move widgets back into the AdjCont's Inside container (where children
-- created with the AdjCont as parent actually live. Adjustable.Container:add
-- redirects there, but changeContainer goes through add2 which does not).
local function restoreToAdjCont(home, widgets)
  if not home or not home.Inside then return end
  for _, w in ipairs(widgets) do
    w:changeContainer(home.Inside)
    -- home may be newer than the widget (the layout mode was switched while
    -- it was embedded), which would leave its background label on top
    if w.raiseAll then w:raiseAll() end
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
    name = "Map",
    description = "The Medievia ASCII map console",
    ready = function()
      return (MedUI.MedMap and MedUI.MedMap.AdjCont and MedUI.MedMap.Console) and true or false
    end,
    widgets = function() return {MedUI.MedMap.Console} end,
    home = function() return MedUI.MedMap.AdjCont end,
    -- The floating map refits its font on AdjustableContainerRepositionFinish;
    -- embedded, the pane's size changes arrive through Muxlet's resize hook.
    resize = function(_target)
      if MedUI.MedMap and MedUI.MedMap.fitMapFont then MedUI.MedMap.fitMapFont() end
    end,
  },

  chat = {
    contentId = "medui_chat",
    name = "Chat",
    description = "The Medievia tabbed chat window",
    ready = function()
      return (MedChat and MedChat.AdjCont and MedChat.EMCOConsole) and true or false
    end,
    widgets = function() return {MedChat.EMCOConsole} end,
    home = function() return MedChat.AdjCont end,
  },

  gauges = {
    contentId = "medui_gauges",
    name = "Gauges & Buffs",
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
    name = "MultiPlay",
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

-- Where a surface lives when it isn't in a pane. An external surface that is
-- also handed to the MedUI dock (MedUI.Layout.registerExternal, same key)
-- lives in its dock section while the docked layout is on, not in its own
-- package's (then hidden) container. Built-in defs have no key; their home()
-- already follows the layout mode.
local function homeOf(def)
  local docked = def.key and MedUI.Layout and MedUI.Layout.externalHome
    and MedUI.Layout.externalHome(def.key)
  return docked or def.home()
end

-- Fill in the default AdjCont-backed behavior for defs without custom hooks.
-- Shared by the built-ins below and by externally registered surfaces.
local function applyDefDefaults(def)
  def.layout = def.layout or function() fillTarget(def.widgets()) end
  def.afterDetach = def.afterDetach or function() detachAdjCont(homeOf(def)) end
  def.restore = def.restore or function()
    restoreToAdjCont(homeOf(def), def.widgets())
    updateRightBorder()
  end
end

for _, key in ipairs(contentKeys) do applyDefDefaults(contentDefs[key]) end

local function applyContent(key, target)
  local def = contentDefs[key]

  -- Same surface moved to a different pane: Muxlet only calls remove() when
  -- a target's content *changes*, so un-hide the old pane's placeholder.
  local old = MedUI.Mux.hosted[key]
  if old and old.id ~= target.id then
    if old.contentBg then old.contentBg:show() end
    unnamePane(old)
  end

  -- Build-on-demand surfaces (registered before their widgets exist, e.g. a
  -- ProfileWindow mirror created only when first embedded) construct their
  -- widgets here, just before the readiness check, so ready()/widgets() resolve.
  if def.ensure then def.ensure() end

  if not def.ready() then
    MedUI.Mux.pending[key] = target
    cecho(string.format(
      "\n<DeepSkyBlue>MedUI: '<yellow>%s<DeepSkyBlue>' will appear in pane '<yellow>%s<DeepSkyBlue>' once MedUI initializes.\n",
      def.name, tostring(target.name or target.id)))
    return
  end

  MedUI.Mux.pending[key] = nil
  -- Muxlet 2.x gives each applied content its own slot container and only
  -- points target.content at it for the duration of its apply() call. A
  -- deferred apply (completePending, after MedUI initializes) runs outside
  -- that window, so target.content is the pane's outer content area there;
  -- use the slot directly so every embed lands in the same place.
  local host = target._contentSlot or target.content
  for _, w in ipairs(def.widgets()) do
    w:changeContainer(host)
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
  -- Re-style the hosting pane with the current Muxlet theme: Mux.applyTheme's
  -- pane loop is unprotected, so a pane that missed a theme pass stays stale
  -- until something re-themes it. Tab proxies have no applyTheme; skip them.
  if type(target.applyTheme) == "function" then
    pcall(target.applyTheme, target)
  end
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

  -- Muxlet 2.x deletes the content slot, recursively, right after remove()
  -- returns, so the live widgets must be out of it before anything else here
  -- gets a chance to throw. If the normal restore fails, park them on the main
  -- window rather than let them be destroyed with the slot.
  if def.ready() then
    for _, w in ipairs(def.widgets()) do
      unthrottleReposition(w)
    end
    local ok, err = pcall(def.restore)
    if not ok then
      for _, w in ipairs(def.widgets()) do
        pcall(w.changeContainer, w, "main")
      end
      cecho(string.format("\n<red>MedUI: error returning '%s' from Muxlet: %s\n", def.name, tostring(err)))
    end
  end
  pcall(unnamePane, hosted)
end

-- ── Muxlet theme ──────────────────────────────────────────────────────────────
-- A "medui" Muxlet theme derived from the active MedUI class accent: Muxlet's
-- dark theme with the chrome (pane borders, titlebars, menus, tabs, drag
-- ghosts) recolored to match MedUI's containers. Registered alongside the
-- content types and re-synced when the MedUI theme changes; switch to it with
-- `medui mux theme` or Muxlet Settings > Design (Muxlet persists the choice).
--
-- Muxlet 2.x themes are sparse token tables layered over the dark fallback
-- (see Muxlet's library/themes/light.lua for the full key list); anything not
-- listed here keeps the dark default.

local function rgba(hex, alpha)
  hex = (hex or ""):gsub("#", "")
  local r = tonumber(hex:sub(1, 2), 16) or 139
  local g = tonumber(hex:sub(3, 4), 16) or 26
  local b = tonumber(hex:sub(5, 6), 16) or 26
  return string.format("rgba(%d, %d, %d, %s)", r, g, b, tostring(alpha))
end

local function buildMuxTheme(t)
  local textColor = "rgba(232, 228, 228, 0.95)"
  return {
    -- Pane frame. Pure black content like MedUI's consoles and containers, so
    -- embedded content blends into the pane instead of sitting on dark gray.
    ["pane.border.color"]             = rgba(t.accent, 0.60),
    ["content.bg"]                    = "rgba(0, 0, 0, 255)",

    -- Titlebar: the mid tone of the gradient MedUI.themedAdjLabelStyle puts
    -- on the AdjCont title bars. Kept a flat color because Muxlet's Design
    -- settings edit titlebar.bg as a color field.
    ["titlebar.bg"]                   = t.accentMid,
    ["titlebar.borderBottom.color"]   = t.accent,
    ["titlebar.text.color"]           = textColor,

    -- Split handles
    ["handle.hover.bg"]               = rgba(t.hoverBorder, 0.65),
    ["cornerHandle.hover.bg"]         = rgba(t.hoverBorder, 0.45),

    -- Context menu
    ["contextMenu.bg"]                = "rgba(18, 18, 28, 252)",
    ["contextMenu.border.color"]      = rgba(t.hoverBorder, 0.55),
    ["contextMenu.text.color"]        = "rgba(215, 215, 230, 0.95)",
    ["contextMenuItem.hover.bg"]      = rgba(t.accent, 0.35),

    -- Drag ghosts / insertion markers
    ["ghostSlot.bg"]                  = "rgba(20, 16, 18, 180)",
    ["ghostSlot.border.color"]        = rgba(t.accent, 0.50),
    ["ghostSlot.hover.bg"]            = "rgba(28, 20, 22, 200)",
    ["ghostSlot.hover.border.color"]  = rgba(t.hoverBorder, 0.65),
    ["ghostSlot.drop.bg"]             = rgba(t.accentDark, 0.85),
    ["ghostSlot.drop.border.color"]   = rgba(t.hoverBorder, 0.85),
    ["insertionGhost.bg"]             = rgba(t.accent, 0.25),
    ["insertionGhost.border.color"]   = rgba(t.hoverBorder, 0.75),

    -- Tabs
    ["tabDropTarget.bg"]              = rgba(t.accentDark, 0.90),
    ["tabDropTarget.borderBottom.color"] = rgba(t.hoverBorder, 0.55),
    ["tab.active.bg"]                 = rgba(t.accentDark, 1.0),
    ["tab.active.border.color"]       = rgba(t.hoverBorder, 0.75),
    ["tab.active.text.color"]         = "rgba(238, 232, 232, 1.0)",
    ["tab.hover.highlight"]           = rgba(t.hoverBorder, 0.65),
  }
end

-- Muxlet's persisted theme choice. Muxlet 1.x saved it as mux.theme; 2.x uses
-- muxtheme.active, whose get() returns its "dark" default when nothing was
-- ever saved, so Muxlet's own fallback to the old key never fires. Carry a
-- legacy "medui" choice over once so upgrading from 1.x keeps the MedUI look
-- (the setting's onChange applies the theme). Call only after "medui" is
-- registered.
local function savedMuxTheme()
  if not (Mux.settings and Mux.settings.get) then return nil end
  local data = Mux.settings._data
  local explicit = data and data.muxtheme and data.muxtheme.active
  if explicit == nil and data and data.mux and data.mux.theme == "medui" and Mux.settings.set then
    if Mux.settings.set("muxtheme", "active", "medui") then
      explicit = "medui"
      -- One-shot: drop the retired key so clearing the theme later doesn't
      -- re-migrate it.
      data.mux.theme = nil
      if Mux.settings.save then Mux.settings.save() end
    end
  end
  return explicit or Mux.settings.get("muxtheme", "active")
end

-- Register/refresh the "medui" theme. Re-applies it when it is already the
-- active Muxlet theme and the accent changed, or when Muxlet's persisted
-- theme choice is "medui" but it couldn't be applied at startup because
-- MedUI hadn't registered it yet.
function MedUI.Mux.syncTheme()
  if not (Mux and Mux.registerTheme and Mux.applyTheme and MedUI.getTheme) then
    return false
  end
  local t = MedUI.getTheme()
  local accentChanged = MedUI.Mux._themeAccent ~= t.accent
  Mux.registerTheme("medui", buildMuxTheme(t))
  MedUI.Mux._themeAccent = t.accent
  local saved = savedMuxTheme()
  if (Mux._activeThemeName == "medui" and accentChanged)
     or (Mux._activeThemeName ~= "medui" and saved == "medui") then
    Mux.applyTheme("medui")
  end
  return true
end

-- `medui mux theme`: switch Muxlet to the "medui" theme. Muxlet 2.5.1's own
-- `mux theme <name>` writes the retired mux.theme setting and fails, so set
-- muxtheme.active (what Settings > Design's theme picker writes) directly.
function MedUI.Mux.useTheme()
  if not (Mux and Mux.settings and Mux.settings.set and MedUI.Mux.syncTheme()) then
    cecho("\n<DeepSkyBlue>MedUI: Muxlet not detected.\n")
    return
  end
  local ok, err = Mux.settings.set("muxtheme", "active", "medui")
  if ok then
    cecho("\n<DeepSkyBlue>MedUI: Muxlet theme set to '<yellow>medui<DeepSkyBlue>'.\n")
  else
    cecho(string.format("\n<red>MedUI: couldn't set the Muxlet theme: %s\n", tostring(err)))
  end
end

-- Register a single content key with Muxlet. Caller must ensure Muxlet is
-- present (Mux.registerContent exists).
--
-- Every MedUI surface is a singleton: its live widgets can only be in one
-- place, so Muxlet blocks a second pane from taking it (with a dialog naming
-- where it is) rather than leaving two panes claiming it in the saved layout.
-- Muxlet tracks the holder on the def table itself (_activeTargetRef), so
-- carry it over when re-registering (script save, MedUI reinstall,
-- muxletReady), or the fresh def would forget which pane holds the surface.
local function registerOne(key)
  local def = contentDefs[key]
  local prev = Mux._content and Mux._content[def.contentId]
  local resize = def.resize
  Mux.registerContent(def.contentId, {
    name = def.name,
    description = def.description,
    group = def.group or "MedUI",
    singleton = true,
    apply = function(target) applyContent(key, target) end,
    remove = function(target) removeContent(key, target) end,
    resize = resize and function(target)
      if MedUI.Mux.hosted[key] == target then resize(target) end
    end or nil,
    _activeTargetRef = prev and prev._activeTargetRef or nil,
  })
end

local function isMedUIContentId(id)
  for _, key in ipairs(contentKeys) do
    if contentDefs[key].contentId == id then return true end
  end
  return false
end

-- Hand back any MedUI surface held by a tab (or its sub-tabs) that is about to
-- be closed. Mux._removeContent runs our remove() and then tidies Muxlet's own
-- bookkeeping (slot, singleton ref, placeholder) the same way a content change
-- does.
function MedUI.Mux.releaseTab(tab)
  for _, sub in ipairs(tab._tabs or {}) do MedUI.Mux.releaseTab(sub) end
  for _, sub in ipairs(tab._hiddenTabs or {}) do MedUI.Mux.releaseTab(sub) end
  if tab._activeContent and isMedUIContentId(tab._activeContent) and Mux._removeContent then
    Mux._removeContent(tab)
  end
end

-- Muxlet 2.5.1's MuxSurface:removeTab (closing a tab) hides the tab without
-- calling its content's remove(), which would strand MedUI's live widgets in
-- the dead tab until a profile reload. Wrap it to release MedUI content first.
-- Done once per loaded copy of Muxlet (a Muxlet reinstall defines a fresh
-- MuxSurface, which gets wrapped on the next register()). The wrapper calls
-- the global MedUI.Mux.releaseTab so a MedUI script reload is picked up.
local function patchTabClose()
  if not (MuxSurface and type(MuxSurface.removeTab) == "function") then return end
  if MuxSurface._meduiTabClosePatched then return end
  local original = MuxSurface.removeTab
  MuxSurface.removeTab = function(self, tabId, ...)
    local tab = self._findTab and self:_findTab(tabId)
    if tab and tab.closeable ~= false and MedUI and MedUI.Mux and MedUI.Mux.releaseTab then
      local ok, err = pcall(MedUI.Mux.releaseTab, tab)
      if not ok then
        cecho(string.format("\n<red>MedUI: error releasing content from closed Muxlet tab: %s\n", tostring(err)))
      end
    end
    return original(self, tabId, ...)
  end
  MuxSurface._meduiTabClosePatched = true
end

-- A MedUI uninstall/reinstall (e.g. every rebuild) pulls the widgets home via
-- restoreAll, but the pane keeps its content assignment and, being a
-- singleton, Muxlet's record of it as the holder (carried over by
-- registerOne). Left alone, that pane would sit empty while Muxlet refused to
-- place the surface anywhere else. Re-embed into the recorded holder instead:
-- immediately if MedUI's windows exist, else parked in pending for MedUIReady
-- (applyContent handles both). Script reloads keep MedUI.Mux.hosted, so they
-- are skipped.
local function reclaimHeldSurfaces()
  for _, key in ipairs(contentKeys) do
    local def = contentDefs[key]
    local muxDef = Mux._content and Mux._content[def.contentId]
    local holder = muxDef and muxDef._activeTargetRef
    if holder and holder._activeContent == def.contentId
       and not MedUI.Mux.hosted[key] and not MedUI.Mux.pending[key] then
      local ok, err = pcall(applyContent, key, holder)
      if not ok then
        cecho(string.format("\n<red>MedUI: couldn't re-embed '%s' in Muxlet: %s\n", def.name, tostring(err)))
      end
    end
  end
end

-- Register (or re-register, e.g. after a script save) all MedUI content
-- types with Muxlet. Safe to call when Muxlet is absent.
function MedUI.Mux.register()
  if not (Mux and Mux.registerContent) then return false end
  for _, key in ipairs(contentKeys) do registerOne(key) end
  reclaimHeldSurfaces()
  patchTabClose()
  MedUI.Mux.syncTheme()
  return true
end

-- Public API for other packages to contribute a surface that MedUI will
-- expose as a Muxlet pane content type. `spec` mirrors an internal contentDef:
--   key         unique MedUI key (string)            [required]
--   contentId   unique Muxlet content id (string)    [required]
--   name        menu label (string)                  [required]
--   ready()     -> bool, widgets built yet           [required]
--   widgets()   -> { Geyser widgets to embed }        [required]
--   home()      -> Adjustable.Container to return to  [required unless all of
--                                                       layout/afterDetach/restore given]
--   description menu tooltip (string)                [optional]
--   package     owning package name, for uninstall   [optional but recommended]
--   ensure()    build widgets on demand, called just  [optional; for surfaces
--               before the ready() check on apply       registered before their
--                                                        widgets exist]
--   layout/afterDetach/restore                       [optional custom hooks]
--   resize(target) called when the hosting pane       [optional]
--               changes size (Muxlet's resize hook)
--   group       Muxlet Content Library section        [optional; default "MedUI"]
-- Like the built-ins, external surfaces are registered as Muxlet singletons.
-- Idempotent: re-registering the same key replaces the spec. Safe to call
-- before Muxlet loads (picked up by the next register()) and before MedUI's
-- own windows exist (ready()/widgets() are deferred).
function MedUI.Mux.registerExternal(spec)
  assert(type(spec) == "table", "registerExternal: spec must be a table")
  local key = spec.key
  assert(type(key) == "string" and key ~= "", "registerExternal: spec.key (string) required")
  assert(type(spec.contentId) == "string" and spec.contentId ~= "", "registerExternal: spec.contentId (string) required")
  assert(type(spec.name) == "string" and spec.name ~= "", "registerExternal: spec.name (string) required")
  assert(type(spec.ready) == "function", "registerExternal: spec.ready (function) required")
  assert(type(spec.widgets) == "function", "registerExternal: spec.widgets (function) required")
  assert(type(spec.home) == "function"
         or (spec.layout and spec.afterDetach and spec.restore),
         "registerExternal: spec.home (function) required unless layout/afterDetach/restore are all provided")

  -- Never let an external registration shadow a built-in surface.
  if contentDefs[key] and not MedUI.Mux.external[key] then
    cecho(string.format(
      "\n<red>MedUI: '<yellow>%s<red>' is a built-in surface key; external registration ignored.\n", key))
    return false
  end

  local isNew = contentDefs[key] == nil
  contentDefs[key] = spec
  applyDefDefaults(spec)
  if isNew then table.insert(contentKeys, key) end
  MedUI.Mux.external[key] = spec.package or true

  -- Register with Muxlet now if present; otherwise MedUI.Mux.register() (fired
  -- on Muxlet install / sysLoadEvent) registers it from contentKeys.
  if Mux and Mux.registerContent then registerOne(key) end
  return true
end

-- Tear down an externally registered surface: pull it home if embedded, drop
-- it from the registries, and remove it from Muxlet's content menu. Muxlet has
-- no public unregister, so clear the catalog entry directly (harmless when
-- Muxlet is absent, the menu reads Mux._content live at open-time).
function MedUI.Mux.unregisterExternal(key)
  local def = contentDefs[key]
  if not def or not MedUI.Mux.external[key] then return false end

  -- Let Muxlet clear the pane properly (slot, singleton ref, placeholder) when
  -- it can, since the content id is about to vanish from its catalog; it calls
  -- our remove(), which brings the widgets home.
  local target = MedUI.Mux.hosted[key] or MedUI.Mux.pending[key]
  if target then
    if Mux and Mux._removeContent and target._activeContent == def.contentId then
      Mux._removeContent(target)
    else
      removeContent(key, target)
      if target.contentBg then target.contentBg:show() end
    end
  end
  MedUI.Mux.hosted[key] = nil
  MedUI.Mux.pending[key] = nil
  MedUI.Mux.external[key] = nil

  if Mux and Mux._content then Mux._content[def.contentId] = nil end

  contentDefs[key] = nil
  for i, k in ipairs(contentKeys) do
    if k == key then table.remove(contentKeys, i); break end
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
  -- Connection setup re-shows the floating home containers (e.g. MultiPlay's
  -- enableModule force-shows its AdjCont). Re-detach any whose content is
  -- already embedded so the empty frames don't linger on screen.
  for _, key in ipairs(contentKeys) do
    if MedUI.Mux.hosted[key] then
      local def = contentDefs[key]
      if def.ready() then def.afterDetach() end
    end
  end
end

-- `medui mux`: report integration state and where each surface lives.
function MedUI.Mux.status()
  if not (Mux and Mux.registerContent) then
    cecho("\n<DeepSkyBlue>MedUI: Muxlet not detected. Install Muxlet (https://github.com/tmtocloud/Muxlet) to embed MedUI windows in panes.\n")
    return
  end
  cecho("\n<DeepSkyBlue>MedUI: Muxlet integration active. Assign content from a pane's Content Library (titlebar icon or right-click menu, under 'MedUI'):\n")
  for _, key in ipairs(contentKeys) do
    local def = contentDefs[key]
    local t = MedUI.Mux.hosted[key]
    local where = t and ("embedded in pane '" .. tostring(t.name or t.id) .. "'") or "floating (not embedded)"
    cecho(string.format("<DeepSkyBlue>  <yellow>%-24s<DeepSkyBlue> %s\n", def.name, where))
  end
  local themeNote = (Mux._activeThemeName == "medui")
    and "active"
    or "available, switch with '<yellow>medui mux theme<DeepSkyBlue>' or Muxlet Settings > Design"
  cecho("<DeepSkyBlue>  Muxlet theme '<yellow>medui<DeepSkyBlue>' (MedUI accent colors): " .. themeNote .. "\n")
end

-- Re-register all content with Muxlet, then signal external packages that the
-- MedUI.Mux.registerExternal API is live so they can (re)contribute their
-- surfaces. Fired on every MedUI (re)load. A script reload rebuilds the
-- file-local contentDefs, dropping external entries, so external handlers must
-- re-register. They are idempotent, so a redundant fire is harmless.
local function announceReady()
  MedUI.Mux.register()
  raiseEvent("MedUIMuxReady")
end

registerNamedEventHandler("MedUI", "MedMuxLoad", "sysLoadEvent",
  function() announceReady() end)

-- Covers both installation orders: Muxlet installed after MedUI, and MedUI
-- (re)installed while Muxlet is already present. A MedUI reinstall rebuilds
-- contentDefs, so re-announce; a Muxlet install just needs (re)registration
-- (MedUI's external defs still live in contentDefs).
registerNamedEventHandler("MedUI", "MedMuxInstall", "sysInstallPackage",
  function(_, pkg)
    if pkg == "MedUI" then
      announceReady()
    elseif pkg == "Muxlet" then
      MedUI.Mux.register()
    end
  end)

registerNamedEventHandler("MedUI", "MedMuxUninstall", "sysUninstallPackage",
  function(_, pkg)
    if pkg == "Muxlet" then
      MedUI.Mux.restoreAll()
      return
    end
    -- An external package that contributed a surface was removed: tear down
    -- each surface it owns. Collect first, since unregisterExternal mutates
    -- MedUI.Mux.external while we iterate.
    local toRemove = {}
    for key, owner in pairs(MedUI.Mux.external) do
      if owner == pkg then toRemove[#toRemove + 1] = key end
    end
    for _, key in ipairs(toRemove) do MedUI.Mux.unregisterExternal(key) end
  end)

-- Muxlet 2.x raises muxletReady once its whole API is loaded (on every load,
-- including after its own self-update reinstall). Re-register then too, so
-- MedUI never depends on its scripts happening to run after Muxlet's.
registerNamedEventHandler("MedUI", "MedMuxletReady", "muxletReady",
  function() MedUI.Mux.register() end)

registerNamedEventHandler("MedUI", "MedMuxReady", "MedUIReady",
  function() MedUI.Mux.completePending() end)

announceReady()
