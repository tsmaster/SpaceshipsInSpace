class_name RetroMenu
extends Control
## Old-school cascading panel menu.
##
## Build a tree of RetroMenuItem, call open(root), and listen for
## item_activated. Controlled with the ui_* input actions and the mouse.
##
## Styling comes from the theme type "RetroMenu". Supported entries:
##   styles:    panel (usually a StyleBoxTexture nine-patch), cursor
##   fonts:     font          font sizes: font_size
##   colors:    font_color, font_disabled_color, arrow_color
##   constants: item_padding, panel_offset_x, panel_offset_y
##     (the offset constants override the panel_offset property, so a Theme can
##     carry the cascade spacing that suits its font)
## Anything missing falls back to a built-in retro look.

## Emitted when a leaf item is chosen.
signal item_activated(item: RetroMenuItem)
## Emitted when a checkbox is toggled, or when a different radio is selected
## (item is the newly selected one). The menu stays open; read item.checked.
signal item_toggled(item: RetroMenuItem)
## Emitted whenever the highlighted item changes.
signal cursor_moved(item: RetroMenuItem)
## Emitted after the menu closes, whether by choosing an item or backing out.
signal closed

const THEME_TYPE := &"RetroMenu"
const ARROW_WIDTH := 10.0
const CHECKBOX_OFF := "[ ] "
const CHECKBOX_ON := "[x] "
const RADIO_OFF := "( ) "
const RADIO_ON := "(x) "

## Where the first panel's top-left corner sits, in this control's local space.
@export var panel_origin := Vector2(16, 16)
## Extra offset of each nested panel relative to its parent, for the cascade
## look. Overridden by the theme constants panel_offset_x / panel_offset_y
## when set.
@export var panel_offset := Vector2(16, 16)
## Up/down wraps from the last row to the first.
@export var wrap_around := true
## Close the whole menu once a leaf item is activated.
@export var close_on_activate := true

## Each entry: {item: RetroMenuItem, cursor: int, top_row: int}
var _panels: Array[Dictionary] = []
var _look := RetroLook.new()


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	visible = false


func is_open() -> bool:
	return not _panels.is_empty()


func open(root: RetroMenuItem) -> void:
	_panels.clear()
	_push_panel(root)
	visible = true
	grab_focus()
	queue_redraw()


func close() -> void:
	if _panels.is_empty():
		return
	_panels.clear()
	visible = false
	closed.emit()


## Closes the top panel; closes the whole menu if it was the last one.
func back() -> void:
	if _panels.size() <= 1:
		close()
		return
	_panels.pop_back()
	queue_redraw()


func current_item() -> RetroMenuItem:
	if _panels.is_empty():
		return null
	var panel: Dictionary = _panels.back()
	return _cursor_item(panel)


# --- input ---------------------------------------------------------------


func _gui_input(event: InputEvent) -> void:
	if _panels.is_empty():
		return
	# Hold on to the viewport: acting on the event may remove this menu from
	# the tree (a listener can mount a new screen), and accept_event() does
	# nothing once the node is outside the tree.
	var viewport := get_viewport()
	if event is InputEventMouseMotion:
		var index := _cell_at(event.position)
		if index >= 0:
			_set_cursor(index)
	elif event is InputEventMouseButton and event.pressed:
		_handle_mouse_button(event)
	elif event.is_action_pressed(&"ui_up", true):
		_move_cursor(0, -1)
	elif event.is_action_pressed(&"ui_down", true):
		_move_cursor(0, 1)
	elif event.is_action_pressed(&"ui_left", true):
		if _columns(_panels.back()) > 1:
			_move_cursor(-1, 0)
		else:
			back()
	elif event.is_action_pressed(&"ui_right", true):
		if _columns(_panels.back()) > 1:
			_move_cursor(1, 0)
		else:
			_activate_current(true)
	elif event.is_action_pressed(&"ui_accept"):
		_activate_current()
	elif event.is_action_pressed(&"ui_cancel"):
		back()
	else:
		return
	viewport.set_input_as_handled()


func _handle_mouse_button(event: InputEventMouseButton) -> void:
	match event.button_index:
		MOUSE_BUTTON_LEFT:
			var index := _cell_at(event.position)
			if index >= 0:
				_set_cursor(index)
				_activate_current()
			elif not _top_rect().has_point(event.position):
				back()
		MOUSE_BUTTON_RIGHT:
			back()
		MOUSE_BUTTON_WHEEL_UP:
			_scroll(-1)
		MOUSE_BUTTON_WHEEL_DOWN:
			_scroll(1)


