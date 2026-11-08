class_name CreditsContext
extends ScreenContext
## Credits page: a RetroTextPanel over black. Closing it (Enter, Esc, a click)
## emits back_requested.

signal back_requested

const TEXT := """[b]Spaceships in Space[/b]

[b]Fonts[/b]
Title font: Lazenby Computer, by Andrew Young (Disaster Fonts), licensed CC BY-SA. A redraw of Moore Computer (James H. Moore, Typographic House, 1968).

[b]Code and tools[/b]
Made with the Godot Engine.
Menus: bdg_retro_menu, inspired by the retro menu of OneLoneCoder (javidx9).
Contexts: bdg_context, after Hovering Skull's "Replacing autoloads with scoped contexts".
Hex grid math: Red Blob Games, redblobgames.com/grids/hexagons
Tests: gdUnit4.
"""

var _panel: RetroTextPanel


func build() -> void:
	super.build()
	var background := ColorRect.new()
	background.color = Color.BLACK
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.add_child(background)

	_panel = RetroTextPanel.new()
	_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel.centered = true
	_panel.panel_size = Vector2(760, 480)
	_panel.closed.connect(func() -> void: back_requested.emit())
	screen.add_child(_panel)


func setup() -> void:
	_panel.open(TEXT, "Credits", true)
