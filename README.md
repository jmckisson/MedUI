# MedUI - A User Interface for Medievia

### Authors: Kymbahl and Kronos

MedUI is a Mudlet package for the Medievia MUD that gives you a modern layout: the in-game map, your chat channels, your vitals and buffs, and the stats of your other characters, each in its own window around the main screen.

## What's new

### 2.2.0

- **Windows side by side in the dock**: put the map next to another window, above your chat. Drag one onto the side of another, or use its right-click menu.
- **SpellUp**: `spellup` casts the spells on your list that you don't have. Set the list with `spellup add`, `spellup remove` and `spellup show`.
- **Buff icons sorted by time left**: the ones about to run out are on the right.
- **Offline characters in MultiPlay** are grayed out when their profile disconnects, closes or turns MultiPlay off. Hide them with `medui hideOffline`.
- **`-cle <cmd>` sends to your clerics**, instead of `-c <cmd>`, so `-c create water` now has all your other characters cast it.
- **MedFaeOrbs** can be installed from Other Medievia Packages (`medui packages`). It casts the fae orb spells with the right numbers.
- **Fixed the Install buttons** in Other Medievia Packages, which could fail with a 404 error.
- **Fixed `chatList` and `setGroup`**, and a chat command your Mudlet doesn't support now says so instead of showing an error.
- **Fixed text from servers that use UTF-8**: MedUI no longer switches the connection back to the Medievia encoding.
- **No more block of color** where the dock goes while a profile loads.
- **Removed the F3 key**, which cast sanctuary on yourself.
- **Removed `startServer`, `stopServer` and `chatPeek`**: Mudlet's built-in chat doesn't support them.

### 2.1.0

- **Companion Bar**: icons at the top of the screen that open MedDummyMeter and MedTrade.
- **Time left on buffs and debuffs**: a bar on each icon and the time in its tooltip.
- **Click a buff to recast it.**
- **Debuffs first**, ahead of your buffs.
- **Effects** when a buff or debuff starts or ends.
- **New buff and gauge icons**, with debuffs in red.
- **Buffs shown at login** and on install.
- **About Medievia and Other Medievia Packages** (`medui about`, `medui packages`).

### 2.0.1

- **Options in sections**, in a two-column options window with tooltips.
- **Options by name**: `medui gauges`, `medui mapFontSize 12`.
- **MultiPlay fixes**.
- **Package icon** in the Package Manager.

### 2.0

- **Docked layout** (Mudlet 5.0+): the map, chat, MultiPlay and gauge windows share one dock on the right that you can resize, rearrange and drag windows out of.
- **Gauges and buffs in one panel** that fits itself to its space, at the bottom of the screen or in the dock.
- **Pick your chat channels**: Say, Telepath and Bloodline join Form, Clan, Town and Chat, and you choose which get a tab and which show in the All tab.
- **A resizable options window** that fits small laptop screens.
- **MultiPlay font size**, which is smaller by default on small screens.
- **Right-click menus** on every MedUI window, and an Extensions menu and toolbar button (Mudlet 5.1+).

## Installing

In Mudlet, type this in the input line:

```
lua installPackage("https://github.com/jmckisson/MedUI/releases/latest/download/MedUI.mpackage")
```

