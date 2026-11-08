# BDG Retro Menu

An old-school panel menu for Godot 4: grid layouts, cascading submenus, and control by keyboard, mouse and gamepad.

## Input

The menu uses Godot's built-in `ui_*` actions and defines no input actions of its own:

| Action | Effect |
|---|---|
| `ui_up`, `ui_down`, `ui_left`, `ui_right` | Move the cursor. In a one-column panel, left goes back and right opens a submenu. |
| `ui_accept` | Choose the item or open its submenu. |
| `ui_cancel` | Go back one panel, or close the menu from the top level. |

The mouse also works: hover to highlight, left-click to choose, right-click or click outside the panel to go back, and the wheel to scroll.

**Gamepad:** in the author's project (Godot 4.7.2) the gamepad B button was not bound to `ui_cancel`, so it did nothing. If back does not work on your controller, bind a button to `ui_cancel` in Project Settings > Input Map. The demo does this in code for the east face button (Xbox B / PlayStation Circle).

## Reacting to the menu

Build a tree of `RetroMenuItem`, open it, and connect to `item_activated`. The signal fires only for leaf items and passes the item. Submenus open and close on their own.

```gdscript
enum Action { ATTACK, CAST, RUN }

var root := RetroMenuItem.new("main")
root.add_item("Attack", Action.ATTACK)
var magic := root.add_submenu("Magic")
magic.add_item("Fire", Action.CAST).metadata = fire_spell   # any value your game wants
root.add_item("Run", Action.RUN)

menu.item_activated.connect(_on_item)
menu.open(root)

func _on_item(item: RetroMenuItem) -> void:
    match item.id:
        Action.ATTACK: attack()
        Action.CAST: cast(item.metadata as Spell)
        Action.RUN: run_away()
```

- **`id`** is an `int`. Use an enum from your own game so typos are caught when the script is parsed. The value comes back as an `int`, so cast it (`item.id as Action`) if you want the enum type.
- **`metadata`** is a `Variant` that the menu never touches. It is handy for menus built from data, such as spells or inventory.
- **Checkboxes:** `add_checkbox("Music", true, Action.MUSIC)` adds an item drawn as `[x]` or `[ ]` before its text. Choosing it (`ui_accept` or click) flips `item.checked` and emits `item_toggled(item)`. The menu stays open, whatever `close_on_activate` is. `ui_right` never toggles a checkbox. Read or set `checked` on the item at any time. Keep the same item tree between openings if you want the state to persist.
- **Radio buttons:** `add_radio("Hard", Group.DIFFICULTY, false, Action.HARD)` adds an item drawn as `(x)` or `( )`. Radios with the same `group` (an int, so an enum from your game works well) under the same parent are mutually exclusive. Choosing one selects it, clears the rest of its group, and emits `item_toggled(item)` with the newly selected item. Choosing the selected one again does nothing, and `ui_right` never selects a radio. Read the current choice with `parent.get_selected_radio(group)`. To change the selection in code, call `parent.select_radio(item)`, not `item.checked = true`, so the rest of the group is cleared.
- Other signals: `cursor_moved(item)` when the highlight changes, and `closed` when the menu closes.
- If you want strong typing for the extra data, subclass `RetroMenuItem` and append your own instances to `children`.

## Text panels

`RetroTextPanel` shows wrapped text in a panel styled like the menu, for a "How to play" page, credits or an about screen.

```gdscript
var panel := RetroTextPanel.new()
panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
panel.centered = true            # or set panel_origin; panel_size is the panel's size
add_child(panel)
panel.closed.connect(func() -> void: menu.open(root))
panel.open("Long text...", "Credits")                 # plain text
panel.open("[b]Bold[/b] and [url=x]a link[/url]", "Help", true)   # BBCode
```

- **Input:** `ui_up` / `ui_down` scroll a line, `ui_page_up` / `ui_page_down` a page, and the mouse wheel scrolls. `ui_accept`, `ui_cancel`, a right-click, or a click outside the panel closes it and emits `closed`. Arrows on the right edge show that there is more text above or below.
- **BBCode:** pass `true` as the third argument to `open()`. Links emit `link_clicked(meta)`.
- **Placement:** `centered` centers the panel in the control, otherwise `panel_origin` places it, as for `RetroMenu`. `panel_size` sets its size.
- A `RetroMenu` and a `RetroTextPanel` can sit in the same scene. Only the one that is open has focus, so reopen the menu from `closed` if the panel was launched from it (the demo does this).

## Fonts and styling

The menu and the text panel read the same theme type, so one Theme restyles both. The text panel uses `panel`, `font`, `font_size`, `font_color`, `arrow_color` and `item_padding`.


By default the menu uses Godot's built-in fallback font (`ThemeDB.fallback_font`), so the addon ships no font files. To change the look, assign a Theme with the type `RetroMenu` to the menu. It reads `font`, `font_size`, colors, the `panel` and `cursor` styleboxes, and the constants `item_padding`, `panel_offset_x` and `panel_offset_y`. The demo shows several pixel fonts this way.

## Credits

The design is inspired by the retro pop-up menu system by **OneLoneCoder** (javidx9):

- Video: <https://youtu.be/jde1Jq5dF0E>
- Source: <https://github.com/OneLoneCoder/Javidx9/blob/master/PixelGameEngine/SmallerProjects/OneLoneCoder_PGE_RetroMenu.cpp>

This is not a port. The code is a new implementation written for Godot.
