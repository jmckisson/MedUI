--[[
  Changelog:
    2.2.0 - Dock rows: windows side by side in the dock; spellup; buff icons sorted by time left
    2.1.0 - Companion Bar, buff time left and click to recast, new buff icons, About/Packages panels
    2.0.1 - Options grouped into sections (two-column options dialog)
    2.0.0 - Add MultiPlay module, major rework
    1.9.1 - Fix windows resizing when map and chat are hidden
    1.9.0 - Detect MMCP for both original PR and development versions
    1.8.2 - Use gmcp Char.Info to trigger options loading
    1.8.1 - Don't reset main font size
    1.8.0 - Use GMCP variables for gauges, remove prompt parsing
    1.7.8 - Fix beginner prompt, add correct map for Medievia and Haven, fix map/chat window placement
    1.7.7 - Embed EMCO chat module instead of requiring as dependency
    1.7.6 - Size and place Map and Chat windows
    1.7.5 - Check for and install MDK requirement for MedChat
    1.7.4 - Fix login triggers
    1.7.3 - Remove updater code - using MPKG now
    1.7.2 - Add mapper additions to Muddler project properly
    1.7.1 - Add font to resources
    1.7.0 - Add Medievia Mapper additions for Mudlet generic_mapper
    1.6.6 - Fix missing Repeat alias pattern
    1.6.5 - Fix missing Repeat alias
    1.6.4 - Fix self-updater
    1.6.3 - Fix prompt regex for prompts containing blind, plague, poison, etc
            Use profile name for options persistence
    1.6.2 - Add option to toggle timestamps in the MedChat window
    1.6.1 - Fixed buffs not hiding when gauges are disabled
            Trim whitespace from MMCP messages to prevent misaligned timestamps
    1.6.0 - Added Changelog
            Add option to keep the inline map in 'medui' command
--]]

AnsiColors = {
    StyleReset = "\27[0m",
    StyleBold = "\27[1m",
    StyleReverse = "\27[7m",
    ForeBlack = "\27[30m",
    ForeRed = "\27[31m",
    ForeGreen = "\27[32m",
    ForeYellow = "\27[33m",
    ForeBlue = "\27[34m",
    ForeMagenta = "\27[35m",
    ForeCyan = "\27[36m",
    ForeWhite = "\27[37m",
    FBLDGRY = "\27[1;30m",
    FBLDRED = "\27[1;31m",
    FBLDGRN = "\27[1;32m",
    FBLDYEL = "\27[1;33m",
    FBLDBLU = "\27[1;34m",
    FBLDMAG = "\27[1;35m",
    FBLDCYN = "\27[1;36m",
    FBLDWHT = "\27[1;37m",
    BBLK = "\27[40m",
    BRED = "\27[41m",
    BGRN = "\27[42m",
    BYEL = "\27[43m",
    BBLU = "\27[44m",
    BMAG = "\27[45m",
    BCYN = "\27[46m",
    BWHT = "\27[47m"
}

AnsiMap = {
  ["<black>"]   = AnsiColors.ForeBlack,
  ["<red>"]     = AnsiColors.ForeRed,
  ["<green>"]   = AnsiColors.ForeGreen,
  ["ansi_010"]  = AnsiColors.ForeGreen,
  ["<yellow>"]  = AnsiColors.ForeYellow,
  ["<blue>"]    = AnsiColors.ForeBlue,
  ["ansi_012"]  = AnsiColors.ForeBlue,
  ["<magenta>"] = AnsiColors.ForeMagenta,
  ["<cyan>"]    = AnsiColors.ForeCyan,
  ["<white>"]   = AnsiColors.ForeWhite,
  ["blue"]    = AnsiColors.ForeBlue,
  ["yellow"]  = AnsiColors.ForeYellow,
  ["ansi_light_red"]     = AnsiColors.ForeRed,
}


MedUI = MedUI or {
  MedChat = {},
  MedMap = {},
  oldBorderBottom = getBorderBottom(),
  options = {
    enableGauges = true,
    keepInlineMap = false,
    enableTimestamps = true,
    mapFontSize = 9,
    mapAutoFit = true,
    chatFontSize = 8,
    enableMultiPlay = false,
    mpGaugeMode = false,
    theme = "warrior",
    customColor = "#8b1a1a",
    autoDetectTheme = false,
    uiHidden = false,
    companionBar = true,
  },
  --Stores the location reference of the PNG for each buff and debuff
  --Use with getMudletHomeDir() to get full path
  iconLocation = "/MedUI"
}

-- Set on every load: an upgrade installed without restarting Mudlet keeps
-- the old MedUI table, and with it the old version
MedUI.version = "__VERSION__"

-- GMCP Char.Afflictions name -> MedUI.buffIconTable key, with the names as
-- the game's spell table spells them (affShortName() ignores case). Set on
-- every load for the same reason as the version: an old copy kept from
-- before an upgrade would miss the new names. The lowercase lookup built
-- from it is dropped so it is rebuilt from this one.
MedUI.affTable = {
  ["Armor"]                 = "armor",
  ["Bless"]                 = "bless",
  ["Blindness"]             = "blind",
  ["Breathe Water"]         = "breathwater",
  ["Curse"]                 = "curse",
  ["Detect Evil"]           = "detectevil",
  ["Detect Good"]           = "detectgood",
  ["Detect Invisibility"]   = "detectinv",
  ["Detect Magic"]          = "detectmagic",
  ["Fire Protection"]       = "protfire",
  ["Fireshield"]            = "fireshield",
  ["Ice Protection"]        = "protice",
  ["Iceshield"]             = "iceshield",
  ["Infravision"]           = "infravision",
  ["Invisibility"]          = "invisibility",
  ["Levitate"]              = "levitate",
  ["Lightning Protection"]  = "protlightning",
  ["Manashield"]            = "manashield",
  ["Phantasmal Images"]     = "phanimages",
  ["Plague"]                = "plague",
  ["Poison"]                = "poison",
  ["Protection From Evil"]  = "protfromevil",
  ["Protection From Good"]  = "protfromgood",
  ["Quickness"]             = "quickness",
  ["Sanctuary"]             = "sanc",
  ["Sense Life"]            = "senselife",
  ["Shield"]                = "shield",
  ["Stone Skin"]            = "stoneskin",
  ["Strength"]              = "strength",
}
MedUI._affTableLower = nil

-- Qt draws a label's tooltip with the label's own stylesheet, so a buff
-- icon's tooltip had the icon behind its text and an options row's was
-- almost see-through. withTooltipCSS keeps a label's css on the label
-- (QLabel {...}) and gives its tooltip a solid style of its own; it
-- overrides each property the label css could hand down.
MedUI.tooltipCSS = [[
QToolTip {
  border-image: none;
  background-color: #23232a;
  color: #f0f0f0;
  border: 1px solid #8a8a96;
  border-radius: 0px;
  padding: 4px;
}]]

function MedUI.withTooltipCSS(css)
  css = css or ""
  if css:find("QToolTip", 1, true) then return css end
  return "QLabel {" .. css .. "}\n" .. MedUI.tooltipCSS
end

-- Theme presets keyed by class. Each theme is a single accent hex; the rest of
-- the palette (gradients, borders, hover states) is derived from it.
MedUI.themes = {
  warrior = {label = "Warrior", accent = "#8b1a1a"},
  cleric  = {label = "Cleric",  accent = "#1f8b1a"},
  mage    = {label = "Mage",    accent = "#1a4b8b"},
  thief   = {label = "Thief",   accent = "#c47118"},
  custom  = {label = "Custom",  accent = nil}, -- accent comes from options.customColor
}

MedUI.themeOrder = {"warrior", "cleric", "mage", "thief", "custom"}

local function hexToRGB(hex)
  hex = (hex or ""):gsub("#", "")
  if #hex ~= 6 then return 139, 26, 26 end -- fallback to warrior red
  local r = tonumber(hex:sub(1, 2), 16) or 0
  local g = tonumber(hex:sub(3, 4), 16) or 0
  local b = tonumber(hex:sub(5, 6), 16) or 0
  return r, g, b
end

local function rgbToHex(r, g, b)
  return string.format("#%02x%02x%02x",
    math.max(0, math.min(255, math.floor(r))),
    math.max(0, math.min(255, math.floor(g))),
    math.max(0, math.min(255, math.floor(b))))
end

local function darken(hex, factor)
  local r, g, b = hexToRGB(hex)
  return rgbToHex(r * factor, g * factor, b * factor)
end

local function lighten(hex, factor)
  local r, g, b = hexToRGB(hex)
  return rgbToHex(r + (255 - r) * factor,
                  g + (255 - g) * factor,
                  b + (255 - b) * factor)
end

function MedUI.isValidHex(hex)
  if type(hex) ~= "string" then return false end
  return hex:match("^#?%x%x%x%x%x%x$") ~= nil
end

function MedUI.normalizeHex(hex)
  if not MedUI.isValidHex(hex) then return nil end
  if hex:sub(1, 1) ~= "#" then hex = "#" .. hex end
  return string.lower(hex)
end

-- Returns the resolved palette for the currently selected theme.
function MedUI.getTheme()
  local key = MedUI.options.theme or "warrior"
  local preset = MedUI.themes[key] or MedUI.themes.warrior
  local accent = preset.accent
  if key == "custom" then
    accent = MedUI.normalizeHex(MedUI.options.customColor) or "#8b1a1a"
  end
  return {
    key = key,
    label = preset.label,
    accent = accent,
    accentMid = darken(accent, 0.75),
    accentDark = darken(accent, 0.4),
    hoverBorder = lighten(accent, 0.45),
    hoverMid = lighten(accent, 0.1),
    hoverDark = darken(accent, 0.55),
  }
end

-- Stylesheet for an Adjustable.Container's title bar, derived from the current
-- theme. Matches the trailing `qproperty-alignment` that the AdjContainer
-- constructor appends so re-applying preserves header alignment.
function MedUI.themedAdjLabelStyle()
  -- The dock is on screen, empty, from script load until the profile has
  -- loaded. Black until then: the theme isn't known yet, and the bare dock
  -- would be one big block of the default color. reconfigure() applies the
  -- theme right after the options are loaded.
  if not MedUI._optionsLoaded then
    return [[
    background-color: black;
    border: 1px solid black;
    padding: 1px; qproperty-alignment: 'AlignLeft | AlignTop';]]
  end
  local t = MedUI.getTheme()
  return string.format([[
    background-color: qlineargradient(x1:0, y1:0, x2:0, y2:1,
      stop:0 %s, stop:1 %s);
    border: 1px solid %s;
    padding: 1px; qproperty-alignment: 'AlignLeft | AlignTop';]],
    t.accentMid, t.accentDark, t.accent)
end

function MedUI.applyThemeToAdjContainer(adjCont)
  if not adjCont or not adjCont.adjLabel then return end
  adjCont.adjLabelstyle = MedUI.themedAdjLabelStyle()
  adjCont.adjLabel:setStyleSheet(adjCont.adjLabelstyle)
end

