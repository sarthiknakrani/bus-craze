extends Node3D
class_name PassengerVisual3D

## Reusable 3D Passenger Visual Component backed by the imported V1 Sharp GLB pack.
## Preserves the actual GLB hierarchy (PassengerRoot -> Head, Torso, Arm_L, Arm_R, Leg_L, Leg_R)
## and imported "Walk" animation while providing cached shared ArrayMeshes, materials,
## rest-to-walk pose sampling for batched MultiMesh crowd rendering, and smooth movement yaw.

const MODEL_PATHS := {
	"red": "res://assets/models/passengers/passenger_red.glb",
	"blue": "res://assets/models/passengers/passenger_blue.glb",
	"yellow": "res://assets/models/passengers/passenger_yellow.glb",
	"green": "res://assets/models/passengers/passenger_green.glb",
	"pink": "res://assets/models/passengers/passenger_pink.glb",
	"purple": "res://assets/models/passengers/passenger_purple.glb",
	"orange": "res://assets/models/passengers/passenger_orange.glb",
	"cyan": "res://assets/models/passengers/passenger_cyan.glb",
}

const PART_NAMES: Array[String] = ["Head", "Torso", "Arm_L", "Arm_R", "Leg_L", "Leg_R"]
const GLB_HEIGHT: float = 1.025
const GLB_WIDTH: float = 0.611
const GLB_DEPTH: float = 0.4674
const DEFAULT_3D_SCALE: float = 1.60
# REA passenger VAT: Move and MoveToBus loops both last 0.60 s.
# Keep sampling the imported GLB over its own full animation length.
const WALK_CLIP_DURATION: float = 0.60
const LEGACY_WALK_CLIP_DURATION: float = 0.72 # historical baseline only
const IDLE_CLIP_DURATION: float = 2.0
# Local calibration, NOT a recovered Unity world speed.
const NOMINAL_WALK_SPEED_3D: float = 1.9
const WALK_BLEND_IN: float = 0.0625
const WALK_BLEND_OUT: float = 0.10
const WEIGHT_LUT_STEPS: int = 16

# Movement drives phase, so waiting frames cannot slide the feet.
static func stride_phase_delta(distance: float) -> float:
	return maxf(0.0, distance) / (NOMINAL_WALK_SPEED_3D * WALK_CLIP_DURATION)

static func idle_rigid_pose(base: Transform3D, clock: float, seed: float) -> Transform3D:
	var angle := deg_to_rad(0.65) * sin(TAU * (clock / IDLE_CLIP_DURATION + seed))
	return Transform3D(base.basis * Basis(Vector3.FORWARD, angle), base.origin)
const POSE_LUT_SAMPLES: int = 128

# Fallback rest transforms (overridden dynamically from imported GLB node transforms)
const DEFAULT_REST_OFFSETS := {
	"Head": Vector3(0.0, 0.7626, 0.0),
	"Torso": Vector3(0.0, 0.367, 0.0),
	"Arm_L": Vector3(-0.205, 0.51, 0.006),
	"Arm_R": Vector3(0.205, 0.51, 0.006),
	"Leg_L": Vector3(-0.104, 0.28845, 0.002),
	"Leg_R": Vector3(0.104, 0.28845, 0.002),
}

# Centralized fallback color table (aligned identically with CarJamVehicleData.PALETTE)
const COLOR_HEX_OVERRIDES := {
	"red": "FF4655",
	"blue": "3499FA",
	"yellow": "FFD428",
	"green": "22BD52",
	"orange": "FF801C",
	"purple": "A642F8",
	"pink": "FF58BD",
	"brown": "A65040",
	"cyan": "20DCFA",
}

# Shared static caches across all passengers
static var _cached_packed: Dictionary = {} # color_id -> PackedScene
static var _cached_base_part_meshes: Array = [] # Array[ArrayMesh] shared across all colors!
static var _cached_idle_merged_mesh: ArrayMesh = null # Single rest-pose mesh for stationary passengers
static var _cached_part_meshes: Dictionary = {} # color_id -> Array[Mesh] (aligned to PART_NAMES)
static var _cached_color_mats: Dictionary = {} # color_id -> StandardMaterial3D
static var _part_rest_origins: Array[Vector3] = [] # Measured directly from imported GLB PassengerRoot children
static var _part_rest_xforms: Array[Transform3D] = []
static var _walk_lut: Array = [] # Array[Array] of [Basis(Arm_L), Basis(Arm_R), Basis(Leg_L), Basis(Leg_R), head_y, torso_y]
static var _walk_xform_lut: Array = [] # Precomputed Array[Array[Transform3D]] of 6 local part transforms per LUT sample
static var _walk_xform_tiers: Array = [] # Precomputed 4 weight tiers (25%, 50%, 75%, 100%) to avoid runtime Basis.slerp()
static var _walk_anim_ref: Animation = null
static var _contact_shadow_mesh: QuadMesh = null
static var _contact_shadow_mat: StandardMaterial3D = null
static var _shadow_proxy_mesh: BoxMesh = null
static var _shadow_proxy_mat: StandardMaterial3D = null

