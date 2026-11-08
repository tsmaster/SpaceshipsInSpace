class_name RetroTextPanel
extends Control
## A panel of wrapped text (instructions, credits, an about page) that looks
## like a RetroMenu panel.
##
## Call open(text, title) and listen for closed. It reads the same theme type
## as RetroMenu ("RetroMenu"): panel, font, font_size, font_color,
## arrow_color and item_padding, with the same built-in fallbacks, so one Theme
## restyles both.
##
## Input: ui_up / ui_down scroll a line, ui_page_up / ui_page_down a page, and
## the mouse wheel scrolls. ui_accept, ui_cancel, a right-click or a click
## outside the panel closes it.

## Emitted after the panel closes.
signal closed
## Emitted when a [url] link in BBCode text is clicked. `meta` is the url value.
signal link_clicked(meta: Variant)

## Where the panel's top-left corner sits, in this control's local space, when
## `centered` is off.
@export var panel_origin := Vector2(16, 16)
## Size of the panel including its border.
@export var panel_size := Vector2(480, 320)
## Center the panel in this control instead of using panel_origin.
@export var centered := false

var _look := RetroLook.new()
var _title := ""
var _label: RichTextLabel
var _open := false


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	visible = false
	_label = RichTextLabel.new()
	_label.focus_mode = Control.FOCUS_NONE
	_label.selection_enabled = false
	_label.context_menu_enabled = false
	_label.scroll_following = false
	_label.meta_clicked.connect(
		func(meta: Variant) -> void: link_clicked.emit(meta)
	)
	add_child(_label, false, Node.INTERNAL_MODE_FRONT)
	# The scroll bar would look out of place, and the arrows show what is
	# hidden, so it is given no size or appearance.
	var bar := _label.get_v_scroll_bar()
	for style_name in [&"scroll", &"grabber", &"grabber_highlight"]:
		bar.add_theme_stylebox_override(style_name, StyleBoxEmpty.new())
	bar.add_theme_stylebox_override(&"grabber_pressed", StyleBoxEmpty.new())
	bar.value_changed.connect(func(_v: float) -> void: queue_redraw())
	_label.finished.connect(queue_redraw)


func is_open() -> bool:
	return _open


## Shows `text`. With `bbcode` on, the text may use BBCode tags such as [b],
## [color] and [url]; otherwise it is shown as is.
func open(text: String, title := "", bbcode := false) -> void:
	_title = title
	_label.bbcode_enabled = bbcode
	_label.text = text
	_label.scroll_to_line(0)
	_open = true
	visible = true
	_apply_theme()
	grab_focus()
	queue_redraw()


func close() -> void:
	if not _open:
		return
	_open = false
	visible = false
	closed.emit()


## The panel's outer rectangle in this control's local space.
func panel_rect() -> Rect2:
	var origin := panel_origin
	if centered:
		origin = ((size - panel_size) * 0.5).floor()
	return Rect2(origin, panel_size)


## True when there is text above or below the visible part.
func can_scroll_up() -> bool:
	return _label.get_v_scroll_bar().value > 0.0


func can_scroll_down() -> bool:
	var bar := _label.get_v_scroll_bar()
	return bar.value + bar.page < bar.max_value - 0.5


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED or what == NOTIFICATION_RESIZED:
		if _label != null:
			_apply_theme()
			queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if not _open:
		return
	# See RetroMenu._gui_input: a listener may remove this node from the tree.
	var viewport := get_viewport()
	if event is InputEventMouseButton and event.pressed:
		if not _handle_mouse_button(event):
			return
	elif event.is_action_pressed(&"ui_up", true):
		_scroll_by(-1)
	elif event.is_action_pressed(&"ui_down", true):
		_scroll_by(1)
	elif event.is_action_pressed(&"ui_page_up", true):
		_scroll_by(-_page_lines())
	elif event.is_action_pressed(&"ui_page_down", true):
		_scroll_by(_page_lines())
	elif (
		event.is_action_pressed(&"ui_accept")
		or event.is_action_pressed(&"ui_cancel")
	):
		close()
	else:
		return
	viewport.set_input_as_handled()