-- Custom lockStyle that decouples the title-area inset from the side/bottom
-- inset so the inner console can sit closer to the frame without clipping the
-- title text. Reads sidePad/topPad off the container each call, so live tweaks
-- via MedUI.tunePadding take effect on the next re-lock without re-registering.
MedUI.defaultSidePad = 3
MedUI.defaultTopPad = 20

function MedUI.applyMedUILockStyle(adjCont)
  if not adjCont then return end
  adjCont:newLockStyle("medui", function(s)
    s:setTitle()
    local side = s.sidePad or MedUI.defaultSidePad
    local top  = s.topPad  or MedUI.defaultTopPad
    s.Inside:resize("-"..side, "-"..side)
    s.Inside:move(side, top)
    s.adjLabel:setStyleSheet(s.adjLabelstyle)
  end)
  adjCont.sidePad = adjCont.sidePad or MedUI.defaultSidePad
  adjCont.topPad  = adjCont.topPad  or MedUI.defaultTopPad

  -- Geyser's default unlockContainer hardcodes the inner geometry back to
  -- (padding, padding*2), ignoring our asymmetric values. Chain through it
  -- (so menus close, buttons reveal, locked flag flips) then re-apply medui
  -- geometry so the inset stays consistent while dragging/resizing.
  if not adjCont._meduiUnlockPatched then
    adjCont._meduiUnlockPatched = true
    local origUnlock = Adjustable.Container.unlockContainer
    function adjCont:unlockContainer()
      origUnlock(self)
      local side = self.sidePad or MedUI.defaultSidePad
      local top  = self.topPad  or MedUI.defaultTopPad
      self.Inside:resize("-"..side, "-"..side)
      self.Inside:move(side, top)
    end
  end

  adjCont:lockContainer("medui")
end

function MedUI.tunePadding(adjCont, top, side)
  if not adjCont then return end
  adjCont.topPad, adjCont.sidePad = top, side
  adjCont:lockContainer("medui")
end

-- Live-tune all MedUI AdjContainers at once. Pass nil to leave a dimension
-- at its current per-container value. Echoes the resolved values so you can
-- see what got applied when iterating from the command line.
function MedUI.tunePaddingAll(top, side)
  MedUI.defaultTopPad  = top  or MedUI.defaultTopPad
  MedUI.defaultSidePad = side or MedUI.defaultSidePad
  local targets = {
    {name = "MedMap",    adj = MedUI.MedMap and MedUI.MedMap.AdjCont},
    {name = "MedChat",   adj = MedChat and MedChat.AdjCont},
    {name = "MultiPlay", adj = MPWindow and MPWindow.window},
  }
  for _, t in ipairs(targets) do
    if t.adj then
      if top  then t.adj.topPad  = top  end
      if side then t.adj.sidePad = side end
      -- Dock sections must stay unlocked (a locked container can't be
      -- dragged); their patched unlockContainer re-applies the pads.
      if MedUI.Layout and MedUI.Layout.isSection(t.adj) then
        t.adj:unlockContainer()
      else
        t.adj:lockContainer("medui")
      end
    end
  end
  cecho(string.format("\n<cyan>MedUI padding: top=%s side=%s\n",
    tostring(MedUI.defaultTopPad), tostring(MedUI.defaultSidePad)))
end

-- Tracks the resolved accent that was last pushed to the containers so a
-- redundant click (cycling back to the same theme, reconfigure with no theme
-- change, etc.) is a no-op instead of re-stringing CSS and re-calling Qt.
MedUI._lastAppliedAccent = nil

-- True when the named MedUI surface (map/chat/gauges/multiplay) is currently
-- embedded in a Muxlet pane by the MuxletBridge script. Border and show/hide
-- management for the floating layout must be skipped while embedded.
function MedUI.muxHosted(key)
  return MedUI.Mux ~= nil and MedUI.Mux.hosted ~= nil and MedUI.Mux.hosted[key] ~= nil
end

-- Right-border and dock upkeep live in Layout.lua (loaded after this script);
-- these wrappers keep call sites safe if an event arrives before it loads.
function MedUI.updateRightBorder()
  if MedUI.Layout and MedUI.Layout.updateRightBorder then
    MedUI.Layout.updateRightBorder()
  end
end

function MedUI.refreshLayout()
  if MedUI.Layout and MedUI.Layout.refresh then
    MedUI.Layout.refresh()
  end
  if MedUI.Gauges and MedUI.Gauges.refresh then
    MedUI.Gauges.refresh()
  end
end

-- Hides or restores every MedUI surface (map, chat, gauges, buffs, MultiPlay
-- window) plus the bottom/right Mudlet borders. Honors the per-feature option
-- flags when restoring so we don't re-show a panel the user has explicitly
-- disabled (e.g. gauges off, MultiPlay off).
--
-- NOTE: the MultiPlay window is the only piece whose backing module keeps
-- running while the window is hidden. enableModule()/disableModule() are not
-- called here, so MultiPlay aliases/triggers stay enabled and the gmcp.Char.Vitals
-- handler continues to broadcast MPInfoResponse to other profiles.
function MedUI.applyUIVisibility()
  local hidden = MedUI.options.uiHidden

  -- Use the auto=true variants of hide/show on AdjustableContainers so we
  -- don't clobber the user's hidden flag (set when they X-close a panel).
  -- show(true) will only display when both hidden and auto_hidden are clear,
  -- so an X-closed panel stays closed across `medui hide`/`medui show`.
  if MedUI.MedMap and MedUI.MedMap.AdjCont then
    if hidden then MedUI.MedMap.AdjCont:hide(true) else MedUI.MedMap.AdjCont:show(true) end
  end

  if MedChat and MedChat.AdjCont then
    if hidden then MedChat.AdjCont:hide(true) else MedChat.AdjCont:show(true) end
  end

  -- Gauges & buffs (Gauges.lua works out shown/hidden and the bottom border)
  if MedUI.Gauges and MedUI.Gauges.refresh then
    MedUI.Gauges.refresh()
    if hidden then
      MedUI.clearAffects()
    elseif MedUI.options.enableGauges then
      MedUI.updateAffects()
    end
  end

  if MPWindow and MPWindow.window then
    if hidden then
      MPWindow.window:hide(true)
    elseif MedUI.options.enableMultiPlay then
      MPWindow.window:show(true)
    end
  end

  if hidden then
    setBorderRight(0)
    setBorderBottom(0)
  else
    MedUI.updateRightBorder()
  end

  -- In dock mode this shows/hides the dock and its sections to match.
  MedUI.refreshLayout()

  if MedUI.CompanionBar and MedUI.CompanionBar.refresh then MedUI.CompanionBar.refresh() end

  -- Extensions menu "Hide UI" tick (Mudlet 5.1+)
  if MedUI.Commands and MedUI.Commands.sync then MedUI.Commands.sync() end
end

function MedUI.hideUI()
  if MedUI.options.uiHidden then
    cecho("\n<DeepSkyBlue>MedUI: UI already hidden. Type '<yellow>medui show<DeepSkyBlue>' to restore.\n")
    return
  end
  MedUI.options.uiHidden = true
  MedUI.applyUIVisibility()
  MedUI.saveOptions(true)
  cecho("\n<DeepSkyBlue>MedUI: UI hidden. Type '<yellow>medui show<DeepSkyBlue>' to restore.\n")
end

function MedUI.showUI()
  if not MedUI.options.uiHidden then
    cecho("\n<DeepSkyBlue>MedUI: UI is already visible.\n")
    return
  end
  MedUI.options.uiHidden = false
  MedUI.applyUIVisibility()
  MedUI.saveOptions(true)
  cecho("\n<DeepSkyBlue>MedUI: UI restored.\n")
end

-- Overrides the X-button on an AdjustableContainer to persist the hidden
-- state immediately. AdjCont's built-in autoSave only fires on sysExitEvent,
-- so closing a panel and then resetProfile-ing would reload the old visible
-- state. Call save() right after hiding so the new state hits disk.
function MedUI.persistOnClose(adjCont)
  if not adjCont or not adjCont.exitLabel then return end
  adjCont.exitLabel:setClickCallback(function()
    adjCont:hide()
    adjCont:adjustBorder()
    adjCont:save()
  end)
end

-- Force-restore an AdjustableContainer even after its X button has set the
-- persistent hidden flags. Plain :show() is not enough in that state because
-- Geyser.Container:show gates show_impl on hidden/auto_hidden already being
-- false. Also persists the cleared state so a resetProfile right after won't
-- reload the old hidden state.
function MedUI.forceShowAdjContainer(cont)
  if not cont then return end
  cont.hidden = false
  cont.auto_hidden = false
  cont:show()
  if cont.save then cont:save() end
end

-- Force-restore the Map / Chat / MultiPlay AdjustableContainers. Used after
-- the user has X-closed one (which persists across sessions via AdjCont
-- autoSave) and wants it back. Gauges are not touched; toggle those via
-- `medui gauges`.
function MedUI.showAll()
  -- Skip surfaces currently embedded in a Muxlet pane. Their AdjConts are
  -- intentionally empty and hidden; re-showing them would display bare frames.
  if not MedUI.muxHosted("map") then
    MedUI.forceShowAdjContainer(MedUI.MedMap and MedUI.MedMap.AdjCont)
  end
  if not MedUI.muxHosted("chat") then
    MedUI.forceShowAdjContainer(MedChat and MedChat.AdjCont)
  end
  if MedUI.options.enableMultiPlay and not MedUI.muxHosted("multiplay") then
    MedUI.forceShowAdjContainer(MPWindow and MPWindow.window)
  end
  -- other packages' windows in the dock (e.g. MMCP Chat)
  if MedUI.Layout and MedUI.Layout.forceShowExternals then
    MedUI.Layout.forceShowExternals()
  end

  -- If the global UI was hidden (via `medui hide`), clear that too so the
  -- gauges/buffs and borders come back. applyUIVisibility handles the borders
  -- and re-shows the secondary widgets without disturbing the AdjConts we
  -- just force-restored (their auto_hidden flag is now false).
  if MedUI.options.uiHidden then
    MedUI.options.uiHidden = false
    MedUI.applyUIVisibility()
    MedUI.saveOptions(true)
  else
    -- Re-lay the dock (dock mode) and re-establish the right border now that
    -- map/chat are visible again.
    MedUI.refreshLayout()
    MedUI.updateRightBorder()
  end

  cecho("\n<DeepSkyBlue>MedUI: all panels restored.\n")
end

