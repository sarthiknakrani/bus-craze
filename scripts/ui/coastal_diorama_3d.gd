class_name CoastalDiorama3D
extends RefCounted

## Modular Real Godot 3D World-Building Kit for Bus Party's Wide-Angle Coastal Town.
## Builds spacious multi-elevation 3D coastal worlds: terraced hillsides, beaches,
## winding roads with light beige sidewalks, arched coastal viaducts, gabled cottages,
## shop townhouses, lighthouse cliffs, wooden piers, palms, sailboats & distant hills.
## Pure crisp matte shading (zero glossy plastic) & balanced cartoon color harmony.

const BusVisual3DScene := preload("res://scenes/gameplay/bus_visual_3d.tscn")
const PassengerVisual3DClass := preload("res://scripts/gameplay/passenger_visual_3d.gd")

static var _mats: Dictionary = {}


static func get_matte_mat(col: Color, key: String = "", emissive: float = 0.0, metallic: float = 0.0, rough: float = 1.0) -> StandardMaterial3D:
	var k := key if key != "" else ("%s_%.2f_%.2f" % [col.to_html(false), emissive, metallic])
	if _mats.has(k):
		return _mats[k]
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = metallic
	m.roughness = rough
	m.metallic_specular = 0.0
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT
	m.clearcoat_enabled = false
	m.rim_enabled = false
	if emissive > 0.0:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = emissive
	_mats[k] = m
	return m


static func setup_daylight_3d_env(root: Node3D, fog_begin: float = 52.0, fog_end: float = 135.0) -> Dictionary:
	var we := WorldEnvironment.new()
	we.name = "DioramaWorldEnv"
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY

	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("55B4F0")
	sky_mat.sky_horizon_color = Color("D4EEFC")
	sky_mat.sky_curve = 0.24
	sky_mat.ground_bottom_color = Color("36A5DF")
	sky_mat.ground_horizon_color = Color("B8E6FC")
	sky_mat.ground_curve = 0.22
	sky.sky_material = sky_mat
	env.sky = sky

	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 0.36
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.tonemap_exposure = 1.0
	env.glow_enabled = false
	env.adjustment_enabled = false

	# Subtle distant horizon atmospheric depth so town & coastal hills read with scale
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color("CEEBF9")
	env.fog_depth_begin = fog_begin
	env.fog_depth_end = fog_end
	env.fog_depth_curve = 1.15
	env.fog_aerial_perspective = 0.25
	env.fog_sky_affect = 0.0

	we.environment = env
	root.add_child(we)

	var sun := DirectionalLight3D.new()
	sun.name = "KeySunLight"
	sun.light_color = Color("FFFDF8")
	sun.light_energy = 0.68
	sun.rotation_degrees = Vector3(-46.0, -34.0, 0.0)
	sun.shadow_enabled = true
	sun.shadow_opacity = 0.26
	sun.shadow_blur = 1.8
	sun.shadow_bias = 0.08
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 120.0
	root.add_child(sun)

	var fill := DirectionalLight3D.new()
	fill.name = "SkyFillLight"
	fill.light_color = Color("E6F4FE")
	fill.light_energy = 0.16
	fill.rotation_degrees = Vector3(-34.0, 142.0, 0.0)
	fill.shadow_enabled = false
	root.add_child(fill)

	return {"env": we, "sun": sun, "fill": fill}


static func spawn_3d_bus(parent: Node3D, color_id: String, variant: String = "medium", bus_scale: float = 0.56) -> BusVisual3D:
	var b := BusVisual3DScene.instantiate() as BusVisual3D
	parent.add_child(b)
	b.setup(color_id, variant, false)
	b.set_arrow_visible(false)
	b.scale = Vector3.ONE * bus_scale
	return b


