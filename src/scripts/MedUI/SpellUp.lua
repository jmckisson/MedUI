-- SpellUp: casts the spells on your list that you don't have (`spellup`),
-- one after another. The list is kept per character in
-- MedUI.options.spellup and edited with `spellup show|add|remove`.
--
-- Which buffs you have comes from GMCP (Char.Afflictions List/Add/Remove),
-- tracked here rather than read from the buff icons, which stop updating
-- while the gauges are off. A cast is done when the game adds its
-- affliction; text triggers are used only for the ways a cast fails, and
-- only while a run is going. A run that hears nothing back for a while
-- stops and says so, so `spellup` can't be left thinking it is still busy.
--
-- A run that stops early (an interruption, `spellup stop`, the watchdog)
-- keeps nothing: `spellup` again casts whatever is still missing.

MedUI = MedUI or {}
MedUI.SpellUp = MedUI.SpellUp or {}
local S = MedUI.SpellUp

-- seconds to wait for word on a cast before giving up on the run
S.TIMEOUT = 15

-- lowercase affliction name -> true, for every affliction you have
S.has = S.has or {}
-- whether a whole list has come in since connecting; until then a run
-- casts every spell on the list
S.listKnown = S.listKnown or false

local function say(msg)
  cecho("\n<DeepSkyBlue>SpellUp: " .. msg .. "\n")
end

local function spells()
  return (MedUI.options and MedUI.options.spellup) or {}
end

-- Spell names are kept in lowercase everywhere (the list, the run, S.has),
-- so table.index_of/table.contains compare them as they are; GMCP's names
-- are lowercased as they come in.
local function ready()
  if MedUI._optionsLoaded and MedUI.options then
    if type(MedUI.options.spellup) ~= "table" then MedUI.options.spellup = {} end
    local list = MedUI.options.spellup
    for i, s in ipairs(list) do list[i] = tostring(s):lower() end
    return true
  end
  say("MedUI is still starting up, try again once you are connected.")
  return false
end

