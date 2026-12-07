extends Node

## Project validator.
##
## Loaded by `scenes/validator.tscn`. It loads every shipped level resource,
## runs it through the authoritative level validator and reports any level whose
## data, colour conservation or footprint layout is broken. Run it headless with:
##
##   godot --headless --path . scenes/validator.tscn
##
## or open scenes/validator.tscn in the editor and read the console output.

const LevelValidator := preload("res://scripts/gameplay/level_validator.gd")
const MAX_ACTIVE_LEVEL := 6


func _ready() -> void:
	var report := validate_all_levels()
	for line in report:
		print(line)
	var has_error := false
	for line in report:
		if line.begins_with("ERROR"):
			has_error = true
			break
	print("VALIDATION %s" % ("PASSED" if not has_error else "FAILED"))
	if DisplayServer.get_name() == "headless":
		get_tree().quit(1 if has_error else 0)


## Validates every required shipped level resource. Returns a list of report lines.
static func validate_all_levels() -> Array[String]:
	var lines: Array[String] = []
	var level_count := 0
	for n in range(1, MAX_ACTIVE_LEVEL + 1):
		var path := "res://levels/level_%03d.tres" % n
		if not ResourceLoader.exists(path):
			lines.append("ERROR Level %d missing at %s" % [n, path])
			continue
		level_count += 1
		var lvl := ResourceLoader.load(path) as CarJamLevelData
		if lvl == null:
			lines.append("ERROR Level %d failed to load as CarJamLevelData" % n)
			continue
		var res: Dictionary = LevelValidator.validate(lvl)
		if bool(res.get("ok", false)):
			lines.append("OK    Level %d '%s' valid (board %s, %d buses, %d groups, ideal %d moves)" % [
				n, lvl.title, str(lvl.board_size), lvl.vehicles.size(), lvl.passenger_groups.size(), lvl.ideal_moves
			])
		else:
			lines.append("ERROR Level %d '%s' invalid:" % [n, lvl.title])
			for err in res.get("errors", []):
				lines.append("        - %s" % str(err))
	lines.append("Checked %d level resource(s)." % level_count)
	return lines
