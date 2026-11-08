class_name RetroLook
extends RefCounted
## Theme lookups shared by RetroMenu and RetroTextPanel.
##
## Reads the theme type "RetroMenu" from a control and falls back to a built-in
## retro look for anything the theme does not provide. Each control owns one
## instance, which caches the generated fallback styleboxes.

const THEME_TYPE := &"RetroMenu"

var _fallback_panel: StyleBox
var _fallback_cursor: StyleBox


func constant(control: Control, name: StringName, default: int) -> int:
	if control.has_theme_constant(name, THEME_TYPE):
		return control.get_theme_constant(name, THEME_TYPE)
	return default


func font(control: Control) -> Font:
	if control.has_theme_font(&"font", THEME_TYPE):
		return control.get_theme_font(&"font", THEME_TYPE)
	return ThemeDB.fallback_font


func font_size(control: Control) -> int:
	if control.has_theme_font_size(&"font_size", THEME_TYPE):
		return control.get_theme_font_size(&"font_size", THEME_TYPE)
	return 16


func color(control: Control, color_name: StringName) -> Color:
	if control.has_theme_color(color_name, THEME_TYPE):
		return control.get_theme_color(color_name, THEME_TYPE)
	match color_name:
		&"font_disabled_color":
			return Color(0.4, 0.4, 0.45)
		&"arrow_color":
			return Color(1, 1, 0.6)
	return Color.WHITE


func panel_style(control: Control) -> StyleBox:
	if control.has_theme_stylebox(&"panel", THEME_TYPE):
		return control.get_theme_stylebox(&"panel", THEME_TYPE)
	if _fallback_panel == null:
		_fallback_panel = _make_fallback_panel()
	return _fallback_panel


func cursor_style(control: Control) -> StyleBox:
	if control.has_theme_stylebox(&"cursor", THEME_TYPE):
		return control.get_theme_stylebox(&"cursor", THEME_TYPE)
	if _fallback_cursor == null:
		var flat := StyleBoxFlat.new()
		flat.bg_color = Color(1, 1, 1, 0.25)
		_fallback_cursor = flat
	return _fallback_cursor


## Draws a small filled triangle centered on `center`, pointing along
## `direction`.
func draw_arrow(control: Control, center: Vector2, direction: Vector2) -> void:
	var side := direction.orthogonal()
	var points := PackedVector2Array(
		[
			center + direction * 4.0,
			center - direction * 3.0 + side * 4.0,
			center - direction * 3.0 - side * 4.0,
		]
	)
	control.draw_colored_polygon(points, color(control, &"arrow_color"))


## A generated nine-patch: dark blue fill inside a light double border.
func _make_fallback_panel() -> StyleBox:
	const SIZE := 24
	var image := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.05, 0.08, 0.35))
	for i in SIZE:
		for depth in [0, 1, 3]:
			var edge := Color.WHITE if depth < 2 else Color(0.5, 0.55, 0.9)
			image.set_pixel(i, depth, edge)
			image.set_pixel(i, SIZE - 1 - depth, edge)
			image.set_pixel(depth, i, edge)
			image.set_pixel(SIZE - 1 - depth, i, edge)
	var style := StyleBoxTexture.new()
	style.texture = ImageTexture.create_from_image(image)
	style.set_texture_margin_all(8)
	style.set_content_margin_all(8)
	return style