@onready var visual_root: Node3D = $VisualRoot
@onready var contact_shadow: MeshInstance3D = $ContactShadow

var color_id: String = "blue"
var base_scale: float = DEFAULT_3D_SCALE
var _model_instance: Node3D = null
var _anim_player: AnimationPlayer = null
var _part_nodes: Array[MeshInstance3D] = []
var _is_moving: bool = false
var _walk_weight: float = 0.0
var _walk_phase: float = 0.0
var _yaw: float = PI
var _has_yaw: bool = false


func _ready() -> void:
	_ensure_children()
	if _model_instance == null:
		setup(color_id, 0)


func _ensure_children() -> void:
	if visual_root == null:
		visual_root = get_node_or_null("VisualRoot") as Node3D
	if visual_root == null:
		visual_root = Node3D.new()
		visual_root.name = "VisualRoot"
		add_child(visual_root)

	if contact_shadow == null:
		contact_shadow = get_node_or_null("ContactShadow") as MeshInstance3D
	if contact_shadow == null:
		contact_shadow = MeshInstance3D.new()
		contact_shadow.name = "ContactShadow"
		add_child(contact_shadow)


func setup(p_color_id: String, p_seed: int = 0) -> void:
	_ensure_children()
	color_id = p_color_id.to_lower()
	_walk_phase = fposmod(float(p_seed * 17) / 100.0, 1.0)
	_build_glb_instance()
	_setup_contact_shadow()
	visual_root.scale = Vector3(base_scale, base_scale, base_scale)


func _build_glb_instance() -> void:
	if _model_instance != null and is_instance_valid(_model_instance):
		_model_instance.queue_free()
		_model_instance = null
	_part_nodes.clear()

	var resolved_key := color_id if MODEL_PATHS.has(color_id) else "blue"
	var packed := _get_packed_model(resolved_key)
	if packed == null:
		push_warning("[PassengerVisual3D] Could not load GLB for color: %s" % color_id)
		return

	_model_instance = packed.instantiate() as Node3D
	if _model_instance == null:
		return
	_model_instance.name = "PassengerGLB"
	visual_root.add_child(_model_instance)

	_anim_player = _model_instance.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _anim_player != null and _anim_player.has_animation("Walk"):
		var anim := _anim_player.get_animation("Walk")
		if anim != null:
			anim.loop_mode = Animation.LOOP_LINEAR
		_anim_player.stop()

	var custom_mat: Material = _get_or_build_color_material(color_id)

	var p_root := _model_instance.find_child("PassengerRoot", true, false) as Node3D
	if p_root != null:
		for pname in PART_NAMES:
			var mi := p_root.get_node_or_null(pname) as MeshInstance3D
			if mi != null:
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				if custom_mat != null:
					mi.material_override = custom_mat
				_part_nodes.append(mi)


func _setup_contact_shadow() -> void:
	if contact_shadow == null:
		return
	contact_shadow.mesh = get_contact_shadow_mesh()
	contact_shadow.material_override = get_contact_shadow_material()
	contact_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	contact_shadow.position = Vector3(0.0, 0.008, 0.0)
	contact_shadow.scale = Vector3(base_scale, 1.0, base_scale)


func set_movement_direction_3d(dir_3d: Vector3, snap: bool = false, delta: float = 0.016) -> void:
	var planar := Vector3(dir_3d.x, 0.0, dir_3d.z)
	if planar.length_squared() < 0.00001:
		return
	# Imported GLB faces -Z in local space
	var target_yaw := atan2(-planar.x, -planar.z)
	if snap or not _has_yaw:
		_yaw = target_yaw
		_has_yaw = true
	else:
		_yaw = lerp_angle(_yaw, target_yaw, minf(1.0, delta * 16.0))
	visual_root.rotation.y = _yaw