static func spawn_3d_passenger(parent: Node3D, color_id: String, seed_val: int = 0, pass_scale: float = 0.78) -> Node3D:
	var pv := PassengerVisual3DClass.new()
	pv.base_scale = pass_scale
	parent.add_child(pv)
	pv.setup(color_id, seed_val)
	return pv


static func _add_box(parent: Node3D, pos: Vector3, sz: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO, shadows: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func _add_cyl(parent: Node3D, pos: Vector3, r_top: float, r_bot: float, h: float, segs: int, mat: Material, shadows: bool = true, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = h
	cm.radial_segments = segs
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	mi.scale = scl
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func _append_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3) -> void:
	st.set_normal(n); st.add_vertex(a)
	st.set_normal(n); st.add_vertex(b)
	st.set_normal(n); st.add_vertex(c)
	st.set_normal(n); st.add_vertex(a)
	st.set_normal(n); st.add_vertex(c)
	st.set_normal(n); st.add_vertex(d)


static func build_curved_road_3d(
	parent: Node3D, curve: Curve3D, road_hw: float, curb_w: float = 0.42,
	closed: bool = false, sidewalk_col: Color = Color("E0D7A5"), road_col: Color = Color("5E6070")
) -> MeshInstance3D:
	var road_mat := get_matte_mat(road_col, "RoadAsphalt_%s" % road_col.to_html(false))
	var curb_mat := get_matte_mat(sidewalk_col, "RoadWalkway_%s" % sidewalk_col.to_html(false))
	var side_mat := get_matte_mat(Color("7B8290"), "RoadCurbSide")
	var line_mat := get_matte_mat(Color("F4F6FA"), "RoadDash")

	var total_len := maxf(1.0, curve.get_baked_length())
	var steps := clampi(int(ceil(total_len / 0.85)), 24, 180)

	var st_road := SurfaceTool.new(); st_road.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_curb := SurfaceTool.new(); st_curb.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_side := SurfaceTool.new(); st_side.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_dash := SurfaceTool.new(); st_dash.begin(Mesh.PRIMITIVE_TRIANGLES)

	for i in range(steps):
		var d0 := (float(i) / float(steps)) * total_len
		var d1 := (float(i + 1) / float(steps)) * total_len
		var p0 := curve.sample_baked(d0)
		var p1 := curve.sample_baked(d1)
		var t0 := (curve.sample_baked(minf(total_len, d0 + 0.30)) - curve.sample_baked(maxf(0.0, d0 - 0.30)))
		if t0.length_squared() < 1e-5 and closed:
			t0 = p1 - p0
		t0.y = 0.0
		t0 = t0.normalized() if t0.length_squared() > 1e-5 else Vector3.FORWARD
		var t1 := (curve.sample_baked(minf(total_len, d1 + 0.30)) - curve.sample_baked(maxf(0.0, d1 - 0.30)))
		if t1.length_squared() < 1e-5 and closed:
			t1 = p1 - p0
		t1.y = 0.0
		t1 = t1.normalized() if t1.length_squared() > 1e-5 else t0

		var r0 := Vector3(-t0.z, 0.0, t0.x).normalized()
		var r1 := Vector3(-t1.z, 0.0, t1.x).normalized()

		# Neutral matte asphalt roadbed
		var a0 := p0 - r0 * road_hw + Vector3(0, 0.02, 0)
		var b0 := p0 + r0 * road_hw + Vector3(0, 0.02, 0)
		var a1 := p1 - r1 * road_hw + Vector3(0, 0.02, 0)
		var b1 := p1 + r1 * road_hw + Vector3(0, 0.02, 0)
		_append_quad(st_road, a0, b0, b1, a1, Vector3.UP)

		# Light beige promenade sidewalks & sloped shoulder walls
		for side_val in [-1.0, 1.0]:
			var side: float = float(side_val)
			var in_hw: float = road_hw * side
			var out_hw: float = (road_hw + curb_w) * side
			var c_in0: Vector3 = p0 + r0 * in_hw + Vector3(0, 0.11, 0)
			var c_out0: Vector3 = p0 + r0 * out_hw + Vector3(0, 0.11, 0)
			var c_in1: Vector3 = p1 + r1 * in_hw + Vector3(0, 0.11, 0)
			var c_out1: Vector3 = p1 + r1 * out_hw + Vector3(0, 0.11, 0)
			if side > 0.0:
				_append_quad(st_curb, c_in0, c_out0, c_out1, c_in1, Vector3.UP)
				_append_quad(st_side, c_out0, c_out0 - Vector3(0, 0.30, 0), c_out1 - Vector3(0, 0.30, 0), c_out1, r0)
				_append_quad(st_side, c_in0 - Vector3(0, 0.11, 0), c_in0, c_in1, c_in1 - Vector3(0, 0.11, 0), -r0)
			else:
				_append_quad(st_curb, c_out0, c_in0, c_in1, c_out1, Vector3.UP)
				_append_quad(st_side, c_out0 - Vector3(0, 0.30, 0), c_out0, c_out1, c_out1 - Vector3(0, 0.30, 0), -r0)
				_append_quad(st_side, c_in0, c_in0 - Vector3(0, 0.11, 0), c_in1 - Vector3(0, 0.11, 0), c_in1, r0)

		if i % 2 == 0:
			var lw := 0.065
			var da0: Vector3 = p0 - r0 * lw + Vector3(0, 0.035, 0)
			var db0: Vector3 = p0 + r0 * lw + Vector3(0, 0.035, 0)
			var p_mid: Vector3 = p0.lerp(p1, 0.65)
			var r_mid: Vector3 = r0.lerp(r1, 0.65)
			var da1: Vector3 = p_mid - r_mid * lw + Vector3(0, 0.035, 0)
			var db1: Vector3 = p_mid + r_mid * lw + Vector3(0, 0.035, 0)
			_append_quad(st_dash, da0, db0, db1, da1, Vector3.UP)

	var holder := MeshInstance3D.new()
	holder.name = "CoastalRoad3D"
	holder.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var root_mesh := ArrayMesh.new()
	for entry in [[st_road, road_mat], [st_curb, curb_mat], [st_side, side_mat], [st_dash, line_mat]]:
		var am := (entry[0] as SurfaceTool).commit()
		if am != null and am.get_surface_count() > 0:
			var idx := root_mesh.get_surface_count()
			root_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, am.surface_get_arrays(0))
			root_mesh.surface_set_material(idx, entry[1])
	holder.mesh = root_mesh
	parent.add_child(holder)
	return holder


