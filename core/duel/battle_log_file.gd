class_name BattleLogFile
extends RefCounted
## Writes duel events to disk as JSON Lines: one JSON object per line, flushed
## after every line so a crash still leaves the story so far. Each line is a
## DuelState event plus "ms", the time since the file was opened (not part of
## the game state; replays ignore it).

var path := ""
var _file: FileAccess
var _opened_msec := 0


## Opens a new log file in `directory` (created if needed), named by date, time
## and seed. Returns null if the directory is empty or the file cannot be made.
static func open_new(directory: String, seed_value: int, prefix := "duel") -> BattleLogFile:
	if directory == "":
		return null
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory)) != OK:
		return null
	var stamp := Time.get_datetime_string_from_system().replace("-", "").replace(":", "").replace("T", "_")
	var log_file := BattleLogFile.new()
	log_file.path = "%s/%s_%s_seed%d.jsonl" % [directory.trim_suffix("/"), prefix, stamp, seed_value]
	log_file._file = FileAccess.open(log_file.path, FileAccess.WRITE)
	if log_file._file == null:
		return null
	log_file._opened_msec = Time.get_ticks_msec()
	return log_file


func write_event(event: Dictionary) -> void:
	if _file == null:
		return
	var line := event.duplicate()
	line["ms"] = Time.get_ticks_msec() - _opened_msec
	_file.store_line(JSON.stringify(line))
	_file.flush()


func close() -> void:
	_file = null


## The events in a log file (numbers come back as floats from JSON).
static func read_events(file_path: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var f := FileAccess.open(file_path, FileAccess.READ)
	if f == null:
		return out
	while not f.eof_reached():
		var line := f.get_line().strip_edges()
		if line == "":
			continue
		var parsed: Variant = JSON.parse_string(line)
		if parsed is Dictionary:
			out.append(parsed)
	return out