function MedUI.applyThemeToAllAdjContainers(force)
  local accent = MedUI.getTheme().accent
  if not force and accent == MedUI._lastAppliedAccent then return end
  MedUI._lastAppliedAccent = accent
  if MedUI.MedMap and MedUI.MedMap.AdjCont then MedUI.applyThemeToAdjContainer(MedUI.MedMap.AdjCont) end
  if MedChat and MedChat.AdjCont then MedUI.applyThemeToAdjContainer(MedChat.AdjCont) end
  if MPWindow and MPWindow.window then MedUI.applyThemeToAdjContainer(MPWindow.window) end
  -- Also the dock and the containers of the inactive layout, so a mode switch
  -- doesn't bring back a stale accent.
  if MedUI.Layout and MedUI.Layout.allContainers then
    for _, cont in ipairs(MedUI.Layout.allContainers()) do
      MedUI.applyThemeToAdjContainer(cont)
    end
  end
  if MedUI.Gauges and MedUI.Gauges.allContainers then
    for _, cont in ipairs(MedUI.Gauges.allContainers()) do
      MedUI.applyThemeToAdjContainer(cont)
    end
  end
  if MedUI.Mux and MedUI.Mux.syncTheme then MedUI.Mux.syncTheme() end
  if MedUI.CompanionBar and MedUI.CompanionBar.restyle then MedUI.CompanionBar.restyle() end
  if MedChat and MedChat.restyleTabs then MedChat.restyleTabs() end
end

--- Says which layout is on, so a toggle never leaves people guessing.
-- already: the command asked for the layout that was on anyway
function MedUI.dockStateMessage(already)
  if not (MedUI.Layout and MedUI.Layout.supported()) then
    cecho("\n<DeepSkyBlue>MedUI: you are on the <green>classic layout<DeepSkyBlue> (the docked layout needs Mudlet 5.0 or later).\n")
  elseif MedUI.options.useDock then
    cecho(string.format("\n<DeepSkyBlue>MedUI: docked layout %s<green>ON<DeepSkyBlue> - the map, chat and MultiPlay windows share the dock on the right. '<yellow>medui dock off<DeepSkyBlue>' switches to the classic layout.\n",
      already and "is already " or ""))
  else
    cecho(string.format("\n<DeepSkyBlue>MedUI: docked layout %s<red>OFF<DeepSkyBlue> - classic layout, each window floats on its own. '<yellow>medui dock<DeepSkyBlue>' turns the dock back on.\n",
      already and "is already " or ""))
  end
end

--- `medui dock` (on = true) and `medui dock off`: turns the docked layout on
-- or off and says so. With it on already, `medui dock` puts every window
-- (and the gauges) back in it, which is what people reach for it to do.
function MedUI.dockCommand(on)
  if not (MedUI.Layout and MedUI.Layout.supported()) then
    MedUI.dockStateMessage()
    return
  end
  if (MedUI.options.useDock and true or false) == on then
    if on then MedUI.Layout.redockAll() end
    MedUI.dockStateMessage(true)
    return
  end
  MedUI.options.useDock = on
  MedUI.reconfigure()
  MedUI.saveOptions(true)
  if MedUI.OptionsDialog and MedUI.OptionsDialog.refreshRow then MedUI.OptionsDialog.refreshRow("useDock") end
  MedUI.dockStateMessage()
end

-- Canonical options definition. Read by both MedUI.config() (text mode)
-- and MedUI.OptionsDialog (GUI). Keep this as the single source of truth.
--
-- Listed section by section, in MedUI.optionSections order: the text list
-- numbers them in this order (`medui <n>`) and prints a heading per section.
-- `cmd` is the word for `medui <cmd>` (matched case-insensitively), so
-- the named commands follow an option wherever it sits in the list.
MedUI.optionSections = {
  {key = "gauges",    label = "Gauges"},
  {key = "map",       label = "Map"},
  {key = "chat",      label = "Chat"},
  {key = "multiplay", label = "MultiPlay"},
  {key = "layout",    label = "Layout & Theme"},
}

MedUI.optionsList = {
  -- Gauges
  {key = "enableGauges",     label = "Enable Gauges",          type = "toggle", section = "gauges", cmd = "gauges",
    tooltip = "Show the health, mana, movement and breath gauges, with your active buffs and debuffs as icons.",
    helpKey = "<white>'<yellow>medui %d<white>' or '<yellow>medui gauges<white>' to toggle"},
  -- Applied by MedUI.Gauges.syncPlacement() at the end of Layout.sync()
  {key = "gaugesInDock",     label = "Gauges in Dock",         type = "toggle", section = "gauges", cmd = "gaugedock",
    tooltip = "Put the gauges in the dock instead of along the bottom of the screen. Needs Docked Layout to be on.",
    onChange = function()
      local dockOn = MedUI.Layout and MedUI.Layout.supported() and MedUI.options.useDock
      if MedUI.options.gaugesInDock and not dockOn then
        cecho("\n<DeepSkyBlue>MedUI: the gauges go in the dock once the docked layout is on (<yellow>medui dock<DeepSkyBlue>); until then they stay at the bottom.\n")
      elseif MedUI.options.gaugesInDock then
        cecho("\n<DeepSkyBlue>MedUI: the gauges are now <green>in the dock<DeepSkyBlue>. '<yellow>medui gaugedock<DeepSkyBlue>' moves them back to the bottom.\n")
      elseif dockOn then
        cecho("\n<DeepSkyBlue>MedUI: the gauges are now <green>at the bottom<DeepSkyBlue> of the screen. '<yellow>medui gaugedock<DeepSkyBlue>' puts them in the dock.\n")
      else
        cecho("\n<DeepSkyBlue>MedUI: the gauges stay <green>at the bottom<DeepSkyBlue> of the screen.\n")
      end
    end,
    helpKey = "<white>'<yellow>medui %d<white>' or '<yellow>medui gaugedock<white>' to toggle"},

  -- Map
  {key = "keepInlineMap",    label = "Keep Inline Map",        type = "toggle", section = "map", cmd = "inlinemap",
    tooltip = "Also leave the map in the main window. Off: the map only appears in the Map window.",
    helpKey = "<white>'<yellow>medui %d<white>' or '<yellow>medui inlinemap<white>' to toggle"},
  {key = "mapFontSize",      label = "Map Font Size",          type = "value", min = 6, max = 24, section = "map", cmd = "mapFontSize",
    tooltip = "The Map window's font size (6-24). Only used while Auto-Fit Map Font is off.",
    -- Only applied directly when auto-fit is off; with auto-fit on the size is
    -- recomputed from the map dimensions on every map draw.
    onChange = function() if MedUI.MedMap and MedUI.MedMap.Console and not MedUI.options.mapAutoFit then MedUI.MedMap.Console:setFontSize(tonumber(MedUI.options.mapFontSize) or 9) end end,
    helpKey = "<white>'<yellow>medui %d <size><white>' or '<yellow>medui mapFontSize <size><white>' to adjust"},
  {key = "mapAutoFit",       label = "Auto-Fit Map Font",      type = "toggle", section = "map", cmd = "mapautofit",
    tooltip = "Use the largest font that fits the whole map in its window, worked out each time the map is drawn. Off: use Map Font Size.",
    onChange = function()
      if not (MedUI.MedMap and MedUI.MedMap.Console) then return end
      if MedUI.options.mapAutoFit then
        MedUI.MedMap.fitMapFont()
      else
        MedUI.MedMap.Console:setFontSize(tonumber(MedUI.options.mapFontSize) or 9)
      end
    end,
    helpKey = "<white>'<yellow>medui %d<white>' or '<yellow>medui mapautofit<white>' to toggle"},

  -- Chat
  {key = "enableTimestamps", label = "Enable Chat Timestamps", type = "toggle", section = "chat", cmd = "timestamp",
    tooltip = "Show the time at the start of each line in the Chat window.",
    helpKey = "<white>'<yellow>medui %d<white>' or '<yellow>medui timestamp<white>' to toggle"},
  {key = "chatFontSize",     label = "Chat Font Size",         type = "value", min = 6, max = 24, section = "chat", cmd = "chatFontSize",
    tooltip = "The Chat window's font size (6-24).",
    onChange = function() if MedChat and MedChat.EMCOConsole then MedChat.EMCOConsole:setFontSize(tonumber(MedUI.options.chatFontSize) or 8) end end,
    helpKey = "<white>'<yellow>medui %d <size><white>' or '<yellow>medui chatFontSize <size><white>' to adjust"},

  -- MultiPlay
  {key = "enableMultiPlay",  label = "Enable MultiPlay Module",type = "toggle", section = "multiplay", cmd = "mp",
    tooltip = "Share stats and commands with your characters in other profiles open in this Mudlet, and show them in the MultiPlay Stats window.",
    helpKey = "<white>'<yellow>medui %d<white>' or '<yellow>medui mp<white>' to toggle"},
  {key = "mpGaugeMode",      label = "MultiPlay Gauge Mode",   type = "toggle", section = "multiplay", cmd = "mpgauges",
    tooltip = "Show health and mana as gauges in the MultiPlay Stats window. Off: plain text.",
    onChange = function() if MPWindow then MPWindow.setDisplayMode(MedUI.options.mpGaugeMode) end end,
    helpKey = "<white>'<yellow>medui %d<white>' or '<yellow>medui mpgauges<white>' to toggle"},
  {key = "mpSortByPercent",  label = "Sort HP/Mana by %",      type = "toggle", section = "multiplay", cmd = "sortPct",
    tooltip = "When the MultiPlay Stats window is sorted by HP or Mana, sort by percent of maximum. Off: by the raw number.",
    onChange = function() if MPWindow and MPWindow.Update then MPWindow.Update() end end,
    helpKey = "<white>'<yellow>medui %d<white>' or '<yellow>medui sortpct<white>' to toggle (off = sort by raw value)"},
  -- offline: the character's profile disconnected, closed or turned MultiPlay
  -- off (MultiPlay.markOffline)
  {key = "mpHideOffline",    label = "Hide Offline Players",   type = "toggle", section = "multiplay", cmd = "hideOffline",
    tooltip = "Leave characters whose profile has disconnected, closed or turned MultiPlay off out of the MultiPlay Stats window. Off: they stay, grayed out.",
    onChange = function() if MPWindow and MPWindow.Update then MPWindow.Update() end end,
    helpKey = "<white>'<yellow>medui %d<white>' or '<yellow>medui hideoffline<white>' to toggle"},
  -- the text view's font size; gauge mode scales by it too (MPWindow.lua)
  {key = "mpFontSize",       label = "MultiPlay Font Size",    type = "value", min = 6, max = 24, section = "multiplay", cmd = "mpFontSize",
    tooltip = "The MultiPlay Stats window's font size (6-24). Gauge mode scales with it.",
    onChange = function() if MPWindow and MPWindow.applyFontSize then MPWindow.applyFontSize() end end,
    helpKey = "<white>'<yellow>medui %d <size><white>' or '<yellow>medui mpFontSize <size><white>' to adjust"},

  -- Layout & Theme
  -- Applied by MedUI.Layout.sync() at the end of reconfigure(), which both
  -- MedUI.config() and the options dialog run after onChange. No `cmd`:
  -- `medui dock` / `medui dock off` have their own aliases (dockCommand).
  {key = "useDock",          label = "Docked Layout (5.0+)",   type = "toggle", section = "layout",
    tooltip = "Stack the Map, Chat and MultiPlay windows in one dock on the right that you can resize and rearrange. Off: each window floats on its own. Needs Mudlet 5.0 or later.",
    onChange = function()
      if MedUI.options.useDock and not (MedUI.Layout and MedUI.Layout.supported()) then
        MedUI.options.useDock = false
        cecho("\n<red>MedUI: the docked layout needs Mudlet 5.0 or later.\n")
        return
      end
      MedUI.dockStateMessage()
    end,
    helpKey = "<white>'<yellow>medui %d<white>' to toggle, or '<yellow>medui dock<white>' / '<yellow>medui dock off<white>'"},
  {key = "autoDetectTheme",  label = "Auto-Detect Theme",      type = "toggle", section = "layout", cmd = "autotheme",
    tooltip = "Set the Color Theme from your character's class (warrior, cleric, mage or thief) when you log in.",
    onChange = function() if MedUI.options.autoDetectTheme then MedUI.applyClassTheme() end end,
    helpKey = "<white>'<yellow>medui %d<white>' or '<yellow>medui autotheme<white>' to toggle"},
  -- Applied by MedUI.CompanionBar.refresh() at the end of reconfigure()
  {key = "companionBar",     label = "Companion Bar",          type = "toggle", section = "layout", cmd = "companions",
    tooltip = "A small bar at the top of the screen with an icon for each installed companion package (MedDummyMeter, MedTrade, MedFaeOrbs): click one to open or close its window. Drag it left or right; the arrow collapses it.",
    helpKey = "<white>'<yellow>medui %d<white>' or '<yellow>medui companions<white>' to toggle, '<yellow>medui companions reset<white>' to center it"},
}

