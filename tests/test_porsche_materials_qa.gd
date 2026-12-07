extends SceneTree

const B := preload("res://scripts/gameplay/bus_visual_3d.gd")
const VEHICLE_SCENE := preload("res://scenes/gameplay/bus_visual_3d.tscn")

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	B.prewarm_meshes()
	assert(B._baked_car_wheel_meshes.size() == 4)
	var car := VEHICLE_SCENE.instantiate() as BusVisual3D
	car.variant_name = "car"
	root.add_child(car)
	await process_frame
	assert(car._is_car_variant)
	assert(car._body_mesh.mesh == B._baked_static_car_mesh)
	assert(car._moving_body_mesh.mesh == B._baked_moving_car_mesh)
	for mesh in [B._baked_static_car_mesh,B._baked_moving_car_mesh]:
		assert(mesh.get_surface_count() == 2)
		assert(mesh.surface_get_material(1) == B._get_car_trim_material())
		var tags := [0,0,0,0]
		var colors: PackedColorArray = mesh.surface_get_arrays(1)[Mesh.ARRAY_COLOR]
		for c in colors:
			tags[0 if c.a < 0.60 else 1 if c.a < 0.78 else 2 if c.a < 0.94 else 3] += 1
		for n in tags:
			assert(n > 0)
	for wheel in B._baked_car_wheel_meshes.values():
		var rubber := 0
		var alloy := 0
		var colors: PackedColorArray = wheel.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
		for c in colors:
			if c.a >= 0.94: rubber += 1
			elif c.a >= 0.78: alloy += 1
		assert(rubber > 0 and alloy > 0)
	for key in B.COLOR_PALETTE.keys():
		car.set_bus_color(key,key=="mystery")
		var mat := B._get_car_paint_material(key)
		assert(mat != B._get_paint_material(key))
		assert(car._body_mesh.get_surface_override_material(0) == mat)
		assert(car._moving_body_mesh.get_surface_override_material(0) == mat)
		car.set_highlight(1.25)
		assert((car._body_mesh.get_surface_override_material(0) as ShaderMaterial).shader == (mat as ShaderMaterial).shader)
		car.set_highlight(1.0)
		assert(car._body_mesh.get_surface_override_material(0) == mat)
	assert(B._baked_static_coach_mesh.surface_get_material(1)==B._get_baked_trim_material())
	car.free()
	print("[PASS] Porsche all 10 colours, both mesh states, four tagged wheels, highlights, and unchanged coach materials")
	quit(0)