## Returns true when the click was used. The wheel and clicks on links are left
## to the label.
func _handle_mouse_button(event: InputEventMouseButton) -> bool:
	match event.button_index:
		MOUSE_BUTTON_RIGHT:
			close()
			return true
		MOUSE_BUTTON_LEFT:
			if not panel_rect().has_point(event.position):
				close()
				return true
	return false


func _scroll_by(lines: int) -> void:
	var bar := _label.get_v_scroll_bar()
	var line_height := _look.font(self).get_height(_look.font_size(self))
	bar.value = clampf(
		bar.value + lines * line_height, 0.0, bar.max_value - bar.page
	)


func _page_lines() -> int:
	var line_height := _look.font(self).get_height(_look.font_size(self))
	return maxi(1, int(_label.size.y / line_height) - 1)


## Rectangle (local space) holding the title, then the text.
func _content_rect() -> Rect2:
	var style := _look.panel_style(self)
	var rect := panel_rect()
	var pad := _look.constant(self, &"item_padding", 4)
	var left := style.get_margin(SIDE_LEFT) + pad
	var top := style.get_margin(SIDE_TOP) + pad
	var right := style.get_margin(SIDE_RIGHT) + pad
	var bottom := style.get_margin(SIDE_BOTTOM) + pad
	return Rect2(
		rect.position + Vector2(left, top),
		rect.size - Vector2(left + right, top + bottom)
	)


func _title_height() -> float:
	if _title == "":
		return 0.0
	var pad := _look.constant(self, &"item_padding", 4)
	return _look.font(self).get_height(_look.font_size(self)) + pad * 2


func _apply_theme() -> void:
	var font := _look.font(self)
	var font_size := _look.font_size(self)
	var color := _look.color(self, &"font_color")
	for style_name in [&"normal_font", &"bold_font", &"italics_font"]:
		_label.add_theme_font_override(style_name, font)
	_label.add_theme_font_override(&"mono_font", font)
	_label.add_theme_font_override(&"bold_italics_font", font)
	for size_name in [
		&"normal_font_size",
		&"bold_font_size",
		&"italics_font_size",
		&"bold_italics_font_size",
		&"mono_font_size",
	]:
		_label.add_theme_font_size_override(size_name, font_size)
	_label.add_theme_color_override(&"default_color", color)
	var content := _content_rect()
	var title_height := _title_height()
	_label.position = content.position + Vector2(0, title_height)
	_label.size = Vector2(
		content.size.x, maxf(0.0, content.size.y - title_height)
	)


func _draw() -> void:
	if not _open:
		return
	var rect := panel_rect()
	draw_style_box(_look.panel_style(self), rect)
	var content := _content_rect()
	if _title != "":
		var font := _look.font(self)
		var font_size := _look.font_size(self)
		var pad := _look.constant(self, &"item_padding", 4)
		var baseline := (
			content.position + Vector2(0, pad + font.get_ascent(font_size))
		)
		draw_string(
			font,
			baseline,
			_title,
			HORIZONTAL_ALIGNMENT_LEFT,
			content.size.x,
			font_size,
			_look.color(self, &"font_color")
		)
		var line_y := content.position.y + _title_height() - pad * 0.5
		draw_line(
			Vector2(content.position.x, line_y),
			Vector2(content.end.x, line_y),
			_look.color(self, &"arrow_color")
		)
	# Scroll indicators sit on the right edge, as in RetroMenu.
	var edge_x := rect.end.x - 10.0
	if can_scroll_up():
		_look.draw_arrow(self, Vector2(edge_x, rect.position.y + 6), Vector2.UP)
	if can_scroll_down():
		_look.draw_arrow(self, Vector2(edge_x, rect.end.y - 6), Vector2.DOWN)
