class_name MainMenuContext
extends ScreenContext
## Main menu built with bdg_retro_menu. Emits choice_made; the parent decides
## what to mount. Most entries are placeholders for features still to come.

signal choice_made(choice: int)

## Mission entries get ids from here: MISSION_BASE + the mission's place in
## MissionCatalog.ENTRIES.
const MISSION_BASE := 100

enum Choice {
	NEW_CAMPAIGN,
	LOAD_SAVEGAME,
	SHIP_COMBAT_SANDBOX,
	TWO_ON_TWO_SANDBOX,
	CREW_ROSTER,
	SETTINGS,
	CREDITS,
	QUIT,
}

var _title := ""
var _menu: RetroMenu
var _items: RetroMenuItem


func bind_dependencies(title: String) -> void:
	_title = title


func build() -> void:
	super.build()
	var background := ColorRect.new()
	background.color = Color.BLACK
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.add_child(background)

	_menu = RetroMenu.new()
	_menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_menu.panel_origin = Vector2(64, 120)
	_menu.close_on_activate = false
	_menu.item_activated.connect(
		func(item: RetroMenuItem) -> void: choice_made.emit(item.id)
	)
	# Backing out of the top level must not leave an empty screen.
	_menu.closed.connect(func() -> void: _menu.open(_items))
	screen.add_child(_menu)

	_items = RetroMenuItem.new("main")
	_items.add_item("New Campaign", Choice.NEW_CAMPAIGN)
	_items.add_item("Load Savegame", Choice.LOAD_SAVEGAME)
	_items.add_item("Ship Combat Sandbox", Choice.SHIP_COMBAT_SANDBOX)
	_items.add_item("Two-on-Two Sandbox", Choice.TWO_ON_TWO_SANDBOX)
	var missions := _items.add_submenu("Missions")
	for i in MissionCatalog.ENTRIES.size():
		missions.add_item(MissionCatalog.ENTRIES[i]["name"], MISSION_BASE + i)
	_items.add_item("Crew Roster", Choice.CREW_ROSTER)
	_items.add_item("Settings", Choice.SETTINGS)
	_items.add_item("Credits", Choice.CREDITS)
	_items.add_item("Quit", Choice.QUIT)


func setup() -> void:
	var title := Label.new()
	title.text = _title
	title.position = Vector2(64, 56)
	var settings := LabelSettings.new()
	settings.font_size = 48
	settings.font_color = TitleContext.GREEN
	settings.font = TitleContext.TITLE_FONT
	title.label_settings = settings
	screen.add_child(title)
	_menu.open(_items)