func set_motion_state(moving: bool, speed_factor: float = 1.0, delta: float = 0.016) -> void:
	_is_moving = moving
	if moving:
		_walk_weight = minf(1.0, _walk_weight + delta / WALK_BLEND_IN)
		_walk_phase = fposmod(_walk_phase + (delta / WALK_CLIP_DURATION) * clampf(speed_factor, 0.45, 2.2), 1.0)
	else:
		_walk_weight = maxf(0.0, _walk_weight - delta / WALK_BLEND_OUT)
	if _anim_player != null:
		_anim_player.stop()
	apply_sampled_walk_pose(_walk_phase, _walk_weight)


func apply_sampled_walk_pose(phase_01: float, walk_weight: float) -> void:
	if _part_nodes.size() < PART_NAMES.size():
		return
	_ensure_walk_lut()
	var rest := _get_rest_origins()
	# PART_NAMES order: 0 Head, 1 Torso, 2 Arm_L, 3 Arm_R, 4 Leg_L, 5 Leg_R
	if walk_weight <= 0.01:
		for pi in range(6):
			_part_nodes[pi].transform = Transform3D(Basis.IDENTITY, rest[pi])
		return

	var f_idx: float = fposmod(phase_01, 1.0) * float(POSE_LUT_SAMPLES)
	var idx0: int = int(f_idx) % POSE_LUT_SAMPLES
	var idx1: int = (idx0 + 1) % POSE_LUT_SAMPLES
	var frac: float = f_idx - float(int(f_idx))
	var s0: Array = _walk_lut[idx0]
	var s1: Array = _walk_lut[idx1]

	var hy_walk: float = lerpf(float(s0[4]), float(s1[4]), frac)
	var ty_walk: float = lerpf(float(s0[5]), float(s1[5]), frac)
	var hy: float = lerpf(rest[0].y, hy_walk, walk_weight)
	var ty: float = lerpf(rest[1].y, ty_walk, walk_weight)
	_part_nodes[0].transform = Transform3D(Basis.IDENTITY, Vector3(rest[0].x, hy, rest[0].z))
	_part_nodes[1].transform = Transform3D(Basis.IDENTITY, Vector3(rest[1].x, ty, rest[1].z))
	for li in range(4):
		var b_walk: Basis = (s0[li] as Basis).slerp(s1[li] as Basis, frac)
		var b_blend: Basis = Basis.IDENTITY.slerp(b_walk, walk_weight) if walk_weight < 0.99 else b_walk
		_part_nodes[li + 2].transform = Transform3D(b_blend, rest[li + 2])


# ------------------------------------------------------------------------------
# SHARED RESOURCE EXTRACTION FOR HIGH-FPS MULTIMESH CROWD BATCHING
# ------------------------------------------------------------------------------

static func _get_packed_model(resolved_color_key: String) -> PackedScene:
	if _cached_packed.has(resolved_color_key):
		return _cached_packed[resolved_color_key]
	var path: String = MODEL_PATHS.get(resolved_color_key, MODEL_PATHS["blue"])
	if not ResourceLoader.exists(path):
		return null
	var ps := ResourceLoader.load(path) as PackedScene
	if ps != null:
		_cached_packed[resolved_color_key] = ps
	return ps


static var _passenger_shader: Shader = null


static func _get_or_build_color_material(p_color_id: String) -> Material:
	var cid := p_color_id.to_lower()
	if _cached_color_mats.has(cid):
		return _cached_color_mats[cid]

	if _passenger_shader == null:
		_passenger_shader = Shader.new()
		_passenger_shader.code = """shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx, fog_disabled;
uniform vec4 albedo_color : source_color = vec4(1.0);
varying float v_ly;
varying vec3 v_ln;
void vertex() {
	v_ly = VERTEX.y;
	v_ln = normalize(NORMAL);
}
void fragment() {
	vec3 base = albedo_color.rgb;
	float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float inner_rim = smoothstep(0.14, 0.86, 1.0 - ndv);
	float under_ao = mix(0.72, 1.04, smoothstep(-0.55, 0.85, v_ln.y));
	float crevice_ao = mix(0.84, 1.02, smoothstep(-0.18, 0.16, v_ly));
	vec3 rich_core = base * base * 0.44 + base * 0.34;
	ALBEDO = clamp(mix(base, rich_core, inner_rim * 0.44) * under_ao * crevice_ao, vec3(0.0), vec3(1.5));
	ROUGHNESS = mix(0.36, 0.56, inner_rim);
	SPECULAR = 0.28;
}
"""

	var resolved_col: Color = CarJamVehicleData.color_to_rgb(cid)
	if resolved_col == Color.WHITE:
		resolved_col = Color(String(COLOR_HEX_OVERRIDES.get(cid, "3499FA")))
	var base_mat := ShaderMaterial.new()
	base_mat.shader = _passenger_shader
	base_mat.resource_name = "PassengerColor_%s" % cid
	base_mat.set_shader_parameter("albedo_color", CarJamVehicleData.to_3d_albedo(resolved_col, 1.0))
	_cached_color_mats[cid] = base_mat
	return base_mat


