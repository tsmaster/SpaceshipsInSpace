class_name MissionCatalog
extends RefCounted
## The missions the menu offers, and a way to start one by its id (the id is
## also what the battle log's start event names, so a replay can rebuild it).

const ENTRIES := [
	{"id": "relay_inspection", "name": "Relay Inspection"},
	{"id": "escort", "name": "Convoy Escort"},
	{"id": "salvage", "name": "Salvage Run"},
	{"id": "boarding", "name": "Boarding Action"},
	{"id": "smuggling", "name": "Smuggling Run"},
]


static func ids() -> Array[String]:
	var out: Array[String] = []
	for e in ENTRIES:
		out.append(e["id"])
	return out


static func title(id: String) -> String:
	for e in ENTRIES:
		if e["id"] == id:
			return e["name"]
	return ""


## A new hex battle for the mission, or null for an unknown id or a mission
## that is not flown (boarding has its own screen and BoardingAction.make). `asteroid_count` of
## -1 uses the mission's own number.
static func make(id: String, p_seed := 1, asteroid_count := -1) -> DuelState:
	match id:
		"relay_inspection":
			return RelayMission.make(p_seed, asteroid_count)
		"escort":
			return EscortMission.make(p_seed, asteroid_count)
		"salvage":
			return SalvageMission.make(p_seed, asteroid_count)
		"smuggling":
			return SmugglingMission.make(p_seed, asteroid_count)
	return null
