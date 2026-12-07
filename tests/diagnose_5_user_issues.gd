extends SceneTree

const CarJamLevelScene := preload("res://scenes/gameplay/car_jam_level.tscn")
const CarJamLevelClass := preload("res://scripts/gameplay/car_jam_level.gd")
const GameControllerClass := preload("res://scripts/autoload/game_controller.gd")
const SaveManagerClass := preload("res://scripts/autoload/save_manager.gd")
const LevelFactoryClass := preload("res://scripts/gameplay/level_factory.gd")

func _init() -> void:
	print("=== RUNNING DIAGNOSTIC FOR 5 USER REPORTED ISSUES ===")
	call_deferred("_run_diagnostics")

func _run_diagnostics() -> void:
	var gc_node = root.get_node_or_null("GameController")
	if gc_node == null:
		gc_node = GameControllerClass.new()
		gc_node.name = "GameController"
		root.add_child(gc_node)

	var sm_node = root.get_node_or_null("SaveManager")
	if sm_node == null:
		sm_node = SaveManagerClass.new()
		sm_node.name = "SaveManager"
		root.add_child(sm_node)

	# Resolutions to test:
	# 1. 390x844 (Base iPhone 14 / viewport standard)
	# 2. 810x1753 (The exact resolution shown in Image 1)
	var test_res = [Vector2(390, 844), Vector2(810, 1753)]

	for res in test_res:
		print("\n=======================================================")
		print("TESTING RESOLUTION: %dx%d" % [int(res.x), int(res.y)])
		print("=======================================================")
		for lvl_num in range(1, 7):
			_test_level(lvl_num, res, gc_node, sm_node)

	print("\n=== DIAGNOSTICS COMPLETE ===")
	quit()

func _test_level(lvl_num: int, vp_size: Vector2, gc_node: Node, sm_node: Node) -> void:
	gc_node.current_level_number = lvl_num
	sm_node.set_current_level(lvl_num)

	var level_scene = CarJamLevelScene.instantiate()
	root.add_child(level_scene)

	var controller = level_scene.find_child("CarJamController", true, false)
	var lvl_res: CarJamLevelData = null
	var path = "res://levels/level_%03d.tres" % lvl_num
	if ResourceLoader.exists(path):
		lvl_res = load(path)
	elif lvl_num == 1: lvl_res = LevelFactoryClass.create_level_1()
	elif lvl_num == 2: lvl_res = LevelFactoryClass.create_level_2()
	elif lvl_num == 3: lvl_res = LevelFactoryClass.create_level_3()
	elif lvl_num == 4: lvl_res = LevelFactoryClass.create_level_4()
	elif lvl_num == 5: lvl_res = LevelFactoryClass.create_level_5()
	elif lvl_num == 6: lvl_res = LevelFactoryClass.create_level_6()
	if lvl_res != null and controller != null:
		controller.load_level(lvl_res)
		level_scene._setup_visuals(lvl_res)

	# Force layout update with specific viewport size
	level_scene._update_layout(vp_size)

	# Let simulation step a bit
	for f in range(30):
		level_scene._process(0.016)

	# Measure key metrics
	var top_bar = level_scene.top_bar
	var top_bar_bot_y = (top_bar.position.y + top_bar.size.y) if top_bar != null else 0.0

	var scale_factor = level_scene.world_root.scale.y
	var track_pos_y = level_scene.passenger_track_root.position.y
	var parking_pos_y = level_scene.parking_root.position.y
	var board_pos_y = level_scene.board_root.position.y

	# Screen coordinate calculation
	var half_h = (vp_size.y / 2.0)
	var track_screen_y = half_h + (track_pos_y * scale_factor)
	var parking_screen_y = half_h + (parking_pos_y * scale_factor)
	var board_screen_y = half_h + (board_pos_y * scale_factor)

	# Top of track in screen coordinates
	var track_shape = level_scene.current_track_shape_def
	var track_top_local = -130.0
	var track_bot_local = 54.0
	if track_shape != null and track_shape.main_curve != null:
		var pts = track_shape.main_curve.get_baked_points()
		if not pts.is_empty():
			track_top_local = pts[0].y
			track_bot_local = pts[0].y
			for p in pts:
				if p.y < track_top_local: track_top_local = p.y
				if p.y > track_bot_local: track_bot_local = p.y

	# Include passenger lane offset (-46.75px)
	var pass_top_screen = track_screen_y + ((track_top_local - 46.75) * scale_factor)
	var clearance_to_top_bar = pass_top_screen - top_bar_bot_y

	# Space between track bottom and parking platform
	var track_bot_screen = track_screen_y + (track_bot_local * scale_factor)
	# Platform top
	var plat_top_local = track_bot_local + (level_scene.get("track_to_parking_gap") if "track_to_parking_gap" in level_scene else 60.0) # approximate
	var gap_track_to_parking = parking_screen_y - track_bot_screen

	# Check vehicles count on board
	var vehicles_count = level_scene.vehicle_views.size()

	# Check passenger count
	var circulating_rows = level_scene._circulating_rows.size()
	var feeder_rows = level_scene._feeder_rows.size() + level_scene._feeder_rows_left.size() + level_scene._feeder_rows_right.size()

	print("Level %d @ %dx%d:" % [lvl_num, int(vp_size.x), int(vp_size.y)])
	print("  Scale: %.3f | Vehicles on board: %d | Circulating: %d | Feeder: %d" % [scale_factor, vehicles_count, circulating_rows, feeder_rows])
	print("  TopBar bottom Y: %.1f | Track Pass Top Y: %.1f | Top Clearance: %.1f px" % [top_bar_bot_y, pass_top_screen, clearance_to_top_bar])
	print("  Track Center Y: %.1f | Track Bot Y: %.1f | Parking Y: %.1f | Gap Track->Parking: %.1f px" % [track_screen_y, track_bot_screen, parking_screen_y, gap_track_to_parking])
	print("  Board Center Y: %.1f" % [board_screen_y])

	if clearance_to_top_bar < 0.0:
		print("  [CRITICAL WARNING] TOP BAR OVERLAPS PASSENGERS by %.1f px!" % [abs(clearance_to_top_bar)])
	elif clearance_to_top_bar < 10.0:
		print("  [WARNING] Top clearance very tight: %.1f px" % [clearance_to_top_bar])

	if gap_track_to_parking < 50.0:
		print("  [CRITICAL WARNING] TRACK TO PARKING GAP TOO SMALL: %.1f px!" % [gap_track_to_parking])

	level_scene.queue_free()
