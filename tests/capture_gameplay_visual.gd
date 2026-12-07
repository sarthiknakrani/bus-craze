extends SceneTree

## Visual capture harness for Bus Party gameplay.
##
## Runs with a REAL rendering driver (not --headless) so viewport textures can be
## read back. Headless uses Godot's dummy renderer which returns a null image.
##
## Usage:
##   godot --path . --script res://tests/capture_gameplay_visual.gd -- \
##       --level=1 --out=/tmp/rea_cap --tag=base --shots=track,dispatch,bus_closeup
##
## Available shots:
##   track        static frame of the level (shows track/feeder junction seam)
##   dispatch     timed frames while a bus drives from the board into a parking bay
##   boarding     timed frames while passengers board a parked bus
##   bus_closeup  zoomed frame of a single bus (shows body detail / windows / mirrors)

const LevelScene := preload("res://scenes/gameplay/car_jam_level.tscn")
const BusVisual3DScene := preload("res://scenes/gameplay/bus_visual_3d.tscn")

var _args: Dictionary = {}
var _out_dir: String = "/tmp/rea_cap"
var _tag: String = "shot"
var _level: int = 1
var _shots: Array = []
var _width: int = 720
var _height: int = 1280


func _init() -> void:
	call_deferred("_run")


func _parse_args() -> void:
	for raw in OS.get_cmdline_user_args():
		if not raw.begins_with("--"):
			continue
		var kv := raw.substr(2).split("=", true, 1)
		var k := kv[0].strip_edges()
		var v := kv[1].strip_edges() if kv.size() > 1 else ""
		_args[k] = v
	_out_dir = _args.get("out", _out_dir)
	_tag = _args.get("tag", _tag)
	_level = int(_args.get("level", str(_level)))
	_width = int(_args.get("w", str(_width)))
	_height = int(_args.get("h", str(_height)))
	var shots_str := String(_args.get("shots", "track"))
	_shots = shots_str.split(",", false)


func _run() -> void:
	_parse_args()
	DirAccess.make_dir_recursive_absolute(_out_dir)

	var vp := SubViewport.new()
	vp.size = Vector2i(_width, _height)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.transparent_bg = false
	root.add_child(vp)

	# Standalone runs have no autoloads; synthesise the GameController the level reads.
	var gc = root.get_node_or_null("GameController")
	if gc == null:
		gc = load("res://scripts/autoload/game_controller.gd").new()
		gc.name = "GameController"
		root.add_child(gc)
	gc.current_level_number = _level

	var lvl: CarJamLevel = LevelScene.instantiate()
	lvl.enable_entrance_parade = false
	vp.add_child(lvl)
	if not lvl.is_node_ready():
		lvl._ready()

	var res = ResourceLoader.load("res://levels/level_%03d.tres" % _level) as CarJamLevelData
	if res != null:
		lvl.controller.load_level(res)
		lvl._setup_visuals(res)

	# Let the track, passengers and boarding settle.
	for f in 30:
		lvl._process(0.05)
		await process_frame

	# --hide-passengers strips the crowd so the road surface and its junctions are
	# visible for seam inspection.
	if _args.has("hide-passengers"):
		for root_name in ["PassengerVisuals", "PassengerTrack"]:
			var pr := lvl.get_node_or_null(root_name)
			if pr != null:
				for c in pr.get_children():
					c.visible = false

	for shot in _shots:
		match String(shot):
			"track":
				await _capture(vp, "track")
			"dispatch":
				await _capture_dispatch(vp, lvl)
			"boarding":
				await _capture_boarding(vp, lvl)
			"bus_closeup":
				await _capture_bus_closeup(vp, lvl)
			"multi_dispatch":
				await _capture_multi_dispatch(vp, lvl)
			_:
				push_warning("unknown shot: %s" % shot)

	lvl.queue_free()
	vp.queue_free()
	print("CAPTURE DONE: %s" % _out_dir)
	quit(0)


func _grab(vp: SubViewport) -> Image:
	# Force a fresh render before reading the texture back.
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	await process_frame
	await process_frame
	var tex := vp.get_texture()
	if tex == null:
		return null
	return tex.get_image()


func _capture(vp: SubViewport, name: String) -> void:
	var img := await _grab(vp)
	if img == null:
		push_error("capture failed: %s" % name)
		return
	var path := "%s/%s_%s_L%d.png" % [_out_dir, _tag, name, _level]
	img.save_png(path)
	print("SAVED %s" % path)


## Drives the first dispatchable bus and captures the transit frame by frame.
## Uses real engine frames only - manually calling lvl._process() on top of the
## engine's own tick would run the game at double speed.
func _capture_dispatch(vp: SubViewport, lvl: CarJamLevel) -> void:
	var vid := _first_dispatchable_vehicle(lvl)
	if vid < 0:
		push_warning("no dispatchable bus found")
		return
	var img := await _grab(vp)
	if img != null:
		img.save_png("%s/%s_dispatch_00_L%d.png" % [_out_dir, _tag, _level])

	lvl.controller.tap_vehicle(vid)
	for i in range(1, 46):
		await process_frame
		var im := await _grab(vp)
		if im != null:
			im.save_png("%s/%s_dispatch_%02d_L%d.png" % [_out_dir, _tag, i, _level])

	# Settled in the bay.
	for f in 40:
		await process_frame
	await _capture(vp, "dispatch_parked")