static func build_terraced_island(
	parent: Node3D, pos: Vector3, rx: float, rz: float, h: float,
	rot_y: float = 0.0, cliff_col: Color = Color("AFB5C6"), grass_col: Color = Color("9FC675"),
	sand_col: Color = Color("E0D7A5")
) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	n.rotation.y = rot_y
	parent.add_child(n)

	var sand_m := get_matte_mat(sand_col, "ShoreSand_%s" % sand_col.to_html(false))
	var cliff_m := get_matte_mat(cliff_col, "CliffStone_%s" % cliff_col.to_html(false))
	var turf_m := get_matte_mat(grass_col, "TurfGrass_%s" % grass_col.to_html(false))

	_add_cyl(n, Vector3(0, -0.35, 0), 1.0, 1.12, 0.65, 20, sand_m, false, Vector3(rx * 1.08, 1.0, rz * 1.08))
	_add_cyl(n, Vector3(0, h * 0.5 - 0.15, 0), 0.94, 1.02, h, 20, cliff_m, true, Vector3(rx, 1.0, rz))
	_add_cyl(n, Vector3(0, h - 0.10, 0), 0.92, 0.95, 0.24, 20, turf_m, true, Vector3(rx * 0.97, 1.0, rz * 0.97))
	return n


static func build_distant_mountains(parent: Node3D, center_z: float = -72.0, col_mid: Color = Color("7DB5A4"), col_far: Color = Color("96C4DE")) -> Node3D:
	var n := Node3D.new()
	n.name = "DistantHorizonHills"
	parent.add_child(n)
	var mid_m := get_matte_mat(col_mid, "HorizonMid")
	var far_m := get_matte_mat(col_far, "HorizonFar")

	var far_peaks: Array = [
		[-44.0, 11.0, 24.0, 16.0], [-22.0, 15.0, 26.0, 18.0], [4.0, 13.5, 28.0, 17.0],
		[28.0, 16.5, 25.0, 18.0], [50.0, 12.0, 22.0, 15.0],
	]
	for spec in far_peaks:
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 1.6
		cm.bottom_radius = float(spec[2])
		cm.height = float(spec[1])
		cm.radial_segments = 12
		mi.mesh = cm
		mi.material_override = far_m
		mi.position = Vector3(float(spec[0]), float(spec[1]) * 0.42 - 2.0, center_z - 16.0)
		mi.scale = Vector3(1.0, 1.0, float(spec[3]) / float(spec[2]))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(mi)

	var mid_peaks: Array = [
		[-36.0, 7.2, 16.0, 12.0], [-14.0, 9.2, 18.0, 12.5], [16.0, 8.6, 17.5, 13.0], [38.0, 7.6, 15.0, 12.0],
	]
	for spec in mid_peaks:
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 2.4
		cm.bottom_radius = float(spec[2])
		cm.height = float(spec[1])
		cm.radial_segments = 14
		mi.mesh = cm
		mi.material_override = mid_m
		mi.position = Vector3(float(spec[0]), float(spec[1]) * 0.40 - 2.0, center_z)
		mi.scale = Vector3(1.0, 1.0, float(spec[3]) / float(spec[2]))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(mi)
	return n


