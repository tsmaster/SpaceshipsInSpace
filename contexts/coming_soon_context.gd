class_name ComingSoonContext
extends ScreenContext
## Placeholder for a feature that is not built yet. Any key press returns.

signal back_requested

var _feature := ""
var _done := false


func bind_dependencies(feature: String) -> void:
	_feature = feature


func build() -> void:
	super.build()
	var background := ColorRect.new()
	background.color = Color.BLACK
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.add_child(background)


# build() runs before bind_dependencies(), so the feature name is used here.
func setup() -> void:
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.add_child(center)
	var label := Label.new()
	label.text = "%s\n\nComing soon.\nPress any key to go back." % _feature
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_color", TitleContext.GREEN)
	center.add_child(label)


# _input, not _unhandled_input: the full-screen background Control would
# otherwise swallow mouse clicks before they got here.
func _input(event: InputEvent) -> void:
	if _done or not ScreenContext.is_any_press(event):
		return
	_done = true
	get_viewport().set_input_as_handled()
	back_requested.emit()
