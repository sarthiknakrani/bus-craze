extends Node

## Global Transition Manager Singleton for Bus Party.
## Handles seamless scene transitions with stylized Plane or Boat animations (UP or DOWN).

const TransitionScreenClass := preload("res://scripts/ui/transition_screen.gd")
const HERO_BUS_WARM_PATHS: Array[String] = [
	"res://assets/ui/premium_3d/transition_diorama_bg.png",
	"res://assets/models/transition_hero_bus.glb",
]

var _current_transition: Node = null
var _prepared_transition: TransitionScreen = null
var _transition_resource_cache: Dictionary = {}

func cache_transition_resource(path: String, resource: Resource) -> void:
	if resource != null:
		_transition_resource_cache[path] = resource

func is_transition_active() -> bool:
	return _current_transition != null and is_instance_valid(_current_transition)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# The loading screen prepares the transition before its first visible frame.


func _warm_hero_bus() -> void:
	for path in HERO_BUS_WARM_PATHS:
		if ResourceLoader.exists(path):
			_transition_resource_cache[path]=ResourceLoader.load(path)


# Construct and upload the coach once, before loading motion begins. Reuse it
# for every later navigation; never allocate a second rig on a tap.
func prepare_transition()->bool:
	if DisplayServer.get_name()=="headless":
		return true
	if is_instance_valid(_prepared_transition):
		return _prepared_transition.is_node_ready() and is_instance_valid(_prepared_transition._curtain)
	var trans:=TransitionScreenClass.new()
	trans.reusable=true
	trans.hide()
	get_tree().root.add_child(trans)
	# Do not publish a partially initialized transition to later callers.
	if not trans.is_inside_tree() or not is_instance_valid(trans._curtain):
		if trans.is_inside_tree():
			trans.queue_free()
		else:
			trans.free()
		return false
	_prepared_transition=trans
	trans.transition_completed.connect(func():
		if _current_transition==trans:
			_current_transition=null
	)
	trans._curtain.set_coach_rendering(false,true)
	return true

func _acquire_transition(theme:int,direction:int)->TransitionScreen:
	if not prepare_transition():
		return null
	var trans:=_prepared_transition
	trans.chosen_theme=theme if theme!=TransitionScreenClass.THEME_RANDOM else TransitionScreenClass.THEME_PLANE
	trans.chosen_direction=randi()%2 if direction==TransitionScreenClass.DIRECTION_RANDOM else direction
	trans._curtain.current_theme=trans.chosen_theme
	trans._curtain.current_direction=trans.chosen_direction
	_current_transition=trans
	return trans

## Spawns and starts a full scene transition
func change_scene(
		target_path: String,
		theme: int = TransitionScreenClass.THEME_PLANE,
		direction: int = TransitionScreenClass.DIRECTION_RANDOM,
		custom_banner: String = ""
) -> void:
	if DisplayServer.get_name() == "headless":
		var tree := get_tree()
		if tree != null:
			tree.change_scene_to_file(target_path)
		return

	if is_transition_active():
		return

	if target_path != "" and ResourceLoader.exists(target_path):
		var st := ResourceLoader.load_threaded_get_status(target_path)
		if st != ResourceLoader.THREAD_LOAD_IN_PROGRESS and st != ResourceLoader.THREAD_LOAD_LOADED:
			ResourceLoader.load_threaded_request(target_path, "", false)

	var trans_screen := _acquire_transition(theme,direction)
	if trans_screen==null:
		change_scene.call_deferred(target_path,theme,direction,custom_banner)
		return
	trans_screen.start_transition(target_path, Callable(), custom_banner)


## General helper to play a transition overlay (Plane UP or DOWN)
func play_transition(
		on_covered: Callable = Callable(),
		theme: int = TransitionScreenClass.THEME_PLANE,
		direction: int = TransitionScreenClass.DIRECTION_RANDOM,
		target_scene: String = "",
		custom_banner: String = ""
) -> Node:
	return _play_custom(theme, direction, on_covered, target_scene, custom_banner)


## Convenience helpers for specific transitions (all use PLANE)
func play_plane_up(on_covered: Callable = Callable(), target_scene: String = "") -> Node:
	return _play_custom(TransitionScreenClass.THEME_PLANE, TransitionScreenClass.DIRECTION_UP, on_covered, target_scene)


func play_plane_down(on_covered: Callable = Callable(), target_scene: String = "") -> Node:
	return _play_custom(TransitionScreenClass.THEME_PLANE, TransitionScreenClass.DIRECTION_DOWN, on_covered, target_scene)


func play_boat_up(on_covered: Callable = Callable(), target_scene: String = "") -> Node:
	return _play_custom(TransitionScreenClass.THEME_PLANE, TransitionScreenClass.DIRECTION_UP, on_covered, target_scene)


func play_boat_down(on_covered: Callable = Callable(), target_scene: String = "") -> Node:
	return _play_custom(TransitionScreenClass.THEME_PLANE, TransitionScreenClass.DIRECTION_DOWN, on_covered, target_scene)


func _play_custom(
		theme: int,
		direction: int,
		on_covered: Callable = Callable(),
		target_scene: String = "",
		custom_banner: String = ""
) -> Node:
	if DisplayServer.get_name() == "headless":
		if on_covered.is_valid():
			on_covered.call()
		if target_scene != "":
			change_scene(target_scene)
		return null

	if is_transition_active():
		return _current_transition

	if target_scene != "" and ResourceLoader.exists(target_scene):
		var st := ResourceLoader.load_threaded_get_status(target_scene)
		if st != ResourceLoader.THREAD_LOAD_IN_PROGRESS and st != ResourceLoader.THREAD_LOAD_LOADED:
			ResourceLoader.load_threaded_request(target_scene, "", false)

	var trans_screen := _acquire_transition(theme,direction)
	if trans_screen==null:
		_play_custom.call_deferred(theme,direction,on_covered,target_scene,custom_banner)
		return null
	trans_screen.start_transition(target_scene, on_covered, custom_banner)
	return trans_screen