--- The optionsList index for `medui <word>`: a number, or an option's `cmd`
-- (any case). nil when it is neither.
function MedUI.optionIndex(word)
  if not word then return nil end
  local n = tonumber(word)
  if n then return MedUI.optionsList[n] and n or nil end
  word = word:lower()
  for i, opt in ipairs(MedUI.optionsList) do
    if opt.cmd and opt.cmd:lower() == word then return i end
  end
  return nil
end

MedUI.buffIconTable = {
    sanc =         {name="Sanctuary", icon="/icons/sanc.png",            active=false, labelName="spell_label_sanc",         buffType="buff",   order=1},
    fireshield =   {name="Fireshield", icon="/icons/fireshield.png",      active=false, labelName="spell_label_fireshield",   buffType="buff",   order=2},
    iceshield =    {name="Iceshield", icon="/icons/iceshield.png",       active=false, labelName="spell_label_iceshield",    buffType="buff",   order=3},
    protfire =     {name="Fire Protection", icon="/icons/prot_fire.png",       active=false, labelName="spell_label_protfire",     buffType="buff",   order=4},
    protice =      {name="Ice Protection", icon="/icons/prot_ice.png",        active=false, labelName="spell_label_protice",      buffType="buff",   order=5},
    protlightning ={name="Lightning Protection", icon="/icons/prot_lightning.png",  active=false, labelName="spell_label_protlightning",buffType="buff",   order=6},
    manashield =   {name="Manashield", icon="/icons/manashield.png",      active=false, labelName="spell_label_manashield",   buffType="buff",   order=7},
    phanimages =   {name="Phantasmal Images", icon="/icons/phanimages.png",      active=false, labelName="spell_label_phanimages",   buffType="buff",   order=8},
    quickness =    {name="Quickness", icon="/icons/quickness.png",       active=false, labelName="spell_label_quickness",    buffType="buff",   order=9},
    levitate =     {name="Levitate", icon="/icons/levitate.png",        active=false, labelName="spell_label_levitate",     buffType="buff",   order=10},
    breathwater =  {name="Breathe Water", icon="/icons/breathwater.png",     active=false, labelName="spell_label_breathwater",  buffType="buff",   order=11},
    strength =     {name="Strength", icon="/icons/strength.png",        active=false, labelName="spell_label_strength",     buffType="buff",   order=12},
    armor =        {name="Armor", icon="/icons/armor.png",           active=false, labelName="spell_label_armor",        buffType="buff",   order=13},
    bless =        {name="Bless", icon="/icons/bless.png",           active=false, labelName="spell_label_bless",        buffType="buff",   order=14},
    stoneskin =    {name="Stoneskin", icon="/icons/stoneskin_shield.png",active=false, labelName="spell_label_stoneskin",    buffType="buff",   order=15},
    shield =       {name="Shield", icon="/icons/shield.png",          active=false, labelName="spell_label_shield",       buffType="buff",   order=16},
    protfromgood = {name="Protection From Good", icon="/icons/protfromgood.png",    active=false, labelName="spell_label_protfromgood", buffType="buff",   order=17},
    blind =        {name="Blind (debuff)", icon="/icons/blind.png",           active=false, labelName="spell_label_blind",        buffType="debuff", order=18},
    infravision =  {name="Infravision", icon="/icons/infravision.png",     active=false, labelName="spell_label_infravision",  buffType="buff",   order=19},
    detectevil =   {name="Detect Evil", icon="/icons/detect_evil.png",     active=false, labelName="spell_label_detectevil",   buffType="buff",   order=20},
    detectgood =   {name="Detect Good", icon="/icons/detect_good.png",     active=false, labelName="spell_label_detectgood",   buffType="buff",   order=21},
    detectinv =    {name="Detect Invisibility", icon="/icons/detect_inv.png",      active=false, labelName="spell_label_detectinv",    buffType="buff",   order=22},
    detectmagic =  {name="Detect Magic", icon="/icons/detect_magic.png",    active=false, labelName="spell_label_detectmagic",  buffType="buff",   order=23},
    senselife =    {name="Sense Life", icon="/icons/senselife.png",       active=false, labelName="spell_label_senselife",    buffType="buff",   order=24},
    protfromevil = {name="Protection From Evil", icon="/icons/protfromevil.png", active=false, labelName="spell_label_protfromevil", buffType="buff", order=25},
    invisibility = {name="Invisibility", icon="/icons/invisibility.png",   active=false, labelName="spell_label_invisibility", buffType="buff",   order=26},
    curse =        {name="Curse (debuff)", icon="/icons/cursed.png",       active=false, labelName="spell_label_curse",        buffType="debuff", order=27},
    plague =       {name="Plague (debuff)", icon="/icons/plague.png",      active=false, labelName="spell_label_plague",       buffType="debuff", order=28},
    poison =       {name="Poison (debuff)", icon="/icons/poison.png",      active=false, labelName="spell_label_poison",       buffType="debuff", order=29},
  }


-- Auto-fit: pick the largest font size at which the whole captured map
-- (mapCols x mapRows characters) fits inside the map console. Cell sizes come
-- from calcFontSize(<window name>), the same 'W'-advance metric Mudlet itself
-- uses for layout, which only reflects a size after it has been applied to the
-- console, so each size is probed once and cached for the session.
MedUI.MedMap.cellCache = MedUI.MedMap.cellCache or {}

local MAP_FONT_MIN, MAP_FONT_MAX = 4, 40

