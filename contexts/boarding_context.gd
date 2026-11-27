class_name BoardingContext
extends ScreenContext
## The boarding mission screen (design.md 3.9). Pick a boarder (click, or Tab),
## then click a green cell to move, a circled door to open or close it, or a
## ringed enemy to attack (hand to hand when adjacent, otherwise a shot). Enter
## ends your turn, R restarts, Esc leaves. With touch_controls, taps do the same
## and a button column has Next, End turn and Back.

signal back_requested

const HINT_GREEN := Color(0.3, 1.0, 0.35, 0.75)
const SAFE := Color(0.3, 1.0, 0.35)
const TOUCH_COLUMN_WIDTH := 224
const LOG_LINES := 4

## Where battle logs are written (see BattleLogFile); empty turns logging off.
var log_directory := "user://battle_logs"
var touch_controls := TouchTheme.wanted()
## Pause between the computer's actions, so you can follow them.
var enemy_delay := 0.6

var fight: BoardingAction
var selected: Skirmish.Unit
var view: InteriorView
var _hud: Label
var _log: Label
var _buttons: VBoxContainer
var _next: Button
var _end: Button
var _busy := false
var _battle_log: BattleLogFile


func build() -> void:
	super.build()
	var background := ColorRect.new()
	background.color = Color.BLACK
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.add_child(background)

	view = InteriorView.new()
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.offset_left = 16
	view.offset_top = 112
	view.offset_right = -16
	view.offset_bottom = -112
	screen.add_child(view)

	var heading := Label.new()
	var title := MissionCatalog.title(BoardingAction.MISSION_ID)
	heading.text = title if touch_controls else title + "    (Tab: next crew, Enter: end turn, R: restart, Esc: back)"
	heading.position = Vector2(16, 12)
	heading.add_theme_color_override("font_color", TitleContext.GREEN)
	screen.add_child(heading)

	_hud = Label.new()
	_hud.position = Vector2(16, 38)
	_hud.add_theme_color_override("font_color", HINT_GREEN)
	screen.add_child(_hud)

	_log = Label.new()
	_log.anchor_top = 1.0
	_log.anchor_bottom = 1.0
	_log.anchor_right = 1.0
	_log.offset_left = 16
	_log.offset_right = -16
	_log.offset_top = -112
	_log.offset_bottom = -8
	_log.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_log.add_theme_color_override("font_color", Color(0.6, 0.75, 0.6, 0.85))
	screen.add_child(_log)

	if touch_controls:
		_buttons = VBoxContainer.new()
		_buttons.anchor_left = 1.0
		_buttons.anchor_right = 1.0
		_buttons.anchor_bottom = 1.0
		_buttons.offset_left = -TOUCH_COLUMN_WIDTH + 12
		_buttons.offset_right = -12
		_buttons.offset_top = 88
		_buttons.offset_bottom = -12
		_buttons.add_theme_constant_override("separation", 8)
		screen.add_child(_buttons)
		_next = _add_button("Next crew", cycle_crew)
		_end = _add_button("End turn", go)
		_add_button("Back", back_requested.emit)
		view.offset_top = 136
		view.offset_right = -TOUCH_COLUMN_WIDTH - 16
		view.offset_bottom = -132
		_log.offset_right = -TOUCH_COLUMN_WIDTH - 4
		_log.offset_top = -132

	start_fight(randi())


