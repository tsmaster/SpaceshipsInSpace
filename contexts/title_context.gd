class_name TitleContext
extends ScreenContext
## Title screen: the game's name in green on black. Emits `dismissed` on the
## first key, mouse button or gamepad button press.

signal dismissed

const GREEN := Color(0.2, 1.0, 0.3)
## Lazenby Computer Smooth (CC BY-SA); see assets/fonts/README.md.
const TITLE_FONT := preload("res://assets/fonts/LazenbyCompSmooth.ttf")

var _title := ""
var _done := false


func bind_dependencies(title: String) -> void:
	_title = title


func build() -> void:
	super.build()
	var background := ColorRect.new()
	background.color = Color.BLACK
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.add_child(background)


# build() runs before bind_dependencies(), so anything that shows the bound
# title is created here.
func setup() -> void:
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.add_child(center)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 48)
	center.add_child(box)

	box.add_child(_make_label(_title, 88, GREEN, TITLE_FONT))
	box.add_child(_make_label("Press any key", 24, GREEN.darkened(0.4)))


# _input, not _unhandled_input: the full-screen background Control would
# otherwise swallow mouse clicks before they got here.
func _input(event: InputEvent) -> void:
	if _done or not accepts_press(event):
		return
	_done = true
	# Mark the event handled before emitting: the listener mounts the next
	# screen, which removes this node from the tree, and the same press must
	# not also reach that screen.
	get_viewport().set_input_as_handled()
	dismissed.emit()


func _make_label(
	text: String, size: int, color: Color, font: Font = null
) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var settings := LabelSettings.new()
	settings.font_size = size
	settings.font_color = color
	if font != null:
		settings.font = font
	label.label_settings = settings
	return label