static func build_townhouse(
	parent: Node3D, pos: Vector3, rot_y: float, w: float, h: float, d: float,
	wall_col: Color, roof_col: Color, awning_col: Color, floors: int = 2
) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	n.rotation.y = rot_y
	parent.add_child(n)

	var plinth_mat := get_matte_mat(Color("D5DCE6"), "TownPlinth")
	var wall_mat := get_matte_mat(wall_col)
	var roof_mat := get_matte_mat(roof_col)
	var trim_mat := get_matte_mat(Color("FFFDF7"), "WindowSill")
	var glass_mat := get_matte_mat(Color("7CC4F5"), "BuildingGlass")
	var door_mat := get_matte_mat(Color("274469"), "ShopDoor")
	var awning_mat := get_matte_mat(awning_col)

	_add_box(n, Vector3(0, 0.14, 0), Vector3(w + 0.16, 0.28, d + 0.16), plinth_mat)
	_add_box(n, Vector3(0, 0.28 + h * 0.5, 0), Vector3(w, h, d), wall_mat)
	_add_box(n, Vector3(0, 0.28 + h + 0.11, 0), Vector3(w + 0.22, 0.22, d + 0.22), trim_mat)
	_add_box(n, Vector3(0, 0.28 + h + 0.34, 0), Vector3(w * 0.88, 0.28, d * 0.88), roof_mat)

	var fz := d * 0.5 + 0.03
	_add_box(n, Vector3(0, 0.72, fz), Vector3(w * 0.30, 0.88, 0.08), door_mat, Vector3.ZERO, false)
	_add_box(n, Vector3(0, 1.24, fz + 0.18), Vector3(w * 0.74, 0.16, 0.42), awning_mat, Vector3(0.24, 0.0, 0.0))

	for fl in range(1, floors + 1):
		var wy: float = 0.28 + (float(fl) + 0.28) * (h / float(floors + 1))
		for side_val in [-0.28, 0.28]:
			var wx: float = w * float(side_val)
			_add_box(n, Vector3(wx, wy, fz), Vector3(w * 0.22, 0.52, 0.08), trim_mat, Vector3.ZERO, false)
			_add_box(n, Vector3(wx, wy + 0.01, fz + 0.025), Vector3(w * 0.17, 0.42, 0.06), glass_mat, Vector3.ZERO, false)
			_add_box(n, Vector3(wx, wy - 0.28, fz + 0.05), Vector3(w * 0.26, 0.08, 0.12), trim_mat, Vector3.ZERO, false)
	return n


