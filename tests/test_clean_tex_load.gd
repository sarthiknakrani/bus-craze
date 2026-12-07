extends SceneTree

func _init() -> void:
	var path := "res://assets/sprites/premium_buses/bus_short_blue_up_clean.png"
	print("ResourceLoader.exists:", ResourceLoader.exists(path))
	var tex = load(path)
	print("Loaded tex:", tex)
	if tex is Texture2D:
		var img = tex.get_image()
		print("Image size:", img.get_size())
		# Check pixel at arrow center (31, 53)
		var p_center = img.get_pixel(31, 53)
		print("Pixel at (31, 53):", p_center)
	quit(0)
