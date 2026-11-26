class_name GameRoot
extends Context
## Root context. It mounts one screen at a time: title, then main menu, and a
## placeholder for each feature that is not built yet. Each mount_*() function
## is written out by hand so the call to bind_dependencies() is type-checked.

const GAME_TITLE := "Spaceships in Space"

## Where the duel writes its battle logs (empty turns logging off).
var battle_log_directory := "user://battle_logs"


func _ready() -> void:
	await start()
	await mount_title()


func mount_title() -> bool:
	var title := TitleContext.new()
	title.dismissed.connect(mount_main_menu)
	return await replace_child(
		title, func() -> void: title.bind_dependencies(GAME_TITLE)
	)


func mount_main_menu() -> bool:
	var menu := MainMenuContext.new()
	menu.choice_made.connect(_on_choice_made)
	return await replace_child(
		menu, func() -> void: menu.bind_dependencies(GAME_TITLE)
	)


func mount_coming_soon(feature: String) -> bool:
	var screen := ComingSoonContext.new()
	screen.back_requested.connect(mount_main_menu)
	return await replace_child(
		screen, func() -> void: screen.bind_dependencies(feature)
	)


func mount_sandbox(ships_per_side := 1, mission_id := "") -> bool:
	var sandbox := SandboxContext.new()
	sandbox.ships_per_side = ships_per_side
	sandbox.mission_id = mission_id
	sandbox.log_directory = battle_log_directory
	sandbox.back_requested.connect(mount_main_menu)
	return await replace_child(sandbox)


func mount_boarding() -> bool:
	var boarding := BoardingContext.new()
	boarding.log_directory = battle_log_directory
	boarding.back_requested.connect(mount_main_menu)
	return await replace_child(boarding)


func mount_credits() -> bool:
	var credits := CreditsContext.new()
	credits.back_requested.connect(mount_main_menu)
	return await replace_child(credits)


func _on_choice_made(choice: int) -> void:
	if choice >= MainMenuContext.MISSION_BASE:
		var id := MissionCatalog.ids()[choice - MainMenuContext.MISSION_BASE]
		if id == BoardingAction.MISSION_ID:
			mount_boarding()
		else:
			mount_sandbox(1, id)
		return
	match choice:
		MainMenuContext.Choice.QUIT:
			get_tree().quit()
		MainMenuContext.Choice.NEW_CAMPAIGN:
			mount_coming_soon("New Campaign")
		MainMenuContext.Choice.LOAD_SAVEGAME:
			mount_coming_soon("Load Savegame")
		MainMenuContext.Choice.SHIP_COMBAT_SANDBOX:
			mount_sandbox()
		MainMenuContext.Choice.TWO_ON_TWO_SANDBOX:
			mount_sandbox(2)
		MainMenuContext.Choice.CREW_ROSTER:
			mount_coming_soon("Crew Roster")
		MainMenuContext.Choice.SETTINGS:
			mount_coming_soon("Settings")
		MainMenuContext.Choice.CREDITS:
			mount_credits()