static func prewarm_meshes() -> void:
	_ensure_base_parts_and_walk()
	_ensure_walk_lut()
	for cid in ["red", "blue", "yellow", "green", "orange", "purple", "pink", "brown", "cyan"]:
		_get_or_build_color_material(cid)


static func get_color_material(p_color_id: String) -> Material:
	return _get_or_build_color_material(p_color_id)


static func get_base_part_meshes() -> Array:
	_ensure_base_parts_and_walk()
	return _cached_base_part_meshes


static func get_idle_merged_mesh() -> ArrayMesh:
	_ensure_base_parts_and_walk()
	return _cached_idle_merged_mesh


static func _build_tapered_capsule_mesh(
	aabb: AABB,
	rings: int,
	segs: int,
	top_radius_mult: float = 1.0,
	bot_radius_mult: float = 1.0,
	st_out: SurfaceTool = null,
	offset: Vector3 = Vector3.ZERO
) -> ArrayMesh:
	var c := aabb.position + aabb.size * 0.5 + offset
	var rx: float = maxf(0.01, aabb.size.x * 0.5)
	var ry: float = maxf(0.01, aabb.size.y * 0.5)
	var rz: float = maxf(0.01, aabb.size.z * 0.5)
	var st := st_out if st_out != null else SurfaceTool.new()
	if st_out == null:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var ring_verts: Array = []
	for ir in range(rings + 1):
		var phi: float = (float(ir) / float(rings)) * PI
		var sin_p: float = sin(phi)
		var cos_p: float = cos(phi) # +1 at top, -1 at bottom
		var taper: float = lerpf(bot_radius_mult, top_radius_mult, 0.5 + 0.5 * cos_p)
		var row: Array[Vector3] = []
		var nrow: Array[Vector3] = []
		for iseg in range(segs):
			var theta: float = (float(iseg) / float(segs)) * TAU
			var nx: float = sin_p * cos(theta) * taper
			var ny: float = cos_p
			var nz: float = sin_p * sin(theta) * taper
			var p := Vector3(c.x + nx * rx, c.y + ny * ry, c.z + nz * rz)
			var n := Vector3(nx / rx, ny / ry, nz / rz).normalized()
			row.append(p)
			nrow.append(n)
		ring_verts.append([row, nrow])

	for ir in range(rings):
		var r0: Array = ring_verts[ir]
		var r1: Array = ring_verts[ir + 1]
		var v0: Array[Vector3] = r0[0]; var n0: Array[Vector3] = r0[1]
		var v1: Array[Vector3] = r1[0]; var n1: Array[Vector3] = r1[1]
		for iseg in range(segs):
			var next_s: int = (iseg + 1) % segs
			st.set_normal(n0[iseg]); st.add_vertex(v0[iseg])
			st.set_normal(n1[iseg]); st.add_vertex(v1[iseg])
			st.set_normal(n1[next_s]); st.add_vertex(v1[next_s])
			st.set_normal(n0[iseg]); st.add_vertex(v0[iseg])
			st.set_normal(n1[next_s]); st.add_vertex(v1[next_s])
			st.set_normal(n0[next_s]); st.add_vertex(v0[next_s])

	if st_out != null:
		return null
	st.index()
	return st.commit()


