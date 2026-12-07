extends SceneTree

const CarJamLevelScene := preload("res://scenes/gameplay/car_jam_level.tscn")

func _init() -> void:
	call_deferred("_capture_all")

func _capture_all() -> void:
	DisplayServer.window_set_size(Vector2i(1080, 2400))
	var gc_node = root.get_node_or_null("GameController")
	if gc_node == null:
		var gc_script = GDScript.new()
		gc_script.source_code = "extends Node\nvar current_level_number: int = 1\nfunc has_level(n: int) -> bool: return n <= 2\n"
		gc_script.reload()
		gc_node = Node.new()
		gc_node.set_script(gc_script)
		gc_node.name = "GameController"
		root.add_child(gc_node)

	# 1. Capture Level 1 Initial Board (6 bigger, tighter buses)
	gc_node.current_level_number = 1
	var lvl1: CarJamLevel = CarJamLevelScene.instantiate() as CarJamLevel
	root.add_child(lvl1)
	await create_timer(1.2).timeout

	var img1 = root.get_viewport().get_texture().get_image()
	if img1 != null:
		var path1 = "/Users/nakranisarthikashokbhai/.gemini/antigravity/brain/fdc78456-50bf-4908-92aa-d61649c6a235/level1_tighter_bigger_buses.png"
		img1.save_png(path1)
		print("Saved Level 1 Initial Screenshot to: ", path1)

	# 2. Tap Bus 3 and capture mid-transit & final approach
	lvl1._on_vehicle_tapped(3)
	await create_timer(0.45).timeout
	var img_transit = root.get_viewport().get_texture().get_image()
	if img_transit != null:
		var path_tr = "/Users/nakranisarthikashokbhai/.gemini/antigravity/brain/fdc78456-50bf-4908-92aa-d61649c6a235/level1_mid_transit_shrink.png"
		img_transit.save_png(path_tr)
		print("Saved Level 1 Mid Transit Screenshot to: ", path_tr)

	# Wait for bus 3 to park
	await create_timer(1.0).timeout
	var img_parked = root.get_viewport().get_texture().get_image()
	if img_parked != null:
		var path_pk = "/Users/nakranisarthikashokbhai/.gemini/antigravity/brain/fdc78456-50bf-4908-92aa-d61649c6a235/level1_bus_parked_fit.png"
		img_parked.save_png(path_pk)
		print("Saved Level 1 Parked Fit Screenshot to: ", path_pk)

	lvl1.queue_free()
	await create_timer(0.3).timeout

	# 3. Capture Level 2 preserved state
	gc_node.current_level_number = 2
	var lvl2: CarJamLevel = CarJamLevelScene.instantiate() as CarJamLevel
	root.add_child(lvl2)
	await create_timer(1.2).timeout

	var img2 = root.get_viewport().get_texture().get_image()
	if img2 != null:
		var path2 = "/Users/nakranisarthikashokbhai/.gemini/antigravity/brain/fdc78456-50bf-4908-92aa-d61649c6a235/level2_preserved_verification.png"
		img2.save_png(path2)
		print("Saved Level 2 Preserved Screenshot to: ", path2)

	lvl2.queue_free()
	await create_timer(0.2).timeout
	quit(0)