static func build_gabled_cottage(
	parent: Node3D, pos: Vector3, rot_y: float, w: float, h: float, d: float,
	wall_col: Color, roof_col: Color
) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	n.rotation.y = rot_y
	parent.add_child(n)

	var wall_m := get_matte_mat(wall_col)
	var roof_m := get_matte_mat(roof_col)
	var trim_m := get_matte_mat(Color("FFFDF7"), "WindowSill")
	var glass_m := get_matte_mat(Color("7CC4F5"), "BuildingGlass")
	var door_m := get_matte_mat(Color("9A4439"), "CottageDoor")

	_add_box(n, Vector3(0, h * 0.5, 0), Vector3(w, h, d), wall_m)
	# Pitched 4-sided hipped/pyramidal cap + wide overhang eaves
	_add_box(n, Vector3(0, h + 0.08, 0), Vector3(w + 0.32, 0.16, d + 0.32), trim_m)
	_add_cyl(n, Vector3(0, h + 0.54, 0), 0.08, 0.78, 0.82, 4, roof_m, true, Vector3(w * 0.94, 1.0, d * 0.94)).rotation.y = PI * 0.25
	_add_box(n, Vector3(w * 0.22, h + 0.62, -d * 0.14), Vector3(0.32, 0.60, 0.32), trim_m, Vector3.ZERO, false)

	var fz := d * 0.5 + 0.03
	_add_box(n, Vector3(-w * 0.18, 0.55, fz), Vector3(w * 0.26, 0.85, 0.08), door_m, Vector3.ZERO, false)
	_add_box(n, Vector3(w * 0.22, h * 0.58, fz), Vector3(w * 0.24, 0.48, 0.08), trim_m, Vector3.ZERO, false)
	_add_box(n, Vector3(w * 0.22, h * 0.58, fz + 0.025), Vector3(w * 0.18, 0.38, 0.06), glass_m, Vector3.ZERO, false)
	return n


static func build_harbor_pier(parent: Node3D, pos: Vector3, rot_y: float, length: float = 5.4, width: float = 2.0) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	n.rotation.y = rot_y
	parent.add_child(n)

	var deck_m := get_matte_mat(Color("DEC8A4"), "PierDeck")
	var post_m := get_matte_mat(Color("9A4439"), "PierPost")
	_add_box(n, Vector3(0, 0.0, 0), Vector3(width, 0.18, length), deck_m)
	for zi in range(-1, 2):
		var pz: float = float(zi) * (length * 0.36)
		for sx in [-1.0, 1.0]:
			_add_cyl(n, Vector3(float(sx) * (width * 0.44), -0.42, pz), 0.11, 0.12, 1.32, 8, post_m, false)
	return n