func _add_button(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_vertical = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", 26)
	button.add_theme_color_override("font_color", SAFE)
	button.add_theme_color_override("font_disabled_color", SAFE.darkened(0.6))
	for state_name in ["normal", "hover", "pressed", "disabled"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.1, 0.3, 0.12) if state_name == "pressed" else Color.BLACK
		style.border_color = SAFE.darkened(0.7 if state_name == "disabled" else 0.2)
		style.set_border_width_all(2)
		style.set_corner_radius_all(6)
		button.add_theme_stylebox_override(state_name, style)
	button.pressed.connect(action)
	_buttons.add_child(button)
	return button


func start_fight(p_seed: int) -> void:
	_close_battle_log("restarted")
	fight = BoardingAction.make(p_seed)
	_battle_log = BattleLogFile.open_new(log_directory, p_seed, "boarding")
	if _battle_log != null:
		for e in fight.events:
			_battle_log.write_event(e)
		fight.event_logged.connect(_battle_log.write_event)
		print("Battle log: ", ProjectSettings.globalize_path(_battle_log.path))
	view.fight = fight
	view.objective_room = fight.objective_room
	_busy = false
	selected = fight.living(0)[0]
	_refresh()


func _close_battle_log(reason: String) -> void:
	if fight != null:
		fight.abandon(reason)
	if _battle_log != null:
		_battle_log.close()
		_battle_log = null


func _exit_tree() -> void:
	_close_battle_log("left")


# -- Player turn --------------------------------------------------------------


func _playing() -> bool:
	return not _busy and fight.phase == Skirmish.Phase.PLAY and fight.side == 0


## Choose a boarder. Returns false if that one cannot be chosen now.
func select(unit: Skirmish.Unit) -> bool:
	if not _playing() or unit == null or not unit.alive or unit.side != 0:
		return false
	selected = unit
	_refresh()
	return true


## The next boarder with action points left (the previous one if `step` is -1).
func cycle_crew(step := 1) -> void:
	if not _playing():
		return
	var crew := fight.living(0)
	var from := crew.find(selected)
	for i in range(1, crew.size() + 1):
		var unit: Skirmish.Unit = crew[posmod(from + i * step, crew.size())]
		if unit.ap > 0:
			select(unit)
			return


## A click on a cell: pick a boarder, attack an enemy, or walk there.
func click_cell(cell: Vector2i) -> void:
	if not _playing():
		return
	var there := fight.unit_at(cell)
	if there != null and there.side == 0:
		select(there)
	elif there != null:
		attack(there)
	elif selected != null and fight.move(selected, cell):
		_after_action()


## Hand to hand if adjacent, otherwise a shot.
func attack(target: Skirmish.Unit) -> bool:
	if not _playing() or selected == null:
		return false
	if fight.melee(selected, target) or fight.shoot(selected, target):
		_after_action()
		return true
	return false


func use_door(a: Vector2i, b: Vector2i) -> bool:
	if not _playing() or selected == null or not fight.use_door(selected, a, b):
		return false
	_after_action()
	return true


## Move on from a boarder who is spent.
func _after_action() -> void:
	if fight.phase == Skirmish.Phase.PLAY and (selected == null or not selected.alive or selected.ap == 0):
		cycle_crew()
	_refresh()


## Enter or the End turn button: end the turn, or fight again.
func go() -> void:
	if fight.phase == Skirmish.Phase.OVER:
		start_fight(randi())
	elif _playing():
		end_turn()


func end_turn() -> void:
	if not _playing():
		return
	fight.end_turn()
	if fight.phase == Skirmish.Phase.PLAY:
		await _run_enemy_turn()
	_refresh()


# -- Computer turn ------------------------------------------------------------


func _run_enemy_turn() -> void:
	var mine := fight  # a restart during a pause abandons this turn
	_busy = true
	_refresh()
	for unit in mine.living(1):
		while mine == fight and mine.phase == Skirmish.Phase.PLAY and mine.ai_action(unit):
			_refresh()
			await _pause()
	if mine != fight:
		return
	if fight.phase == Skirmish.Phase.PLAY:
		fight.end_turn()
	_busy = false
	if fight.phase == Skirmish.Phase.PLAY:
		if selected == null or not selected.alive:
			selected = fight.living(0)[0]
	_refresh()


func _pause() -> void:
	if enemy_delay > 0.0 and is_inside_tree():
		await get_tree().create_timer(enemy_delay).timeout


# -- Input --------------------------------------------------------------------


func _input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton) or not event.pressed or event.button_index != MOUSE_BUTTON_LEFT:
		return
	if _buttons != null and _buttons.get_global_rect().has_point(event.position):
		return
	if view.get_global_rect().has_point(event.position):
		click_at(event.position - view.global_position)