Or download `MedUI.mpackage` from the [latest release](https://github.com/jmckisson/MedUI/releases/latest) and install it from Mudlet's Package Manager. Type `medui` afterwards to see your options.

## Features

### Map window
Captures the in-game ASCII map and shows it in its own window, drawn in a custom font made for Medievia's map. The font size fits itself to the window (`medui mapautofit`), or you can set it (`medui mapFontSize <n>`). `medui inlinemap` keeps a copy of the map in the main window too.

### Chat window
Catches game channels and shows each in its own tab, with an All tab that collects them. Form, Clan, Town and Chat are on to begin with; Say, Telepath and Bloodline are there when you want them. For each channel you choose whether it gets its own tab and whether it shows in All, so All can be "everything except Bloodline" or a channel can live in All only. Set them in the options window, from the chat window's right-click menu (**Channels...**), or with `medui channels` and `medui channel <name> tab|all`. MMCP chat connections get a tab too (see below).

### Gauges and buffs
Health, mana, movement and breath gauges, with your active buffs and debuffs as icons, debuffs first, each sorted by time left so the ones about to run out are on the right. The panel lays itself out to fit: a row along the bottom, or a column when it is narrow. Drag its top edge to change its height, drag it out to float it, or put it in the dock (`medui gaugedock`). Right-click anywhere on it for its menu.

Each icon shows the time left as a bar and in its tooltip. Click a buff to recast it.

### Docked layout (Mudlet 5.0+)
The map, chat, MultiPlay and gauge windows sit in one dock on the right, in rows: each row holds one window, or several side by side.

- Drag the line between two rows to share the height differently, the line between two windows side by side to share the width, and the dock's left edge to change its width.
- Drag a window by its title to move it around the dock: drop it on the left or right side of another window to put it beside that one, or anywhere else to give it a row of its own there.
- Its right-click menu does the same: **Move up** / **Move down**, **Move left** / **Move right**, and **Join the row above**.
- Drag a window out of the dock to float it; **Back to the dock** in its right-click menu, or `medui redock`, puts it back.
- `medui dock reset` restores the default width and sizes, with each window on a row of its own.
- `medui dock off` switches to the classic layout, where each window floats on its own, and `medui dock` turns the dock back on.

### Companion Bar
Icons at the top of the screen for the companion packages you have installed, such as MedDummyMeter and MedTrade. Click one to open or close its window. Drag the bar left or right, or collapse it with its arrow. `medui companions` turns it on or off.

### MultiPlay
For playing several characters in separate Mudlet profiles at once. A MultiPlay Stats window shows every character's health, mana, movement, breath, class, level and spells, as text or as gauges (`medui mpgauges`), sortable by clicking a column header. Hide columns from the options window, hide characters with `#+h <name>`, hide offline characters with `medui hideOffline` (otherwise they are grayed out), and set the font size with `medui mpFontSize <n>`. Send commands to your other profiles:

| Command | Sends to |
|---|---|
| `+<cmd>` | every profile, this one included |
| `-<cmd>` | every other profile |
| `-<w\|m\|t\|cle> <cmd>` | one class: warrior, mage, thief or cleric |
| `#<group> <cmd>` | a MultiPlay group (`#+g <group>` makes one, `#+a <group> <name>` adds to it, `#?` lists them) |

Turn MultiPlay on with `medui mp`.

### MMCP chat
Connect to other players' MudMaster chat clients with `chatCall <host>[:<port>]`, then talk with `chatAll`, `chatTo`, `emoteAll` and chat groups (`setGroup`, `cg`). `medui help` lists them all.

### Themes
The window frames take a color from your class (`medui autotheme`) or one you pick: `medui theme warrior|cleric|mage|thief`, or any color with `medui theme #RRGGBB`.

### Also included
- `/<N> <cmd>` repeats a command N times, with `#` replaced by the count.
- `spellup` casts the spells on your list that you don't have, one after another. Add them with `spellup add <spell>[, <spell>...]` (short forms like `detect i` work), and see or change the list with `spellup show` and `spellup remove <spell or #>`. `spellup stop` stops it.
- Numpad movement keys, including ethereal movement with Ctrl.
- `medui hide` / `medui show` hides or restores all of MedUI, for characters you don't need it on, and `medui showall` re-opens windows you closed.
- Works with Muxlet: MedUI's windows can live in Muxlet panes (`medui mux`).

## Options

Type `medui` to see every option and change it, `medui options` (or the MedUI toolbar button) for the options window, and `medui help` for every command. `medui packages` installs our other Medievia packages.