func _move_cursor(dx: int, dy: int) -> void:
	var panel: Dictionary = _panels.back()
	var count: int = panel.item.children.size()
	var cols := _columns(panel)
	var rows := _row_count(panel)
	var col: int = panel.cursor % cols + dx
	var row: int = panel.cursor / cols + dy
	col = clampi(col, 0, cols - 1)
	if wrap_around:
		row = posmod(row, rows)
	else:
		row = clampi(row, 0, rows - 1)
	# The last row may be only partly filled.
	_set_cursor(mini(row * cols + col, count - 1))


func _set_cursor(index: int) -> void:
	var panel: Dictionary = _panels.back()
	if index == panel.cursor:
		return
	panel.cursor = index
	_scroll_to_cursor(panel)
	queue_redraw()
	cursor_moved.emit(_cursor_item(panel))


func _scroll(delta_rows: int) -> void:
	var panel: Dictionary = _panels.back()
	panel.top_row = clampi(
		panel.top_row + delta_rows, 0, _row_count(panel) - _visible_rows(panel)
	)
	queue_redraw()


func _scroll_to_cursor(panel: Dictionary) -> void:
	var row: int = panel.cursor / _columns(panel)
	var visible_rows := _visible_rows(panel)
	if row < panel.top_row:
		panel.top_row = row
	elif row >= panel.top_row + visible_rows:
		panel.top_row = row - visible_rows + 1


## `from_right` is true when triggered by ui_right, which opens submenus and
## activates plain items but never flips a checkbox or radio.
func _activate_current(from_right := false) -> void:
	var item := current_item()
	if item == null or not item.enabled:
		return
	if item.type == RetroMenuItem.Type.CHECKBOX:
		if not from_right:
			item.checked = not item.checked
			queue_redraw()
			item_toggled.emit(item)
	elif item.type == RetroMenuItem.Type.RADIO:
		# Radios can't be switched off by choosing them again.
		if not from_right and not item.checked:
			var panel: Dictionary = _panels.back()
			panel.item.select_radio(item)
			queue_redraw()
			item_toggled.emit(item)
	elif item.is_submenu():
		_push_panel(item)
		queue_redraw()
	else:
		item_activated.emit(item)
		if close_on_activate:
			close()


func _push_panel(item: RetroMenuItem) -> void:
	if item.children.is_empty():
		return
	_panels.append({"item": item, "cursor": 0, "top_row": 0})


# --- layout --------------------------------------------------------------


func _cursor_item(panel: Dictionary) -> RetroMenuItem:
	return panel.item.children[panel.cursor]


func _columns(panel: Dictionary) -> int:
	return maxi(1, panel.item.columns)


func _row_count(panel: Dictionary) -> int:
	return ceili(float(panel.item.children.size()) / _columns(panel))


func _visible_rows(panel: Dictionary) -> int:
	var rows := _row_count(panel)
	var limit: int = panel.item.max_visible_rows
	return rows if limit <= 0 else mini(rows, limit)


## Geometry of one panel: outer rect, where the cells start, and the cell size.
func _layout(panel_index: int) -> Dictionary:
	var panel: Dictionary = _panels[panel_index]
	var font := _font()
	var font_size := _font_size()
	var pad := _look.constant(self, &"item_padding", 4)
	var indicator_width := _indicator_width(panel.item, font, font_size)
	var widest := 0.0
	for child: RetroMenuItem in panel.item.children:
		widest = maxf(
			widest,
			(
				font
				. get_string_size(
					child.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size
				)
				. x
			)
		)
	var cell := Vector2(
		indicator_width + widest + pad * 2 + ARROW_WIDTH,
		font.get_height(font_size) + pad * 2
	)
	var style := _panel_style()
	var border := Vector2(
		style.get_margin(SIDE_LEFT), style.get_margin(SIDE_TOP)
	)
	var content := Vector2(
		_columns(panel) * cell.x, _visible_rows(panel) * cell.y
	)
	var origin := panel_origin + _panel_offset() * panel_index
	return {
		"rect":
		Rect2(
			origin,
			(
				content
				+ border
				+ Vector2(
					style.get_margin(SIDE_RIGHT), style.get_margin(SIDE_BOTTOM)
				)
			)
		),
		"content_origin": origin + border,
		"cell": cell,
		"pad": pad,
		"indicator_width": indicator_width,
	}


## Room reserved before the text of every row when any child is a checkbox or
## radio, so the labels line up. It fits the widest indicator string in use.
func _indicator_width(item: RetroMenuItem, font: Font, font_size: int) -> float:
	var has_checkbox := false
	var has_radio := false
	for child: RetroMenuItem in item.children:
		has_checkbox = has_checkbox or child.type == RetroMenuItem.Type.CHECKBOX
		has_radio = has_radio or child.type == RetroMenuItem.Type.RADIO
	var widest := 0.0
	var strings: Array[String] = []
	if has_checkbox:
		strings.append_array([CHECKBOX_OFF, CHECKBOX_ON])
	if has_radio:
		strings.append_array([RADIO_OFF, RADIO_ON])
	for text in strings:
		widest = maxf(
			widest,
			(
				font
				. get_string_size(
					text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size
				)
				. x
			)
		)
	return widest


