extends Node
## Global game state: current scene, transitions, haptics, etc.

signal scene_loaded(scene_path: String)
signal back_to_home()

var _current_level_path: String = ""
var current_level_number: int = 2

const MAIN_SCENE := "res://scenes/main.tscn"
const GAMEPLAY_SCENE := "res://scenes/level1.tscn"

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var sm = get_node_or_null("/root/SaveManager")
	if sm != null and sm.has_method("get_current_level"):
		current_level_number = sm.get_current_level()
	else:
		current_level_number = 2

func start_level(level_num: int) -> void:
	if not has_level(level_num):
		return
	current_level_number = level_num
	var sm = get_node_or_null("/root/SaveManager")
	if sm != null and sm.has_method("set_current_level"):
		sm.set_current_level(level_num)
	goto_scene(GAMEPLAY_SCENE)

func next_level() -> void:
	var next_num := current_level_number + 1
	if has_level(next_num):
		start_level(next_num)
	else:
		# No further level authored — return to home.
		goto_scene(MAIN_SCENE)

const MAX_ACTIVE_LEVEL: int = 5

## Authoritative check: does a level resource exist for the given 1-based number?
## Uses the actual disk files (res://levels/level_NNN.tres) constrained to MAX_ACTIVE_LEVEL,
## so progression gracefully caps at the final authored level.
func has_level(level_num: int) -> bool:
	if level_num < 1 or level_num > MAX_ACTIVE_LEVEL:
		return false
	var path := "res://levels/level_%03d.tres" % level_num
	return ResourceLoader.exists(path)

## Total authored level count — used by Level Select UI to know how many
## buttons to render and what the last available level is.
func available_level_count() -> int:
	var n := 1
	while has_level(n):
		n += 1
	return n - 1

func next_available_level(level_num: int) -> int:
	var n := level_num + 1
	while has_level(n):
		n += 1
	return n  # first non-existent level after `level_num`

func goto_scene(path: String, use_transition: bool = true) -> void:
	var st := get_tree()
	if st == null:
		return

	st.paused = false
	if use_transition and DisplayServer.get_name() != "headless":
		var tm = st.root.get_node_or_null("TransitionManager")
		if tm != null and tm.has_method("change_scene"):
			_current_level_path = path
			tm.change_scene(path)
			emit_signal("scene_loaded", path)
			return

	var err := st.change_scene_to_file(path)
	if err != OK:
		push_error("Failed to load scene: %s (err %d)" % [path, err])
		return
	_current_level_path = path
	emit_signal("scene_loaded", path)

func current_scene_path() -> String:
	return _current_level_path

func is_mobile() -> bool:
	return OS.has_feature("mobile")

func _haptics_ok() -> bool:
	var sm = get_node_or_null("/root/SettingsManager")
	if sm != null and sm.has_method("haptics_enabled"):
		return sm.haptics_enabled()
	return true

func haptic_light() -> void:
	if not _haptics_ok() or DisplayServer.get_name() == "headless":
		return
	Input.vibrate_handheld(45, 0.72)

func haptic_medium() -> void:
	if not _haptics_ok() or DisplayServer.get_name() == "headless":
		return
	Input.vibrate_handheld(65, 0.88)

func haptic_blocked() -> void:
	if not _haptics_ok() or DisplayServer.get_name() == "headless":
		return
	Input.vibrate_handheld(80, 0.92)

func haptic_failure() -> void:
	if not _haptics_ok() or DisplayServer.get_name() == "headless":
		return
	Input.vibrate_handheld(120, 1.0)

func haptic_success() -> void:
	if not _haptics_ok() or DisplayServer.get_name() == "headless":
		return
	Input.vibrate_handheld(95, 1.0)
