extends SceneTree

func _init():
	print("Checking clean texture loading in Godot engine...")
	var path := "res://assets/sprites/premium_buses/bus_short_blue_up_clean.png"
	var exists_res := ResourceLoader.exists(path)
	print("ResourceLoader.exists:", exists_res)
	var tex = load(path)
	print("load(path):", tex)

	# Now test vehicle_view instance
	var vv_script = load("res://scripts/gameplay/vehicle_view.gd")
	var vv = Node2D.new()
	vv.set_script(vv_script)
	vv.setup(1, "B1", "blue", 0, 3)
	vv._ready()
	print("VV initial _arrow_visible:", vv._arrow_visible)
	print("VV initial texture:", vv._base_sprite.texture.resource_path if vv._base_sprite.texture else "null")
	
	vv.set_arrow_visible(false)
	print("After set_arrow_visible(false) texture:", vv._base_sprite.texture.resource_path if vv._base_sprite.texture else "null")
	
	vv.set_parking_mode(true)
	print("After set_parking_mode(true) texture:", vv._base_sprite.texture.resource_path if vv._base_sprite.texture else "null")
	
	var final_img: Image = vv._base_sprite.texture.get_image()
	var final_white := 0
	for y in range(final_img.get_height()):
		for x in range(final_img.get_width()):
			var col: Color = final_img.get_pixel(x, y)
			if col.r > 0.9 and col.g > 0.9 and col.b > 0.9 and col.a > 0.5:
				final_white += 1
	print("Final white pixel count on bus sprite:", final_white)

	quit(0 if final_white == 0 else 1)
