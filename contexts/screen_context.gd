class_name ScreenContext
extends Context
## Base for full-screen UI contexts. It owns one full-rect Control called
## `screen`; subclasses call super.build() and add their widgets to it.

## Presses in the first moments after a screen appears are ignored, so a key
## still held from the previous screen (or from launching the game) cannot skip
## it by accident. Set to 0 to turn the guard off (tests do).
var input_delay_seconds := 0.5

var screen: Control
var _shown_msec := 0


## True for the "any key / mouse button / gamepad button" kind of press.
## Key repeats and releases do not count.
static func is_any_press(event: InputEvent) -> bool:
	if event is InputEventKey:
		return event.pressed and not event.echo
	if event is InputEventMouseButton or event is InputEventJoypadButton:
		return event.pressed
	return false


func _ready() -> void:
	_shown_msec = Time.get_ticks_msec()


## True for an "any press" event that arrives after the input delay.
func accepts_press(event: InputEvent) -> bool:
	if not ScreenContext.is_any_press(event):
		return false
	return Time.get_ticks_msec() - _shown_msec >= input_delay_seconds * 1000.0


func build() -> void:
	screen = Control.new()
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Set here, not on the window: theme lookup stops at this plain Node parent.
	if TouchTheme.wanted():
		screen.theme = TouchTheme.make()
	add_child(screen)
