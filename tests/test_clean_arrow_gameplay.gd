extends SceneTree

var _level_node: Node = null
var _frame := 0

func _init():
	print("Starting test_clean_arrow_gameplay...")

func _process(delta: float) -> bool:
	_frame += 1
	if _frame == 1:
		var gc = root.get_node_or_null("/root/GameController")
		if gc:
			gc.current_level_number = 1
		var scene_res = load("res://scenes/level1.tscn")
		_level_node = scene_res.instantiate()
		root.add_child(_level_node)
		return false
	
	if _frame == 30:
		# Tap blue bus (id 5)
		print("Tapping vehicle 5 (blue)...")
		_level_node._on_vehicle_tapped(5)
		return false

	if _frame == 80:
		# Tap red bus (id 4)
		print("Tapping vehicle 4 (red)...")
		_level_node._on_vehicle_tapped(4)
		return false

	if _frame == 200:
		# Inspect parked vehicles
		var parked_node = _level_node.parked_vehicles_node
		print("Parked node:", parked_node)
		if parked_node != null:
			print("Parked children count:", parked_node.get_child_count())
			for c in parked_node.get_children():
				if c is Node2D and c.get("_base_sprite") != null and c._base_sprite != null:
					var tex = c._base_sprite.texture
					print("Bus: ", c.name, " texture: ", tex.resource_path if tex else "null")
					var img: Image = tex.get_image()
					var w_count := 0
					for y in img.get_height():
						for x in img.get_width():
							var col = img.get_pixel(x, y)
							if col.r > 0.9 and col.g > 0.9 and col.b > 0.9 and col.a > 0.5:
								w_count += 1
					print("  White pixels in texture: ", w_count)
					print("  _arrow_visible: ", c._arrow_visible)
					print("  is_in_parking: ", c.is_in_parking)
		
		# Save screenshot
		var vp = root.get_viewport()
		var tex = vp.get_texture()
		if tex:
			var img = tex.get_image()
			if img:
				var out_path = "/Users/nakranisarthikashokbhai/.gemini/antigravity/brain/54c5a70b-e2a7-4f3e-b14d-4f9792ec5b83/test_live_parked_arrows.png"
				img.save_png(out_path)
				print("Saved screenshot to ", out_path)
		quit(0)
		return true

	return false