-- Width of a map line in display columns. The map frame uses box-drawing
-- characters (│ ─ ┌ ┤ ...) which are 3 bytes each in UTF-8, so the byte
-- length (#) overstates the width about 3x; count characters instead, and
-- ignore trailing padding since it renders as nothing.
local function visibleLen(line)
  line = ansi2string(line or ""):gsub("%s+$", "")
  return (utf8 and utf8.len(line)) or #line
end

local function mapCellSize(size)
  local cached = MedUI.MedMap.cellCache[size]
  if cached then return cached[1], cached[2] end
  MedUI.MedMap.Console:setFontSize(size)
  local w, h = calcFontSize(MedUI.MedMap.Console.name)
  if not w then
    w, h = calcFontSize(size, "Medievia Mudlet Sans Mono")
  end
  MedUI.MedMap.cellCache[size] = {w, h}
  return w, h
end

function MedUI.MedMap.fitMapFont()
  local map = MedUI.MedMap
  if not MedUI.options.mapAutoFit or not map.Console then return end
  local cols, rows = map.mapCols or 0, map.mapRows or 0
  if cols < 1 or rows < 1 then return end

  local maxW, maxH = map.Console:get_width(), map.Console:get_height()
  if maxW <= 0 or maxH <= 0 then return end

  -- Cell sizes grow monotonically with font size, so walk up until the map
  -- no longer fits. If it doesn't fit even at the minimum, take the minimum.
  local best = MAP_FONT_MIN
  for size = MAP_FONT_MIN, MAP_FONT_MAX do
    local cw, ch = mapCellSize(size)
    if cols * cw > maxW or rows * ch > maxH then break end
    best = size
  end
  map.Console:setFontSize(best)
end

-- Re-fit the last captured map when the user resizes the map container
-- (classic or dock section) or the dock that holds it.
function MedUI.MedMap.onContainerResize(_, containerName)
  local cont = MedUI.MedMap.AdjCont
  if (cont and containerName == cont.name)
     or (MedUI.Layout and containerName == MedUI.Layout.dockName) then
    MedUI.MedMap.fitMapFont()
  end
end

-- Map border lines (top and bottom of the frame) look identical in ASCII, so
-- we can't tell them apart by pattern alone. Flat triggers + an inMap flag
-- replace the old chain trigger that wasn't reliably opening for ASCII parents.
function MedUI.MedMap.mapBorder(roomName)
  if not MedUI.MedMap.inMap then
    MedUI.MedMap.inMap = true
    MedUI.MedMap.Console:clear()
    selectCurrentLine()

    MedUI.MedMap.mapRows = 1
    MedUI.MedMap.mapCols = visibleLen(getCurrentLine())

    copy()
    MedUI.MedMap.Console:appendBuffer()
  else
    selectCurrentLine()
    MedUI.MedMap.mapRows = (MedUI.MedMap.mapRows or 0) + 1
    MedUI.MedMap.mapCols = math.max(MedUI.MedMap.mapCols or 0, visibleLen(getCurrentLine()))
    copy()
    MedUI.MedMap.Console:appendBuffer()

    -- The full map is in the console now and its exact dimensions are known;
    -- size the font once. The repaint happens after this batch of lines is
    -- processed, so the map appears already fitted.
    MedUI.MedMap.fitMapFont()

    if not MedUI.options.keepInlineMap then
      deleteLine()
    end

    -- cecho must come after deleteLine: cecho-then-delete on the same selected
    -- line takes the new echoed text out along with the border line.
    if roomName and not MedUI.options.keepInlineMap then
      cecho("\n<yellow>"..roomName)
    end

    MedUI.MedMap.inMap = false
    return
  end

  if not MedUI.options.keepInlineMap then
    deleteLine()
  end
end

function MedUI.MedMap.mapMid()
  if not MedUI.MedMap.inMap then return end
  selectCurrentLine()
  MedUI.MedMap.mapRows = (MedUI.MedMap.mapRows or 0) + 1
  MedUI.MedMap.mapCols = math.max(MedUI.MedMap.mapCols or 0, visibleLen(getCurrentLine()))
  copy()
  MedUI.MedMap.Console:appendBuffer()
  if not MedUI.options.keepInlineMap then
    deleteLine()
  end
end

---------------------------------------------------------------------------------
---- Buffs and Bars Code --------------------------------------------------------
---------------------------------------------------------------------------------
MedBuffsNBars = MedBuffsNBars or {}

-- The gauges and buff icons are built and laid out by Gauges.lua
function MedUI.createGauges()
  if MedUI.Gauges and MedUI.Gauges.build then MedUI.Gauges.build() end
end

function MedUI.InitUI()

  -- Don't re-init if already done
  if MedBuffsNBars.Panel then
    return
  end

  -- Gauges from a MedUI before Gauges.lua (a script saved over a running
  -- older version); the panel replaces them
  for _, old in ipairs({"Bottom", "BuffBox"}) do
    if MedBuffsNBars[old] then
      pcall(MedBuffsNBars[old].delete, MedBuffsNBars[old])
      MedBuffsNBars[old] = nil
    end
  end
  for _, v in pairs(MedUI.buffIconTable) do v.label = nil end

  -- nullify the map window if it it somehow loaded with a 0 width
  if MedUI.MedMap.AdjCont and MedUI.MedMap.AdjCont:get_width() == 0 then
    MedUI.MedMap.AdjCont = nil
    MedUI.MedMap.Console = nil
    if MedUI.Layout then MedUI.Layout.forget("map") end
  end

  -- Classic (free-standing) map container. In the docked layout
  -- (MedUI.Layout, Mudlet 5.0+) the map lives in a dock section instead and
  -- this is only built if the user switches back to classic.
  local function buildClassicMap()
    local cont = Adjustable.Container:new({
      name = "Medievia Map",
      x = "-30.303%", y = 0,
      width = "30.303%",
      height = "50%",
      lockStyle = "border",
      adjLabelstyle = MedUI.themedAdjLabelStyle(),
      autoLoad = true,
      autoSave = true
    })
    cont:setTitle("Medievia Map")
    cont:connectToBorder("right")
    -- Respect the autoloaded hidden state: if the user closed the map AdjCont
    -- via its X button last session, leave it closed (use `medui showall` to
    -- bring it back). The AdjCont is shown by default for fresh installs.
    if not cont.hidden then
      cont:show()
    end
    MedUI.applyMedUILockStyle(cont)
    MedUI.persistOnClose(cont)
    return cont
  end

  -- Mapper container
  MedUI.Layout.register("map", buildClassicMap)
  MedUI.MedMap.AdjCont = MedUI.Layout.homeFor("map")

  MedUI.MedMap.Console = Geyser.MiniConsole:new({
    name="MapConsole",
    x= 0, y= 0,
    autoWrap = false,
    color = "black",
    scrollBar = false,
    scrolling = false,
    fontSize = tonumber(MedUI.options.mapFontSize) or 9,
    width="100%", height="100%",
  }, MedUI.MedMap.AdjCont)

  MedUI.MedMap.Console:setFont("Medievia Mudlet Sans Mono")

  -- Gauges and buff icons (Gauges.lua): one panel, in the bottom strip
  MedUI.Gauges.build()

  MedUI.initAffects() --SpellEffects
end

--Helper function to show which buffs have been turned on in the table, used for debugging
-- lua med_showBuffTable()
-- Only used for debugging
local function medBuffsNBars_showBuffTable()
  echo('\n')
  for k, v in pairs(MedUI.buffIconTable) do
    echo(v.icon.."::"..tostring(v.active).."::"..v.labelName.."::"..v.buffType..'\n')
  end
end


--All icons must be enabled by default, then we can show and hide
function MedUI.initAffects()
  MedBuffsNBars.sortedBuffTable = MedUI.sortedBuffsTable()
  local panel = MedBuffsNBars.Panel
  if not panel then return end

  for _, v in ipairs(MedBuffsNBars.sortedBuffTable) do
    if not v.label then
      -- placed and sized by the panel's layout (Gauges.lua)
      v.label = Geyser.Label:new({
        name = v.labelName,
        x = 0, y = 0,
        width = "30px", height = "30px",
      }, panel)
      local medPicImageLoc = getMudletHomeDir() .. MedUI.iconLocation .. v.icon
      v.label:setStyleSheet(MedUI.withTooltipCSS("border-image:url(" .. medPicImageLoc .. ");"))
      -- left-click recasts a buff, right-click opens the gauges window's menu
      if MedUI.Gauges and MedUI.Gauges.hookBuff then MedUI.Gauges.hookBuff(v) end
      v.label:hide()
    end
    -- hovering an icon names the buff (and Gauges.lua adds its time left)
    if v.name then
      pcall(v.label.setToolTip, v.label, v.name)
      v._tip = v.name
    end
  end
end

--Shows the active buffs, where the panel's layout puts them
function MedUI.buildAffects()
  if MedUI.Gauges and MedUI.Gauges.placeBuffs then
    MedUI.Gauges.placeBuffs()
  end
end

--Used to hide all of the buffs before an update
function MedUI.clearAffects()

  -- Geyser :hide() rather than raw hideWindow() so the hidden flag is set.
  -- Otherwise any show()/reposition cascade on an ancestor container (e.g.
  -- a Muxlet pane hosting the BuffBox) re-shows every icon.
  for k, v in pairs(MedUI.buffIconTable) do
    if v.label then
      v.label:hide()
    else
      hideWindow(v.labelName)
    end
  end
end

--Clears and the builds the buffs
function MedUI.updateAffects()
  MedUI.clearAffects()

  if MedUI.options.enableGauges then
    MedUI.buildAffects()
  elseif MedUI.Gauges and MedUI.Gauges.hideBuffExtras then
    -- the divider and any gain/loss effect go with the icons
    MedUI.Gauges.hideBuffExtras()
  end
end

--Used with testing to make sure icons are displaying, turns them all on
-- (they go off again with the next affliction update)
local function medBuffsNBars_test_showAllBuffIcons()
  for _, v in pairs(MedUI.buffIconTable) do
    v.active = true
  end
  MedUI.updateAffects()
end

--Used to sort the table in position of priority which is in the buff table
--KEEP IN MIND THIS CREATES A SECOND TABLE THAT IS USED TEMPORARILY
--DO NOT ATTEMPT TO SET VALUES IN THIS TABLE
function MedUI.sortedBuffsTable()
  local sortedBuffTable = {}
  for k, v in pairs(MedUI.buffIconTable) do
    sortedBuffTable[v.order] = v
  end
  return sortedBuffTable
end

--Turns off all buffs in the table itself. Nothing calls it now that GMCP
-- (Char.Afflictions Add/Remove/List) keeps the icons in step; `sc a` used to,
-- through a trigger that also needed per-buff line triggers to turn them back on.
function MedUI.allBuffsOff()
  for k, v in pairs(MedUI.buffIconTable) do
    v.active = false
  end
end

function MedUI.enableGauges()

  MedUI.clearAffects()
  MedUI.createGauges()

  registerNamedEventHandler("MedUI", "MedBuffsNBars", "gmcp.Char.Vitals", "MedUI.updateVitals")
  -- Older versions of this script registered a single "MedBuffs" handler on
  -- the parent gmcp.Char.Afflictions event. Clean it up so a reinstall on top
  -- of an older version doesn't leave a dangling handler firing on Add/Remove.
  stopNamedEventHandler("MedUI", "MedBuffs")
  registerNamedEventHandler("MedUI", "MedBuffsAdd",    "gmcp.Char.Afflictions.Add",    "MedUI.updateAfflictionAdd")
  registerNamedEventHandler("MedUI", "MedBuffsRemove", "gmcp.Char.Afflictions.Remove", "MedUI.updateAfflictionRemove")
  registerNamedEventHandler("MedUI", "MedBuffsList",   "gmcp.Char.Afflictions.List",   "MedUI.updateAfflictionsList")

  -- shows the panel's home (the bottom strip, or its dock section);
  -- Gauges.lua (and Adjustable, for the strip) look after the bottom border
  MedUI.refreshLayout()
  MedUI.updateAffects()

end

function MedUI.disableGauges()
  MedUI.clearAffects()
  MedUI.refreshLayout()
end


function MedUI.enableMultiPlay()
  if MultiPlay then
    MultiPlay.enableModule()
  end
end


function MedUI.disableMultiPlay()
  if MultiPlay then
    MultiPlay.disableModule()
  end
end


-- Case-insensitive lookup into MedUI.affTable. GMCP delivers affliction
-- names inconsistently: TitleCase in Add/Remove ("Iceshield"), UPPERCASE in
-- List ("ICESHIELD"). Builds a lazy lowercase index so the affTable
-- definition stays human-readable.
local function affShortName(name)
  if type(name) ~= "string" then return nil end
  local direct = MedUI.affTable[name]
  if direct then return direct end
  if not MedUI._affTableLower then
    local lower = {}
    for k, v in pairs(MedUI.affTable) do
      lower[k:lower()] = v
    end
    MedUI._affTableLower = lower
  end
  return MedUI._affTableLower[name:lower()]
end


function MedUI.updateAfflictionAdd()
  if not MedUI.options.enableGauges then return end
  if not gmcp.Char or not gmcp.Char.Afflictions then return end
  local added = gmcp.Char.Afflictions.Add
  if not added or not added.name then return end
  local shortName = affShortName(added.name)
  local v = shortName and MedUI.buffIconTable[shortName]
  if not v then return end
  local G = MedUI.Gauges
  -- a second affect of a buff already shown (Bless brings two), or the buff
  -- recast: only its time left changes. One coming back while it fades
  -- out is gained again.
  if v.active and not v.fading then
    if G and G.setTicks then
      G.setTicks(v, added.ticks)
      G.refreshTimeLeft()
      -- with its time back it sorts further left
      if G.reorderBuffs then G.reorderBuffs() end
    end
    return
  end
  if G and G.cancelFx then G.cancelFx(v) end
  v.active = true
  if G and G.setTicks then G.setTicks(v, added.ticks) end
  MedUI.updateAffects()
  if G and G.buffGained then G.buffGained(v) end
end


function MedUI.updateAfflictionRemove()
  if not MedUI.options.enableGauges then return end
  if not gmcp.Char or not gmcp.Char.Afflictions then return end
  local removed = gmcp.Char.Afflictions.Remove
  if not removed then return end
  local shortName = affShortName(removed)
  local v = shortName and MedUI.buffIconTable[shortName]
  if not (v and v.active) then return end
  v.active = false
  -- the icon dims in place for a moment (v.fading) before the rest close up
  local G = MedUI.Gauges
  -- (a buff wearing off on its own shows when the game's tick fell)
  if G and G.buffEnded then G.buffEnded(v) end
  if G and G.cancelFx then G.cancelFx(v) end
  if G and G.buffLost then G.buffLost(v) end
  MedUI.updateAffects()
end


-- Full-list snapshot (gmcp.Char.Afflictions.List). Authoritative for
-- affTable-managed buffs. Only resets entries that affTable knows about, so
-- debuffs/states driven by other paths (triggers, etc.) aren't cleared.
function MedUI.updateAfflictionsList()
  if not MedUI.options.enableGauges then return end
  if not gmcp.Char or not gmcp.Char.Afflictions or not gmcp.Char.Afflictions.List then return end
  local entries = gmcp.Char.Afflictions.List.afflictions
  if type(entries) ~= "table" then return end
  MedUI._affListReceived = true

  -- a whole list (at login) is applied quietly, without gain/loss effects
  if MedUI.Gauges and MedUI.Gauges.cancelAllFx then MedUI.Gauges.cancelAllFx() end

  -- each buff's time left, from its longest-lasting affect: one that
  -- doesn't run out ("From Equipment", or -1 ticks) over the most ticks
  local function lasting(t)
    if type(t) == "string" or t == -1 then return math.huge end
    return type(t) == "number" and t or -2
  end
  local found = {}
  for _, entry in ipairs(entries) do
    local shortName = type(entry) == "table" and affShortName(entry.name)
    if shortName and MedUI.buffIconTable[shortName] then
      local t, had = entry.ticks, found[shortName]
      if t == nil then t = false end
      if had == nil or lasting(t) > lasting(had) then found[shortName] = t end
    end
  end

  local G = MedUI.Gauges
  for _, short in pairs(MedUI.affTable) do
    local v = MedUI.buffIconTable[short]
    if v then
      local was = v.active
      v.active = found[short] ~= nil
      if v.active then
        local ticks = found[short]
        -- a buff already shown keeps its bar's full length
        if G and G.setTicks then G.setTicks(v, ticks or nil, was) end
      else
        v.ticks, v.fullTicks, v.permanent = nil, nil, nil
      end
    end
  end
  MedUI.updateAffects()
end


--- Asks the game for the whole list of afflictions (a Char.Afflictions.List
-- comes back), once per login: on the first gmcp.Char.Info after
-- connecting, and after resetProfile() or installing the package while
-- connected (force), which start the buff table over. The game answers one
-- request per 10 seconds, so if no list has come in 12 seconds later it
-- asks once more.
function MedUI.requestAfflictions(force)
  if MedUI._affRequested and not force then return end
  MedUI._affRequested = true
  MedUI._affListReceived = false
  sendGMCP("Char.Afflictions.Get")
  if MedUI._affRetryTimer then killTimer(MedUI._affRetryTimer) end
  MedUI._affRetryTimer = tempTimer(12, function()
    MedUI._affRetryTimer = nil
    if not MedUI._affListReceived then sendGMCP("Char.Afflictions.Get") end
  end)
end


-- Update gauge values from data parsed from GMCP
function MedUI.updateVitals()
  if not MedUI.options.enableGauges or not gmcp.Char or not gmcp.Char.Vitals then
    return
  end
  local G = MedUI.Gauges
  if not (G and G.setVital) then return end

  local vitals = gmcp.Char.Vitals

  if vitals.hp and vitals.maxHp then G.setVital("HP", vitals.hp, vitals.maxHp) end
  if vitals.mana and vitals.maxMana then G.setVital("MP", vitals.mana, vitals.maxMana) end
  if vitals.mv and vitals.maxMv then G.setVital("MV", vitals.mv, vitals.maxMv) end
  if vitals.br then G.setVital("BR", vitals.br, 100) end
end


---------------------------------------------------------------------------------
---- End Buffs and Bars Code ----------------------------------------------------
---------------------------------------------------------------------------------

function MedUI.config(arg)

  -- The `medui options` alias handles the popup dialog; suppress the text page here.
  if arg == "options" then return end

  -- `medui hide` / `medui show` / `medui showall` have dedicated aliases;
  -- suppress the catch-all options dump so the only output is the action's
  -- own confirmation.
  if arg == "hide" or arg == "show" or arg == "showall" or arg == "mux" or arg == "redock" or arg == "dock reset" or arg == "companions reset" then return end
  if arg == "channels" or arg == "channel" or (arg and arg:match("^channel%s")) then return end
  if arg == "dock" or arg == "dock on" or arg == "dock off" then return end

  -- `medui help` is handled by its dedicated alias.
  if arg == "help" or arg == "about" or arg == "packages" then return end

  if arg and arg ~= " " then
    local cols = getColumnCount("main")
    local graphicStr = "medui_110.ans"
    -- display smaller graphic if needed
    if cols < 90 then
      graphicStr = "medui_80.ans"
    elseif cols < 110 then
      graphicStr = "medui_90.ans"
    end

    local logoPath = getMudletHomeDir() .. MedUI.iconLocation .. "/graphics/" .. graphicStr
    local f, err = io.open(logoPath, "r")
    if f then
      local logo = f:read("*a")
      f:close()
      decho("\n" .. ansi2decho(logo))
    else
      cecho("\n<red>MedUI: could not load logo (" .. tostring(err) .. ")")
    end
  end


  cecho("<DeepSkyBlue>MedUI by <firebrick>Kymbahl <DeepSkyBlue>& <gold>Kronos<DeepSkyBlue>, version: <orange>" .. MedUI.version .. "\n")

  local optionsList = MedUI.optionsList

  local args = {}
  for a in arg:gmatch("%S+") do table.insert(args, a) end

  -- `medui <n> [value]` or `medui <cmd> [value]`
  local argNum = MedUI.optionIndex(args[1])
  if argNum then
    local selectedOption = optionsList[argNum]

    if selectedOption.type == "toggle" then
      -- Toggle the option
      MedUI.options[selectedOption.key] = not MedUI.options[selectedOption.key]
    else
      local value = tonumber(args[2])
      if value then
        value = math.floor(value)
        if selectedOption.min and value < selectedOption.min then value = selectedOption.min end
        if selectedOption.max and value > selectedOption.max then value = selectedOption.max end
        MedUI.options[selectedOption.key] = value
      end

    end
    if selectedOption.onChange then
      selectedOption.onChange()
    end
  end

  local YES = "<green>YES"
  local NO = "<red>NO"

  local sectionLabels = {}
  for _, s in ipairs(MedUI.optionSections or {}) do sectionLabels[s.key] = s.label end

	local str = "\n<DeepSkyBlue>Options:"
  local lastSection
  for i, option in ipairs(optionsList) do

    if option.section ~= lastSection then
      lastSection = option.section
      str = string.format("%s\n<gold>  %s", str, sectionLabels[option.section] or tostring(option.section))
    end

    if option.type == "toggle" then
      local status = MedUI.options[option.key] and YES or NO
      str = string.format("%s\n<DeepSkyBlue>%2d] %-26s: %s     %s%s",
        str,
        i,
        option.label,
        status,
        (status == NO and " " or ""), -- Need extra space here because apparently strlen is broken with color tags
        string.format(option.helpKey, i))
    else
      local value = MedUI.options[option.key]
      str = string.format("%s\n<DeepSkyBlue>%2d] %-26s: %s%s%s",
        str,
        i,
        option.label,
        value,
        string.rep(" ", 8 - string.len(tostring(value))),
        string.format(option.helpKey, i))
    end
  end
  str = string.format("%s\n", str)
  cecho(str)

  cecho("<DeepSkyBlue>    ")
  cechoLink("<yellow>\"Options GUI\"", [[MedUI.OptionsDialog.toggle()]],
    "Click to open the MedUI Options dialog", true)
  cecho("<DeepSkyBlue> - Click here or type '<yellow>medui options<DeepSkyBlue>'\n")

  -- window commands, each a link that runs it; the dock ones only where
  -- there is a dock (Mudlet 5.0+)
  local windowCommands = {}
  if MedUI.Layout and MedUI.Layout.supported() then
    windowCommands[#windowCommands + 1] = {"medui redock", "Put windows dragged out of the dock (and the gauges) back"}
    windowCommands[#windowCommands + 1] = {"medui dock reset", "Default dock width, window heights and order"}
  end
  windowCommands[#windowCommands + 1] = {"medui showall", "Re-open Map/Chat/MP windows you closed via their X"}
  windowCommands[#windowCommands + 1] = {"medui companions reset", "Center the Companion Bar and expand it"}
  for _, c in ipairs(windowCommands) do
    cecho("<DeepSkyBlue>    ")
    cechoLink("<yellow>" .. c[1], [[expandAlias("]] .. c[1] .. [[")]], "Click to run " .. c[1], true)
    cecho(string.format("<DeepSkyBlue>%s - %s\n", string.rep(" ", 16 - #c[1]), c[2]))
  end

  MedUI.reconfigure()

  if arg and arg ~= "" then
    MedUI.saveOptions()
  end
end

-- `medui help`: render the same config screen as bare `medui`, then
-- print a reference of every MedUI alias / keybinding underneath.
function MedUI.help()
  MedUI.config("")

  local sections = {
    {"MedUI Aliases", {
      {"medui",                     "Display config and options"},
      {"medui help",                "Show this help screen"},
      {"medui options",             "Open/Close the GUI options dialog"},
      {"medui about",               "About Medievia, with its website and Discord"},
      {"medui packages",            "Install our other Medievia packages"},
      {"medui hide / medui show",   "Hide or restore the MedUI panels (for MP chars)"},
      {"medui showall",             "Re-open Map/Chat/MP windows you closed via their X"},
      {"medui theme <name|#hex>",   "Set theme (warrior/cleric/mage/thief/#RRGGBB)"},
      {"medui gauges",              "Toggle HP/MP/MV/BR gauges"},
      {"medui inlinemap",           "Toggle keeping inline maps in the main window"},
      {"medui timestamp",           "Toggle chat timestamps"},
      {"medui mapFontSize <n>",     "Set map font size (used when auto-fit is off)"},
      {"medui mapautofit",          "Toggle auto-fitting the map font to the map window"},
      {"medui chatFontSize <n>",    "Set chat font size"},
      {"medui channels",            "List the chat channels and where they show"},
      {"medui channel <name> tab",  "Toggle a chat channel's own tab"},
      {"medui channel <name> all",  "Toggle whether a chat channel shows in All"},
      {"medui mp",                  "Toggle the MultiPlay module"},
      {"medui mpFontSize <n>",      "Set the MultiPlay window font size"},
      {"medui mpgauges",            "Toggle MultiPlay gauge display mode"},
      {"medui autotheme",           "Toggle auto-detecting theme from class"},
      {"medui dock",                "Docked layout on (Mudlet 5.0+); if on, put every window back in it"},
      {"medui dock off",            "Classic layout: each window floats on its own"},
      {"medui redock",              "Put windows dragged out of the dock (and the gauges) back"},
      {"medui dock reset",          "Default dock width, window heights and order"},
      {"medui gaugedock",           "Toggle the gauges between the dock and the bottom"},
      {"medui mux",                 "Show Muxlet integration status (embed windows in panes)"},
      {"medui mux theme",           "Switch Muxlet to the MedUI-colored 'medui' theme"},
    }},
    {"General", {
      {"/<N> <cmd>",                "Repeat <cmd> N times ('#' is replaced with the index)"},
    }},
    {"SpellUp", MedUI.SpellUp and MedUI.SpellUp.helpRows or {}},
    {"MedChat (MMCP)", {
      {"chatList",                  "List chat connections"},
      {"chatCall <host>[:<port>]",  "Call a chat host (default port 4050)"},
      {"chatName <name>",           "Set your chat name"},
      {"chatAll <msg>",             "Broadcast to all chat connections"},
      {"chatTo <name> <msg>",       "Private message a chat connection"},
      {"emoteAll <msg>",            "Emote to all chat connections"},
      {"chatPing <name>",           "Ping a chat connection"},
      {"cg <group> <msg>",          "Chat to a chat group"},
      {"setGroup <name> [group]",   "Put a connection in a chat group (no group removes it)"},
      {"chatIgnore <name>",         "Ignore a chat connection"},
      {"chatSnoop <name>",          "Snoop a chat connection"},
      {"chatAllowSnoop <name>",     "Allow someone to snoop you"},
      {"unChat <name>",             "Disconnect from a chat"},
    }},
    {"MultiPlay (between Mudlet profiles)", {
      {"+<cmd>",                    "Send <cmd> to all profiles (including self)"},
      {"-<cmd>",                    "Send <cmd> to all other profiles"},
      {"-<w|m|t|cle> <cmd>",        "Send to one class (warrior/mage/thief/cleric)"},
      {"#<group> <cmd>",            "Send <cmd> to a MultiPlay group"},
      {"#+g <group>",               "Create a MultiPlay group"},
      {"#+a <group> <player>",      "Add a player to a MultiPlay group"},
      {"#?",                        "Show MultiPlay groups"},
    }},
    {"Keybindings (Numpad)", {
      {"Arrows, Keypad 8/2/6/4",    "n/s/e/w movement"},
      {"Home/End, Keypad 7/1",      "up / down movement"},
      {"Ctrl+Arrows, or Keypad",    "Ethereal movement (c eth n/s/e/w)"},
      {"Ctrl+Home/End, or Keypad",  "Ethereal up / down"},
      {"Clear, Keypad 5",           "scan"},
    }},
  }

  for _, section in ipairs(sections) do
    cecho(string.format("\n<DeepSkyBlue>%s:\n", section[1]))
    for _, row in ipairs(section[2]) do
      cecho(string.format("<DeepSkyBlue>  <yellow>%-27s<DeepSkyBlue> %s\n", row[1], row[2]))
    end
  end
end

function MedUI.setMudletOptions()
  tempTimer(1, function() 

    setFont("main", "Medievia Mudlet Sans Mono")

    -- No setServerEncoding here: this runs after login and on every option
    -- change, and would undo the UTF-8 the server agreed on with CHARSET.
    -- The connection starts on MEDIEVIA in the sysConnectionEvent handler.
    setConfig("controlCharacterHandling", "oem")

    MedUI.updateRightBorder()

    -- Disable the generic_mapper "English Exits Trigger" to allow the Medievia mapper to function properly
    disableTrigger("English Exits Trigger")

    -- Add A Medievia prompt test pattern to the mapper test patterns
    local test_pattern = "^%b()<(.-)>"
    if map then
      if not table.index_of(map.defaults.prompt_test_patterns, test_pattern) then
        table.insert(map.defaults.prompt_test_patterns, "^%b()<(.-)>")
      end
    end
  end)
end

function MedUI.reconfigure()

    MedUI.setMudletOptions()

    if MedUI.options.enableGauges then
        MedUI.enableGauges()
        MedUI.updateVitals()
    else
        MedUI.disableGauges()
    end

    if MedUI.options.enableMultiPlay then
      MedUI.enableMultiPlay()
    else
      MedUI.disableMultiPlay()
    end

    if MPWindow then
      MPWindow.setDisplayMode(MedUI.options.mpGaugeMode)
    end

    MedUI.applyThemeToAllAdjContainers()

    -- Classic vs docked layout (options.useDock); moves the windows across if
    -- the mode changed, otherwise just re-lays the dock.
    if MedUI.Layout and MedUI.Layout.sync then
      MedUI.Layout.sync()
    end

    -- on or off (options.companionBar), at its saved place and size
    if MedUI.CompanionBar and MedUI.CompanionBar.refresh then
      MedUI.CompanionBar.refresh()
    end

    -- Re-assert hidden state last so it overrides the show()/border calls above.
    -- Skipped when not hidden; reconfigure already left everything visible.
    if MedUI.options.uiHidden then
      MedUI.applyUIVisibility()
    end

    -- Extensions menu ticks (Mudlet 5.1+)
    if MedUI.Commands and MedUI.Commands.sync then MedUI.Commands.sync() end
end

function MedUI.loadOptions()
  local charName = string.lower(getProfileName())

  local loadTable = {}
  local tablePath = getMudletHomeDir().."/medui_"..charName..".lua"
  if io.exists(tablePath) then
    table.load(tablePath, loadTable)
  end

  MedUI.options = table.deepcopy(loadTable.options)

  MedUI.options = MedUI.options or {
    enableGauges = true,
    keepInlineMap = false,
    enableTimestamps = true,
    mapFontSize = 9,
    chatFontSize = 8,
    enableMultiPlay = false,
    mpGaugeMode = false,
    mpGroups = {}
  }

  -- Backfill defaults for options added after this character's save file was written.
  if MedUI.options.theme == nil then MedUI.options.theme = "warrior" end
  if MedUI.options.customColor == nil then MedUI.options.customColor = "#8b1a1a" end
  if MedUI.options.autoDetectTheme == nil then MedUI.options.autoDetectTheme = false end
  if MedUI.options.uiHidden == nil then MedUI.options.uiHidden = false end
  if MedUI.options.mpSortDir == nil then MedUI.options.mpSortDir = "asc" end
  if MedUI.options.mpSortByPercent == nil then MedUI.options.mpSortByPercent = false end
  if MedUI.options.mpHideOffline == nil then MedUI.options.mpHideOffline = false end
  if MedUI.options.mapAutoFit == nil then MedUI.options.mapAutoFit = true end
  if MedUI.options.companionBar == nil then MedUI.options.companionBar = true end
  -- the spells `spellup` casts, in order (SpellUp.lua)
  if type(MedUI.options.spellup) ~= "table" then MedUI.options.spellup = {} end
  if MedUI.options.mpFontSize == nil then
    -- 13 as it always was, but 10 where the Mudlet window is short (a laptop,
    -- or a big screen at high scaling: the size is in scaled pixels)
    local _, h = getMainWindowSize()
    MedUI.options.mpFontSize = (h and h > 0 and h < 900) and 10 or 13
  end
  if MedUI.options.useDock == nil then
    -- on by default only where it can work, so the options page doesn't
    -- show it on under a Mudlet that is stuck with the classic layout
    MedUI.options.useDock = MedUI.Layout ~= nil and MedUI.Layout.supported() or false
  end
  -- From here MedUI.Layout reads useDock from MedUI.options rather than
  -- peeking at the saved file.
  MedUI._optionsLoaded = true
  MedUI.options.mpHiddenColumns = MedUI.options.mpHiddenColumns or {}
  MedUI.options.mpHiddenPlayers = MedUI.options.mpHiddenPlayers or {}

  -- Share the persisted groups table with MultiPlay so any mutation lands in
  -- MedUI.options and gets written by the next saveOptions() call.
  MedUI.options.mpGroups = MedUI.options.mpGroups or {}
  if MultiPlay then
    MultiPlay.myGroups = MedUI.options.mpGroups
  end
  -- the MultiPlay window may be up already, made before the options were in
  if MPWindow and MPWindow.applyFontSize then MPWindow.applyFontSize() end

  cecho("\n<DeepSkyBlue> MedUI: loaded options for <yellow>" .. charName .. "\n")
  MedUI.charName = charName
end

function MedUI.saveOptions(silent)
  local charName = string.lower(getProfileName())

  local saveTable = {
    options = table.deepcopy(MedUI.options)
  }

  table.save(getMudletHomeDir().."/medui_"..charName..".lua", saveTable)

  if not silent then
    cecho("\n<DeepSkyBlue> MedUI: saved options for <yellow>" .. charName .. "\n")
  end
  MedUI.charName = charName
end


function MedUI.eventHandler(event, ...)

    if event == "sysWindowResizeEvent" then
        local x, y, windowName = arg[1], arg[2], arg[3]

        -- Classic: keep the w/3.3 border while map and chat are open.
        -- Docked: Adjustable keeps the attached dock's border itself.
        if windowName == "main" then
          MedUI.updateRightBorder()
          -- the dock's minimum section heights are in pixels, so it is
          -- re-stacked for the new height
          if MedUI.Layout and MedUI.Layout.queueRefresh then MedUI.Layout.queueRefresh() end
        end

        -- The map container is sized in percentages, so a main window resize
        -- changes its pixel size. Re-fit the last captured map.
        if windowName == "main" and MedUI.MedMap and MedUI.MedMap.fitMapFont then
          MedUI.MedMap.fitMapFont()
        end

    elseif event == "sysLoadEvent" then
      MedUI.doConnectionSetup()
      closeMapWidget()
      -- false: after resetProfile(), which starts the buff table over
      if arg[1] == false then MedUI.requestAfflictions(true) end

    elseif event == "sysInstallPackage" and arg[1] == "MedUI" then
      MedUI.doConnectionSetup()
      MedUI.config(" ")
      MedUI.setMudletOptions()
      closeMapWidget()
      -- installed (or reinstalled) while playing: the new buff table is
      -- empty, so ask for the whole list now rather than at the next login
      local _, _, connected = getConnectionInfo()
      if connected then MedUI.requestAfflictions(true) end

      -- Installed mid-session, so sysConnectionEvent already went by: use
      -- MEDIEVIA unless the server already switched us to UTF-8 (CHARSET)
      if getServerEncoding() ~= "UTF-8" then setServerEncoding("MEDIEVIA") end

    elseif event == "sysConnectionEvent" then
      -- Start each connection on MEDIEVIA. Mudlet raises this before it
      -- reads anything from the game, so a server that does CHARSET can
      -- still ask for UTF-8 right after, and Mudlet switches to it
      setServerEncoding("MEDIEVIA")

      -- a new login: ask for the whole buff list once Char.Info arrives,
      -- and learn the game's tick again (it may have rebooted)
      MedUI._affRequested = false
      if MedUI.Gauges then
        MedUI.Gauges.tickAt, MedUI.Gauges._tickSeen, MedUI.Gauges._tickBase = nil, nil, nil
      end
      tempTimer(5, function()
        sendGMCP("Client.GUI.Version", "{\"version\":\""..MedUI.version.."\"}")
      end)

    elseif event == "sysUninstallPackage" and arg[1] == "MedUI" then
      sendGMCP("Client.GUI.Version", "{\"version\":\"\"}")

      -- Pull any Muxlet-embedded consoles back into their home containers
      -- before those containers are deleted below; otherwise the widgets
      -- would survive in Muxlet panes with their backing scripts gone.
      if MedUI.Mux and MedUI.Mux.restoreAll then MedUI.Mux.restoreAll() end
      stopNamedEventHandler("MedUI", "MedMuxLoad")
      stopNamedEventHandler("MedUI", "MedMuxInstall")
      stopNamedEventHandler("MedUI", "MedMuxUninstall")
      stopNamedEventHandler("MedUI", "MedMuxReady")

      stopNamedEventHandler("MedUI", "MedUIResize")
      stopNamedEventHandler("MedUI", "MedMapRefit")
      stopNamedEventHandler("MedUI", "MedUILoad")
      stopNamedEventHandler("MedUI", "MedUIInstall")
      stopNamedEventHandler("MedUI", "MedUIUninstall")
      stopNamedEventHandler("MedUI", "MedLoginHandler")
      stopNamedEventHandler("MedUI", "MedAffRequest")
      if MedUI._affRetryTimer then killTimer(MedUI._affRetryTimer) MedUI._affRetryTimer = nil end
      if MedUI.Gauges and MedUI.Gauges.cancelAllFx then MedUI.Gauges.cancelAllFx() end
      stopNamedEventHandler("MedUI", "MedClassThemeHandler")
      stopNamedEventHandler("MedUI", "MedBuffsNBars")
      stopNamedEventHandler("MedUI", "MedBuffsAdd")
      stopNamedEventHandler("MedUI", "MedBuffsRemove")
      stopNamedEventHandler("MedUI", "MedBuffsList")
      stopNamedEventHandler("MedUI", "MedDockDrop")
      stopNamedEventHandler("MedUI", "MedDockPkgUninstall")
      stopNamedEventHandler("MedUI", "MedCompanionUninstall")
      stopNamedEventHandler("MedUI", "MedCompanionResize")
      if MedUI.CompanionBar and MedUI.CompanionBar.deleteAll then MedUI.CompanionBar.deleteAll() end
      stopNamedEventHandler("MedUI", "MedInfoPkgInstall")
      stopNamedEventHandler("MedUI", "MedInfoPkgUninstall")
      stopNamedEventHandler("MedUI", "MedInfoDownloadError")
      if MedUI.OptionsDialog then
        if MedUI.OptionsDialog.isOpen then MedUI.OptionsDialog.close() end
        if MedUI.OptionsDialog.closeInfo then MedUI.OptionsDialog.closeInfo() end
      end
      -- Extensions menu / toolbar entries and their sysCommandClicked handler
      if MedUI.Commands and MedUI.Commands.removeAll then MedUI.Commands.removeAll() end
      -- MedUI.Layout owns every map/chat/MultiPlay container (classic ones,
      -- dock sections - dragged out or not - and the dock itself).
      local layoutDeleted = MedUI.Layout and MedUI.Layout.deleteAll and MedUI.Layout.deleteAll()
      -- the chat channel triggers (temp triggers MedChat made)
      if MedChat and MedChat.killTriggers then MedChat.killTriggers() end
      if MedChat and MedChat.AdjCont then
        if not layoutDeleted then MedChat.AdjCont:delete() end
        MedChat.AdjCont = nil
        MedChat.EMCOConsole = nil
      end
      if MedUI.MedMap and MedUI.MedMap.AdjCont then
        if not layoutDeleted then MedUI.MedMap.AdjCont:delete() end
        MedUI.MedMap.AdjCont = nil
        MedUI.MedMap.Console = nil
      end
      -- The gauges panel, its bottom strip and section (or the band), and
      -- their event handlers
      if MedUI.Gauges and MedUI.Gauges.deleteAll then MedUI.Gauges.deleteAll() end
      if MPWindow then
        -- The MultiPlay event chain (gmcp.Char.Vitals → MultiPlay.eventHandler →
        -- raiseEvent("MultiPlayConsoleUpdate") → MPWindow.queueUpdate) keeps
        -- firing on movement after uninstall; without stopping it here the
        -- queued Update() lands on a nil console.
        stopNamedEventHandler("MultiPlay", "WindowUpdate")
        if MultiPlay and MultiPlay.handlerEvents then
          for _, name in ipairs(MultiPlay.handlerEvents) do
            stopNamedEventHandler("MultiPlay", name)
          end
        end
        if MPWindow.pendingUpdateTimer then
          killTimer(MPWindow.pendingUpdateTimer)
          MPWindow.pendingUpdateTimer = nil
        end
        if MPWindow.window and not layoutDeleted then MPWindow.window:delete() end
        MPWindow.window = nil
        MPWindow.console = nil
        MPWindow.gaugeContainer = nil
        MPWindow.gaugeFrames = {}
      end
      for _, v in pairs(MedUI.buffIconTable) do
        v.label = nil
      end
      setBorderRight(0)
      setBorderBottom(0)

    end
end


if MedUI.configAliases then
  for _, id in ipairs(MedUI.configAliases) do
    killAlias(id)
  end
end

MedUI.configAliases = {
  -- `medui <n>` and the named option commands (`medui gauges`, `medui
  -- mapFontSize 12`, ...; each option's `cmd`) all go through this one
  tempAlias("^medui\\s*(.*)?$", [[MedUI.config(matches[2])]]),
  tempAlias("^medui dock(?: on)?$", [[MedUI.dockCommand(true)]]),
  tempAlias("^medui dock off$", [[MedUI.dockCommand(false)]]),
  tempAlias("^medui channels$", [[if MedChat and MedChat.listChannels then MedChat.listChannels() end]]),
  tempAlias("^medui channel (\\S+) (tab|all)$", [[if MedChat and MedChat.channelCommand then MedChat.channelCommand(matches[2], matches[3]) end]]),
  tempAlias("^medui channel(?: (\\S+))?$", [[cecho("\n<DeepSkyBlue>MedUI: '<yellow>medui channel <name> tab<DeepSkyBlue>' or '<yellow>medui channel <name> all<DeepSkyBlue>' (see '<yellow>medui channels<DeepSkyBlue>')\n")]]),
  tempAlias("^medui redock$", [[if MedUI.Layout then MedUI.Layout.redockAll() end]]),
  tempAlias("^medui dock reset$", [[if MedUI.Layout then MedUI.Layout.resetSizes() end]]),
  tempAlias("^medui companions reset$", [[if MedUI.CompanionBar then MedUI.CompanionBar.resetPosition() end]]),
  tempAlias("^medui hide$", [[MedUI.hideUI()]]),
  tempAlias("^medui show$", [[MedUI.showUI()]]),
  tempAlias("^medui showall$", [[MedUI.showAll()]]),
  tempAlias("^medui help$", [[MedUI.help()]]),
  tempAlias("^medui about$", [[MedUI.OptionsDialog.openInfo("about")]]),
  tempAlias("^medui packages$", [[MedUI.OptionsDialog.openInfo("packages")]]),
  tempAlias("^medui mux$", [[if MedUI.Mux then MedUI.Mux.status() end]]),
  tempAlias("^medui mux theme$", [[if MedUI.Mux then MedUI.Mux.useTheme() end]]),
  tempAlias("^medui theme (\\S+)$", [[MedUI.setTheme(matches[2])]])
}

-- `medui theme <arg>`: arg is either a class name (warrior/cleric/mage/thief)
-- or a hex color (#RRGGBB / RRGGBB), which selects the Custom theme.
function MedUI.setTheme(arg)
  arg = arg or ""
  local hex = MedUI.normalizeHex(arg)
  if hex then
    MedUI.options.customColor = hex
    MedUI.options.theme = "custom"
    cecho(string.format("\n<DeepSkyBlue>MedUI: custom theme set to <yellow>%s\n", hex))
  else
    local name = string.lower(arg)
    if not MedUI.themes[name] or name == "custom" then
      cecho(string.format(
        "\n<red>MedUI: unknown theme '%s'. Use warrior, cleric, mage, thief, or a #RRGGBB hex color.\n",
        arg))
      return
    end
    MedUI.options.theme = name
    cecho(string.format("\n<DeepSkyBlue>MedUI: theme set to <yellow>%s\n", MedUI.themes[name].label))
  end
  MedUI.saveOptions(true)
  MedUI.applyThemeToAllAdjContainers()
  if MedUI.OptionsDialog and MedUI.OptionsDialog.isOpen then
    MedUI.OptionsDialog.reopen()
  end
end


-- Maps gmcp.Char.Info.class values to theme keys. Unknown classes are ignored
-- (auto-detect leaves the current theme alone rather than guessing).
MedUI.classToTheme = {
  warrior = "warrior",
  cleric  = "cleric",
  mage    = "mage",
  thief   = "thief",
}

-- Fires from the gmcp.Char.Info handler. Silent (no cecho) since this runs
-- automatically on each Char.Info push and we don't want to spam the log.
function MedUI.applyClassTheme()
  if not MedUI.options or not MedUI.options.autoDetectTheme then return end
  if not gmcp or not gmcp.Char or not gmcp.Char.Info then return end
  local class = gmcp.Char.Info.class
  if type(class) ~= "string" then return end
  local key = MedUI.classToTheme[string.lower(class)]
  if not key or MedUI.options.theme == key then return end
  MedUI.options.theme = key
  MedUI.saveOptions(true)
  MedUI.applyThemeToAllAdjContainers()
  if MedUI.OptionsDialog and MedUI.OptionsDialog.isOpen then
    MedUI.OptionsDialog.reopen()
  end
end

MedUI.charName = string.lower(getProfileName())

local setupComplete = false

function MedUI.doConnectionSetup()

  if setupComplete then
    return
  end
  setupComplete = true

  MedUI.InitUI()
  MedUI.loadOptions()
  MedUI.reconfigure()

  sendGMCP("Client.GUI.Version", "{\"version\":\""..MedUI.version.."\"}")

  loadMap(getMudletHomeDir().."/MedUI/MedieviaMap.dat")
  closeMapWidget()

  -- Let optional integrations know the UI objects now exist (MuxletBridge
  -- completes any pane-content applies that arrived before initialization).
  raiseEvent("MedUIReady")

end

registerNamedEventHandler("MedUI", "MedUIResize", "sysWindowResizeEvent", "MedUI.eventHandler")
registerNamedEventHandler("MedUI", "MedMapRefit", "AdjustableContainerRepositionFinish", "MedUI.MedMap.onContainerResize")
registerNamedEventHandler("MedUI", "MedUILoad", "sysLoadEvent", "MedUI.eventHandler")
registerNamedEventHandler("MedUI", "MedUIInstall", "sysInstallPackage", "MedUI.eventHandler")
registerNamedEventHandler("MedUI", "MedUIUninstall", "sysUninstallPackage", "MedUI.eventHandler")
registerNamedEventHandler("MedUI", "MedLoginHandler", "gmcp.Char.Info", "MedUI.doConnectionSetup")
registerNamedEventHandler("MedUI", "MedClassThemeHandler", "gmcp.Char.Info", "MedUI.applyClassTheme")
registerNamedEventHandler("MedUI", "MedConnectHandler", "sysConnectionEvent", "MedUI.eventHandler")

-- the whole buff list, once per login (MedUI.requestAfflictions)
function MedUI.onCharInfoAfflictions()
  MedUI.requestAfflictions()
end
registerNamedEventHandler("MedUI", "MedAffRequest", "gmcp.Char.Info", "MedUI.onCharInfoAfflictions")

