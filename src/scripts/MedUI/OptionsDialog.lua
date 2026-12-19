MedUI = MedUI or {}
MedUI.OptionsDialog = MedUI.OptionsDialog or {}

local Dialog = MedUI.OptionsDialog
Dialog.isOpen = false
Dialog.rows = Dialog.rows or {}

local TITLE_HEIGHT = 44
local ROW_HEIGHT = 38
local COLUMNS_ROW_HEIGHT = 88
local CHANNELS_ROW_HEIGHT = 86
local ROWS_TOP = TITLE_HEIGHT + 14
local SIDE_PAD = 18

-- Two columns of section boxes (MedUI.optionSections), each a heading over
-- its option rows and any extra rows
local COL_W = 490
local COL_GAP = 14
local DIALOG_WIDTH = SIDE_PAD * 2 + COL_W * 2 + COL_GAP
local SECTION_HEAD = 28
local SECTION_BOTTOM = 4
local SECTION_GAP = 10
local ROW_X = 8
local ROW_W = COL_W - ROW_X * 2

-- The dialog's own rows, the ones not in MedUI.optionsList, and their heights
local EXTRA_HEIGHT = {
  chatChannels = CHANNELS_ROW_HEIGHT,
  mpColumns = COLUMNS_ROW_HEIGHT,
  theme = ROW_HEIGHT,
  customColor = ROW_HEIGHT,
}

-- Which column each section goes in, and the extra rows under its options.
-- A section missing here goes in whichever column is shorter.
local PLACEMENT = {
  gauges    = {column = 1},
  map       = {column = 1},
  chat      = {column = 1, extras = {"chatChannels"}},
  multiplay = {column = 2, extras = {"mpColumns"}},
  layout    = {column = 2, extras = {"theme", "customColor"}},
}

