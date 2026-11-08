class_name SandboxContext
extends ScreenContext
## The ship combat sandbox: a hex map with two ships, a planet and a moon.
## Esc (or the gamepad cancel button) goes back.

signal back_requested

## Not called `state`: Context already has a lifecycle `state`.
var sandbox: SandboxState
var view: SandboxView


func build() -> void:
	super.build()
	var background := ColorRect.new()
	background.color = Color.BLACK
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.add_child(background)

	sandbox = SandboxState.make_default()
	view = SandboxView.new()
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.state = sandbox
	screen.add_child(view)

	var heading := Label.new()
	heading.text = "Ship Combat Sandbox    (Esc: back)"
	heading.position = Vector2(16, 12)
	heading.add_theme_color_override("font_color", TitleContext.GREEN)
	screen.add_child(heading)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		back_requested.emit()