static func build_lighthouse(parent: Node3D, pos: Vector3, scale_f: float = 0.82) -> Node3D:
	var n := Node3D.new()
	n.name = "CoastalLighthouse3D"
	n.position = pos
	n.scale = Vector3.ONE * scale_f
	parent.add_child(n)

	var stone_mat := get_matte_mat(Color("A7B4C4"), "RockMat")
	var white_mat := get_matte_mat(Color("FFFDF5"), "LighthouseWhite")
	var red_mat := get_matte_mat(Color("FB4346"), "LighthouseRed")
	var navy_mat := get_matte_mat(Color("274469"), "LighthouseNavy")
	var glow_mat := get_matte_mat(Color("FCC925"), "LighthouseLamp", 0.35)

	_add_cyl(n, Vector3(0, 0.5, 0), 1.50, 1.95, 1.0, 12, stone_mat)
	_add_cyl(n, Vector3(0, 1.75, 0), 0.88, 1.08, 1.5, 14, white_mat)
	_add_cyl(n, Vector3(0, 3.10, 0), 0.74, 0.88, 1.2, 14, red_mat)
	_add_cyl(n, Vector3(0, 4.30, 0), 0.60, 0.74, 1.2, 14, white_mat)
	_add_cyl(n, Vector3(0, 5.05, 0), 0.88, 0.82, 0.28, 14, navy_mat)
	_add_cyl(n, Vector3(0, 5.50, 0), 0.46, 0.46, 0.64, 12, glow_mat, false)
	_add_cyl(n, Vector3(0, 6.08, 0), 0.06, 0.64, 0.54, 12, red_mat)
	return n


static func build_palm_tree(parent: Node3D, pos: Vector3, scale_f: float = 0.85, rot_y: float = 0.0) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	n.rotation.y = rot_y
	n.scale = Vector3.ONE * scale_f
	parent.add_child(n)

	var trunk_mat := get_matte_mat(Color("9A4439"), "PalmTrunk")
	var frond_dark := get_matte_mat(Color("487B3D"), "PalmDark")
	var frond_lit := get_matte_mat(Color("5C914C"), "PalmLit")

	var crown := Node3D.new()
	crown.name = "PalmCrown"
	for si in range(5):
		var t := float(si) / 5.0
		var seg := _add_cyl(n, Vector3(sin(t * 0.9) * 0.24, 0.40 + float(si) * 0.64, 0.0), 0.14 - t * 0.05, 0.18 - t * 0.05, 0.72, 8, trunk_mat)
		seg.rotation.z = -0.10 * (1.0 - t * 0.3)

	crown.position = Vector3(0.22, 3.45, 0.0)
	n.add_child(crown)
	for fi in range(6):
		var ang := float(fi) * (TAU / 6.0)
		var f_pivot := Node3D.new()
		f_pivot.rotation.y = ang
		crown.add_child(f_pivot)
		var fmat := frond_dark if fi % 2 == 0 else frond_lit
		var blade1 := _add_box(f_pivot, Vector3(0.65, 0.10, 0.0), Vector3(1.30, 0.09, 0.38), fmat, Vector3(0.0, 0.0, 0.16))
		var blade2 := _add_box(f_pivot, Vector3(1.42, -0.18, 0.0), Vector3(0.95, 0.07, 0.28), fmat, Vector3(0.0, 0.0, -0.45))
		blade1.name = "FrondA_%d" % fi
		blade2.name = "FrondB_%d" % fi
	return n


static func build_shrub(parent: Node3D, pos: Vector3, col: Color = Color("5C914C"), scale_f: float = 0.85) -> void:
	var n := Node3D.new()
	n.position = pos
	n.scale = Vector3.ONE * scale_f
	parent.add_child(n)
	var m := get_matte_mat(col)
	for offset in [Vector3(0, 0.35, 0), Vector3(-0.34, 0.24, 0.16), Vector3(0.32, 0.24, -0.12)]:
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.42 if offset.x == 0 else 0.30
		sm.height = sm.radius * 1.65
		sm.radial_segments = 10
		sm.rings = 6
		mi.mesh = sm
		mi.material_override = m
		mi.position = offset
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(mi)


