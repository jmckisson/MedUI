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
MedUI.Mux.external = MedUI.Mux.external or {} -- key -> owning package name (surfaces registered by other packages)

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
    name = "Map",
    description = "The Medievia ASCII map console",
    ready = function()
      return (MedUI.MedMap and MedUI.MedMap.AdjCont and MedUI.MedMap.Console) and true or false
    end,
    widgets = function() return {MedUI.MedMap.Console} end,
    home = function() return MedUI.MedMap.AdjCont end,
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

-- Fill in the default AdjCont-backed behavior for defs without custom hooks.
-- Shared by the built-ins below and by externally registered surfaces.
local function applyDefDefaults(def)
  def.layout = def.layout or function() fillTarget(def.widgets()) end
  def.afterDetach = def.afterDetach or function() detachAdjCont(def.home()) end
  def.restore = def.restore or function()
    restoreToAdjCont(def.home(), def.widgets())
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
  unnamePane(hosted)
  if not def.ready() then return end
  for _, w in ipairs(def.widgets()) do
    unthrottleReposition(w)
  end
  def.restore()
end

-- ── Muxlet theme ──────────────────────────────────────────────────────────────
-- A "medui" Muxlet theme derived from the active MedUI class accent: Muxlet's
-- dark theme with the chrome (pane borders, titlebars, focus ring, menus,
-- tabs, drag ghosts) recolored to match MedUI's containers. Registered
-- alongside the content types and re-synced when the MedUI theme changes;
-- switch to it with `mux theme medui` (Muxlet persists the choice).

local function rgba(hex, alpha)
  hex = (hex or ""):gsub("#", "")
  local r = tonumber(hex:sub(1, 2), 16) or 139
  local g = tonumber(hex:sub(3, 4), 16) or 26
  local b = tonumber(hex:sub(5, 6), 16) or 26
  return string.format("rgba(%d, %d, %d, %s)", r, g, b, tostring(alpha))
end

local function buildMuxTheme(t)
  return Mux._merge(Mux._themes["dark"], {
    paneOuterCss = string.format([[
        background-color: rgba(10, 10, 16, 248);
        border: 2px solid %s;
        border-radius: 3px;
    ]], rgba(t.accent, 0.60)),

    -- Pure black like MedUI's consoles and containers, so embedded content
    -- blends into the pane instead of sitting on dark gray.
    contentCss = [[
        background-color: rgba(0, 0, 0, 255);
        border: none;
    ]],

    -- Same gradient MedUI.themedAdjLabelStyle puts on the AdjCont title bars.
    titlebarCss = string.format([[
        background-color: qlineargradient(x1:0, y1:0, x2:0, y2:1,
            stop:0 %s, stop:1 %s);
        border-bottom: 1px solid %s;
        color: rgba(232, 228, 228, 0.95);
        font-size: 11px;
        font-weight: bold;
    ]], t.accentMid, t.accentDark, t.accent),
    titlebarTextColor = "rgba(232, 228, 228, 0.95)",

    focusedFrameCss = string.format([[
        background-color: rgba(10, 10, 16, 248);
        border: 2px solid %s;
        border-radius: 3px;
    ]], rgba(t.hoverBorder, 0.90)),

    revealStripHoverCss = string.format([[
        background-color: %s;
        border: none;
        border-bottom: 1px solid %s;
    ]], rgba(t.accent, 0.25), rgba(t.hoverBorder, 0.50)),

    handleHoverCss = string.format([[
        background-color: %s;
        border: none;
    ]], rgba(t.hoverBorder, 0.65)),
    cornerHandleHoverCss = string.format([[
        background-color: %s;
        border: none;
        border-radius: 2px;
    ]], rgba(t.hoverBorder, 0.45)),

    contextMenuCss = string.format([[
        background-color: rgba(18, 18, 28, 252);
        border: 1px solid %s;
        border-radius: 4px;
        color: rgba(215, 215, 230, 0.95);
        font-size: 11px;
    ]], rgba(t.hoverBorder, 0.55)),
    contextMenuItemHoverCss = string.format(
      "color:rgba(255,255,255,1.0);background-color:%s;border:none;font-size:11px;",
      rgba(t.accent, 0.35)),

    ghostSlotCss = string.format([[
        background-color: rgba(20, 16, 18, 180);
        border: 2px dashed %s;
        border-radius: 3px;
    ]], rgba(t.accent, 0.50)),
    ghostSlotHoverCss = string.format([[
        background-color: rgba(28, 20, 22, 200);
        border: 2px dashed %s;
        border-radius: 3px;
    ]], rgba(t.hoverBorder, 0.65)),
    ghostSlotDropHighlightCss = string.format([[
        background-color: %s;
        border: 2px solid %s;
        border-radius: 3px;
    ]], rgba(t.accentDark, 0.85), rgba(t.hoverBorder, 0.85)),
    insertionGhostCss = string.format([[
        background-color: %s;
        border: 2px solid %s;
        border-radius: 2px;
    ]], rgba(t.accent, 0.25), rgba(t.hoverBorder, 0.75)),

    hintOverlayCss = string.format([[
        background-color: rgba(15, 15, 24, 235);
        border: 1px solid %s;
        border-radius: 5px;
        color: rgba(210, 220, 235, 0.95);
        font-size: 11px;
        font-family: "Consolas", "Monaco", monospace;
        padding: 8px;
    ]], rgba(t.hoverBorder, 0.55)),
    hintKeyColor = rgba(t.hoverBorder, 1.0),

    tabDropTargetBarCss = string.format([[
        background-color: %s;
        border-bottom: 2px solid %s;
    ]], rgba(t.accentDark, 0.90), rgba(t.hoverBorder, 0.55)),
    tabActiveCss = string.format([[
        QLabel {
            background-color: %s;
            border: 1px solid rgba(255, 255, 255, 0.22);
            border-top: 2px solid %s;
            border-bottom: none;
            color: rgba(238, 232, 232, 1.0);
            font-size: 11px;
            font-weight: bold;
            padding: 0 4px;
        }
    ]], rgba(t.accentDark, 1.0), rgba(t.hoverBorder, 0.75)),
  })
