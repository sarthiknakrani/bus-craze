extends SceneTree

const COLORS := {
	"red": Color("ef4444"),
	"blue": Color("3b82f6"),
	"yellow": Color("eab308"),
	"green": Color("22c55e"),
	"purple": Color("a855f7"),
	"orange": Color("f97316"),
	"pink": Color("ec4899"),
}

func _init() -> void:
	_run()

func _run() -> void:
	var subvp = SubViewport.new()
	subvp.size = Vector2i(256, 256)
	subvp.transparent_bg = true
	subvp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(subvp)

	var env_node = WorldEnvironment.new()
	var env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("dce5f0")
	env.ambient_light_energy = 0.65
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env_node.environment = env
	subvp.add_child(env_node)

	var sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-62.0, 38.0, 0.0)
	sun.light_color = Color("fffaf0")
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	subvp.add_child(sun)

	var cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 3.6
	cam.position = Vector3(0.0, 8.0, 2.6)
	cam.rotation_degrees = Vector3(-72.0, 0.0, 0.0)
	subvp.add_child(cam)

	# Bus container
	var bus = Node3D.new()
	subvp.add_child(bus)

	# Build a test bus (orange, facing left like reference)
	_build_toy_bus(bus, COLORS["orange"], "left", true, false)

	for i in 6:
		await process_frame

	var img = subvp.get_texture().get_image()
	img.save_png("/Users/nakranisarthikashokbhai/.gemini/antigravity/brain/54c5a70b-e2a7-4f3e-b14d-4f9792ec5b83/test_bus_render.png")
	print("Render saved successfully")
	quit(0)