static func _ensure_base_parts_and_walk() -> void:
	if _cached_base_part_meshes.size() == PART_NAMES.size() and _cached_idle_merged_mesh != null:
		return

	var ps := _get_packed_model("blue")
	if ps == null:
		return

	var aabbs: Array[AABB] = []
	var inst := ps.instantiate() as Node3D
	if inst != null:
		var p_root := inst.find_child("PassengerRoot", true, false)
		if p_root != null:
			var captured: Array[Vector3] = []
			for pname in PART_NAMES:
				var mi := p_root.get_node_or_null(pname) as MeshInstance3D
				if mi != null and mi.mesh != null:
					captured.append(mi.position)
					aabbs.append(mi.mesh.get_aabb())
			if captured.size() == PART_NAMES.size():
				_part_rest_origins = captured
		if _walk_anim_ref == null:
			var ap := inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
			if ap != null and ap.has_animation("Walk"):
				var anim := ap.get_animation("Walk")
				if anim != null:
					_walk_anim_ref = anim.duplicate() as Animation
					_walk_anim_ref.loop_mode = Animation.LOOP_LINEAR
		inst.free()

	if aabbs.size() != PART_NAMES.size():
		return

	var part_specs := [
		[6, 10, 1.0, 1.0],   # Head (smooth compact sphere, ~100 tris vs 1200)
		[4, 10, 0.88, 1.04], # Torso (plump pear capsule, ~70 tris vs 432)
		[3, 6, 0.92, 0.96],  # Arm_L (~24 tris vs 192)
		[3, 6, 0.92, 0.96],  # Arm_R (~24 tris vs 192)
		[3, 6, 0.96, 1.00],  # Leg_L (~24 tris vs 300)
		[3, 6, 0.96, 1.00],  # Leg_R (~24 tris vs 300)
	]

	_cached_base_part_meshes.clear()
	var st_merged := SurfaceTool.new()
	st_merged.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rest := _get_rest_origins()
	for pi in range(PART_NAMES.size()):
		var spec: Array = part_specs[pi]
		var m := _build_tapered_capsule_mesh(aabbs[pi], int(spec[0]), int(spec[1]), float(spec[2]), float(spec[3]))
		_cached_base_part_meshes.append(m)
		_build_tapered_capsule_mesh(aabbs[pi], int(spec[0]), int(spec[1]), float(spec[2]), float(spec[3]), st_merged, rest[pi])

	st_merged.index()
	_cached_idle_merged_mesh = st_merged.commit()


static func get_color_part_meshes(p_color_id: String) -> Array:
	var cid := p_color_id.to_lower()
	if _cached_part_meshes.has(cid):
		return _cached_part_meshes[cid]

	_ensure_base_parts_and_walk()
	if _cached_base_part_meshes.size() != PART_NAMES.size():
		return []

	var calibrated_mat: Material = _get_or_build_color_material(cid)
	var result: Array = []
	for base_m in _cached_base_part_meshes:
		# Shallow mesh copy sharing vertex arrays via surface arrays? Wait: mmi.material_override works with zero duplicate!
		# Keep surface material populated too in case callers don't set material_override.
		var dup_mesh: ArrayMesh = (base_m as ArrayMesh).duplicate() as ArrayMesh
		if calibrated_mat != null and dup_mesh != null and dup_mesh.get_surface_count() > 0:
			dup_mesh.surface_set_material(0, calibrated_mat)
		result.append(dup_mesh)

	if result.size() == PART_NAMES.size():
		_cached_part_meshes[cid] = result
	return result


static func _get_rest_origins() -> Array[Vector3]:
	if _part_rest_origins.size() == PART_NAMES.size():
		return _part_rest_origins
	return [
		DEFAULT_REST_OFFSETS["Head"],
		DEFAULT_REST_OFFSETS["Torso"],
		DEFAULT_REST_OFFSETS["Arm_L"],
		DEFAULT_REST_OFFSETS["Arm_R"],
		DEFAULT_REST_OFFSETS["Leg_L"],
		DEFAULT_REST_OFFSETS["Leg_R"],
	]