local function trim(s)
  return ((s or ""):gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s+", " "))
end

local function castCommand(spell)
  -- the game matches the spell's words itself, as for a click on a buff icon
  return "cast " .. spell .. " me"
end

-- A spell's name as shown: each word capitalized
local function pretty(spell)
  return (spell:gsub("(%a)([%w']*)", function(a, b) return a:upper() .. b end))
end

---------------------------------------------------------------------------------
-- Spell names
---------------------------------------------------------------------------------

-- The buffs MedUI knows by name (MedUI.affTable keys), debuffs left out
local function knownSpells()
  local names = {}
  for name, short in pairs(MedUI.affTable or {}) do
    local v = MedUI.buffIconTable and MedUI.buffIconTable[short]
    if not (v and v.buffType == "debuff") then names[#names + 1] = name end
  end
  table.sort(names)
  return names
end

-- Whether each word typed starts the matching word of name ("detect i" for
-- "Detect Invisibility")
local function abbreviates(typed, name)
  local words = {}
  for w in name:lower():gmatch("%S+") do words[#words + 1] = w end
  local i = 0
  for w in typed:gmatch("%S+") do
    i = i + 1
    if not words[i] or words[i]:sub(1, #w) ~= w then return false end
  end
  return i > 0
end

-- How many letters must change (added, removed or replaced) to turn a into b
local function distance(a, b)
  local prev = {}
  for j = 0, #b do prev[j] = j end
  for i = 1, #a do
    local cur = {[0] = i}
    for j = 1, #b do
      local cost = a:byte(i) == b:byte(j) and 0 or 1
      cur[j] = math.min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + cost)
    end
    prev = cur
  end
  return prev[#b]
end

--- The known buffs closest to a name that matched none ("levitation" for
-- Levitate): those fewest letters away, as a whole name or as the start of
-- one ("detct" for Detect ...), if that is few enough to be a slip
function S.closest(typed)
  typed = trim(typed):lower()
  local best, found = math.max(2, math.floor(#typed / 3)) + 1, {}
  for _, name in ipairs(knownSpells()) do
    local l = name:lower()
    local d = math.min(distance(typed, l), distance(typed, l:sub(1, #typed)))
    if d < best then
      best, found = d, {name}
    elseif d == best then
      found[#found + 1] = name
    end
  end
  return found
end

local function orList(names)
  if #names <= 1 then return names[1] or "" end
  return table.concat(names, ", ", 1, #names - 1) .. " or " .. names[#names]
end

--- The name to keep for a spell as typed, in lowercase: a known buff's
-- full name, from its full name or an abbreviation of it, or the words as
-- typed when no known buff matches. nil and the candidates when it could
-- be several.
function S.resolve(typed)
  typed = trim(typed):lower()
  if typed == "" then return nil end
  local matches = {}
  for _, name in ipairs(knownSpells()) do
    if name:lower() == typed then return typed end
    if abbreviates(typed, name) then matches[#matches + 1] = name end
  end
  if #matches == 1 then return matches[1]:lower() end
  if #matches > 1 then return nil, matches end
  return typed, nil, true
end

local function hasSpell(spell)
  return S.has[spell] == true
end

---------------------------------------------------------------------------------
-- A run
---------------------------------------------------------------------------------

S.queue = S.queue or {}
-- spells that wore off during the run and went back in the queue: once each,
-- or two spells that end each other would be cast for ever
S.requeued = S.requeued or {}
S.triggers = S.triggers or {}

local function killTriggers()
  for _, id in ipairs(S.triggers) do killTrigger(id) end
  S.triggers = {}
end

local function killWatchdog()
  if S.timer then killTimer(S.timer) end
  S.timer = nil
end

local function armWatchdog()
  killWatchdog()
  S.timer = tempTimer(S.TIMEOUT, function()
    S.timer = nil
    S.onTimeout()
  end)
end

--- Ends a run, with a message (none when quiet)
function S.finish(msg)
  killTriggers()
  killWatchdog()
  S.running = false
  S.current = nil
  S.queue = {}
  S.requeued = {}
  if msg then say(msg) end
end

-- How many spells a run still had to cast, the one being cast included
local function leftCount()
  return #S.queue + (S.current and 1 or 0)
end

local function leftText()
  local names = {}
  if S.current then names[1] = pretty(S.current) end
  for _, s in ipairs(S.queue) do names[#names + 1] = pretty(s) end
  return table.concat(names, ", ")
end

local function castCurrent()
  send(castCommand(S.current))
  armWatchdog()
end

local function castNext()
  S.current = table.remove(S.queue, 1)
  if not S.current then
    -- one that wore off again after its second cast
    local lost = {}
    for _, s in ipairs(spells()) do
      if S.requeued[s] and not S.has[s] then lost[#lost + 1] = pretty(s) end
    end
    if #lost > 0 then
      S.finish(string.format("done, but <yellow>%s<DeepSkyBlue> wore off again.", table.concat(lost, ", ")))
    else
      S.finish("<green>done spelling up!")
    end
    return
  end
  castCurrent()
end

-- A run stopped before its end: says why and what is left
local function interrupted(reason)
  local n = leftCount()
  local left = leftText()
  S.finish(string.format("stopped, %s. <yellow>%d<DeepSkyBlue> left (%s): type <yellow>spellup<DeepSkyBlue> to cast %s.",
    reason, n, left, n == 1 and "it" or "them"))
end

function S.onFumble()
  if not (S.running and S.current) then return end
  castCurrent()
end

function S.onTimeout()
  if not S.running then return end
  interrupted(string.format("no word from the game on %s after %d seconds",
    S.current and pretty(S.current) or "a spell", S.TIMEOUT))
end

-- The ways a cast fails, watched only while a run is going
S.failures = {
  {pattern = "^You fumble",              fumble = true},
  {pattern = "^The battle distracts you", reason = "you are fighting"},
  {pattern = "^You have to stand up",    reason = "you have to stand up"},
  {pattern = "^That is impossible",      reason = "the game says that is impossible"},
}

local function makeTriggers()
  killTriggers()
  for _, f in ipairs(S.failures) do
    local id = tempRegexTrigger(f.pattern, function()
      if not S.running then return end
      if f.fumble then
        S.onFumble()
      else
        interrupted(f.reason)
      end
    end)
    table.insert(S.triggers, id)
  end
end

--- `spellup`: casts the spells on the list that you don't have. Does
-- nothing while a run is going.
function S.start()
  if S.running then return end
  if not ready() then return end
  local list = spells()
  if #list == 0 then
    say("no spells on your list yet. Add them with <yellow>spellup add <spell>[, <spell>...]")
    return
  end
  local queue = {}
  for _, spell in ipairs(list) do
    if not (S.listKnown and hasSpell(spell)) then table.insert(queue, spell) end
  end
  if #queue == 0 then
    say("<green>every spell on your list is up.")
    return
  end
  S.queue = queue
  S.running = true
  makeTriggers()
  castNext()
end

--- `spellup stop`
function S.stop()
  if not S.running then
    say("not spelling up.")
    return
  end
  interrupted("as you asked")
end

---------------------------------------------------------------------------------
-- GMCP
---------------------------------------------------------------------------------

function S.onAfflictionAdd()
  local added = gmcp.Char and gmcp.Char.Afflictions and gmcp.Char.Afflictions.Add
  if type(added) ~= "table" or type(added.name) ~= "string" then return end
  local name = added.name:lower()
  S.has[name] = true
  if not S.running then return end
  if S.current == name then
    castNext()
  else
    -- a spell still to come landed some other way (a groupmate cast it)
    local i = table.index_of(S.queue, name)
    if i then table.remove(S.queue, i) end
  end
end

function S.onAfflictionRemove()
  local removed = gmcp.Char and gmcp.Char.Afflictions and gmcp.Char.Afflictions.Remove
  if type(removed) ~= "string" then return end
  local name = removed:lower()
  S.has[name] = nil
  if not S.running then return end
  -- one of yours wore off during the run: it goes on the end of it, once
  if table.contains(spells(), name) and S.current ~= name and not table.contains(S.queue, name)
      and not S.requeued[name] then
    S.requeued[name] = true
    table.insert(S.queue, name)
  end
end

function S.onAfflictionsList()
  local list = gmcp.Char and gmcp.Char.Afflictions and gmcp.Char.Afflictions.List
  local entries = type(list) == "table" and list.afflictions
  if type(entries) ~= "table" then return end
  local has = {}
  for _, entry in ipairs(entries) do
    if type(entry) == "table" and type(entry.name) == "string" then
      has[entry.name:lower()] = true
    end
  end
  S.has = has
  S.listKnown = true
  if not S.running then return end
  for i = #S.queue, 1, -1 do
    if hasSpell(S.queue[i]) then table.remove(S.queue, i) end
  end
  -- the one being cast was up already: the game may not add it again
  if S.current and hasSpell(S.current) then castNext() end
end

-- A new connection: what you had is forgotten until the next whole list
function S.onConnection()
  S.has = {}
  S.listKnown = false
  if S.running then S.finish() end
end

function S.onDisconnection()
  if S.running then S.finish() end
end

function S.onUninstall(_, name)
  if name ~= "MedUI" then return end
  S.finish()
  for _, h in ipairs({"MedSpellUpAdd", "MedSpellUpRemove", "MedSpellUpList",
                      "MedSpellUpConnect", "MedSpellUpDisconnect", "MedSpellUpUninstall"}) do
    stopNamedEventHandler("MedUI", h)
  end
end

---------------------------------------------------------------------------------
-- The list
---------------------------------------------------------------------------------

--- `spellup show`
function S.show()
  if not ready() then return end
  local list = spells()
  if #list == 0 then
    say("no spells on your list yet. Add them with <yellow>spellup add <spell>[, <spell>...]")
    return
  end
  cecho("\n<DeepSkyBlue>SpellUp spells, cast in this order:\n")
  for i, spell in ipairs(list) do
    local mark
    if not S.listKnown then
      mark = "<gray>?"
    elseif hasSpell(spell) then
      mark = "<green>up"
    else
      mark = "<red>missing"
    end
    cecho(string.format("<DeepSkyBlue>  %2d. <yellow>%-24s %s\n", i, pretty(spell), mark))
  end
  if S.running then
    cecho(string.format("<DeepSkyBlue>  Spelling up now: %s\n", leftText()))
  end
end

--- `spellup add <spell>[, <spell>...]`
function S.add(arg)
  if not ready() then return end
  local list = spells()
  local added = {}
  for part in (arg or ""):gmatch("[^,]+") do
    local typed = trim(part)
    -- in quotes: added as typed, for a spell MedUI doesn't know
    local quoted = typed:match('^"(.*)"$') or typed:match("^'(.*)'$")
    if quoted then typed = trim(quoted) end
    if typed ~= "" then
      local name, choices, unknown
      if quoted then
        name = typed:lower()
        unknown = true
        for _, k in ipairs(knownSpells()) do
          if k:lower() == name then unknown = false end
        end
      else
        name, choices, unknown = S.resolve(typed)
      end
      if not name then
        say(string.format("'<yellow>%s<DeepSkyBlue>' could be %s. Type more of it.", typed, orList(choices or {})))
      elseif unknown and not quoted then
        local near = S.closest(typed)
        local hint = #near > 0 and string.format(" Did you mean <yellow>%s<DeepSkyBlue>?", orList(near)) or ""
        say(string.format("'<yellow>%s<DeepSkyBlue>' isn't a buff MedUI knows.%s To add it as typed anyway: <yellow>spellup add \"%s\"",
          typed, hint, typed))
      elseif table.contains(list, name) then
        say(string.format("<yellow>%s<DeepSkyBlue> is on your list already.", pretty(name)))
      else
        table.insert(list, name)
        added[#added + 1] = pretty(name)
        if unknown then
          say(string.format("'<yellow>%s<DeepSkyBlue>' isn't a buff MedUI knows, so a cast of it counts as done only when the game adds an affect with that name.", pretty(name)))
        end
      end
    end
  end
  if #added == 0 then
    if trim(arg) == "" then say("<yellow>spellup add <spell>[, <spell>...]") end
    return
  end
  MedUI.saveOptions(true)
  say("added " .. table.concat(added, ", ") .. ".")
end

--- `spellup remove <spell or number>`
function S.remove(arg)
  if not ready() then return end
  local list = spells()
  arg = trim(arg)
  if arg == "" then
    say("<yellow>spellup remove <spell or number><DeepSkyBlue> (see <yellow>spellup show<DeepSkyBlue>)")
    return
  end
  -- its number, its name, or the start of the words of one on the list
  local typed = arg:lower()
  local i = tonumber(arg) or table.index_of(list, typed)
  if not i then
    local matches = {}
    for n, spell in ipairs(list) do
      if abbreviates(typed, spell) then matches[#matches + 1] = n end
    end
    if #matches > 1 then
      local names = {}
      for _, n in ipairs(matches) do names[#names + 1] = pretty(list[n]) end
      say(string.format("'<yellow>%s<DeepSkyBlue>' could be %s. Type more of it.", arg, table.concat(names, ", ")))
      return
    end
    i = matches[1]
  end
  if not (i and list[i]) then
    say(string.format("'<yellow>%s<DeepSkyBlue>' isn't on your list (see <yellow>spellup show<DeepSkyBlue>).", arg))
    return
  end
  local spell = table.remove(list, i)
  MedUI.saveOptions(true)
  -- a run going drops it too
  local q = table.index_of(S.queue, spell)
  if q then table.remove(S.queue, q) end
  say("removed " .. pretty(spell) .. ".")
end

local function usage()
  cecho("\n<DeepSkyBlue>SpellUp commands:\n")
  for _, row in ipairs(S.helpRows) do
    cecho(string.format("<DeepSkyBlue>  <yellow>%-27s<DeepSkyBlue> %s\n", row[1], row[2]))
  end
end

-- (also listed by `medui help`)
S.helpRows = {
  {"spellup",                   "Cast the spells on your list that you don't have"},
  {"spellup show",              "List your spells, in casting order, and which are up"},
  {"spellup add <spell>[, ...]", "Add spells (short forms work: detect i, lev)"},
  {"spellup remove <spell|#>",  "Remove a spell, by name or its number in the list"},
  {"spellup stop",              "Stop spelling up"},
}

--- The `spellup` alias: no argument starts a run
function S.command(arg)
  arg = trim(arg)
  local cmd, rest = arg:match("^(%S+)%s*(.*)$")
  cmd = cmd and cmd:lower()
  if not cmd then
    S.start()
  elseif cmd == "show" or cmd == "list" then
    S.show()
  elseif cmd == "add" then
    S.add(rest)
  elseif cmd == "remove" or cmd == "rem" or cmd == "del" then
    S.remove(rest)
  elseif cmd == "stop" then
    S.stop()
  else
    usage()
  end
end

---------------------------------------------------------------------------------

-- A re-saved script (or reinstall) ends any run the old copy left going
S.finish()

registerNamedEventHandler("MedUI", "MedSpellUpAdd",        "gmcp.Char.Afflictions.Add",    "MedUI.SpellUp.onAfflictionAdd")
registerNamedEventHandler("MedUI", "MedSpellUpRemove",     "gmcp.Char.Afflictions.Remove", "MedUI.SpellUp.onAfflictionRemove")
registerNamedEventHandler("MedUI", "MedSpellUpList",       "gmcp.Char.Afflictions.List",   "MedUI.SpellUp.onAfflictionsList")
registerNamedEventHandler("MedUI", "MedSpellUpConnect",    "sysConnectionEvent",           "MedUI.SpellUp.onConnection")
registerNamedEventHandler("MedUI", "MedSpellUpDisconnect", "sysDisconnectionEvent",        "MedUI.SpellUp.onDisconnection")
registerNamedEventHandler("MedUI", "MedSpellUpUninstall",  "sysUninstallPackage",          "MedUI.SpellUp.onUninstall")