## The "[x] " style prefix for a checkbox or radio, or "" for other items.
func _indicator_text(item: RetroMenuItem) -> String:
	match item.type:
		RetroMenuItem.Type.CHECKBOX:
			return CHECKBOX_ON if item.checked else CHECKBOX_OFF
		RetroMenuItem.Type.RADIO:
			return RADIO_ON if item.checked else RADIO_OFF
	return ""


func _top_rect() -> Rect2:
	return _layout(_panels.size() - 1).rect


## Index of the child of the top panel under the local point, or -1.
func _cell_at(point: Vector2) -> int:
	var panel: Dictionary = _panels.back()
	var layout := _layout(_panels.size() - 1)
	var local: Vector2 = point - layout.content_origin
	if local.x < 0 or local.y < 0:
		return -1
	var col := int(local.x / layout.cell.x)
	var row := int(local.y / layout.cell.y)
	if col >= _columns(panel) or row >= _visible_rows(panel):
		return -1
	var index: int = (row + panel.top_row) * _columns(panel) + col
	return index if index < panel.item.children.size() else -1


# --- drawing -------------------------------------------------------------


func _draw() -> void:
	for i in _panels.size():
		_draw_panel(i, i == _panels.size() - 1)


func _draw_panel(panel_index: int, is_top: bool) -> void:
	var panel: Dictionary = _panels[panel_index]
	var layout := _layout(panel_index)
	var font := _font()
	var font_size := _font_size()
	var cols := _columns(panel)
	var visible_rows := _visible_rows(panel)
	draw_style_box(_panel_style(), layout.rect)

	var children: Array[RetroMenuItem] = panel.item.children
	for row in visible_rows:
		for col in cols:
			var index: int = (row + panel.top_row) * cols + col
			if index >= children.size():
				break
			var child := children[index]
			var cell_pos: Vector2 = (
				layout.content_origin
				+ Vector2(col * layout.cell.x, row * layout.cell.y)
			)
			if index == panel.cursor:
				draw_style_box(_cursor_style(), Rect2(cell_pos, layout.cell))
				# Dim the cursor on parent panels so the active panel stands out.
				if not is_top:
					draw_rect(
						Rect2(cell_pos, layout.cell), Color(0, 0, 0, 0.35)
					)
			var color := _color(
				&"font_color" if child.enabled else &"font_disabled_color"
			)
			var baseline := (
				cell_pos
				+ Vector2(layout.pad, layout.pad + font.get_ascent(font_size))
			)
			var indicator := _indicator_text(child)
			if indicator != "":
				draw_string(
					font,
					baseline,
					indicator,
					HORIZONTAL_ALIGNMENT_LEFT,
					-1,
					font_size,
					color
				)
			baseline.x += layout.indicator_width
			draw_string(
				font,
				baseline,
				child.text,
				HORIZONTAL_ALIGNMENT_LEFT,
				-1,
				font_size,
				color
			)
			if child.is_submenu():
				_draw_arrow(
					(
						cell_pos
						+ Vector2(
							layout.cell.x - ARROW_WIDTH, layout.cell.y * 0.5
						)
					),
					Vector2.RIGHT
				)

	# Scroll indicators sit on the right edge of the panel.
	var edge_x: float = layout.rect.end.x - ARROW_WIDTH
	if panel.top_row > 0:
		_draw_arrow(Vector2(edge_x, layout.rect.position.y + 6), Vector2.UP)
	if panel.top_row + visible_rows < _row_count(panel):
		_draw_arrow(Vector2(edge_x, layout.rect.end.y - 6), Vector2.DOWN)


# --- theme lookups with built-in fallbacks -------------------------------


func _panel_offset() -> Vector2:
	return Vector2(
		_look.constant(self, &"panel_offset_x", int(panel_offset.x)),
		_look.constant(self, &"panel_offset_y", int(panel_offset.y))
	)


func _font() -> Font:
	return _look.font(self)


func _font_size() -> int:
	return _look.font_size(self)


func _color(color_name: StringName) -> Color:
	return _look.color(self, color_name)


func _panel_style() -> StyleBox:
	return _look.panel_style(self)


func _cursor_style() -> StyleBox:
	return _look.cursor_style(self)


func _draw_arrow(center: Vector2, direction: Vector2) -> void:
	_look.draw_arrow(self, center, direction)