## A click at a pixel of the deck plan: a door if one is under it, else a cell.
func click_at(pixel: Vector2) -> void:
	var door := view.door_at(pixel)
	if not door.is_empty():
		use_door(door[0], door[1])
	else:
		click_cell(view.cell_at(pixel))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		back_requested.emit()
	elif event.is_action_pressed(&"ui_accept"):
		if fight.phase == Skirmish.Phase.PLAY:
			go()
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_R:
			start_fight(randi())
		elif event.keycode == KEY_TAB:
			cycle_crew(-1 if event.shift_pressed else 1)


# -- Display ------------------------------------------------------------------


func _refresh() -> void:
	var targets := []
	var doors := []
	var reach := {}
	if _playing() and selected != null and selected.alive:
		reach = fight.reachable(selected)
		for foe in fight.living(1):
			if fight.can_melee(selected, foe):
				targets.append({"unit": foe, "text": "%d%%" % roundi(Skirmish.chance(fight.melee_need(selected, foe)) * 100.0)})
			elif fight.can_shoot(selected, foe):
				targets.append({"unit": foe, "text": "%d%%" % roundi(Skirmish.chance(fight.shot_need(selected, foe)) * 100.0)})
		for d in ShipLayout.ORTHO:
			if fight.can_use_door(selected, selected.cell, selected.cell + d):
				doors.append([selected.cell, selected.cell + d])
	view.selected = selected if _playing() else null
	view.reach = reach
	view.targets = targets
	view.usable_doors = doors
	view.queue_redraw()
	_hud.text = _hud_text(targets)
	_log.text = "\n".join(fight.log_lines.slice(-LOG_LINES))
	if _buttons != null:
		_next.disabled = not _playing()
		_end.text = "Again" if fight.phase == Skirmish.Phase.OVER else "End turn"
		_end.disabled = fight.phase == Skirmish.Phase.PLAY and not _playing()


func _hud_text(targets: Array) -> String:
	if fight.phase == Skirmish.Phase.OVER:
		var verdict := "MISSION COMPLETE" if fight.winner == 0 else "MISSION FAILED"
		return "%s.  %s" % [verdict, "Tap Again to fight again, Back to leave." if touch_controls else "Press R to fight again, Esc to leave."]
	var text := "Turn %d of %d   Take the %s: end a turn with crew on it and no defender there\n" % [fight.turn, fight.turn_limit, fight.objective_room]
	if not _playing():
		return text + "Enemy turn..." + _alarm_note()
	text += "%s  health %d/%d  action points %d" % [selected.name, selected.hp, selected.max_hp, selected.ap]
	if not targets.is_empty():
		var parts: Array = targets.map(func(t: Dictionary) -> String:
			var foe: Skirmish.Unit = t["unit"]
			return "%s %s %s (%d/%d)" % ["strike" if fight.can_melee(selected, foe) else "shoot", foe.name, t["text"], foe.hp, foe.max_hp])
		text += "   " + ", ".join(parts)
	text += "\nMove %d a cell, door %d, attack %d.   " % [Skirmish.MOVE_COST, Skirmish.DOOR_COST, Skirmish.SHOOT_COST]
	if fight.living(0).all(func(u: Skirmish.Unit) -> bool: return u.ap == 0):
		text += "Everyone is spent: " + ("tap End turn" if touch_controls else "press Enter")
	return text + _alarm_note()


## What the player needs to know about the alarm, if anything.
func _alarm_note() -> String:
	if fight.alarm_raised:
		return "   ALARM: the whole ship is awake"
	var runners: Array = fight.living(1).filter(func(u: Skirmish.Unit) -> bool: return u.hurt() and not u.guard)
	if runners.is_empty():
		return ""
	var names: Array = runners.map(func(u: Skirmish.Unit) -> String: return u.name)
	return "   %s fleeing to sound the alarm (!)" % (", ".join(names) + (" is" if names.size() == 1 else " are"))
