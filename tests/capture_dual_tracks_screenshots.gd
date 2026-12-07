extends SceneTree

const CarJamLevelScene := preload("res://scenes/gameplay/car_jam_level.tscn")

func _init() -> void:
	call_deferred("_capture")

func _capture() -> void:
	DisplayServer.window_set_size(Vector2i(720, 1280))
	var gc_node = root.get_node_or_null("GameController")
	if gc_node == null:
		var gc_script = GDScript.new()
		gc_script.source_code = "extends Node\nvar current_level_number: int = 2\nfunc has_level(n: int) -> bool: return n <= 2\n"
		gc_script.reload()
		gc_node = Node.new()
		gc_node.set_script(gc_script)
		gc_node.name = "GameController"
		root.add_child(gc_node)

	# 1. Capture Level 2 Dual Tracks
	gc_node.current_level_number = 2
	var lvl2: CarJamLevel = CarJamLevelScene.instantiate() as CarJamLevel
	root.add_child(lvl2)
	await create_timer(1.2).timeout

	var img2 = root.get_viewport().get_texture().get_image()
	if img2 != null:
		var path2 = "/Users/nakranisarthikashokbhai/.gemini/antigravity/brain/c728cf8f-a5f0-47d4-bf47-cd75afc92827/level_2_dual_tracks_verification.png"
		img2.save_png(path2)
		print("Saved Level 2 Screenshot to: ", path2)

	lvl2.queue_free()
	await create_timer(0.3).timeout

	# 2. Capture Level 1 Single Track
	gc_node.current_level_number = 1
	var lvl1: CarJamLevel = CarJamLevelScene.instantiate() as CarJamLevel
	root.add_child(lvl1)
	await create_timer(1.2).timeout

	var img1 = root.get_viewport().get_texture().get_image()
	if img1 != null:
		var path1 = "/Users/nakranisarthikashokbhai/.gemini/antigravity/brain/c728cf8f-a5f0-47d4-bf47-cd75afc92827/level_1_single_track_preserved.png"
		img1.save_png(path1)
		print("Saved Level 1 Screenshot to: ", path1)

	lvl1.queue_free()
	await create_timer(0.2).timeout
	quit(0)
