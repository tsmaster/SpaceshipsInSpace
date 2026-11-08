class_name ScreenContext
extends Context
## Base for full-screen UI contexts. It owns one full-rect Control called
## `screen`; subclasses call super.build() and add their widgets to it.

var screen: Control


## True for the "any key / mouse button / gamepad button" kind of press.
## Key repeats and releases do not count.
static func is_any_press(event: InputEvent) -> bool:
	if event is InputEventKey:
		return event.pressed and not event.echo
	if event is InputEventMouseButton or event is InputEventJoypadButton:
		return event.pressed
	return false


func build() -> void:
	screen = Control.new()
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(screen)