func _build_toy_bus(parent: Node3D, col: Color, dir: String, has_arrow: bool, is_long: bool) -> void:
	# Root node with direction rotation
	var root_bus = Node3D.new()
	parent.add_child(root_bus)
	match dir:
		"up": root_bus.rotation_degrees.y = 180.0
		"down": root_bus.rotation_degrees.y = 0.0
		"left": root_bus.rotation_degrees.y = 90.0
		"right": root_bus.rotation_degrees.y = -90.0

	var b_len := 2.7 if is_long else 1.95
	var b_width := 1.15
	var b_height := 0.75

	# Materials
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = col
	body_mat.roughness = 0.28
	body_mat.metallic = 0.05

	var cream_mat := StandardMaterial3D.new()
	cream_mat.albedo_color = Color("fef3c7")
	cream_mat.roughness = 0.35

	var glass_mat := StandardMaterial3D.new()
	glass_mat.albedo_color = Color("18202c")
	glass_mat.roughness = 0.12

	var wheel_mat := StandardMaterial3D.new()
	wheel_mat.albedo_color = Color("1e293b")
	wheel_mat.roughness = 0.8

	var rim_mat := StandardMaterial3D.new()
	rim_mat.albedo_color = Color("cbd5e1")
	rim_mat.roughness = 0.3

	# Ground contact shadow disk
	var shadow = CSGBox3D.new()
	shadow.size = Vector3(b_width + 0.18, 0.01, b_len + 0.18)
	shadow.position = Vector3(-0.06, 0.005, 0.08)
	var sh_mat := StandardMaterial3D.new()
	sh_mat.albedo_color = Color(0.02, 0.05, 0.12, 0.38)
	sh_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shadow.material = sh_mat
	root_bus.add_child(shadow)

	# Lower body (colored)
	var lower_body = CSGBox3D.new()
	lower_body.size = Vector3(b_width, 0.35, b_len)
	lower_body.position = Vector3(0.0, 0.22, 0.0)
	lower_body.material = body_mat
	root_bus.add_child(lower_body)

	# Bumper front & rear
	var bumper_f = CSGBox3D.new()
	bumper_f.size = Vector3(b_width * 0.95, 0.12, 0.08)
	bumper_f.position = Vector3(0.0, 0.12, b_len / 2.0 + 0.03)
	bumper_f.material = cream_mat
	root_bus.add_child(bumper_f)

	var bumper_r = CSGBox3D.new()
	bumper_r.size = Vector3(b_width * 0.95, 0.12, 0.08)
	bumper_r.position = Vector3(0.0, 0.12, -b_len / 2.0 - 0.03)
	bumper_r.material = cream_mat
	root_bus.add_child(bumper_r)

	# Headlights
	for side in [-1.0, 1.0]:
		var hl = CSGSphere3D.new()
		hl.radius = 0.08
		hl.position = Vector3(side * (b_width * 0.36), 0.22, b_len / 2.0 + 0.02)
		var hl_mat := StandardMaterial3D.new()
		hl_mat.albedo_color = Color("fef08a")
		hl_mat.emission_enabled = true
		hl_mat.emission = Color("fef08a")
		hl_mat.emission_energy_multiplier = 0.8
		hl.material = hl_mat
		root_bus.add_child(hl)

	# Window Band (cream pillars + dark tinted glass)
	var mid_body = CSGBox3D.new()
	mid_body.size = Vector3(b_width * 0.98, 0.30, b_len * 0.96)
	mid_body.position = Vector3(0.0, 0.52, 0.0)
	mid_body.material = cream_mat
	root_bus.add_child(mid_body)

	# Dark windows
	var windshield = CSGBox3D.new()
	windshield.size = Vector3(b_width * 0.88, 0.24, 0.12)
	windshield.position = Vector3(0.0, 0.53, b_len / 2.0 - 0.02)
	windshield.material = glass_mat
	root_bus.add_child(windshield)

	var rear_win = CSGBox3D.new()
	rear_win.size = Vector3(b_width * 0.88, 0.22, 0.12)
	rear_win.position = Vector3(0.0, 0.53, -b_len / 2.0 + 0.02)
	rear_win.material = glass_mat
	root_bus.add_child(rear_win)

	# Side windows
	var num_win = 3 if is_long else 2
	var win_span = b_len * 0.65
	var win_step = win_span / float(num_win)
	for w_idx in num_win:
		var z_pos = -win_span / 2.0 + (float(w_idx) + 0.5) * win_step
		for side in [-1.0, 1.0]:
			var sw = CSGBox3D.new()
			sw.size = Vector3(0.10, 0.22, win_step * 0.72)
			sw.position = Vector3(side * (b_width / 2.0), 0.53, z_pos)
			sw.material = glass_mat
			root_bus.add_child(sw)

	# Roof (colored, broad, rounded)
	var roof = CSGBox3D.new()
	roof.size = Vector3(b_width * 1.02, 0.14, b_len * 1.01)
	roof.position = Vector3(0.0, 0.72, 0.0)
	roof.material = body_mat
	root_bus.add_child(roof)

	# Molded roof center panel (slight inset/tray)
	var roof_tray = CSGBox3D.new()
	roof_tray.size = Vector3(b_width * 0.78, 0.04, b_len * 0.80)
	roof_tray.position = Vector3(0.0, 0.77, 0.0)
	var tray_mat := StandardMaterial3D.new()
	tray_mat.albedo_color = col.darkened(0.08)
	tray_mat.roughness = 0.32
	roof_tray.material = tray_mat
	root_bus.add_child(roof_tray)

	# Arrow on roof
	if has_arrow:
		var arrow_node = Node3D.new()
		arrow_node.position = Vector3(0.0, 0.80, 0.0)
		root_bus.add_child(arrow_node)

		var arrow_col := StandardMaterial3D.new()
		arrow_col.albedo_color = Color.WHITE
		arrow_col.roughness = 0.2

		# Shaft
		var shaft = CSGBox3D.new()
		shaft.size = Vector3(0.18, 0.03, 0.40)
		shaft.position = Vector3(0.0, 0.0, -0.10)
		shaft.material = arrow_col
		arrow_node.add_child(shaft)

		# Head (prism)
		var head = CSGPolygon3D.new()
		var pts = PackedVector2Array([
			Vector2(-0.24, 0.0),
			Vector2(0.24, 0.0),
			Vector2(0.0, 0.32)
		])
		head.polygon = pts
		head.depth = 0.03
		head.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		head.position = Vector3(0.0, 0.015, 0.10)
		head.material = arrow_col
		arrow_node.add_child(head)

	# Wheels
	var wheel_z_offsets = [-b_len * 0.32, b_len * 0.32]
	for wz in wheel_z_offsets:
		for side in [-1.0, 1.0]:
			var wh = CSGCylinder3D.new()
			wh.radius = 0.15
			wh.height = 0.10
			wh.rotation_degrees = Vector3(0.0, 0.0, 90.0)
			wh.position = Vector3(side * (b_width / 2.0 - 0.02), 0.14, wz)
			wh.material = wheel_mat
			root_bus.add_child(wh)

			var rim = CSGCylinder3D.new()
			rim.radius = 0.08
			rim.height = 0.11
			rim.rotation_degrees = Vector3(0.0, 0.0, 90.0)
			rim.position = Vector3(side * (b_width / 2.0), 0.14, wz)
			rim.material = rim_mat
			root_bus.add_child(rim)