end

-- Register/refresh the "medui" theme. Re-applies it when it is already the
-- active Muxlet theme and the accent changed, or when Muxlet's persisted
-- theme choice is "medui" but it couldn't be applied at startup because
-- MedUI hadn't registered it yet.
function MedUI.Mux.syncTheme()
  if not (Mux and Mux.registerTheme and Mux.applyTheme and Mux._merge
          and Mux._themes and Mux._themes["dark"] and MedUI.getTheme) then
    return false
  end
  local t = MedUI.getTheme()
  local accentChanged = MedUI.Mux._themeAccent ~= t.accent
  Mux.registerTheme("medui", buildMuxTheme(t))
  MedUI.Mux._themeAccent = t.accent
  local saved = Mux.settings and Mux.settings.get and Mux.settings.get("mux", "theme")
  if (Mux._activeThemeName == "medui" and accentChanged)
     or (Mux._activeThemeName ~= "medui" and saved == "medui") then
    Mux.applyTheme("medui")
  end
  return true
end

-- Register a single content key with Muxlet. Caller must ensure Muxlet is
-- present (Mux.registerContent exists).
local function registerOne(key)
  local def = contentDefs[key]
  Mux.registerContent(def.contentId, {
    name = def.name,
    description = def.description,
    apply = function(target) applyContent(key, target) end,
    remove = function(target) removeContent(key, target) end,
  })
end

-- Register (or re-register, e.g. after a script save) all MedUI content
-- types with Muxlet. Safe to call when Muxlet is absent.
function MedUI.Mux.register()
  if not (Mux and Mux.registerContent) then return false end
  for _, key in ipairs(contentKeys) do registerOne(key) end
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
-- Muxlet is absent — the menu reads Mux._content live at open-time).
function MedUI.Mux.unregisterExternal(key)
  local def = contentDefs[key]
  if not def or not MedUI.Mux.external[key] then return false end

  local target = MedUI.Mux.hosted[key]
  if target then
    removeContent(key, target)
    if target.contentBg then target.contentBg:show() end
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
  local themeNote = (Mux._activeThemeName == "medui")
    and "active"
    or "available — switch with '<yellow>mux theme medui<DeepSkyBlue>'"
  cecho("<DeepSkyBlue>  Muxlet theme '<yellow>medui<DeepSkyBlue>' (MedUI accent colors): " .. themeNote .. "\n")
end

-- Re-register all content with Muxlet, then signal external packages that the
-- MedUI.Mux.registerExternal API is live so they can (re)contribute their
-- surfaces. Fired on every MedUI (re)load — a script reload rebuilds the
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

registerNamedEventHandler("MedUI", "MedMuxReady", "MedUIReady",
  function() MedUI.Mux.completePending() end)

announceReady()