## Parks a bus and captures the passenger boarding window.
func _capture_boarding(vp: SubViewport, lvl: CarJamLevel) -> void:
	var vid := _first_dispatchable_vehicle(lvl)
	if vid < 0:
		push_warning("no dispatchable bus found")
		return
	lvl.controller.tap_vehicle(vid)
	# Let the bus drive in and dock (~1.5 s of real frames).
	for f in 100:
		await process_frame
	for i in range(1, 31):
		await process_frame
		var im := await _grab(vp)
		if im != null:
			im.save_png("%s/%s_boarding_%02d_L%d.png" % [_out_dir, _tag, i, _level])


## Dispatches every bus that can legally escape, in rapid succession, and captures
## the frames so bus-to-bus clipping during transit can be inspected.
func _capture_multi_dispatch(vp: SubViewport, lvl: CarJamLevel) -> void:
	var ctrl = lvl.controller
	var escapable: Array[int] = []
	for vid in ctrl.vehicles.keys():
		var vm = ctrl.vehicles[vid]
		if vm.can_dispatch() and ctrl.board.check_swept_escape(vm).get("can_escape", false):
			escapable.append(int(vid))
	print("MULTI escapable: %s" % str(escapable))
	for vid in escapable:
		ctrl.tap_vehicle(vid)
		await process_frame
	for i in range(1, 31):
		await process_frame
		var im := await _grab(vp)
		if im != null:
			im.save_png("%s/%s_multi_%02d_L%d.png" % [_out_dir, _tag, i, _level])


## Renders the bus model standalone at a 3/4 angle so body detail
## (window partitions, side mirror, roof arrow) is clearly legible.
func _capture_bus_closeup(vp: SubViewport, lvl: CarJamLevel) -> void:
	var variant := String(_args.get("variant", "medium"))
	var color := String(_args.get("color", "blue"))
	await _render_bus_model(variant, color, "bus_closeup")
	await _render_bus_model("car", color, "car_closeup")


func _render_bus_model(variant: String, color: String, name: String) -> void:
	var mvp := SubViewport.new()
	mvp.size = Vector2i(1000, 620)
	mvp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	mvp.own_world_3d = true
	root.add_child(mvp)

	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("6E7C8C")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("F8FBFF")
	e.ambient_light_energy = 0.75
	env.environment = e
	mvp.add_child(env)

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-58.0, 38.0, 0.0)
	key.light_energy = 1.15
	key.light_color = Color("FFF6E8")
	mvp.add_child(key)

	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-24.0, -140.0, 0.0)
	fill.light_energy = 0.45
	mvp.add_child(fill)

	var bus := BusVisual3DScene.instantiate()
	mvp.add_child(bus)
	bus.setup(color, variant, false)

	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	cam.fov = 34.0
	cam.near = 0.1
	cam.far = 200.0
	mvp.add_child(cam)
	# 3/4 front-left view: node -X flank and node -Z nose (VisualRoot adds the PI yaw).
	cam.position = Vector3(-9.5, 4.6, -8.2)
	cam.look_at(Vector3(0.0, 1.55, -0.35), Vector3.UP)
	cam.current = true

	for f in 25:
		await process_frame

	var tex := mvp.get_texture()
	if tex != null:
		var img := tex.get_image()
		if img != null:
			img.save_png("%s/%s_%s.png" % [_out_dir, _tag, name])
			print("SAVED %s/%s_%s.png" % [_out_dir, _tag, name])

	mvp.queue_free()
	await process_frame


func _find_stage(lvl: CarJamLevel) -> Node:
	return _find_first_of_type(lvl, "CarJamStage3D")


func _find_first_of_type(node: Node, cls: String) -> Node:
	for c in node.get_children():
		if c.get_script() != null and String(c.get_script().get_global_name()) == cls:
			return c
		var found := _find_first_of_type(c, cls)
		if found != null:
			return found
	return null


func _find_camera(node: Node) -> Camera3D:
	for c in node.get_children():
		if c is Camera3D:
			return c
		var found := _find_camera(c)
		if found != null:
			return found
	return null


func _find_bus_node(node: Node, vid: int) -> Node:
	for c in node.get_children():
		if "vehicle_id" in c and int(c.get("vehicle_id")) == vid:
			return c
		var found := _find_bus_node(c, vid)
		if found != null:
			return found
	return null


## Finds a bus that can legally leave the board right now.
func _first_dispatchable_vehicle(lvl: CarJamLevel) -> int:
	var ctrl = lvl.controller
	if ctrl == null or ctrl.vehicles.is_empty():
		return -1
	for vid in ctrl.vehicles.keys():
		var v = ctrl.vehicles[vid]
		if v == null:
			continue
		if not bool(ctrl.board.check_swept_escape(v).get("can_escape", false)):
			continue
		return int(vid)
	return -1