-- Every section with its options, extras, column, and natural position
-- (x, y, height) on the panel; and the height of the taller column
local function layoutSections()
  local placed, colH = {}, {0, 0}
  for _, s in ipairs(MedUI.optionSections or {}) do
    local opts = {}
    for _, opt in ipairs(MedUI.optionsList or {}) do
      if opt.section == s.key then opts[#opts + 1] = opt end
    end
    local place = PLACEMENT[s.key] or {}
    local extras = place.extras or {}
    local h = SECTION_HEAD + #opts * ROW_HEIGHT + SECTION_BOTTOM
    for _, e in ipairs(extras) do h = h + EXTRA_HEIGHT[e] end
    local col = place.column or (colH[1] <= colH[2] and 1 or 2)
    local y = colH[col] > 0 and colH[col] + SECTION_GAP or 0
    colH[col] = y + h
    placed[#placed + 1] = {
      key = s.key, label = s.label, options = opts, extras = extras,
      x = SIDE_PAD + (col - 1) * (COL_W + COL_GAP), y = ROWS_TOP + y, height = h,
    }
  end
  return placed, math.max(colH[1], colH[2])
end

-- The About Medievia / Other Medievia Packages buttons under the columns
local FOOTER_HEIGHT = 30

-- Tall enough for the taller column and the footer, with the same margin
-- below as above
local function dialogHeight()
  local _, h = layoutSections()
  return ROWS_TOP + h + SECTION_GAP + FOOTER_HEIGHT + 14
end

-- The dialog's size relative to its natural one (the pixel sizes above).
-- Every position, size and font goes through px()/pt(), so the whole dialog
-- scales together. You choose it by dragging the bottom-right corner (saved
-- as options.optionsDialogScale); it shrinks further when it would not fit
-- the Mudlet window.
local MIN_SCALE, MAX_SCALE = 0.5, 1.5
local GRIP = 12
local S = 1
local function px(n) return math.floor(n * S + 0.5) end
local function pt(n) return math.max(6, math.floor(n * S + 0.5)) end

local function panelCSS(t)
  return string.format([[
    background-color: qlineargradient(x1:0, y1:0, x2:0, y2:1,
      stop:0 rgba(38, 38, 44, 245), stop:1 rgba(22, 22, 26, 245));
    border: 2px solid %s;
    border-radius: 10px;
  ]], t.accent)
end

local function backdropCSS()
  return [[background-color: rgba(0, 0, 0, 140);]]
end

local function titleCSS(t)
  return string.format([[
    background-color: qlineargradient(x1:0, y1:0, x2:0, y2:1,
      stop:0 %s, stop:1 %s);
    border-top-left-radius: 8px;
    border-top-right-radius: 8px;
    border-bottom: 1px solid %s;
  ]], t.accentMid, t.accentDark, t.accent)
end

local function sectionCSS(t)
  return string.format([[
    background-color: rgba(255, 255, 255, 4);
    border: 1px solid %s;
    border-radius: 8px;
  ]], t.accent)
end

local function rowCSS()
  return [[
    background-color: rgba(255, 255, 255, 8);
    border: 1px solid rgba(255, 255, 255, 20);
    border-radius: 6px;
  ]]
end

local function toggleOnCSS()
  return [[
    background-color: qlineargradient(x1:0, y1:0, x2:0, y2:1,
      stop:0 #2e8b2e, stop:1 #1f5f1f);
    border: 1px solid #7fdc7f;
    border-radius: 5px;
  ]]
end

local function toggleOnHoverCSS()
  return [[
    background-color: qlineargradient(x1:0, y1:0, x2:0, y2:1,
      stop:0 #38a738, stop:1 #267326);
    border: 1px solid #a0f0a0;
    border-radius: 5px;
  ]]
end

local function toggleOffCSS()
  return [[
    background-color: qlineargradient(x1:0, y1:0, x2:0, y2:1,
      stop:0 #6e1f1f, stop:1 #3e0d0d);
    border: 1px solid #c46666;
    border-radius: 5px;
  ]]
end

local function toggleOffHoverCSS()
  return [[
    background-color: qlineargradient(x1:0, y1:0, x2:0, y2:1,
      stop:0 #8a2a2a, stop:1 #501212);
    border: 1px solid #e08585;
    border-radius: 5px;
  ]]
end

local function stepperButtonCSS()
  return [[
    background-color: qlineargradient(x1:0, y1:0, x2:0, y2:1,
      stop:0 #4a4a55, stop:1 #2a2a30);
    border: 1px solid #8a8a96;
    border-radius: 5px;
  ]]
end

local function stepperButtonHoverCSS()
  return [[
    background-color: qlineargradient(x1:0, y1:0, x2:0, y2:1,
      stop:0 #5e5e6c, stop:1 #38384a);
    border: 1px solid #b0b0c0;
    border-radius: 5px;
  ]]
end

local function disabledButtonCSS()
  return [[
    background-color: rgba(255, 255, 255, 10);
    border: 1px solid rgba(255, 255, 255, 30);
    border-radius: 5px;
  ]]
end

local function valueDisplayCSS()
  return [[
    background-color: rgba(0, 0, 0, 120);
    border: 1px solid rgba(255, 255, 255, 40);
    border-radius: 5px;
  ]]
end

local function closeXCSS()
  return string.format([[
    background-color: transparent;
    border: 1px solid transparent;
    border-radius: %dpx;
  ]], px(14))
end

local function closeXHoverCSS()
  return string.format([[
    background-color: rgba(255, 60, 60, 180);
    border: 1px solid #ffaaaa;
    border-radius: %dpx;
  ]], px(14))
end

-- the resize grip: a small triangle in the bottom-right corner
local function gripCSS(t)
  return string.format([[
    background-color: qlineargradient(x1:0, y1:0, x2:1, y2:1,
      stop:0 transparent, stop:0.5 transparent, stop:0.51 %s, stop:1 %s);
  ]], t.accent, t.accent)
end

local function swatchCSS(hex)
  return string.format([[
    background-color: %s;
    border: 1px solid rgba(255, 255, 255, 80);
    border-radius: 4px;
  ]], hex)
end

local function cmdLineCSS(t)
  return string.format([[QLineEdit {
    background-color: rgba(0, 0, 0, 160);
    color: #ffffff;
    border: 1px solid %s;
    border-radius: 4px;
    padding: %dpx %dpx;
    font-family: 'Bitstream Vera Sans';
    font-size: %dpt;
  }]], t.accent, px(2), px(6), pt(10))
end

local function htmlLabel(text, sizePt, color, align, bold)
  sizePt = sizePt or 10
  color = color or "#e6e6e6"
  align = align or "left"
  local weight = bold and "font-weight: bold;" or ""
  local style = string.format(
    "font-family: 'Bitstream Vera Sans'; color: %s; font-size: %dpt; %s",
    color, pt(sizePt), weight)
  return string.format([[<div align="%s" style="%s">%s</div>]], align, style, text)
end

-- Hover help for the dialog's own rows; the option rows use each option's
-- `tooltip` from MedUI.optionsList
local TIPS = {
  chatChannels = "Own tab: the channel gets its own tab in the Chat window. In All: it also shows in the All tab.",
  mpColumns = "Choose which columns the MultiPlay Stats window shows. Green: shown. Red: hidden.",
  theme = "The color of MedUI's window borders and titles. The arrows step through the class colors and Custom.",
  customColor = "Type a color as #RRGGBB and press Enter to use it as the Custom theme.",
}

-- From now on the label's stylesheets, its hover restyles included, carry
-- the solid tooltip style (MedUI.withTooltipCSS); the tooltip is otherwise
-- drawn with the label's own translucent background
local function solidTooltip(label)
  if label._solidTooltip or not MedUI.withTooltipCSS then return end
  label._solidTooltip = true
  local set = label.setStyleSheet
  label.setStyleSheet = function(self, css)
    return set(self, MedUI.withTooltipCSS(css or self.stylesheet))
  end
  if label.stylesheet then label:setStyleSheet(label.stylesheet) end
end

-- Puts the tip on every label given: a row and each label on it, since the
-- label under the mouse is the one whose tip shows
local function setTip(tip, ...)
  if not tip then return end
  for i = 1, select("#", ...) do
    local l = select(i, ...)
    if l then
      solidTooltip(l)
      pcall(l.setToolTip, l, tip)
    end
  end
end

local function columnTip(col, visible)
  return string.format(visible and "%s column: shown (click to hide)" or "%s column: hidden (click to show)", col.label)
end

local function applyChange(option)
  if option.onChange then option.onChange() end
  MedUI.reconfigure()
  MedUI.saveOptions(true)
end

function Dialog.onToggle(key)
  MedUI.options[key] = not MedUI.options[key]
  local options = MedUI.optionsList
  for _, opt in ipairs(options) do
    if opt.key == key then applyChange(opt) break end
  end
  Dialog.refreshRow(key)
end

function Dialog.onStep(key, delta)
  local current = tonumber(MedUI.options[key]) or 0
  local options = MedUI.optionsList
  local optMin, optMax = 6, 24
  local opt
  for _, o in ipairs(options) do
    if o.key == key then
      opt = o
      optMin = o.min or optMin
      optMax = o.max or optMax
      break
    end
  end
  local newVal = current + delta
  if newVal < optMin then newVal = optMin end
  if newVal > optMax then newVal = optMax end
  MedUI.options[key] = newVal
  if opt then applyChange(opt) end
  Dialog.refreshRow(key)
end

function Dialog.refreshRow(key)
  local row = Dialog.rows[key]
  if not row then return end
  if row.type == "toggle" then
    local on = MedUI.options[key] and true or false
    row.toggle:setStyleSheet(on and toggleOnCSS() or toggleOffCSS())
    row.toggle.onState = on
    row.toggle:echo(htmlLabel(on and "ON" or "OFF", 9, "#ffffff", "center", true))
  elseif row.type == "value" then
    row.valueLabel:echo(htmlLabel(tostring(MedUI.options[key]), 10, "#ffffff", "center", true))
  end
end

function Dialog.onThemeStep(delta)
  local order = MedUI.themeOrder
  local current = MedUI.options.theme or "warrior"
  local idx = 1
  for i, k in ipairs(order) do if k == current then idx = i break end end
  idx = ((idx - 1 + delta) % #order) + 1
  MedUI.options.theme = order[idx]
  MedUI.saveOptions(true)
  MedUI.applyThemeToAllAdjContainers()
  Dialog.reopen()
end

function Dialog.onColorSubmit(text)
  local hex = MedUI.normalizeHex(text)
  if not hex then
    cecho(string.format("\n<red>MedUI: '%s' is not a valid hex color (expected #RRGGBB)\n", tostring(text)))
    Dialog.reopen()
    return
  end
  MedUI.options.customColor = hex
  MedUI.options.theme = "custom"
  MedUI.saveOptions(true)
  MedUI.applyThemeToAllAdjContainers()
  Dialog.reopen()
end

local function setHoverable(label, normalCSS, hoverCSS)
  label:setStyleSheet(normalCSS)
  label:setOnEnter(function()
    if label.onState then
      label:setStyleSheet(toggleOnHoverCSS())
    elseif label.onState == false then
      label:setStyleSheet(toggleOffHoverCSS())
    else
      label:setStyleSheet(hoverCSS)
    end
  end)
  label:setOnLeave(function()
    if label.onState then
      label:setStyleSheet(toggleOnCSS())
    elseif label.onState == false then
      label:setStyleSheet(toggleOffCSS())
    else
      label:setStyleSheet(normalCSS)
    end
  end)
end

-- Row builders take and return natural (unscaled) sizes, and scale them
-- with px() as they place things
local function buildBaseRow(parent, y, key, label, tip)
  local rowBgHeight = ROW_HEIGHT - 6
  local ctlHeight = 20
  local ctlY = math.floor((rowBgHeight - ctlHeight) / 2)

  local rowBg = Geyser.Label:new({
    name = "MedUIOptRow_" .. key,
    x = px(ROW_X), y = px(y),
    width = px(ROW_W), height = px(rowBgHeight),
  }, parent)
  rowBg:setStyleSheet(rowCSS())

  -- clear of the widest controls (the theme row's, ~166px from the right)
  local nameLabel = Geyser.Label:new({
    name = "MedUIOptName_" .. key,
    x = px(12), y = 0,
    width = px(ROW_W - 180), height = "100%",
  }, rowBg)
  nameLabel:setStyleSheet([[
    background-color: transparent;
    qproperty-alignment: 'AlignVCenter | AlignLeft';
    padding-left: 4px;
  ]])
  nameLabel:echo(htmlLabel(label, 10, "#e6e6e6", "left", false))
  setTip(tip, rowBg, nameLabel)

  return rowBg, rowBgHeight, ctlHeight, ctlY
end

local function buildThemeRow(parent, y)
  local row = {type = "theme", key = "theme"}
  local rowBg, _, ctlHeight, ctlY = buildBaseRow(parent, y, "theme", "Color Theme", TIPS.theme)

  local btnW = 22
  local swatchW = 16
  local nameW = 86
  local groupW = btnW + swatchW + 4 + nameW + 4 + btnW
  local startX = -(groupW + 12)

  local prev = Geyser.Label:new({
    name = "MedUIOptThemePrev",
    x = px(startX), y = px(ctlY),
    width = px(btnW), height = px(ctlHeight),
  }, rowBg)
  prev:echo(htmlLabel("&#9664;", 9, "#ffffff", "center", true))
  prev:setClickCallback("MedUI.OptionsDialog.onThemeStep", -1)
  setHoverable(prev, stepperButtonCSS(), stepperButtonHoverCSS())

  local theme = MedUI.getTheme()

  local swatch = Geyser.Label:new({
    name = "MedUIOptThemeSwatch",
    x = px(startX + btnW + 4), y = px(ctlY + 2),
    width = px(swatchW), height = px(ctlHeight - 4),
  }, rowBg)
  swatch:setStyleSheet(swatchCSS(theme.accent))

  local nameLabel = Geyser.Label:new({
    name = "MedUIOptThemeName",
    x = px(startX + btnW + 4 + swatchW + 4), y = px(ctlY),
    width = px(nameW), height = px(ctlHeight),
  }, rowBg)
  nameLabel:setStyleSheet(valueDisplayCSS())
  nameLabel:echo(htmlLabel(theme.label, 10, "#ffffff", "center", true))

  local next_ = Geyser.Label:new({
    name = "MedUIOptThemeNext",
    x = px(startX + btnW + 4 + swatchW + 4 + nameW + 4), y = px(ctlY),
    width = px(btnW), height = px(ctlHeight),
  }, rowBg)
  next_:echo(htmlLabel("&#9654;", 9, "#ffffff", "center", true))
  next_:setClickCallback("MedUI.OptionsDialog.onThemeStep", 1)
  setHoverable(next_, stepperButtonCSS(), stepperButtonHoverCSS())
  setTip(TIPS.theme, prev, swatch, nameLabel, next_)

  return row
end

local function buildColorRow(parent, y)
  local row = {type = "color", key = "customColor"}
  local rowBg, _, ctlHeight, ctlY = buildBaseRow(parent, y, "customColor", "Custom Color (hex)", TIPS.customColor)

  local swatchW = 16
  local inputW = 110
  local groupW = swatchW + 4 + inputW
  local startX = -(groupW + 12)

  local theme = MedUI.getTheme()
  local current = MedUI.normalizeHex(MedUI.options.customColor) or "#8b1a1a"

  local swatch = Geyser.Label:new({
    name = "MedUIOptColorSwatch",
    x = px(startX), y = px(ctlY + 2),
    width = px(swatchW), height = px(ctlHeight - 4),
  }, rowBg)
  swatch:setStyleSheet(swatchCSS(current))
  setTip(TIPS.customColor, swatch)

  local input = Geyser.CommandLine:new({
    name = "MedUIOptColorInput",
    x = px(startX + swatchW + 4), y = px(ctlY),
    width = px(inputW), height = px(ctlHeight),
  }, rowBg)
  input:setStyleSheet(cmdLineCSS(theme))
  input:print(current)
  input:setAction("MedUI.OptionsDialog.onColorSubmit")

  row.input = input
  return row
end

local function buildRow(parent, y, option)
  local row = {type = option.type, key = option.key}
  local rowBg, _, ctlHeight, ctlY = buildBaseRow(parent, y, option.key, option.label, option.tooltip)

  if option.type == "toggle" then
    local on = MedUI.options[option.key] and true or false
    local toggleW = 64
    local toggle = Geyser.Label:new({
      name = "MedUIOptToggle_" .. option.key,
      x = px(-(toggleW + 12)), y = px(ctlY),
      width = px(toggleW), height = px(ctlHeight),
    }, rowBg)
    toggle:setStyleSheet(on and toggleOnCSS() or toggleOffCSS())
    toggle.onState = on
    toggle:echo(htmlLabel(on and "ON" or "OFF", 9, "#ffffff", "center", true))
    toggle:setClickCallback("MedUI.OptionsDialog.onToggle", option.key)
    toggle:setOnEnter(function()
      toggle:setStyleSheet(toggle.onState and toggleOnHoverCSS() or toggleOffHoverCSS())
    end)
    toggle:setOnLeave(function()
      toggle:setStyleSheet(toggle.onState and toggleOnCSS() or toggleOffCSS())
    end)
    setTip(option.tooltip, toggle)
    row.toggle = toggle
  elseif option.type == "value" then
    local btnW = 26
    local valW = 42
    local groupW = btnW + valW + btnW + 4
    local startX = -(groupW + 12)

    local minus = Geyser.Label:new({
      name = "MedUIOptMinus_" .. option.key,
      x = px(startX), y = px(ctlY),
      width = px(btnW), height = px(ctlHeight),
    }, rowBg)
    minus:echo(htmlLabel("&#8722;", 11, "#ffffff", "center", true))
    minus:setClickCallback("MedUI.OptionsDialog.onStep", option.key, -1)
    setHoverable(minus, stepperButtonCSS(), stepperButtonHoverCSS())

    local valueLabel = Geyser.Label:new({
      name = "MedUIOptValue_" .. option.key,
      x = px(startX + btnW + 2), y = px(ctlY),
      width = px(valW), height = px(ctlHeight),
    }, rowBg)
    valueLabel:setStyleSheet(valueDisplayCSS())
    valueLabel:echo(htmlLabel(tostring(MedUI.options[option.key]), 10, "#ffffff", "center", true))

    local plus = Geyser.Label:new({
      name = "MedUIOptPlus_" .. option.key,
      x = px(startX + btnW + valW + 4), y = px(ctlY),
      width = px(btnW), height = px(ctlHeight),
    }, rowBg)
    plus:echo(htmlLabel("+", 11, "#ffffff", "center", true))
    plus:setClickCallback("MedUI.OptionsDialog.onStep", option.key, 1)
    setHoverable(plus, stepperButtonCSS(), stepperButtonHoverCSS())
    setTip(option.tooltip, minus, valueLabel, plus)

    row.valueLabel = valueLabel
  end

  return row
end

local function buildColumnVisibilityRow(parent, y)
  -- Custom row: a label across the top, then a horizontal strip of mini
  -- toggle buttons (one per MultiPlay column). Each button is green when
  -- the column is visible, red when hidden.
  local row = {type = "columns", key = "mpColumns", buttons = {}}
  local rowBgHeight = COLUMNS_ROW_HEIGHT - 6

  local rowBg = Geyser.Label:new({
    name = "MedUIOptRow_mpColumns",
    x = px(ROW_X), y = px(y),
    width = px(ROW_W), height = px(rowBgHeight),
  }, parent)
  rowBg:setStyleSheet(rowCSS())

  local nameLabel = Geyser.Label:new({
    name = "MedUIOptName_mpColumns",
    x = px(12), y = px(4),
    width = px(ROW_W - 24), height = px(18),
  }, rowBg)
  nameLabel:setStyleSheet([[
    background-color: transparent;
    qproperty-alignment: 'AlignVCenter | AlignLeft';
    padding-left: 4px;
  ]])
  nameLabel:echo(htmlLabel("MultiPlay Columns (click to toggle)", 10, "#e6e6e6", "left", false))
  setTip(TIPS.mpColumns, rowBg, nameLabel)

  local cols = (MPWindow and MPWindow.columnDefs) or {}
  local count = #cols
  if count == 0 then return row end

  local btnW = 48
  local btnH = 24
  local gap = 4
  local rowGap = 4
  local btnY0 = 26
  -- Split into exactly 2 rows so the strip stays compact on smaller monitors.
  local perRow = math.ceil(count / 2)

  for i, col in ipairs(cols) do
    local rowIdx = math.ceil(i / perRow)
    local posInRow = ((i - 1) % perRow) + 1
    local btnsThisRow = math.min(count - ((rowIdx - 1) * perRow), perRow)
    local thisRowW = (btnsThisRow * btnW) + ((btnsThisRow - 1) * gap)
    local rowStartX = math.floor((ROW_W - thisRowW) / 2)
    local bx = rowStartX + ((posInRow - 1) * (btnW + gap))
    local by = btnY0 + ((rowIdx - 1) * (btnH + rowGap))
    local btn = Geyser.Label:new({
      name = "MedUIOptCol_" .. col.key,
      x = px(bx), y = px(by),
      width = px(btnW), height = px(btnH),
    }, rowBg)
    local visible = not (MedUI.options.mpHiddenColumns and MedUI.options.mpHiddenColumns[col.key])
    btn.onState = visible
    btn:setStyleSheet(visible and toggleOnCSS() or toggleOffCSS())
    btn:echo(htmlLabel(col.label, 9, "#ffffff", "center", true))
    btn:setClickCallback("MedUI.OptionsDialog.onColumnToggle", col.key)
    btn.col = col
    setTip(columnTip(col, visible), btn)
    local boundBtn = btn
    btn:setOnEnter(function()
      boundBtn:setStyleSheet(boundBtn.onState and toggleOnHoverCSS() or toggleOffHoverCSS())
    end)
    btn:setOnLeave(function()
      boundBtn:setStyleSheet(boundBtn.onState and toggleOnCSS() or toggleOffCSS())
    end)
    row.buttons[col.key] = btn
  end

  return row
end


-- A section's box, with its name across the top; its rows go inside it
local function buildSection(parent, sec, theme)
  local box = Geyser.Label:new({
    name = "MedUIOptSection_" .. sec.key,
    x = px(sec.x), y = px(sec.y),
    width = px(COL_W), height = px(sec.height),
  }, parent)
  box:setStyleSheet(sectionCSS(theme))

  local head = Geyser.Label:new({
    name = "MedUIOptSectionHead_" .. sec.key,
    x = px(12), y = px(4),
    width = px(COL_W - 24), height = px(SECTION_HEAD - 8),
  }, box)
  head:setStyleSheet([[
    background-color: transparent;
    border: none;
    qproperty-alignment: 'AlignVCenter | AlignLeft';
  ]])
  head:echo(htmlLabel((sec.label:gsub("&", "&amp;")), 11, "#ffd9a0", "left", true))
  return box
end

-- Chat channels (MedChat.catalog): one column per channel, its "own tab"
-- switch above its "in All" switch, green on and red off
local function buildChannelsRow(parent, y)
  local row = {type = "channels", key = "chatChannels", buttons = {}}
  local rowBgHeight = CHANNELS_ROW_HEIGHT - 6
  local innerW = ROW_W

  local rowBg = Geyser.Label:new({
    name = "MedUIOptRow_chatChannels",
    x = px(ROW_X), y = px(y),
    width = px(innerW), height = px(rowBgHeight),
  }, parent)
  rowBg:setStyleSheet(rowCSS())

  local nameLabel = Geyser.Label:new({
    name = "MedUIOptName_chatChannels",
    x = px(12), y = px(4),
    width = px(innerW - 24), height = px(18),
  }, rowBg)
  nameLabel:setStyleSheet([[
    background-color: transparent;
    qproperty-alignment: 'AlignVCenter | AlignLeft';
    padding-left: 4px;
  ]])
  nameLabel:echo(htmlLabel("Chat Channels (own tab / shown in All)", 10, "#e6e6e6", "left", false))
  setTip(TIPS.chatChannels, rowBg, nameLabel)

  local channels = (MedChat and MedChat.channels and MedChat.channels()) or {}
  local count = #channels
  if count == 0 then return row end

  local labelW, gap, btnH = 56, 4, 22
  local lineY = {26, 52}
  local startX = 12 + labelW + gap
  local btnW = math.min(56, math.floor((innerW - 12 - startX - (count - 1) * gap) / count))

  for i, text in ipairs({"Own tab", "In All"}) do
    local l = Geyser.Label:new({
      name = "MedUIOptChanLine" .. i,
      x = px(12), y = px(lineY[i]),
      width = px(labelW), height = px(btnH),
    }, rowBg)
    l:setStyleSheet([[
      background-color: transparent;
      qproperty-alignment: 'AlignVCenter | AlignRight';
    ]])
    l:echo(htmlLabel(text, 9, "#bbbbbb", "right", false))
    setTip(TIPS.chatChannels, l)
  end

  for i, ch in ipairs(channels) do
    row.buttons[ch.key] = {}
    for line, field in ipairs({"tab", "all"}) do
      local btn = Geyser.Label:new({
        name = "MedUIOptChan_" .. ch.key .. "_" .. field,
        x = px(startX + (i - 1) * (btnW + gap)), y = px(lineY[line]),
        width = px(btnW), height = px(btnH),
      }, rowBg)
      btn:echo(htmlLabel(ch.tab, 9, "#ffffff", "center", true))
      btn:setClickCallback("MedUI.OptionsDialog.onChannelToggle", ch.key, field)
      btn:setOnEnter(function()
        btn:setStyleSheet(btn.onState and toggleOnHoverCSS() or toggleOffHoverCSS())
      end)
      btn:setOnLeave(function()
        btn:setStyleSheet(btn.onState and toggleOnCSS() or toggleOffCSS())
      end)
      setTip(string.format(field == "tab"
        and "%s: its own tab (click to toggle)" or "%s: also shown in the All tab (click to toggle)", ch.label), btn)
      row.buttons[ch.key][field] = btn
    end
  end

  Dialog.refreshChannels(row)
  return row
end

--- Recolors the chat channel buttons from MedChat's switches
function Dialog.refreshChannels(row)
  row = row or (Dialog.rows and Dialog.rows.chatChannels)
  if not (row and row.buttons and MedChat and MedChat.state) then return end
  for key, btns in pairs(row.buttons) do
    local tab, all = MedChat.state(key)
    for field, on in pairs({tab = tab, all = all}) do
      local btn = btns[field]
      if btn then
        btn.onState = on
        btn:setStyleSheet(on and toggleOnCSS() or toggleOffCSS())
      end
    end
  end
end

function Dialog.onChannelToggle(key, field)
  if MedChat and MedChat.toggleChannel then MedChat.toggleChannel(key, field) end
  Dialog.refreshChannels()
end

function Dialog.onColumnToggle(key)
  if MPWindow and MPWindow.toggleColumnVisibility then
    MPWindow.toggleColumnVisibility(key)
  end
  local row = Dialog.rows and Dialog.rows.mpColumns
  if not row or not row.buttons or not row.buttons[key] then return end
  local btn = row.buttons[key]
  local visible = not (MedUI.options.mpHiddenColumns and MedUI.options.mpHiddenColumns[key])
  btn.onState = visible
  btn:setStyleSheet(visible and toggleOnCSS() or toggleOffCSS())
  if btn.col then setTip(columnTip(btn.col, visible), btn) end
end


function Dialog.close()
  Dialog.closeInfo()
  -- Geyser.CommandLine wraps a separately-created command-line widget that
  -- isn't torn down by the parent Label's :delete(). Remove it explicitly.
  local colorRow = Dialog.rows and Dialog.rows.customColor
  if colorRow and colorRow.input then
    colorRow.input:type_delete()
  end
  if Dialog.backdrop then
    Dialog.backdrop:hide()
    Dialog.backdrop:delete()
    Dialog.backdrop = nil
  end
  Dialog.panel = nil
  Dialog.rows = {}
  Dialog.dragging = false
  Dialog.resizing, Dialog.pendingScale = nil, nil
  Dialog.isOpen = false
end

-- Title-bar drag handlers. The panel follows the cursor; because the title
-- moves with the panel, mouse-move events keep firing on it during a drag.
function Dialog.onTitleClick(event)
  if not event or not Dialog.panel then return end
  -- Skip when the click lands on the close X (last ~50px of the title).
  if event.x and event.x > Dialog.panel:get_width() - px(50) then return end
  -- Left-button only.
  if event.button and event.button ~= "LeftButton" then return end
  Dialog.dragging = true
  Dialog.dragOffsetX = event.globalX - Dialog.panel:get_x()
  Dialog.dragOffsetY = event.globalY - Dialog.panel:get_y()
end

function Dialog.onTitleRelease()
  Dialog.dragging = false
end

function Dialog.onTitleMove(event)
  if not Dialog.dragging or not Dialog.panel or not event then return end
  local sw, sh = getMainWindowSize()
  local newX = event.globalX - (Dialog.dragOffsetX or 0)
  local newY = event.globalY - (Dialog.dragOffsetY or 0)
  if newX < 0 then newX = 0 end
  if newY < 0 then newY = 0 end
  if newX > sw - Dialog.panel:get_width() then newX = sw - Dialog.panel:get_width() end
  local h = Dialog.panel:get_height()
  if newY > sh - h then newY = sh - h end
  Dialog.panel:move(newX, newY)
end

-- Corner-grip resizing. While dragging, only the panel's outline follows
-- the cursor (keeping its shape); on release the contents are rebuilt at
-- the new scale, which is saved.

-- The scale a drag to w x h pixels asks for, kept within MIN..MAX_SCALE and
-- to what fits in the Mudlet window from where the panel is
local function dragScale(w, h)
  local sw, sh = getMainWindowSize()
  local x, y = Dialog.panel:get_x(), Dialog.panel:get_y()
  local s = math.min(w / DIALOG_WIDTH, h / dialogHeight())
  local fit = math.min((sw - x) / DIALOG_WIDTH, (sh - y) / dialogHeight())
  return math.min(fit, math.max(MIN_SCALE, math.min(MAX_SCALE, s)))
end

function Dialog.onGripClick(event)
  if not (event and Dialog.panel) then return end
  if event.button and event.button ~= "LeftButton" then return end
  Dialog.resizing = {
    x = event.globalX, y = event.globalY,
    w = Dialog.panel:get_width(), h = Dialog.panel:get_height(),
  }
end

function Dialog.onGripMove(event)
  local r = Dialog.resizing
  if not (r and event and Dialog.panel) then return end
  local s = dragScale(r.w + event.globalX - r.x, r.h + event.globalY - r.y)
  Dialog.pendingScale = s
  Dialog.panel:resize(math.floor(DIALOG_WIDTH * s + 0.5), math.floor(dialogHeight() * s + 0.5))
end

function Dialog.onGripRelease()
  local s = Dialog.pendingScale
  Dialog.resizing, Dialog.pendingScale = nil, nil
  if not s then return end
  MedUI.options.optionsDialogScale = math.floor(s * 100 + 0.5) / 100
  MedUI.saveOptions(true)
  -- not from inside the grip's own callback: the rebuild deletes the grip
  tempTimer(0, function() Dialog.reopen() end)
end

-- The scale the dialog opens at: the one you chose, shrunk to fit the
-- Mudlet window
local function openScale(sw, sh)
  local want = tonumber(MedUI.options and MedUI.options.optionsDialogScale) or 1
  want = math.max(MIN_SCALE, math.min(MAX_SCALE, want))
  local fit = math.min((sw - 20) / DIALOG_WIDTH, (sh - 20) / dialogHeight())
  return math.max(0.3, math.min(want, fit))
end

local function eatClick() end

-- A push button, gray and lighter on hover; a disabled one is dimmed and
-- does nothing when clicked. Natural (unscaled) position and size.
local function makeButton(parent, name, x, y, w, h, text, tip, disabled, callback, ...)
  local b = Geyser.Label:new({
    name = name,
    x = px(x), y = px(y),
    width = px(w), height = px(h),
  }, parent)
  b:echo(htmlLabel(text, 10, disabled and "#9a9a9a" or "#ffffff", "center", true))
  if disabled then
    b:setStyleSheet(disabledButtonCSS())
  else
    setHoverable(b, stepperButtonCSS(), stepperButtonHoverCSS())
    if callback then b:setClickCallback(callback, ...) end
  end
  setTip(tip, b)
  return b
end

local function buildFooter(parent, y)
  local w, gap = 230, 14
  local x0 = math.floor((DIALOG_WIDTH - (2 * w + gap)) / 2)
  makeButton(parent, "MedUIOptAboutBtn", x0, y, w, FOOTER_HEIGHT, "About Medievia",
    "What Medievia is, with links to its website and Discord", false,
    "MedUI.OptionsDialog.openInfo", "about")
  makeButton(parent, "MedUIOptPackagesBtn", x0 + w + gap, y, w, FOOTER_HEIGHT, "Other Medievia Packages",
    "Install our other Medievia packages: MMChat, MedDummyMeter, MedTrade and MedFaeOrbs", false,
    "MedUI.OptionsDialog.openInfo", "packages")
end

-- pos (optional): where to put the panel's top-left corner; centered otherwise
function Dialog.open(pos)
  if Dialog.isOpen then
    Dialog.close()
    return
  end
  -- one opened on its own (`medui about`) would sit under this one
  Dialog.closeInfo()

  local theme = MedUI.getTheme()

  local sw, sh = getMainWindowSize()
  S = openScale(sw, sh)
  local width = px(DIALOG_WIDTH)
  Dialog.height = px(dialogHeight())
  local dx, dy
  if type(pos) == "table" and pos.x and pos.y then
    dx, dy = pos.x, pos.y
  else
    dx = math.floor((sw - width) / 2)
    dy = math.floor((sh - Dialog.height) / 2)
  end
  dx = math.max(0, math.min(dx, sw - width))
  dy = math.max(0, math.min(dy, sh - Dialog.height))

  Dialog.backdrop = Geyser.Label:new({
    name = "MedUIOptBackdrop",
    x = 0, y = 0,
    width = "100%", height = "100%",
  })
  Dialog.backdrop:setStyleSheet(backdropCSS())
  Dialog.backdrop:setClickCallback(eatClick)

  Dialog.panel = Geyser.Label:new({
    name = "MedUIOptPanel",
    x = dx, y = dy,
    width = width, height = Dialog.height,
  }, Dialog.backdrop)
  Dialog.panel:setStyleSheet(panelCSS(theme))
  Dialog.panel:setClickCallback(eatClick)

  local title = Geyser.Label:new({
    name = "MedUIOptTitle",
    x = 0, y = 0,
    width = "100%", height = px(TITLE_HEIGHT),
  }, Dialog.panel)
  title:setStyleSheet(titleCSS(theme))
  title:echo(htmlLabel("MedUI Options &mdash; v" .. tostring(MedUI.version), 12, "#ffd9a0", "center", true))
  title:setClickCallback("MedUI.OptionsDialog.onTitleClick")
  title:setReleaseCallback("MedUI.OptionsDialog.onTitleRelease")
  title:setMoveCallback("MedUI.OptionsDialog.onTitleMove")

  local closeX = Geyser.Label:new({
    name = "MedUIOptCloseX",
    x = px(-36), y = px(8),
    width = px(28), height = px(28),
  }, title)
  closeX:setStyleSheet(closeXCSS())
  closeX:echo(htmlLabel("&#10006;", 10, "#ffaaaa", "center", true))
  closeX:setClickCallback("MedUI.OptionsDialog.close")
  closeX:setOnEnter(function() closeX:setStyleSheet(closeXHoverCSS()) end)
  closeX:setOnLeave(function() closeX:setStyleSheet(closeXCSS()) end)

  local extraBuilders = {
    chatChannels = buildChannelsRow,
    mpColumns = buildColumnVisibilityRow,
    theme = buildThemeRow,
    customColor = buildColorRow,
  }
  local placed, colH = layoutSections()
  for _, sec in ipairs(placed) do
    local box = buildSection(Dialog.panel, sec, theme)
    local y = SECTION_HEAD
    for _, option in ipairs(sec.options) do
      Dialog.rows[option.key] = buildRow(box, y, option)
      y = y + ROW_HEIGHT
    end
    for _, extra in ipairs(sec.extras) do
      Dialog.rows[extra] = extraBuilders[extra](box, y)
      y = y + EXTRA_HEIGHT[extra]
    end
  end

  buildFooter(Dialog.panel, ROWS_TOP + colH + SECTION_GAP)

  -- the resize grip, in the margin below the footer
  local grip = Geyser.Label:new({
    name = "MedUIOptGrip",
    x = -px(GRIP + 4), y = -px(GRIP + 4),
    width = px(GRIP), height = px(GRIP),
  }, Dialog.panel)
  grip:setStyleSheet(gripCSS(theme))
  setTip("Drag to resize", grip)
  pcall(grip.setCursor, grip, "ResizeTopLeft")
  grip:setClickCallback("MedUI.OptionsDialog.onGripClick")
  grip:setMoveCallback("MedUI.OptionsDialog.onGripMove")
  grip:setReleaseCallback("MedUI.OptionsDialog.onGripRelease")

  Dialog.backdrop:show()
  Dialog.isOpen = true
end

-------------------------------------------------------------------------------
-- About Medievia / Other Medievia Packages
--
-- A smaller panel over the options dialog, or on its own backdrop when it
-- is opened without it (`medui about`, `medui packages`, the Extensions
-- menu). Labels don't wrap, so the text is broken into lines by hand.
-------------------------------------------------------------------------------

-- wide enough for the longest package description line beside its button
local INFO_W = 640
local INFO_PAD = 24
local CARD_H = 64
local CARD_GAP = 8
local REPOSITORY = "https://github.com/Mudlet/mudlet-package-repository/raw/refs/heads/main/packages"

Dialog.about = {
  lines = {
    "Medievia is a free, text-based fantasy world that has been running",
    "since 1991, combining one of the deepest games around with a lively",
    "chat community. Explore player-built areas, sail the seas and the",
    "depths below them, raise dragons, trade, and join clans, towns and",
    "bloodlines in a game that is still growing.",
  },
  links = {
    {label = "Website", url = "https://www.medievia.com"},
    {label = "Discord", url = "https://discord.gg/WanRtHwxsR"},
  },
}

-- name: the package name in the Mudlet package repository and getPackages();
-- installedAs: older names it may be installed under
Dialog.packages = {
  {name = "MMChat", installedAs = {"MMCPChat"}, lines = {
    "Talk to players on other MUD clients over MudMaster Chat (MMCP),",
    "with a window listing everyone you are connected to.",
  }},
  {name = "MedDummyMeter", lines = {
    "A live damage meter for fights with the target dummies,",
    "broken down by player, skill and round.",
  }},
  {name = "MedTrade", lines = {
    "Values the goods at a trade post and works out",
    "the most profitable freight to haul.",
  }},
  {name = "MedFaeOrbs", lines = {
    "Casts the fae orb spells from buttons, with the right",
    "numbers for the new moon and the solar eclipse.",
  }},
}

Dialog.installing = Dialog.installing or {}

local function packageState(pkg)
  if Dialog.installing[pkg.name] then return "installing" end
  local installed = getPackages() or {}
  for _, p in ipairs(installed) do
    if p == pkg.name then return "installed" end
    for _, other in ipairs(pkg.installedAs or {}) do
      if p == other then return "installed" end
    end
  end
  return "available"
end

local function findPackage(name)
  for _, pkg in ipairs(Dialog.packages) do
    if pkg.name == name then return pkg end
  end
end

local function infoHeight(kind)
  if kind == "packages" then
    return TITLE_HEIGHT + 14 + #Dialog.packages * (CARD_H + CARD_GAP) - CARD_GAP + 18
  end
  return TITLE_HEIGHT + 14 + #Dialog.about.lines * 19 + 12 + FOOTER_HEIGHT + 18
end

function Dialog.closeInfo()
  local root = Dialog.infoBackdrop or Dialog.info
  if root then
    root:hide()
    root:delete()
  end
  Dialog.info, Dialog.infoBackdrop, Dialog.infoKind = nil, nil, nil
end

function Dialog.openUrl(url)
  openUrl(url)
end

function Dialog.installPackage(name)
  local pkg = findPackage(name)
  if not pkg or packageState(pkg) ~= "available" then return end
  local started
  if mpkg and mpkg.install and mpkg.packages and mpkg.packages.packages then
    -- says what it is doing, or that the package is not in the repository
    started = mpkg.install(name)
  else
    cecho(string.format("\n<DeepSkyBlue>MedUI: installing <yellow>%s<DeepSkyBlue> from the Mudlet package repository...\n", name))
    installPackage(((mpkg and mpkg.repository) or REPOSITORY) .. "/" .. name .. ".mpackage")
    started = true
  end
  if started then Dialog.installing[name] = true end
  Dialog.refreshInfo()
end

local function buildAbout(panel)
  local textH = #Dialog.about.lines * 19
  local text = Geyser.Label:new({
    name = "MedUIInfoAboutText",
    x = px(INFO_PAD), y = px(TITLE_HEIGHT + 14),
    width = px(INFO_W - INFO_PAD * 2), height = px(textH),
  }, panel)
  text:setStyleSheet([[background-color: transparent;]])
  text:echo(htmlLabel(table.concat(Dialog.about.lines, "<br>"), 10, "#e6e6e6", "left", false))

  local w, gap = 150, 14
  local n = #Dialog.about.links
  local x0 = math.floor((INFO_W - (n * w + (n - 1) * gap)) / 2)
  local y = TITLE_HEIGHT + 14 + textH + 12
  for i, link in ipairs(Dialog.about.links) do
    makeButton(panel, "MedUIInfoLink" .. i, x0 + (i - 1) * (w + gap), y, w, FOOTER_HEIGHT,
      link.label, "Open " .. link.url .. " in your browser", false, "MedUI.OptionsDialog.openUrl", link.url)
  end
end

local function buildPackages(panel)
  local cardW = INFO_W - 36
  for i, pkg in ipairs(Dialog.packages) do
    local card = Geyser.Label:new({
      name = "MedUIInfoPkg_" .. pkg.name,
      x = px(18), y = px(TITLE_HEIGHT + 14 + (i - 1) * (CARD_H + CARD_GAP)),
      width = px(cardW), height = px(CARD_H),
    }, panel)
    card:setStyleSheet(rowCSS())

    local text = Geyser.Label:new({
      name = "MedUIInfoPkgText_" .. pkg.name,
      x = px(12), y = px(6),
      width = px(cardW - 150), height = px(CARD_H - 12),
    }, card)
    text:setStyleSheet([[background-color: transparent; border: none;]])
    text:echo(htmlLabel("<b>" .. pkg.name .. "</b><br>"
      .. string.format("<span style=\"font-size: %dpt; color: #bbbbbb;\">%s</span>", pt(9), table.concat(pkg.lines, "<br>")),
      11, "#ffd9a0", "left", false))

    local state = packageState(pkg)
    local caption = ({installed = "Installed", installing = "Installing...", available = "Install"})[state]
    local tip = ({
      installed = pkg.name .. " is installed",
      installing = pkg.name .. " is being installed",
      available = "Install " .. pkg.name .. " from the Mudlet package repository",
    })[state]
    makeButton(card, "MedUIInfoPkgBtn_" .. pkg.name, -(110 + 12), math.floor((CARD_H - 28) / 2), 110, 28,
      caption, tip, state ~= "available", "MedUI.OptionsDialog.installPackage", pkg.name)
  end
end

--- Opens the About Medievia ("about") or Other Medievia Packages
-- ("packages") panel, over the options dialog when that is open
function Dialog.openInfo(kind)
  Dialog.closeInfo()
  kind = kind == "packages" and "packages" or "about"
  local theme = MedUI.getTheme()
  local sw, sh = getMainWindowSize()

  local parent
  if Dialog.isOpen and Dialog.backdrop then
    parent = Dialog.backdrop
  else
    S = openScale(sw, sh)
    Dialog.infoBackdrop = Geyser.Label:new({
      name = "MedUIInfoBackdrop",
      x = 0, y = 0,
      width = "100%", height = "100%",
    })
    Dialog.infoBackdrop:setStyleSheet(backdropCSS())
    Dialog.infoBackdrop:setClickCallback(eatClick)
    parent = Dialog.infoBackdrop
  end

  local w, h = px(INFO_W), px(infoHeight(kind))
  local cx, cy = sw / 2, sh / 2
  if Dialog.isOpen and Dialog.panel then
    cx = Dialog.panel:get_x() + Dialog.panel:get_width() / 2
    cy = Dialog.panel:get_y() + Dialog.panel:get_height() / 2
  end
  local x = math.max(0, math.min(math.floor(cx - w / 2), sw - w))
  local y = math.max(0, math.min(math.floor(cy - h / 2), sh - h))

  local panel = Geyser.Label:new({
    name = "MedUIInfoPanel",
    x = x, y = y,
    width = w, height = h,
  }, parent)
  panel:setStyleSheet(panelCSS(theme))
  panel:setClickCallback(eatClick)

  local title = Geyser.Label:new({
    name = "MedUIInfoTitle",
    x = 0, y = 0,
    width = "100%", height = px(TITLE_HEIGHT),
  }, panel)
  title:setStyleSheet(titleCSS(theme))
  title:echo(htmlLabel(kind == "packages" and "Other Medievia Packages" or "About Medievia",
    12, "#ffd9a0", "center", true))

  local closeX = Geyser.Label:new({
    name = "MedUIInfoCloseX",
    x = px(-36), y = px(8),
    width = px(28), height = px(28),
  }, title)
  closeX:setStyleSheet(closeXCSS())
  closeX:echo(htmlLabel("&#10006;", 10, "#ffaaaa", "center", true))
  closeX:setClickCallback("MedUI.OptionsDialog.closeInfo")
  closeX:setOnEnter(function() closeX:setStyleSheet(closeXHoverCSS()) end)
  closeX:setOnLeave(function() closeX:setStyleSheet(closeXCSS()) end)

  if kind == "packages" then buildPackages(panel) else buildAbout(panel) end

  Dialog.info, Dialog.infoKind = panel, kind
  if Dialog.infoBackdrop then Dialog.infoBackdrop:show() else panel:show() end
end

function Dialog.refreshInfo()
  if Dialog.info and Dialog.infoKind then Dialog.openInfo(Dialog.infoKind) end
end

-- Keeps the Install buttons in step with packages installed or removed by
-- any means. The uninstall event comes before the package is gone, hence
-- the short wait.
function Dialog.onPackageEvent(event, name)
  if event == "sysInstallPackage" and name then
    Dialog.installing[name] = nil
  elseif event == "sysDownloadError" then
    Dialog.installing = {}
  end
  if Dialog.infoKind == "packages" then
    tempTimer(0.2, function() Dialog.refreshInfo() end)
  end
end

registerNamedEventHandler("MedUI", "MedInfoPkgInstall", "sysInstallPackage", "MedUI.OptionsDialog.onPackageEvent")
registerNamedEventHandler("MedUI", "MedInfoPkgUninstall", "sysUninstallPackage", "MedUI.OptionsDialog.onPackageEvent")
registerNamedEventHandler("MedUI", "MedInfoDownloadError", "sysDownloadError", "MedUI.OptionsDialog.onPackageEvent")

function Dialog.toggle()
  if Dialog.isOpen then Dialog.close() else Dialog.open() end
end

-- rebuilds an open dialog where it is
function Dialog.reopen()
  if Dialog.isOpen then
    local pos = Dialog.panel and {x = Dialog.panel:get_x(), y = Dialog.panel:get_y()}
    Dialog.close()
    Dialog.open(pos)
  end
end

if MedUI.optionsDialogAlias then
  killAlias(MedUI.optionsDialogAlias)
end
MedUI.optionsDialogAlias = tempAlias("^medui options$", [[MedUI.OptionsDialog.toggle()]])
