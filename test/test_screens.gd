extends GdUnitTestSuite
## Covers the title screen, main menu and placeholder screen, mounted under a
## plain Context the way GameRoot does it.

var parent: Context


## GameRoot without its automatic start, so tests drive the mounts themselves.
class QuietRoot:
	extends GameRoot

	func _init() -> void:
		battle_log_directory = ""  # tests do not write battle logs

	func _ready() -> void:
		pass


func before_test() -> void:
	parent = auto_free(Context.new())
	add_child(parent)


func after_test() -> void:
	# Let queue_free() of removed contexts finish before orphans are counted.
	await get_tree().process_frame


func _press_action(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	get_viewport().push_input(event)


func _press_key(keycode: Key, pressed := true, echo := false) -> void:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.pressed = pressed
	event.echo = echo
	get_viewport().push_input(event)


func _click() -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.position = Vector2(5, 5)
	get_viewport().push_input(event)


func _mount_title() -> TitleContext:
	var title := TitleContext.new()
	await parent.replace_child(
		title, func() -> void: title.bind_dependencies("Test Title")
	)
	title.input_delay_seconds = 0.0
	return title


func test_title_dismisses_on_a_key() -> void:
	var title := await _mount_title()
	var dismissed := [0]
	title.dismissed.connect(func() -> void: dismissed[0] += 1)
	_press_key(KEY_SPACE)
	assert_int(dismissed[0]).is_equal(1)


func test_title_dismisses_on_a_mouse_click() -> void:
	var title := await _mount_title()
	var dismissed := [0]
	title.dismissed.connect(func() -> void: dismissed[0] += 1)
	_click()
	assert_int(dismissed[0]).is_equal(1)


func test_title_ignores_presses_during_the_input_delay() -> void:
	var title := await _mount_title()
	title.input_delay_seconds = 60.0
	var dismissed := [0]
	title.dismissed.connect(func() -> void: dismissed[0] += 1)
	_press_key(KEY_SPACE)
	_click()
	assert_int(dismissed[0]).is_equal(0)


func test_title_ignores_key_release_and_repeat() -> void:
	var title := await _mount_title()
	var dismissed := [0]
	title.dismissed.connect(func() -> void: dismissed[0] += 1)
	_press_key(KEY_SPACE, false)
	_press_key(KEY_SPACE, true, true)
	assert_int(dismissed[0]).is_equal(0)


func test_title_dismisses_only_once() -> void:
	var title := await _mount_title()
	var dismissed := [0]
	title.dismissed.connect(func() -> void: dismissed[0] += 1)
	_press_key(KEY_A)
	_press_key(KEY_B)
	_click()
	assert_int(dismissed[0]).is_equal(1)


func test_title_shows_the_game_title() -> void:
	var title := await _mount_title()
	var texts: Array[String] = []
	for label in title.screen.find_children("*", "Label", true, false):
		texts.append(label.text)
	assert_array(texts).contains(["Test Title"])


func test_title_uses_the_title_font() -> void:
	var title := await _mount_title()
	var big: Label
	for label in title.screen.find_children("*", "Label", true, false):
		if label.text == "Test Title":
			big = label
	assert_object(big.label_settings.font).is_same(TitleContext.TITLE_FONT)


func test_main_menu_reports_the_chosen_entry() -> void:
	var menu := MainMenuContext.new()
	await parent.replace_child(
		menu, func() -> void: menu.bind_dependencies("t")
	)
	var chosen: Array[int] = []
	menu.choice_made.connect(func(c: int) -> void: chosen.append(c))
	for i in 6:
		_press_action(&"ui_down")
	_press_action(&"ui_accept")
	assert_array(chosen).is_equal([MainMenuContext.Choice.SETTINGS])


func test_main_menu_stays_open_after_backing_out() -> void:
	var menu := MainMenuContext.new()
	await parent.replace_child(
		menu, func() -> void: menu.bind_dependencies("t")
	)
	_press_action(&"ui_cancel")
	var chosen: Array[int] = []
	menu.choice_made.connect(func(c: int) -> void: chosen.append(c))
	_press_action(&"ui_accept")
	assert_array(chosen).is_equal([MainMenuContext.Choice.NEW_CAMPAIGN])


func test_coming_soon_returns_on_a_key() -> void:
	var screen := ComingSoonContext.new()
	await parent.replace_child(
		screen, func() -> void: screen.bind_dependencies("Thing")
	)
	screen.input_delay_seconds = 0.0
	var backed := [0]
	screen.back_requested.connect(func() -> void: backed[0] += 1)
	_press_key(KEY_ENTER)
	assert_int(backed[0]).is_equal(1)


func test_credits_close_returns_to_the_menu() -> void:
	var credits := CreditsContext.new()
	await parent.replace_child(credits)
	var backed := [0]
	credits.back_requested.connect(func() -> void: backed[0] += 1)
	_press_action(&"ui_cancel")
	assert_int(backed[0]).is_equal(1)


func test_root_opens_credits_from_the_menu() -> void:
	var root := QuietRoot.new()
	add_child(root)
	auto_free(root)
	await root.start()
	await root.mount_main_menu()
	for i in 7:
		_press_action(&"ui_down")
	_press_action(&"ui_accept")  # Credits
	await get_tree().process_frame
	assert_object(root.get_child_context()).is_instanceof(CreditsContext)


func test_sandbox_goes_back_on_cancel() -> void:
	var sandbox := SandboxContext.new()
	sandbox.log_directory = ""
	sandbox.asteroid_count = 0
	await parent.replace_child(sandbox)
	var backed := [0]
	sandbox.back_requested.connect(func() -> void: backed[0] += 1)
	_press_action(&"ui_cancel")
	assert_int(backed[0]).is_equal(1)


func test_root_opens_the_sandbox_from_the_menu() -> void:
	var root := QuietRoot.new()
	add_child(root)
	auto_free(root)
	await root.start()
	await root.mount_main_menu()
	for i in 2:
		_press_action(&"ui_down")
	_press_action(&"ui_accept")  # Ship Combat Sandbox
	await get_tree().process_frame
	assert_object(root.get_child_context()).is_instanceof(SandboxContext)


func test_root_goes_from_title_to_main_menu() -> void:
	var root := QuietRoot.new()
	add_child(root)
	auto_free(root)
	await root.start()
	await root.mount_title()
	assert_object(root.get_child_context()).is_instanceof(TitleContext)
	var title := root.get_child_context() as TitleContext
	title.input_delay_seconds = 0.0
	_press_key(KEY_SPACE)
	await get_tree().process_frame
	assert_object(root.get_child_context()).is_instanceof(MainMenuContext)


func test_root_opens_placeholder_then_returns_to_menu() -> void:
	var root := QuietRoot.new()
	add_child(root)
	auto_free(root)
	await root.start()
	await root.mount_main_menu()
	_press_action(&"ui_accept")  # New Campaign
	await get_tree().process_frame
	assert_object(root.get_child_context()).is_instanceof(ComingSoonContext)
	(root.get_child_context() as ComingSoonContext).input_delay_seconds = 0.0
	_press_key(KEY_SPACE)
	await get_tree().process_frame
	assert_object(root.get_child_context()).is_instanceof(MainMenuContext)


func test_duel_player_turn_flows_to_the_enemy_and_back() -> void:
	var sandbox := SandboxContext.new()
	sandbox.log_directory = ""
	sandbox.asteroid_count = 0
	sandbox.enemy_delay = 0.0
	await parent.replace_child(sandbox)
	var me := sandbox.duel.active
	assert_int(me.team).is_equal(0)
	# Fly straight ahead, one chosen hex at a time.
	for i in sandbox.plan_speed:
		var end := sandbox.plan_end()
		assert_bool(sandbox.add_step(Hex.neighbor(end["hex"], end["facing"]))).is_true()
	assert_bool(sandbox.confirm_move()).is_true()
	assert_int(sandbox.duel.phase).is_equal(DuelState.Phase.FIRE)
	sandbox.hold_fire()
	await get_tree().process_frame
	# The computer has moved and it is the player's turn again.
	assert_int(sandbox.duel.turn).is_equal(2)
	assert_object(sandbox.duel.active).is_same(me)
	assert_int(sandbox.duel.phase).is_equal(DuelState.Phase.MOVE)


func test_duel_refuses_a_hex_that_is_not_next() -> void:
	var sandbox := SandboxContext.new()
	sandbox.log_directory = ""
	sandbox.asteroid_count = 0
	await parent.replace_child(sandbox)
	assert_bool(sandbox.add_step(sandbox.duel.active.hex + Vector2i(5, 5))).is_false()
	assert_bool(sandbox.confirm_move()).is_false()


func test_duel_speed_changes_only_before_choosing_hexes() -> void:
	var sandbox := SandboxContext.new()
	sandbox.log_directory = ""
	sandbox.asteroid_count = 0
	await parent.replace_child(sandbox)
	var start := sandbox.plan_speed
	sandbox.change_speed(1)
	assert_int(sandbox.plan_speed).is_equal(start + 1)
	var end := sandbox.plan_end()
	sandbox.add_step(Hex.neighbor(end["hex"], end["facing"]))
	sandbox.change_speed(-1)
	assert_int(sandbox.plan_speed).is_equal(start + 1)
	sandbox.undo_step()
	sandbox.change_speed(-1)
	assert_int(sandbox.plan_speed).is_equal(start)


func test_duel_hud_shows_hit_chances_when_a_target_is_in_range() -> void:
	var sandbox := SandboxContext.new()
	sandbox.log_directory = ""
	sandbox.asteroid_count = 0
	await parent.replace_child(sandbox)
	var me := sandbox.duel.active
	var foe := sandbox.sandbox.ships[1]
	foe.hex = me.hex + Vector2i(0, 4)
	for i in sandbox.plan_speed:
		var end := sandbox.plan_end()
		sandbox.add_step(Hex.neighbor(end["hex"], end["facing"]))
	foe.hex = sandbox.plan_end()["hex"] + Vector2i(0, 3)
	assert_bool(sandbox.confirm_move()).is_true()
	assert_str(sandbox._hud.text).contains("Click to fire")
	assert_str(sandbox._hud.text).contains("%")


func test_duel_hud_names_the_tail_bonus_in_the_fire_step() -> void:
	var sandbox := SandboxContext.new()
	sandbox.log_directory = ""
	sandbox.asteroid_count = 0
	await parent.replace_child(sandbox)
	var me := sandbox.duel.active
	var foe := sandbox.sandbox.ships[1]
	for i in sandbox.plan_speed:
		var end := sandbox.plan_end()
		sandbox.add_step(Hex.neighbor(end["hex"], end["facing"]))
	foe.hex = sandbox.plan_end()["hex"] + Vector2i(0, 3)
	assert_bool(sandbox.confirm_move()).is_true()
	# Dead astern of the foe: full bonus. Facing us: none.
	foe.hex = me.hex + Hex.DIRECTIONS[me.facing] * 2
	foe.facing = me.facing
	sandbox._refresh()
	assert_str(sandbox._hud.text).contains("(tail +2)")
	foe.facing = (me.facing + 3) % 6
	sandbox._refresh()
	assert_str(sandbox._hud.text).not_contains("tail +")


func test_duel_hud_explains_knocked_out_guns() -> void:
	var sandbox := SandboxContext.new()
	sandbox.log_directory = ""
	sandbox.asteroid_count = 0
	await parent.replace_child(sandbox)
	var me := sandbox.duel.active
	for i in sandbox.plan_speed:
		var end := sandbox.plan_end()
		sandbox.add_step(Hex.neighbor(end["hex"], end["facing"]))
	sandbox.sandbox.ships[1].hex = sandbox.plan_end()["hex"] + Vector2i(0, 3)
	me.jammed = true
	sandbox.confirm_move()
	assert_str(sandbox._hud.text).contains("Guns knocked out")


func test_duel_player_can_hold_position_at_speed_zero() -> void:
	var sandbox := SandboxContext.new()
	sandbox.log_directory = ""
	sandbox.asteroid_count = 0
	await parent.replace_child(sandbox)
	var me := sandbox.duel.active
	var start := me.hex
	for i in 5:
		sandbox.change_speed(-1)
	assert_int(sandbox.plan_speed).is_equal(me.throttle - 1)  # one step at a time
	me.throttle = 1
	sandbox._begin_plan()
	sandbox.change_speed(-1)
	assert_int(sandbox.plan_speed).is_equal(0)
	assert_bool(sandbox.confirm_move()).is_true()
	assert_object(me.hex).is_equal(start)
	assert_int(me.throttle).is_equal(0)


func test_duel_player_can_turn_in_place_at_speed_zero() -> void:
	var sandbox := SandboxContext.new()
	sandbox.log_directory = ""
	sandbox.asteroid_count = 0
	sandbox.enemy_delay = 0.0
	await parent.replace_child(sandbox)
	var me := sandbox.duel.active
	me.throttle = 1
	sandbox._begin_plan()
	sandbox.change_speed(-1)
	assert_int(sandbox.plan_speed).is_equal(0)
	assert_int(sandbox.plan_facing).is_equal(me.facing)
	sandbox.turn_in_place(1)
	assert_int(sandbox.plan_facing).is_equal(Hex.rotate_facing(me.facing, 1))
	# Clicking a side picks that facing.
	sandbox.click_hex(Hex.neighbor(me.hex, 4))
	assert_int(sandbox.plan_facing).is_equal(4)
	assert_bool(sandbox.confirm_move()).is_true()
	assert_int(me.facing).is_equal(4)
	assert_int(me.throttle).is_equal(0)


func test_turning_in_place_is_ignored_above_speed_zero() -> void:
	var sandbox := SandboxContext.new()
	sandbox.log_directory = ""
	sandbox.asteroid_count = 0
	await parent.replace_child(sandbox)
	var me := sandbox.duel.active
	assert_bool(sandbox.plan_speed > 0).is_true()
	var before := sandbox.plan_facing
	sandbox.turn_in_place(2)
	assert_int(sandbox.plan_facing).is_equal(before)


# -- Touch controls ---------------------------------------------------------


func _touch_sandbox() -> SandboxContext:
	var sandbox := SandboxContext.new()
	sandbox.log_directory = ""
	sandbox.asteroid_count = 0
	sandbox.enemy_delay = 0.0
	sandbox.touch_controls = true
	await parent.replace_child(sandbox)
	return sandbox


func test_touch_buttons_exist_only_when_asked_for() -> void:
	var plain := SandboxContext.new()
	plain.touch_controls = false
	plain.log_directory = ""
	plain.asteroid_count = 0
	await parent.replace_child(plain)
	assert_object(plain._buttons).is_null()
	var touch := await _touch_sandbox()
	assert_object(touch._buttons).is_not_null()
	assert_int(touch._buttons.get_child_count()).is_equal(8)  # includes the Fit map button, hidden until zoomed


func test_touch_go_is_disabled_until_the_move_is_planned() -> void:
	var sandbox := await _touch_sandbox()
	if sandbox.plan_speed == 0:
		sandbox.change_speed(1)
	assert_bool(sandbox._go.disabled).is_true()
	for i in sandbox.plan_speed:
		var end := sandbox.plan_end()
		sandbox.add_step(Hex.neighbor(end["hex"], end["facing"]))
	assert_bool(sandbox._go.disabled).is_false()
	assert_bool(sandbox._undo.disabled).is_false()
	assert_bool(sandbox._slower.disabled).is_true()  # hexes chosen: speed is locked


func test_touch_go_flies_then_holds_fire() -> void:
	var sandbox := await _touch_sandbox()
	if sandbox.plan_speed == 0:
		sandbox.change_speed(1)
	for i in sandbox.plan_speed:
		var end := sandbox.plan_end()
		sandbox.add_step(Hex.neighbor(end["hex"], end["facing"]))
	sandbox.go()
	assert_int(sandbox.duel.phase).is_equal(DuelState.Phase.FIRE)
	assert_str(sandbox._go.text).is_equal("Hold fire")
	sandbox.go()
	assert_str(sandbox._go.text).is_equal("Go")


func test_touch_turn_buttons_work_only_at_speed_zero() -> void:
	var sandbox := await _touch_sandbox()
	sandbox.duel.active.throttle = 0  # a stopped ship, as if it had slowed over turns
	sandbox._begin_plan()
	assert_bool(sandbox._turn_left.disabled).is_false()
	var before := sandbox.plan_facing
	sandbox._turn_left.pressed.emit()
	assert_int(sandbox.plan_facing).is_equal(posmod(before + 1, 6))
	sandbox.change_speed(1)
	assert_bool(sandbox._turn_left.disabled).is_true()


func test_touch_tapping_a_button_does_not_turn_the_ship() -> void:
	var sandbox := await _touch_sandbox()
	sandbox.duel.active.throttle = 0  # a stopped ship, as if it had slowed over turns
	sandbox._begin_plan()
	await get_tree().process_frame
	var before := sandbox.plan_facing
	var tap := InputEventMouseButton.new()
	tap.button_index = MOUSE_BUTTON_LEFT
	tap.pressed = true
	tap.position = sandbox._buttons.get_global_rect().get_center()
	sandbox._input(tap)
	assert_int(sandbox.plan_facing).is_equal(before)


func test_touch_map_keeps_clear_of_the_buttons() -> void:
	var sandbox := await _touch_sandbox()
	await get_tree().process_frame
	await get_tree().process_frame
	var map_right := 0.0
	for h in sandbox.sandbox.map.cells():
		map_right = maxf(map_right, sandbox.view.layout().to_pixel(h).x + sandbox.view.layout().size)
	map_right += sandbox.view.global_position.x
	assert_float(map_right).is_less(sandbox._buttons.get_global_rect().position.x)


# -- Map zoom and pan ---------------------------------------------------------


func _mouse(sandbox: SandboxContext, button: MouseButton, pressed: bool, at: Vector2) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = pressed
	e.position = at
	sandbox._input(e)


func _stopped_sandbox() -> SandboxContext:
	var sandbox := await _touch_sandbox()
	sandbox.duel.active.throttle = 0
	sandbox._begin_plan()
	await get_tree().process_frame
	await get_tree().process_frame
	return sandbox


func test_a_tap_on_a_side_turns_the_stopped_ship() -> void:
	var sandbox := await _stopped_sandbox()
	var me := sandbox.duel.active
	var side := (me.facing + 2) % 6
	var at := sandbox.view.layout().to_pixel(Hex.neighbor(me.hex, side)) + sandbox.view.global_position
	_mouse(sandbox, MOUSE_BUTTON_LEFT, true, at)
	_mouse(sandbox, MOUSE_BUTTON_LEFT, false, at)
	assert_int(sandbox.plan_facing).is_equal(side)


func test_a_drag_pans_the_map_and_is_not_a_tap() -> void:
	var sandbox := await _stopped_sandbox()
	sandbox.view.zoom_at(sandbox.view.size / 2.0, 3.0)
	var me := sandbox.duel.active
	var before := sandbox.plan_facing
	var at := sandbox.view.global_position + sandbox.view.size / 2.0
	_mouse(sandbox, MOUSE_BUTTON_LEFT, true, at)
	var move := InputEventMouseMotion.new()
	move.position = at + Vector2(60, 0)
	move.relative = Vector2(60, 0)
	sandbox._input(move)
	_mouse(sandbox, MOUSE_BUTTON_LEFT, false, at + Vector2(60, 0))
	assert_vector(sandbox.view.camera.pan).is_not_equal(Vector2.ZERO)
	assert_int(sandbox.plan_facing).is_equal(before)


func test_a_small_wobble_is_still_a_tap() -> void:
	var sandbox := await _stopped_sandbox()
	var me := sandbox.duel.active
	var side := (me.facing + 3) % 6
	var at := sandbox.view.layout().to_pixel(Hex.neighbor(me.hex, side)) + sandbox.view.global_position
	_mouse(sandbox, MOUSE_BUTTON_LEFT, true, at)
	var move := InputEventMouseMotion.new()
	move.position = at + Vector2(3, 2)
	move.relative = Vector2(3, 2)
	sandbox._input(move)
	_mouse(sandbox, MOUSE_BUTTON_LEFT, false, at)
	assert_int(sandbox.plan_facing).is_equal(side)


func test_the_wheel_zooms() -> void:
	var sandbox := await _stopped_sandbox()
	var at := sandbox.view.global_position + sandbox.view.size / 2.0
	_mouse(sandbox, MOUSE_BUTTON_WHEEL_UP, true, at)
	assert_float(sandbox.view.camera.zoom).is_greater(1.0)
	_mouse(sandbox, MOUSE_BUTTON_WHEEL_DOWN, true, at)
	assert_float(sandbox.view.camera.zoom).is_equal_approx(1.0, 0.001)


func test_home_and_a_middle_click_fit_the_whole_map_back() -> void:
	var sandbox := await _stopped_sandbox()
	var at := sandbox.view.global_position + sandbox.view.size / 2.0
	sandbox.view.zoom_at(sandbox.view.size / 2.0, 3.0)
	sandbox.view.pan_by(Vector2(40, 10))
	var home := InputEventKey.new()
	home.keycode = KEY_HOME
	home.pressed = true
	sandbox._unhandled_input(home)
	assert_float(sandbox.view.camera.zoom).is_equal(1.0)
	assert_vector(sandbox.view.camera.pan).is_equal(Vector2.ZERO)
	sandbox.view.zoom_at(sandbox.view.size / 2.0, 2.0)
	_mouse(sandbox, MOUSE_BUTTON_MIDDLE, true, at)
	assert_float(sandbox.view.camera.zoom).is_equal(1.0)


func test_the_fit_map_button_shows_only_while_zoomed() -> void:
	var sandbox := await _touch_sandbox()
	sandbox._process(0.0)
	assert_bool(sandbox._fit.visible).is_false()
	sandbox.view.zoom_at(sandbox.view.size / 2.0, 2.0)
	sandbox._process(0.0)
	assert_bool(sandbox._fit.visible).is_true()
	sandbox._fit.pressed.emit()
	sandbox._process(0.0)
	assert_float(sandbox.view.camera.zoom).is_equal(1.0)
	assert_bool(sandbox._fit.visible).is_false()


func _finger(sandbox: SandboxContext, index: int, at: Vector2, pressed := true) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.pressed = pressed
	e.position = at
	sandbox._input(e)


func _drag_finger(sandbox: SandboxContext, index: int, to: Vector2, from: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = index
	e.position = to
	e.relative = to - from
	sandbox._input(e)


func test_pinching_apart_zooms_in_and_together_zooms_out() -> void:
	var sandbox := await _stopped_sandbox()
	var mid := sandbox.view.global_position + sandbox.view.size / 2.0
	_finger(sandbox, 0, mid + Vector2(-50, 0))
	_finger(sandbox, 1, mid + Vector2(50, 0))
	_drag_finger(sandbox, 1, mid + Vector2(150, 0), mid + Vector2(50, 0))
	var zoomed := sandbox.view.camera.zoom
	assert_float(zoomed).is_greater(1.5)
	_drag_finger(sandbox, 1, mid + Vector2(60, 0), mid + Vector2(150, 0))
	assert_float(sandbox.view.camera.zoom).is_less(zoomed)


func test_a_pinch_never_ends_as_a_tap() -> void:
	var sandbox := await _stopped_sandbox()
	var me := sandbox.duel.active
	var before := sandbox.plan_facing
	var at := sandbox.view.layout().to_pixel(Hex.neighbor(me.hex, (me.facing + 2) % 6)) + sandbox.view.global_position
	_finger(sandbox, 0, at)
	_mouse(sandbox, MOUSE_BUTTON_LEFT, true, at)  # the first finger's mouse twin
	_finger(sandbox, 1, at + Vector2(80, 0))
	_finger(sandbox, 1, at + Vector2(80, 0), false)
	_finger(sandbox, 0, at, false)
	_mouse(sandbox, MOUSE_BUTTON_LEFT, false, at)
	assert_int(sandbox.plan_facing).is_equal(before)


func test_taps_outside_the_map_area_do_nothing() -> void:
	var sandbox := await _stopped_sandbox()
	var before := sandbox.plan_facing
	var above := sandbox.view.global_position + Vector2(100, -30)
	_mouse(sandbox, MOUSE_BUTTON_LEFT, true, above)
	_mouse(sandbox, MOUSE_BUTTON_LEFT, false, above)
	assert_int(sandbox.plan_facing).is_equal(before)


# -- Two-on-two ---------------------------------------------------------------


func _squad_sandbox(touch := false) -> SandboxContext:
	var sandbox := SandboxContext.new()
	sandbox.log_directory = ""
	sandbox.asteroid_count = 0
	sandbox.enemy_delay = 0.0
	sandbox.ships_per_side = 2
	sandbox.touch_controls = touch
	await parent.replace_child(sandbox)
	return sandbox


func _fly_straight(sandbox: SandboxContext) -> void:
	for i in sandbox.plan_speed:
		var end := sandbox.plan_end()
		assert_bool(sandbox.add_step(Hex.neighbor(end["hex"], end["facing"]))).is_true()
	assert_bool(sandbox.confirm_move()).is_true()


func test_the_menu_offers_a_two_on_two_sandbox() -> void:
	var root := QuietRoot.new()
	add_child(root)
	auto_free(root)
	await root.start()
	await root.mount_main_menu()
	for i in 3:
		_press_action(&"ui_down")
	_press_action(&"ui_accept")  # Two-on-Two Sandbox
	await get_tree().process_frame
	var sandbox := root.get_child_context() as SandboxContext
	assert_object(sandbox).is_not_null()
	assert_int(sandbox.sandbox.ships.size()).is_equal(4)


func test_two_on_two_starts_with_the_first_ship_chosen() -> void:
	var sandbox := await _squad_sandbox()
	assert_int(sandbox.sandbox.ships.size()).is_equal(4)
	assert_str(sandbox.duel.active.name).is_equal("Starling")
	assert_int(sandbox.duel.unacted().size()).is_equal(2)
	assert_str(sandbox._hud.text).contains("Corsair II hull")  # yours
	assert_str(sandbox._hud.text).contains("Starling II hull")  # theirs


func test_tapping_your_other_ship_picks_it_and_restarts_the_plan() -> void:
	var sandbox := await _squad_sandbox()
	var second: SandboxState.Ship = sandbox.sandbox.ships[2]
	var end := sandbox.plan_end()
	sandbox.add_step(Hex.neighbor(end["hex"], end["facing"]))
	assert_int(sandbox.plan_steps.size()).is_equal(1)
	sandbox.click_hex(second.hex)
	assert_object(sandbox.duel.active).is_same(second)
	assert_int(sandbox.plan_steps.size()).is_equal(0)
	assert_str(sandbox._hud.text).contains("Corsair II:")


func test_tab_cycles_between_your_waiting_ships() -> void:
	var sandbox := await _squad_sandbox()
	_press_key(KEY_TAB)
	assert_str(sandbox.duel.active.name).is_equal("Corsair II")
	_press_key(KEY_TAB)
	assert_str(sandbox.duel.active.name).is_equal("Starling")


func test_you_cannot_pick_an_enemy_or_a_ship_that_has_acted() -> void:
	var sandbox := await _squad_sandbox()
	var first := sandbox.duel.active
	assert_bool(sandbox.select_ship(sandbox.sandbox.ships[1])).is_false()  # an enemy
	_fly_straight(sandbox)
	assert_bool(sandbox.select_ship(sandbox.sandbox.ships[2])).is_false()  # must fire first
	sandbox.hold_fire()
	assert_bool(sandbox.select_ship(first)).is_false()  # it has acted
	assert_array(sandbox.view.dimmed).is_equal([first])


func test_the_second_ship_acts_before_the_enemy_replies() -> void:
	var sandbox := await _squad_sandbox()
	sandbox.select_ship(sandbox.sandbox.ships[2])
	_fly_straight(sandbox)
	sandbox.hold_fire()
	await get_tree().process_frame
	assert_int(sandbox.duel.side).is_equal(0)  # still your side: Starling waits
	assert_str(sandbox.duel.active.name).is_equal("Starling")
	assert_int(sandbox.duel.turn).is_equal(1)
	_fly_straight(sandbox)
	sandbox.hold_fire()
	await get_tree().process_frame
	# Both of yours acted, both of the computer's replied, and it is turn 2.
	assert_int(sandbox.duel.turn).is_equal(2)
	assert_int(sandbox.duel.side).is_equal(0)
	assert_int(sandbox.duel.unacted().size()).is_equal(2)
	var enemy_moves := sandbox.duel.events.filter(func(e: Dictionary) -> bool: return e["type"] == "move" and e["side"] == 1)
	assert_int(enemy_moves.size()).is_equal(2)


func test_chosen_and_waiting_ships_are_marked_on_the_map() -> void:
	var sandbox := await _squad_sandbox()
	var hexes := sandbox.view.marks.map(func(m: Dictionary) -> Vector2i: return m["hex"])
	assert_bool(hexes.has(sandbox.sandbox.ships[0].hex)).is_true()
	assert_bool(hexes.has(sandbox.sandbox.ships[2].hex)).is_true()


func test_a_duel_shows_no_ship_selection_marks_or_button() -> void:
	var sandbox := await _touch_sandbox()
	assert_object(sandbox._next_ship).is_null()
	assert_int(sandbox.duel.unacted().size()).is_equal(1)


func test_touch_two_on_two_has_a_next_ship_button() -> void:
	var sandbox := await _squad_sandbox(true)
	assert_object(sandbox._next_ship).is_not_null()
	assert_bool(sandbox._next_ship.disabled).is_false()
	sandbox._next_ship.pressed.emit()
	assert_str(sandbox.duel.active.name).is_equal("Corsair II")
	_fly_straight(sandbox)
	assert_bool(sandbox._next_ship.disabled).is_true()  # fire step: no switching


func test_a_two_on_two_battle_can_be_won() -> void:
	var sandbox := await _squad_sandbox()
	for s in sandbox.sandbox.ships:
		if s.team == 1:
			s.alive = false
			s.hp = 0
	sandbox.duel._check_winner()
	sandbox._refresh()
	assert_str(sandbox._hud.text).contains("VICTORY")


# -- Relay inspection mission -------------------------------------------------


func _mission_sandbox() -> SandboxContext:
	var sandbox := SandboxContext.new()
	sandbox.log_directory = ""
	sandbox.mission_id = "relay_inspection"
	sandbox.mission_asteroids = 0
	sandbox.enemy_delay = 0.0
	await parent.replace_child(sandbox)
	return sandbox


func test_the_frame_rate_readout_is_off_by_default_and_shows_when_asked() -> void:
	var plain := await _mission_sandbox()
	assert_object(plain._fps_label).is_null()
	var sandbox := SandboxContext.new()
	sandbox.log_directory = ""
	sandbox.show_fps = true
	await parent.replace_child(sandbox)
	assert_object(sandbox._fps_label).is_not_null()
	sandbox._process(0.0)
	assert_str(sandbox._fps_label.text).ends_with("fps")


func test_your_gun_range_is_shown_for_the_ship_you_plan_with() -> void:
	var sandbox := await _mission_sandbox()
	sandbox._refresh()
	var rings: Array = sandbox.view.range_rings
	assert_int(rings.size()).is_equal(1)
	var origin: Vector2i = sandbox.plan_end()["hex"]
	var range: int = sandbox.duel.active.gun_range
	for h: Vector2i in rings[0]["hexes"]:
		assert_int(Hex.distance(origin, h)).is_equal(range)
		assert_bool(sandbox.duel.has_line_of_sight(origin, h)).is_true()


func test_the_range_edge_leaves_a_gap_behind_a_rock() -> void:
	var sandbox := await _mission_sandbox()
	var me: SandboxState.Ship = sandbox.duel.active
	var rock_hex := Hex.neighbor(me.hex, 0)
	sandbox.sandbox.bodies.append(SandboxState.Body.new("moon", rock_hex))
	sandbox._refresh()
	var shown: Array = sandbox.view.range_rings[0]["hexes"]
	var behind := me.hex
	for i in me.gun_range:
		behind = Hex.neighbor(behind, 0)
	assert_bool(shown.has(behind)).is_false()
	var away := me.hex
	for i in me.gun_range:
		away = Hex.neighbor(away, 3)
	if sandbox.sandbox.map.contains(away):
		assert_bool(shown.has(away)).is_true()


func test_the_menu_offers_the_relay_inspection_mission() -> void:
	var root := QuietRoot.new()
	add_child(root)
	auto_free(root)
	await root.start()
	await root.mount_main_menu()
	for i in 4:
		_press_action(&"ui_down")
	_press_action(&"ui_accept")  # Missions
	await get_tree().process_frame
	_press_action(&"ui_accept")  # Relay Inspection
	await get_tree().process_frame
	var sandbox := root.get_child_context() as SandboxContext
	assert_object(sandbox).is_not_null()
	assert_object(sandbox.duel.mission).is_not_null()
	assert_int(sandbox.sandbox.ships.size()).is_equal(1)


func test_the_menu_offers_the_escort_mission_second_in_the_mission_list() -> void:
	var root := QuietRoot.new()
	add_child(root)
	auto_free(root)
	await root.start()
	await root.mount_main_menu()
	for i in 4:
		_press_action(&"ui_down")
	_press_action(&"ui_accept")  # Missions
	await get_tree().process_frame
	_press_action(&"ui_down")
	_press_action(&"ui_accept")  # Convoy Escort
	await get_tree().process_frame
	var sandbox := root.get_child_context() as SandboxContext
	assert_object(sandbox).is_not_null()
	assert_bool(sandbox.duel.mission is EscortMission).is_true()
	assert_int(sandbox.sandbox.ships.size()).is_equal(2)


func test_the_escort_hud_shows_the_exit_distance_and_the_raider_timer() -> void:
	var sandbox := SandboxContext.new()
	sandbox.log_directory = ""
	sandbox.mission_id = "escort"
	sandbox.mission_asteroids = 0
	sandbox.enemy_delay = 0.0
	await parent.replace_child(sandbox)
	var text := sandbox._hud.text
	assert_str(text).contains("Freighter")
	assert_str(text).contains("from the exit")
	assert_str(text).contains("Raiders due in 3 turns")
	assert_int(sandbox.view.range_rings.size()).is_greater_equal(1)  # the exit column


func test_the_salvage_screen_shows_cargo_and_marks_the_wrecks() -> void:
	var sandbox := SandboxContext.new()
	sandbox.log_directory = ""
	sandbox.mission_id = "salvage"
	sandbox.mission_asteroids = 0
	sandbox.enemy_delay = 0.0
	await parent.replace_child(sandbox)
	assert_str(sandbox._hud.text).contains("Cargo 0/3")
	assert_str(sandbox._hud.text).contains("Raiders due in 5 turns")
	assert_int(sandbox.view.salvage.size()).is_equal(5)
	assert_bool(sandbox.view.salvage.any(func(info: Dictionary) -> bool: return info["cargo"] != 0)).is_false()  # hidden
	var run := sandbox.duel.mission as SalvageMission
	run.haul = run.quota
	run.wrecks[0].salvaged = true
	sandbox._refresh()
	assert_str(sandbox._hud.text).contains("west edge")
	assert_bool(sandbox.view.salvage[0]["salvaged"]).is_true()


func test_the_smuggling_screen_shows_what_patrols_will_watch() -> void:
	var sandbox := SandboxContext.new()
	sandbox.log_directory = ""
	sandbox.mission_id = "smuggling"
	sandbox.enemy_delay = 0.0
	await parent.replace_child(sandbox)
	assert_str(sandbox._hud.text).contains("Scan 0 of 2")
	assert_str(sandbox._hud.text).contains("east edge")
	assert_bool(sandbox.view.watch["cones"].is_empty()).is_false()
	assert_int(sandbox.view.watch["ghosts"].size()).is_equal(3)
	assert_bool(sandbox.view.watch["dots"].is_empty()).is_false()
	var run := sandbox.duel.mission as SmugglingMission
	run.shot_fired(sandbox.duel, run.player(sandbox.duel))
	sandbox._refresh()
	assert_bool(sandbox.view.watch.is_empty()).is_true()
	assert_str(sandbox._hud.text).contains("HUNTING")


# -- Boarding -----------------------------------------------------------------


func _boarding_screen() -> BoardingContext:
	var boarding := BoardingContext.new()
	boarding.log_directory = ""
	boarding.enemy_delay = 0.0
	boarding.touch_controls = false
	await parent.replace_child(boarding)
	await get_tree().process_frame
	return boarding


## The pixel (in the deck plan) in the middle of the airlock's door.
func _airlock_door(boarding: BoardingContext) -> Vector2:
	return (boarding.view.center(Vector2i(1, 2)) + boarding.view.center(Vector2i(2, 2))) / 2.0


func test_the_menu_offers_the_boarding_mission_fourth_in_the_mission_list() -> void:
	var root := QuietRoot.new()
	add_child(root)
	auto_free(root)
	await root.start()
	await root.mount_main_menu()
	for i in 4:
		_press_action(&"ui_down")
	_press_action(&"ui_accept")  # Missions
	await get_tree().process_frame
	for i in 3:
		_press_action(&"ui_down")
	_press_action(&"ui_accept")  # Boarding Action
	await get_tree().process_frame
	assert_bool(root.get_child_context() is BoardingContext).is_true()


func test_the_boarding_screen_selects_crew_and_shows_where_they_can_go() -> void:
	var boarding := await _boarding_screen()
	assert_str(boarding.selected.name).is_equal("Vega")
	assert_str(boarding._hud.text).contains("action points 4")
	assert_bool(boarding.view.reach.is_empty()).is_false()
	boarding.click_cell(boarding.fight.living(0)[1].cell)
	assert_str(boarding.selected.name).is_equal("Okafor")
	boarding.cycle_crew()
	assert_str(boarding.selected.name).is_equal("Brandt")


func test_clicking_a_cell_moves_and_clicking_a_door_opens_it() -> void:
	var boarding := await _boarding_screen()
	boarding.click_at(boarding.view.center(Vector2i(1, 2)))
	assert_bool(boarding.selected.cell == Vector2i(1, 2)).is_true()
	assert_int(boarding.view.usable_doors.size()).is_equal(1)
	boarding.click_at(_airlock_door(boarding))
	assert_bool(boarding.fight.is_open(Vector2i(1, 2), Vector2i(2, 2))).is_true()
	assert_int(boarding.selected.ap).is_equal(2)


func test_an_enemy_in_sight_is_ringed_with_its_chance_and_can_be_shot() -> void:
	var boarding := await _boarding_screen()
	boarding.click_at(boarding.view.center(Vector2i(1, 2)))
	boarding.click_at(_airlock_door(boarding))
	assert_bool(boarding.view.targets.is_empty()).is_false()
	assert_str(boarding._hud.text).contains("shoot Raider 1")
	var foe: Skirmish.Unit = boarding.view.targets[0]["unit"]
	boarding.click_cell(foe.cell)
	assert_bool(boarding.fight.events.any(func(e: Dictionary) -> bool: return e["type"] == "shot")).is_true()
	# Spent: the screen moves on to the next boarder.
	assert_str(boarding.selected.name).is_equal("Okafor")


func test_ending_the_turn_lets_the_enemy_act_and_comes_back() -> void:
	var boarding := await _boarding_screen()
	await boarding.end_turn()
	assert_int(boarding.fight.turn).is_equal(2)
	assert_int(boarding.fight.side).is_equal(0)
	assert_int(boarding.selected.ap).is_equal(Skirmish.AP_PER_TURN)


func test_a_finished_fight_says_so_and_go_starts_another() -> void:
	var boarding := await _boarding_screen()
	var old := boarding.fight
	old.finish(0, "Done.")
	boarding._refresh()
	assert_str(boarding._hud.text).contains("MISSION COMPLETE")
	boarding.go()
	assert_bool(boarding.fight != old).is_true()


func test_the_boarding_screen_has_touch_buttons() -> void:
	var boarding := BoardingContext.new()
	boarding.log_directory = ""
	boarding.touch_controls = true
	await parent.replace_child(boarding)
	assert_int(boarding._buttons.get_child_count()).is_equal(3)
	assert_str(boarding._hud.text).not_contains("press Enter")


func test_the_mission_hud_shows_progress_and_the_patrol_timer() -> void:
	var sandbox := await _mission_sandbox()
	assert_str(sandbox._hud.text).contains("Relays inspected 0/4")
	assert_str(sandbox._hud.text).contains("Patrol due in 8 turns")
	assert_int(sandbox.view.relays.size()).is_equal(4)


func test_the_hud_says_when_you_are_in_scan_range_and_tracks_the_scan() -> void:
	var sandbox := await _mission_sandbox()
	var m := sandbox.duel.mission as RelayMission
	var st: RelayMission.Station = m.stations[0]
	sandbox.duel.active.hex = Hex.neighbor(Hex.neighbor(st.hex, 0), 0)
	sandbox._refresh()
	assert_str(sandbox._hud.text).contains("Relay 1 in scan range")
	sandbox.duel.hold_position()
	sandbox.hold_fire()
	assert_int(st.progress).is_equal(1)
	assert_int(sandbox.view.relays[0]["progress"]).is_equal(1)
	assert_int(sandbox.duel.turn).is_equal(2)


func test_finishing_the_mission_says_so() -> void:
	var sandbox := await _mission_sandbox()
	for st in (sandbox.duel.mission as RelayMission).stations:
		st.inspected = true
	sandbox.duel.hold_position()
	sandbox.hold_fire()
	assert_str(sandbox._hud.text).contains("MISSION COMPLETE")


func test_losing_the_ship_fails_the_mission() -> void:
	var sandbox := await _mission_sandbox()
	sandbox.duel._damage(sandbox.duel.active, 99)
	sandbox._refresh()
	assert_str(sandbox._hud.text).contains("MISSION FAILED")


func test_hijacked_guns_draw_and_can_be_shot() -> void:
	var sandbox := await _mission_sandbox()
	var st: RelayMission.Station = (sandbox.duel.mission as RelayMission).stations.filter(func(x: RelayMission.Station) -> bool: return x.state == "hijacked")[0]
	for h in Hex.ring(st.hex, 2):
		if sandbox.sandbox.map.contains(h) and not sandbox.sandbox.is_occupied(h):
			sandbox.duel.active.hex = h
			break
	sandbox.duel.hold_position()
	sandbox.hold_fire()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_bool(st.awake).is_true()
	assert_str(sandbox._hud.text).contains("%s hull 6/6" % st.name)
	sandbox.view.queue_redraw()
	await get_tree().process_frame
