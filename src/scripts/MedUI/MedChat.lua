MedChat = MedChat or {}

---------------------------------------------------------------------------------
-- Channel catalog
---------------------------------------------------------------------------------

-- Every channel the chat window can show, in tab order (after All). Each has
-- two switches, saved per character in MedUI.options.chatChannels[key]:
--   tab - it gets a tab of its own
--   all - its lines also show in the All tab
-- A channel with neither has no trigger; its lines just stay in the main
-- window. `on` is both switches' default.
--
-- The matching lines are caught by temp triggers MedChat makes and kills
-- itself (MedChat.apply), so none of them show in Mudlet's Triggers editor.
-- `begins` are plain "line starts with" matches, `regex` are PCRE. Line
-- formats are the server's (act_comm.c, bloodline.c, clan.c, ...). A line is
-- only ever routed once, to the first channel that catches it.
--
-- Say: an optional leading `*` is the channel-headers setting. The name part
-- may not contain `, '` so a say quoting someone ("Bob says, 'Jim telepaths
-- you, ...'") stays a say, and a telepath quoting a say stays a telepath.
-- Lines starting with `[` belong to the bracketed channels ([TOWN] ... says).
MedChat.catalog = {
  {key = "form",      tab = "Form",  label = "Formation", on = true,  begins = {"[FORM]"}},
  {key = "clan",      tab = "Clan",  label = "Clan",      on = true,  begins = {"[CLAN]"}},
  {key = "town",      tab = "Town",  label = "Town",      on = true,  begins = {"[TOWN]"}},
  {key = "chat",      tab = "Chat",  label = "Chat",      on = true,  begins = {"[CHAT about "}},
  {key = "say",       tab = "Say",   label = "Say",       on = false, regex = {
    [[^\*?You say(?: to (?:(?!, ').)+?)?, ']],
    [[^\*?(?!\[)(?:(?!, ').)+? says(?: to (?:(?!, ').)+?)?, ']],
  }},
  {key = "telepath",  tab = "Tele",  label = "Telepath",  on = false, regex = {
    [[^(?!\[)(?:(?!, ').)+? telepaths you, ']],
    [[^You telepath (?:(?!, ').)+?, ']],
  }},
  {key = "bloodline", tab = "Blood", label = "Bloodline", on = false, begins = {"[BLOODLINE]", "[BL] "}},
  -- MudMaster chat: fed by MedChat.eventHandler rather than a trigger, and
  -- only offered where Mudlet speaks MMCP
  {key = "mmcp",      tab = "MMCP",  label = "MMCP",      on = true,
    available = function() return (mudlet.supports and mudlet.supports.mmcp) or chatCall ~= nil end},
}

--- Runs a MudMaster chat command for one of the Chat aliases: with
-- Mudlet's own MMCP (mmcp.<mmcpName>) where this Mudlet has it, otherwise
-- with the chat functions older Mudlets have (the global <fallbackName>).
-- A command the chat in use doesn't have is reported instead of raising an
-- error. label is the alias's command, for that message.
function MedChat.command(label, mmcpName, fallbackName, ...)
  local builtIn = mudlet and mudlet.supports and mudlet.supports.mmcp
  local fn
  if builtIn then
    fn = type(mmcp) == "table" and mmcp[mmcpName] or nil
  else
    fn = _G[fallbackName]
  end
  if type(fn) ~= "function" then
    if builtIn then
      cecho(string.format("\n<DeepSkyBlue>MedUI: <yellow>%s<DeepSkyBlue> isn't in this Mudlet's MudMaster chat (MMCP) yet.\n", label))
    else
      cecho(string.format("\n<DeepSkyBlue>MedUI: <yellow>%s<DeepSkyBlue> needs MudMaster chat, which this Mudlet doesn't have.\n", label))
    end
    return
  end
  return fn(...)
end

local byKey = {}
for _, ch in ipairs(MedChat.catalog) do byKey[ch.key] = ch end

local function allTabName()
  return (MedChat.EMCOConsole and MedChat.EMCOConsole.allTabName) or "All"
end

local function available(ch)
  if not ch.available then return true end
  local ok, yes = pcall(ch.available)
  return ok and yes and true or false
end

--- The channels this Mudlet can offer, in tab order
function MedChat.channels()
  local list = {}
  for _, ch in ipairs(MedChat.catalog) do
    if available(ch) then list[#list + 1] = ch end
  end
  return list
end

--- A channel's two switches: whether it has a tab, whether it shows in All
function MedChat.state(key)
  local ch = byKey[key]
  if not ch then return false, false end
  local saved = MedUI.options and MedUI.options.chatChannels and MedUI.options.chatChannels[key]
  if type(saved) == "table" then
    return saved.tab and true or false, saved.all and true or false
  end
  return ch.on and true or false, ch.on and true or false
end

-- the tabs the switches ask for, in catalog order
local function wantedTabs()
  local tabs = {}
  for _, ch in ipairs(MedChat.channels()) do
    if (MedChat.state(ch.key)) then tabs[#tabs + 1] = ch.tab end
  end
  return tabs
end

---------------------------------------------------------------------------------
-- Routing
---------------------------------------------------------------------------------

-- Where a channel's lines go: its own tab (EMCO copies it to All unless the
-- tab is excluded), or straight to All when it has no tab but shows there
local function target(key)
  local emco = MedChat.EMCOConsole
  if not emco then return nil end
  local tab, all = MedChat.state(key)
  local ch = byKey[key]
  if tab and ch and table.contains(emco.consoles, ch.tab) then return ch.tab end
  if all then return allTabName() end
  return nil
end

local function stamp(where)
  if MedUI.options and MedUI.options.enableTimestamps then
    MedChat.EMCOConsole:cecho(where, "<white>[" .. getTime(true, "HH:mm:ss") .. "] ")
  end
end

--- Copies the current line to a channel's tab (and/or All). Called by the
-- channel triggers; a line two triggers catch goes only where the first sent it.
function MedChat.route(key)
  local line, n = getCurrentLine(), getLineNumber()
  if MedChat._routedN == n and MedChat._routedLine == line then return end
  MedChat._routedN, MedChat._routedLine = n, line
  local where = target(key)
  if not where then return end
  selectCurrentLine()
  stamp(where)
  MedChat.EMCOConsole:append(where)
  deselect()
  resetFormat()
end

--- Copies the current line to the tab called `channel`, if it is there.
-- The channel triggers use MedChat.route; this stays for anything else
-- (user triggers) that calls it.
function MedChat.appendToChatPanel(channel)
  local emco = MedChat.EMCOConsole
  if not (emco and table.contains(emco.consoles, channel)) then return end
  selectCurrentLine()
  stamp(channel)
  emco:append(channel)
  deselect()
  resetFormat()
end

---------------------------------------------------------------------------------
-- Applying the switches: tabs, the All filter, triggers
---------------------------------------------------------------------------------

function MedChat.killTriggers()
  for _, id in ipairs(MedChat.triggerIds or {}) do
    killTrigger(id)
  end
  MedChat.triggerIds = {}
end

local function makeTriggers()
  MedChat.killTriggers()
  local ids = MedChat.triggerIds
  for _, ch in ipairs(MedChat.channels()) do
    local tab, all = MedChat.state(ch.key)
    if tab or all then
      local key = ch.key
      local function fire() MedChat.route(key) end
      for _, prefix in ipairs(ch.begins or {}) do
        ids[#ids + 1] = tempBeginOfLineTrigger(prefix, fire)
      end
      for _, pattern in ipairs(ch.regex or {}) do
        ids[#ids + 1] = tempRegexTrigger(pattern, fire)
      end
    end
  end
end

-- Adds and removes catalog tabs to match the switches. Tabs MedChat does not
-- know (anything else added to the EMCO) are left alone. A removed tab's
-- scrollback is lost; All keeps its copy.
local function syncTabs()
  local emco = MedChat.EMCOConsole
  local want = {}
  for _, name in ipairs(wantedTabs()) do want[name] = true end
  for _, ch in ipairs(MedChat.catalog) do
    if not want[ch.tab] and table.contains(emco.consoles, ch.tab) then
      emco:removeTab(ch.tab)
    end
  end
  -- each wanted tab goes after the catalog tabs before it, so the order
  -- holds whatever order they are switched on in
  local position = (table.contains(emco.consoles, allTabName()) and 1 or 0)
  for _, ch in ipairs(MedChat.channels()) do
    if want[ch.tab] then
      local at = table.index_of(emco.consoles, ch.tab)
      if at then
        position = at
      else
        position = position + 1
        if position > #emco.consoles then
          emco:addTab(ch.tab)
        else
          emco:addTab(ch.tab, position)
        end
        emco:disableTabLogging(ch.tab)
        if MedUI.options and MedUI.options.chatFontSize then
          pcall(emco.setFontSize, emco, tonumber(MedUI.options.chatFontSize) or 8)
        end
      end
    end
  end
end

-- the All filter: a tab whose channel is not to show in All is excluded
local function syncAllFilter()
  local emco = MedChat.EMCOConsole
  for _, ch in ipairs(MedChat.catalog) do
    if table.contains(emco.consoles, ch.tab) then
      local _, all = MedChat.state(ch.key)
      if all then emco:removeAllTabExclusion(ch.tab) else emco:addAllTabExclusion(ch.tab) end
    end
  end
end

--- Brings the tabs, the All filter and the triggers in line with the switches
function MedChat.apply()
  makeTriggers()
  if not MedChat.EMCOConsole then return end
  syncTabs()
  syncAllFilter()
end

--- Sets one of a channel's switches ("tab" or "all") and applies it
function MedChat.setChannel(key, field, on)
  if not byKey[key] or (field ~= "tab" and field ~= "all") then return end
  local tab, all = MedChat.state(key)
  if field == "tab" then tab = on and true or false else all = on and true or false end
  MedUI.options.chatChannels = MedUI.options.chatChannels or {}
  MedUI.options.chatChannels[key] = {tab = tab, all = all}
  MedUI.saveOptions(true)
  MedChat.apply()
end

function MedChat.toggleChannel(key, field)
  local tab, all = MedChat.state(key)
  MedChat.setChannel(key, field, not (field == "tab" and tab or field == "all" and all))
end

-- a channel by key, tab name or label, or a unique start of one
local function findChannel(name)
  name = string.lower(name or "")
  local hits = {}
  for _, ch in ipairs(MedChat.channels()) do
    local names = {ch.key, string.lower(ch.tab), string.lower(ch.label)}
    for _, n in ipairs(names) do
      if n == name then return ch end
    end
    for _, n in ipairs(names) do
      if n:sub(1, #name) == name then hits[#hits + 1] = ch break end
    end
  end
  if #hits == 1 then return hits[1] end
  return nil
end

local function onOff(on)
  return on and "<green>on<DeepSkyBlue>" or "<red>off<DeepSkyBlue>"
end

--- `medui channels`
function MedChat.listChannels()
  cecho("\n<DeepSkyBlue>MedUI chat channels:\n")
  for _, ch in ipairs(MedChat.channels()) do
    local tab, all = MedChat.state(ch.key)
    cecho(string.format("<DeepSkyBlue>  <yellow>%-10s<DeepSkyBlue> tab %s   in All %s\n",
      string.lower(ch.label), onOff(tab), onOff(all)))
  end
  cecho("<DeepSkyBlue>  '<yellow>medui channel <name> tab<DeepSkyBlue>' / '<yellow>medui channel <name> all<DeepSkyBlue>' to toggle, or the Options GUI\n")
end

--- `medui channel <name> tab|all`
function MedChat.channelCommand(name, field)
  local ch = findChannel(name)
  if not ch then
    cecho(string.format("\n<DeepSkyBlue>MedUI: no chat channel called '<yellow>%s<DeepSkyBlue>' (see '<yellow>medui channels<DeepSkyBlue>').\n", tostring(name)))
    return
  end
  MedChat.toggleChannel(ch.key, field)
  local tab, all = MedChat.state(ch.key)
  cecho(string.format("\n<DeepSkyBlue>MedUI: %s - tab %s, in All %s\n", ch.label, onOff(tab), onOff(all)))
  if MedUI.OptionsDialog and MedUI.OptionsDialog.refreshChannels then
    MedUI.OptionsDialog.refreshChannels()
  end
end

---------------------------------------------------------------------------------
-- The chat window
---------------------------------------------------------------------------------

-- Folder tabs: the selected tab is black like the chat text and opens into it
-- (EMCO puts the consoles right under the tab row), with a class-color
-- outline; the others sit 3px lower in dark gray. The tab text color comes
-- from EMCO's echo, so hover can only change the background.
local TAB_TEXT_ACTIVE   = "white"
local TAB_TEXT_INACTIVE = "#9a9aa8"
local TAB_STRIP_COLOR   = "#0e0e12"

local function tabTextInactive()
  return TAB_TEXT_INACTIVE
end

local function tabStripColor()
  return TAB_STRIP_COLOR
end

local function consoleColor()
  return "black"
end

local function activeTabCSS()
  return string.format([[
    QLabel { background-color: #000000; border: 1px solid %s; border-bottom: none;
             border-top-left-radius: 6px; border-top-right-radius: 6px;
             margin: 0px 1px 0px 1px; font-weight: bold; }]], MedUI.getTheme().accent)
end

local function inactiveTabCSS()
  return [[
    QLabel { background-color: #1e1e24; border: 1px solid #3a3a44; border-bottom: none;
             border-top-left-radius: 6px; border-top-right-radius: 6px;
             margin: 3px 1px 0px 1px; }
    QLabel:hover { background-color: #2a2a32; }]]
end

--- Re-applies the tab styles: after a theme change, and to an EMCO kept from
-- before a script reload (it was built with the options of that time).
function MedChat.restyleTabs()
  local emco = MedChat.EMCOConsole
  if not emco then return end
  emco.activeTabFGColor = TAB_TEXT_ACTIVE
  emco.inactiveTabFGColor = tabTextInactive()
  emco.activeTabCSS = activeTabCSS()
  emco.inactiveTabCSS = inactiveTabCSS()
  emco:setTabBoxColor(tabStripColor())
  emco:adjustTabBackgrounds()
  -- the consoles, and the gap around them
  if emco.consoleColor ~= consoleColor() then
    emco:setConsoleColor(consoleColor())
    -- text echoed from now on takes the new background (lines already there
    -- keep the one they were written with)
    for _, name in ipairs(emco.consoles) do
      local mc = emco.mc and emco.mc[name]
      if mc then pcall(resetFormat, mc.name) end
    end
  end
  pcall(emco.setConsoleContainerColor, emco, consoleColor())
  -- not emco:adjustTabNames(), which reads a misspelled field for the active color
  for _, name in ipairs(emco.consoles) do
    local tab = emco.tabs[name]
    if tab then
      tab:echo(name, name == emco.currentTab and TAB_TEXT_ACTIVE or tabTextInactive())
    end
  end
end

local function medieviaTabbedChat_InitMedChat()

  local EMCO = require("MedUI.emco")

  if MedChat.AdjCont and MedChat.AdjCont:get_width() == 0 then
    --cecho("\n<yellow>Found existing MedChat.AdjCont with 0 width, setting to nil and reinitializing...\n")
    MedChat.AdjCont = nil
    MedChat.EMCOConsole = nil
    if MedUI.Layout then MedUI.Layout.forget("chat") end
  end

  -- Classic (free-standing) chat container. In the docked layout
  -- (MedUI.Layout, Mudlet 5.0+) chat lives in a dock section instead and this
  -- is only built if the user switches back to classic.
  local function buildClassicChat()
    local cont = Adjustable.Container:new({
      name = "Medievia Chat",
      x = "-30.303%", y = "50%",  -- compensate for the border being width/3.3
      width = "30.303%",
      height = "50%",
      lockStyle = "border",
      adjLabelstyle = MedUI.themedAdjLabelStyle(),
      autoLoad = true,
      autoSave = true,
    })
    cont:setTitle("Medievia Chat")
    cont:connectToBorder("right")
    -- Respect the autoloaded hidden state: if the user closed the chat AdjCont
    -- via its X button last session, leave it closed (use `medui showall` to
    -- bring it back). The AdjCont is shown by default for fresh installs.
    if not cont.hidden then
      cont:show()
    end
    MedUI.applyMedUILockStyle(cont)
    if MedUI.persistOnClose then MedUI.persistOnClose(cont) end
    return cont
  end

  MedUI.Layout.register("chat", buildClassicChat)
  -- the chat window's right-click menu, wherever it lives (Layout.lua)
  if MedUI.Layout.addWindowMenuItem then
    MedUI.Layout.addWindowMenuItem("chat", "Channels...", function()
      local dialog = MedUI.OptionsDialog
      if dialog and not dialog.isOpen then dialog.open() end
    end)
  end
  MedChat.AdjCont = MedChat.AdjCont or MedUI.Layout.homeFor("chat")

  local consoles = {"All"}
  for _, name in ipairs(wantedTabs()) do consoles[#consoles + 1] = name end

  MedChat.EMCOConsole = MedChat.EMCOConsole or EMCO:new({
    name = "MedChat",
    x = "0",
    y = "0",
    width = "100%",
    height = "100%",
    allTab = true,
    allTabName = "All",
    gap = 2,
    consoleColor = consoleColor(),
    consoles = consoles,
    activeTabCSS = activeTabCSS(),
    inactiveTabCSS = inactiveTabCSS(),
    activeTabFGColor = TAB_TEXT_ACTIVE,
    inactiveTabFGColor = tabTextInactive(),
    tabBoxColor = tabStripColor(),
    fontSize=tonumber(MedUI.options.chatFontSize) or 8,
  }, MedChat.AdjCont)

  -- Disable file logging on all tabs
  MedChat.EMCOConsole:disableAllLogging()

  -- an EMCO kept from before a script reload still has its old tab styles
  MedChat.restyleTabs()

  -- tabs (for an EMCO kept from before a script reload), All filter, triggers
  MedChat.apply()
end


function MedChat.eventHandler(event, ...)

  if event == "sysMMCPChatMessage" or event == "sysMMCPMessage" then
    local where = target("mmcp")
    if not where then return end
    local trimmedStr = arg[2]:match("^%s*(.-)%s*$")
    stamp(where)
    MedChat.EMCOConsole:decho(where, ansi2decho(trimmedStr) .. "\n", false)

  elseif event == "sysUninstallPackage" and arg[1] == "MedUI" then
    stopNamedEventHandler("MedUI", "MedChat")
    MedChat.killTriggers()
  end
end

local mudletVersion = getMudletVersion()
if mudletVersion.major == 4 and mudletVersion.minor < 20 then
  registerNamedEventHandler("MedUI", "MedChatLegacy", "sysMMCPMessage", "MedChat.eventHandler")
end
registerNamedEventHandler("MedUI", "MedChat", "sysMMCPChatMessage", "MedChat.eventHandler")

-- Defer one tick so Qt drains its deleteLater queue (old TLabels from
-- before resetProfile) before any luaL_ref runs for our new callbacks.
-- probably not needed anymore after PTB fix
tempTimer(0, medieviaTabbedChat_InitMedChat)
