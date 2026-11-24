class_name Mission
extends RefCounted
## What every mission shares: a title and the three hooks DuelState calls
## (`after_side`, `round_started`, `check_end`). A mission adds its own rules
## on top of the duel's flying and shooting. See MissionCatalog for the list.

var title := ""


## The end of a side's turn (after any autopilot ships have moved).
func after_side(_d: DuelState) -> void:
	pass


## The start of a new round.
func round_started(_d: DuelState) -> void:
	pass


## Called when a ship is destroyed and after each side. Ends the battle if the
## mission is won or lost.
func check_end(_d: DuelState) -> void:
	pass