static func _ensure_walk_lut() -> void:
	if not _walk_lut.is_empty():
		return
	if _walk_anim_ref == null:
		# Force extraction from blue GLB
		get_color_part_meshes("blue")

	var rest := _get_rest_origins()
	_part_rest_xforms.clear()
	for pi in range(6):
		_part_rest_xforms.append(Transform3D(Basis.IDENTITY, rest[pi]))

	var anim: Animation = _walk_anim_ref
	var t_arm_l := -1
	var t_arm_r := -1
	var t_leg_l := -1
	var t_leg_r := -1
	var t_head := -1
	var t_torso := -1
	if anim != null:
		for ti in anim.get_track_count():
			var p := String(anim.track_get_path(ti))
			if p.ends_with("Arm_L"): t_arm_l = ti
			elif p.ends_with("Arm_R"): t_arm_r = ti
			elif p.ends_with("Leg_L"): t_leg_l = ti
			elif p.ends_with("Leg_R"): t_leg_r = ti
			elif p.ends_with("Head"): t_head = ti
			elif p.ends_with("Torso"): t_torso = ti

	var dur: float = anim.length if (anim != null and anim.length > 0.01) else WALK_CLIP_DURATION
	_walk_xform_lut.clear()
	_walk_xform_tiers.clear()
	for i in POSE_LUT_SAMPLES:
		var t: float = (float(i) / float(POSE_LUT_SAMPLES)) * dur
		if anim == null:
			_walk_lut.append([Basis.IDENTITY, Basis.IDENTITY, Basis.IDENTITY, Basis.IDENTITY, rest[0].y, rest[1].y])
			_walk_xform_lut.append(_part_rest_xforms.duplicate())
			continue
		var b_al := Basis(anim.rotation_track_interpolate(t_arm_l, t)) if t_arm_l >= 0 else Basis.IDENTITY
		var b_ar := Basis(anim.rotation_track_interpolate(t_arm_r, t)) if t_arm_r >= 0 else Basis.IDENTITY
		var b_ll := Basis(anim.rotation_track_interpolate(t_leg_l, t)) if t_leg_l >= 0 else Basis.IDENTITY
		var b_lr := Basis(anim.rotation_track_interpolate(t_leg_r, t)) if t_leg_r >= 0 else Basis.IDENTITY
		var head_pos: Vector3 = anim.position_track_interpolate(t_head, t) if t_head >= 0 else rest[0]
		var torso_pos: Vector3 = anim.position_track_interpolate(t_torso, t) if t_torso >= 0 else rest[1]
		_walk_lut.append([b_al, b_ar, b_ll, b_lr, head_pos.y, torso_pos.y])
		_walk_xform_lut.append([
			Transform3D(Basis.IDENTITY, Vector3(rest[0].x, head_pos.y, rest[0].z)),
			Transform3D(Basis.IDENTITY, Vector3(rest[1].x, torso_pos.y, rest[1].z)),
			Transform3D(b_al, rest[2]),
			Transform3D(b_ar, rest[3]),
			Transform3D(b_ll, rest[4]),
			Transform3D(b_lr, rest[5]),
		])

	for wi in range(1, WEIGHT_LUT_STEPS):
		var w := float(wi) / float(WEIGHT_LUT_STEPS)
		var tier_list: Array = []
		for si in POSE_LUT_SAMPLES:
			var s_full: Array = _walk_lut[si]
			var hy_w: float = lerpf(rest[0].y, float(s_full[4]), w)
			var ty_w: float = lerpf(rest[1].y, float(s_full[5]), w)
			tier_list.append([
				Transform3D(Basis.IDENTITY, Vector3(rest[0].x, hy_w, rest[0].z)),
				Transform3D(Basis.IDENTITY, Vector3(rest[1].x, ty_w, rest[1].z)),
				Transform3D(Basis.IDENTITY.slerp(s_full[0] as Basis, w), rest[2]),
				Transform3D(Basis.IDENTITY.slerp(s_full[1] as Basis, w), rest[3]),
				Transform3D(Basis.IDENTITY.slerp(s_full[2] as Basis, w), rest[4]),
				Transform3D(Basis.IDENTITY.slerp(s_full[3] as Basis, w), rest[5]),
			])
		_walk_xform_tiers.append(tier_list)
	_walk_xform_tiers.append(_walk_xform_lut)


static func write_part_transforms_for_pose(
		base_xf: Transform3D,
		phase_01: float,
		walk_weight: float,
		out_transforms: Array[Transform3D]
) -> void:
	if _walk_xform_tiers.is_empty():
		_ensure_walk_lut()
	if out_transforms.size() < 6:
		out_transforms.resize(6)
	if walk_weight <= 0.001:
		for pi in range(6):
			out_transforms[pi] = base_xf * _part_rest_xforms[pi]
		return

	var f_idx: float = fposmod(phase_01, 1.0) * float(POSE_LUT_SAMPLES)
	var idx0: int = roundi(f_idx) % POSE_LUT_SAMPLES
	var tier_idx: int = clampi(roundi(walk_weight * WEIGHT_LUT_STEPS) - 1, 0, WEIGHT_LUT_STEPS - 1)
	var tier_arr: Array = _walk_xform_tiers[tier_idx]
	var xfs: Array = tier_arr[idx0]
	out_transforms[0] = base_xf * (xfs[0] as Transform3D)
	out_transforms[1] = base_xf * (xfs[1] as Transform3D)
	out_transforms[2] = base_xf * (xfs[2] as Transform3D)
	out_transforms[3] = base_xf * (xfs[3] as Transform3D)
	out_transforms[4] = base_xf * (xfs[4] as Transform3D)
	out_transforms[5] = base_xf * (xfs[5] as Transform3D)