static func build_sailboat(parent: Node3D, pos: Vector3, rot_y: float, sail_col: Color, scale_f: float = 0.90) -> Node3D:
	var boat := Node3D.new()
	boat.position = pos
	boat.rotation.y = rot_y
	boat.scale = Vector3.ONE * scale_f
	parent.add_child(boat)

	var hull_mat := get_matte_mat(Color("274469"), "SailHull")
	var deck_mat := get_matte_mat(Color("FFFDF5"), "SailDeck")
	var mast_mat := get_matte_mat(Color("985C37"), "SailMast")
	var sail_mat := get_matte_mat(sail_col)

	_add_box(boat, Vector3(0, 0.16, 0), Vector3(0.90, 0.36, 2.25), hull_mat, Vector3.ZERO, false)
	_add_box(boat, Vector3(0, 0.36, 0), Vector3(0.76, 0.10, 1.95), deck_mat, Vector3.ZERO, false)
	_add_cyl(boat, Vector3(0, 1.55, 0.05), 0.05, 0.06, 2.4, 8, mast_mat, false)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var s_a := Vector3(0.0, 2.65, 0.05)
	var s_b := Vector3(0.0, 0.65, 0.05)
	var s_c := Vector3(0.18, 0.72, -1.05)
	_append_quad(st, s_a, s_b, s_c, s_a, Vector3.RIGHT)
	_append_quad(st, s_a, s_c, s_b, s_a, Vector3.LEFT)
	var sail_mi := MeshInstance3D.new()
	sail_mi.mesh = st.commit()
	sail_mi.material_override = sail_mat
	sail_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	boat.add_child(sail_mi)
	return boat


static func build_bus_shelter(parent: Node3D, pos: Vector3, rot_y: float = 0.0, scale_f: float = 0.78) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	n.rotation.y = rot_y
	n.scale = Vector3.ONE * scale_f
	parent.add_child(n)

	var frame_mat := get_matte_mat(Color("274469"), "ShelterSteel")
	var roof_mat := get_matte_mat(Color("49AAFB"), "ShelterRoof")
	var trim_mat := get_matte_mat(Color("FCC925"), "ShelterGold")
	var wood_mat := get_matte_mat(Color("FB7D1C"), "ShelterBench")

	_add_box(n, Vector3(-1.1, 0.85, -0.35), Vector3(0.14, 1.70, 0.14), frame_mat)
	_add_box(n, Vector3(1.1, 0.85, -0.35), Vector3(0.14, 1.70, 0.14), frame_mat)
	_add_box(n, Vector3(0, 0.70, -0.42), Vector3(2.15, 1.25, 0.08), get_matte_mat(Color("BAE6FD"), "ShelterBack"))
	_add_box(n, Vector3(0, 1.78, 0.12), Vector3(2.70, 0.18, 1.28), roof_mat, Vector3(-0.08, 0.0, 0.0))
	_add_box(n, Vector3(0, 1.88, 0.12), Vector3(2.40, 0.08, 1.05), trim_mat, Vector3(-0.08, 0.0, 0.0))
	_add_box(n, Vector3(0, 0.42, -0.10), Vector3(1.75, 0.12, 0.44), wood_mat)
	_add_cyl(n, Vector3(1.65, 1.05, 0.25), 0.06, 0.06, 2.1, 8, frame_mat)
	_add_box(n, Vector3(1.65, 2.02, 0.25), Vector3(0.48, 0.56, 0.10), roof_mat)
	_add_box(n, Vector3(1.65, 2.12, 0.31), Vector3(0.32, 0.22, 0.04), trim_mat, Vector3.ZERO, false)
	return n


static func build_cloud_3d(parent: Node3D, pos: Vector3, s: float = 1.0) -> Node3D:
	var c := Node3D.new()
	c.position = pos
	c.scale = Vector3.ONE * s
	parent.add_child(c)
	var m := get_matte_mat(Color("FFFDF9"), "Cloud3D", 0.08)
	for spec in [[Vector3(0, 0.3, 0), 1.35], [Vector3(-1.1, 0, 0.1), 1.0], [Vector3(1.1, 0, -0.1), 1.05]]:
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = float(spec[1])
		sm.height = sm.radius * 1.45
		sm.radial_segments = 10
		sm.rings = 6
		mi.mesh = sm
		mi.material_override = m
		mi.position = spec[0]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		c.add_child(mi)
	return c