static func get_contact_shadow_mesh() -> QuadMesh:
	if _contact_shadow_mesh == null:
		_contact_shadow_mesh = QuadMesh.new()
		_contact_shadow_mesh.size = Vector2(GLB_WIDTH * 0.76, GLB_DEPTH * 0.76)
		_contact_shadow_mesh.orientation = PlaneMesh.FACE_Y
	return _contact_shadow_mesh


static func get_contact_shadow_material() -> StandardMaterial3D:
	if _contact_shadow_mat == null:
		var w := 32
		var h := 32
		var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
		for y in h:
			var ny: float = (float(y) / float(h - 1)) * 2.0 - 1.0
			for x in w:
				var nx: float = (float(x) / float(w - 1)) * 2.0 - 1.0
				var d: float = sqrt(nx * nx + ny * ny)
				var a: float = clampf(1.0 - d, 0.0, 1.0)
				a = a * a * 0.15
				img.set_pixel(x, y, Color(0.22, 0.25, 0.32, a))
		_contact_shadow_mat = StandardMaterial3D.new()
		_contact_shadow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_contact_shadow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_contact_shadow_mat.albedo_texture = ImageTexture.create_from_image(img)
		_contact_shadow_mat.albedo_color = Color.WHITE
		_contact_shadow_mat.cull_mode = BaseMaterial3D.CULL_BACK
		_contact_shadow_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	return _contact_shadow_mat


static func get_shadow_proxy_mesh() -> BoxMesh:
	if _shadow_proxy_mesh == null:
		_shadow_proxy_mesh = BoxMesh.new()
		_shadow_proxy_mesh.size = Vector3(0.32, 0.65, 0.26)
	return _shadow_proxy_mesh


static func get_shadow_proxy_material() -> StandardMaterial3D:
	if _shadow_proxy_mat == null:
		_shadow_proxy_mat = StandardMaterial3D.new()
		_shadow_proxy_mat.albedo_color = Color.WHITE
	return _shadow_proxy_mat


# Offline startup cache: the procedural builders remain the fallback.
static func export_startup_bake() -> Dictionary:
	return {
		"_cached_base_part_meshes": _cached_base_part_meshes,
		"_cached_idle_merged_mesh": _cached_idle_merged_mesh,
		"_cached_color_mats": _cached_color_mats,
		"_part_rest_origins": _part_rest_origins,
		"_part_rest_xforms": _part_rest_xforms,
		"_walk_lut": _walk_lut,
		"_walk_xform_lut": _walk_xform_lut,
		"_walk_xform_tiers": _walk_xform_tiers,
		"_walk_anim_ref": _walk_anim_ref,
		"_passenger_shader": _passenger_shader,
	}

static func install_startup_bake(data: Dictionary) -> bool:
	for key in ["_cached_base_part_meshes", "_cached_idle_merged_mesh", "_cached_color_mats", "_part_rest_origins", "_part_rest_xforms", "_walk_lut", "_walk_xform_lut", "_walk_xform_tiers", "_walk_anim_ref", "_passenger_shader"]:
		if not data.has(key): return false
	_cached_base_part_meshes = data["_cached_base_part_meshes"]
	_cached_idle_merged_mesh = data["_cached_idle_merged_mesh"]
	_cached_color_mats = data["_cached_color_mats"]
	_part_rest_origins.assign(data["_part_rest_origins"])
	_part_rest_xforms.assign(data["_part_rest_xforms"])
	_walk_lut = data["_walk_lut"]
	_walk_xform_lut = data["_walk_xform_lut"]
	_walk_xform_tiers = data["_walk_xform_tiers"]
	_walk_anim_ref = data["_walk_anim_ref"]
	_passenger_shader = data["_passenger_shader"]
	return _cached_base_part_meshes.size() == PART_NAMES.size() and _cached_idle_merged_mesh != null and not _walk_lut.is_empty()
