extends Node3D
class_name BusVisual3D

## Reusable 3D Luxury Coach visual component backed by elite_luxury_coach_opt.glb.
## Keeps gameplay logic decoupled from 3D visuals while binding position, orientation,
## color, capacity variant, roof arrow, wheel spin, front steering, and boarding anchors.

const OPT_MODEL_PATH := "res://assets/models/elite_luxury_coach_opt.glb"
const SRC_MODEL_PATH := "res://assets/models/elite_luxury_coach.glb"
const BUSJAM_MODEL_PATH := "res://assets/models/busjam_pack/buses/bus_blue.glb"
const CAR_MODEL_PATH := "res://assets/models/busjam_pack/cars/vintage_car_blue.glb"
const LEGACY_CAR_MODEL_PATH := "res://assets/models/2022_porsche_911_gt3_rsr_opt.glb"
const VINTAGE_POLISH_VERSION := 2
# Keep the old car envelope as the reference for coach bay sizing.

# Authoritative GLB dimensions (meters in GLB local space)
const GLB_LENGTH: float = 7.361163
const GLB_BODY_WIDTH: float = 2.53
const GLB_FULL_WIDTH: float = 3.29
const GLB_HEIGHT: float = 3.193

## The car is drawn at the SAME board length as the coach, so the model itself decides
## how big a car looks next to a bus. Targeting the coach's footprint (width + length)
## makes a car fill its 2-cell slot exactly like a bus does. The uniform fit below keeps
## the sports-car proportions, so the car stays lower than the coach.
const CAR_TARGET_SIZE := Vector3(3.29, 2.10, 7.361163)
const WHEEL_RADIUS: float = 0.425

# GLB forward is +Z; Godot conventional forward is -Z -> PI rotation around Y
const MODEL_FORWARD_YAW_OFFSET: float = PI
const BUS_WIDTH_SCALE: float = 1.20
const BUS_LENGTH_SCALE: float = 0.90

# Recovered 4/6/10-seat reference dimensions (X width, Y height, Z length).
# Normalized to the existing fitted 10-seat envelope. Horizontal extents
# never exceed the existing collision hull, which stays conservative.
const REA_SIZE_BY_CAPACITY := {
	4: Vector3(0.270, 0.270, 0.472),
	6: Vector3(0.270, 0.315, 0.486),
	10: Vector3(0.270, 0.387, 0.679),
}
var rea_reference_axis_scale: Vector3 = Vector3.ONE

func calibrate_reference_dimensions(capacity: int) -> void:
	var size_class: int = int(capacity / 4.0) if capacity in [16, 24, 40] else capacity
	if not REA_SIZE_BY_CAPACITY.has(size_class):
		rea_reference_axis_scale = Vector3.ONE
		return
	var source: Vector3 = REA_SIZE_BY_CAPACITY[size_class]
	var model := parking_model_size(_is_car_variant)
	var ref_scale := GLB_LENGTH * BUS_LENGTH_SCALE / 0.679
	rea_reference_axis_scale = Vector3(
		minf(1.0, source.x * ref_scale / maxf(0.01, model.x * BUS_WIDTH_SCALE)),
		source.y * ref_scale / maxf(0.01, model.y),
		minf(1.0, source.z * ref_scale / maxf(0.01, model.z * BUS_LENGTH_SCALE))
	)


# Reusable size/variant configuration (preserves wheel/windshield proportions)
const VARIANT_CONFIGS := {
	"car": {
		"model_path": CAR_MODEL_PATH,
		"uniform_scale": 1.0,
		"is_car": true,
		"capacity_default": 4,
	},
	"short": {
		"model_path": OPT_MODEL_PATH,
		"uniform_scale": 1.0,
		"is_car": false,
		"capacity_default": 6,
	},
	"medium": {
		"model_path": OPT_MODEL_PATH,
		"uniform_scale": 1.0,
		"is_car": false,
		"capacity_default": 6,
	},
	"long": {
		"model_path": OPT_MODEL_PATH,
		"uniform_scale": 1.0,
		"is_car": false,
		"capacity_default": 10,
	},
}

const COLOR_PALETTE := {
	"red": Color("FF4655"),
	"blue": Color("3499FA"),
	"yellow": Color("FFD428"),
	"green": Color("22BD52"),
	"orange": Color("FF801C"),
	"purple": Color("A642F8"),
	"pink": Color("FF58BD"),
	"brown": Color("A65040"),
	"cyan": Color("20DCFA"),
	"mystery": Color("55647B"),
}

# Shared resource caches across all BusVisual3D instances (minimal draw calls & memory)
static var _cached_packed_models: Dictionary = {}
static var _paint_materials: Dictionary = {}
static var _trim_materials: Dictionary = {}
static var _arrow_material: StandardMaterial3D = null
static var _arrow_outline_material: StandardMaterial3D = null
static var _baked_trim_mat: Material = null
static var _paint_shader: Shader = null
static var _trim_shader: Shader = null
static var _car_paint_shader: Shader = null
static var _car_trim_mat: ShaderMaterial = null
static var _baked_arrow_clay_mat: StandardMaterial3D = null
static var _baked_glass_mat: StandardMaterial3D = null
static var _baked_static_coach_mesh: ArrayMesh = null
static var _baked_moving_body_mesh: ArrayMesh = null
static var _baked_static_car_mesh: ArrayMesh = null
static var _baked_moving_car_mesh: ArrayMesh = null
static var _baked_wheel_mesh: ArrayMesh = null
static var _baked_arrow_mesh: ArrayMesh = null
static var _busjam_arrow_mesh: ArrayMesh = null
static var _vintage_arrow_mesh: ArrayMesh = null
static var _busjam_wheel_meshes: Dictionary = {}
static var _busjam_tire_mats: Dictionary = {}
const BUSJAM_COLORS := {"brown":Color("803c14"), "purple":Color("8e20ff"), "pink":Color("ff3698"), "blue":Color("0076ff"), "green":Color("12c62c"), "cyan":Color("00c3ff"), "orange":Color("ff6c00"), "red":Color("ee1616"), "yellow":Color("ffd400"), "mystery":Color("55647B")}
static func busjam_color(cid:String) -> Color:
	return BUSJAM_COLORS.get(cid, BUSJAM_COLORS["blue"])

static func _busjam_tire_material(cid:String) -> StandardMaterial3D:
	if _busjam_tire_mats.has(cid):return _busjam_tire_mats[cid]
	var mat:=StandardMaterial3D.new()
	mat.albedo_color=busjam_color(cid).darkened(0.46)
	mat.roughness=0.72
	_busjam_tire_mats[cid]=mat
	return mat

static var _baked_meshes_ready: bool = false
static var _baked_wheel_transforms: Dictionary = {} # node_name -> Transform3D
static var _baked_car_wheel_meshes: Dictionary = {}
static var _baked_car_wheel_transforms: Dictionary = {} # node_name -> Transform3D
static var _baked_arrow_transform: Transform3D = Transform3D.IDENTITY
static var _baked_car_arrow_transform: Transform3D = Transform3D.IDENTITY

@onready var visual_root: Node3D = $VisualRoot
@onready var passenger_entry_anchor: Marker3D = $PassengerEntryAnchor
@onready var passenger_exit_anchor: Marker3D = $PassengerExitAnchor
@onready var selection_feedback: Node3D = $SelectionFeedback

var variant_name: String = "medium"
var color_id: String = "blue"
var is_mystery: bool = false
var arrow_visible: bool = true

var _coach_instance: Node3D = null
var _body_mesh: MeshInstance3D = null
var _moving_body_mesh: MeshInstance3D = null
var _wheels_root: Node3D = null
var _moving_mode: bool = false
var _is_car_variant: bool = false
var _paint_surface_idx: int = 0
var _roof_arrow_node: Node3D = null
var _roof_arrow_outline: MeshInstance3D = null

var _front_wheels: Array[Node3D] = []
var _rear_wheels: Array[Node3D] = []

var _wheel_spin_rad: float = 0.0
var _steer_rad: float = 0.0
var _has_prev_pose: bool = false
var _prev_world_pos: Vector3 = Vector3.ZERO
var _prev_yaw: float = 0.0

var _bounce_y: float = 0.0
var _bounce_tween: Tween = null
var _blocked_pitch: float = 0.0
var _hit_tween: Tween = null

func has_active_reaction() -> bool:
	return (_bounce_tween != null and _bounce_tween.is_valid()) or (_hit_tween != null and _hit_tween.is_valid())

# Adapt the 0.25 s size-specific hit clip to our rigid bus model.
# Do not modify the vehicle's logical footprint, route or position.
func play_blocked_reaction() -> void:
	if _hit_tween != null and _hit_tween.is_valid():
		_hit_tween.kill()
	var start := _blocked_pitch
	_hit_tween = create_tween()
	_hit_tween.tween_method(_set_blocked_pitch, start, deg_to_rad(-1.0), 5.0 / 60.0).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_hit_tween.tween_method(_set_blocked_pitch, deg_to_rad(-1.0), 0.0, 10.0 / 60.0).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)

func _set_blocked_pitch(value: float) -> void:
	_blocked_pitch = value
	_apply_visual_root_transform()

func cancel_blocked_reaction() -> void:
	if _hit_tween != null and _hit_tween.is_valid():
		_hit_tween.kill()
	_hit_tween = null
	_set_blocked_pitch(0.0)
var _highlight_mat: Material = null
var _last_highlight: float = 1.0

var _vip_altitude: float = 0.0
var _vip_pitch: float = 0.0
var _vip_bank: float = 0.0
var _drift_bank: float = 0.0


func _ready() -> void:
	_ensure_children()
	if _coach_instance == null:
		setup(color_id, variant_name, is_mystery)


func _ensure_children() -> void:
	if visual_root == null:
		visual_root = get_node_or_null("VisualRoot") as Node3D
	if visual_root == null:
		visual_root = Node3D.new()
		visual_root.name = "VisualRoot"
		add_child(visual_root)

	var legacy_cs := get_node_or_null("ContactShadow")
	if legacy_cs != null:
		legacy_cs.queue_free()

	if passenger_entry_anchor == null:
		passenger_entry_anchor = get_node_or_null("PassengerEntryAnchor") as Marker3D
	if passenger_entry_anchor == null:
		passenger_entry_anchor = Marker3D.new()
		passenger_entry_anchor.name = "PassengerEntryAnchor"
		passenger_entry_anchor.position = Vector3(1.26, 0.55, -0.25)
		add_child(passenger_entry_anchor)

	if passenger_exit_anchor == null:
		passenger_exit_anchor = get_node_or_null("PassengerExitAnchor") as Marker3D
	if passenger_exit_anchor == null:
		passenger_exit_anchor = Marker3D.new()
		passenger_exit_anchor.name = "PassengerExitAnchor"
		passenger_exit_anchor.position = Vector3(0.0, 0.55, 3.60)
		add_child(passenger_exit_anchor)

	if selection_feedback == null:
		selection_feedback = get_node_or_null("SelectionFeedback") as Node3D
	if selection_feedback == null:
		selection_feedback = Node3D.new()
		selection_feedback.name = "SelectionFeedback"
		add_child(selection_feedback)


static func resolve_variant_for_footprint(footprint: Array[Vector2i]) -> String:
	var count := footprint.size()
	if count <= 1:
		return "car"
	elif count >= 3:
		return "long"
	return "medium"


static func resolve_variant_for_vehicle(
	vehicle_id: int,
	footprint: Array[Vector2i],
	_capacity: int = 6,
	vehicle_type: String = "",
	level_id: int = 1
) -> String:
	if _capacity in [4, 16]:
		return "car"
	if _capacity in [6, 24]:
		return "car"
	if _capacity in [10, 40]:
		return "long"
	var vt := vehicle_type.to_lower()
	if vt == "car" and level_id >= 3:
		return "car"
	# Levels 1 and 2 strictly use buses only; Level 3+ mixes cars cleanly
	if level_id >= 3 and (footprint.size() <= 1 or (vehicle_id % 2 == 0)):
		return "car"
	return resolve_variant_for_footprint(footprint)


func setup(p_color_id: String, p_variant: String = "medium", p_is_mystery: bool = false) -> void:
	_ensure_children()
	variant_name = p_variant if VARIANT_CONFIGS.has(p_variant) else "medium"
	var want_car := bool(VARIANT_CONFIGS.get(variant_name, {}).get("is_car", false))
	if _coach_instance != null and is_instance_valid(_coach_instance) and _is_car_variant != want_car:
		_coach_instance.queue_free()
		_coach_instance = null
		_body_mesh = null
		_moving_body_mesh = null
		_wheels_root = null
		_roof_arrow_node = null
		_front_wheels.clear()
		_rear_wheels.clear()
	_is_car_variant = want_car
	if passenger_entry_anchor != null:
		passenger_entry_anchor.position = Vector3(1.25, 0.58, 0.18) if _is_car_variant else Vector3(1.26, 0.55, -0.25)
	color_id = p_color_id.to_lower()
	is_mystery = p_is_mystery

	_build_coach_instance()
	set_bus_color(color_id, is_mystery)
	set_arrow_visible(arrow_visible)
	_apply_visual_root_transform()


static func parking_model_size(use_car: bool = false) -> Vector3:
	_ensure_baked_meshes()
	var model := _baked_static_car_mesh if use_car else _baked_static_coach_mesh
	if model == null:
		return Vector3(GLB_FULL_WIDTH, GLB_HEIGHT, GLB_LENGTH)
	return model.get_aabb().size

static func prewarm_meshes() -> void:
	_ensure_baked_meshes()
	for col_key in ["red", "blue", "yellow", "green", "orange", "purple", "pink", "brown", "cyan", "mystery"]:
		_get_paint_material(col_key)
		_get_car_paint_material(col_key)


static func _get_relative_xf(node: Node3D, root_node: Node) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != root_node:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf


static func _get_calibrated_trim_color(mname: String) -> Color:
	match mname:
		"Premium_Satin_Rubber", "Recessed_Tread", "Molded_Sidewall_Ribs":
			return Color("262C38")
		"Diamond_Cut_Alloy":
			return Color("E4EAF2")
		"Polished_Rim_Lip":
			return Color("F0F5FA")
		"Black_Gloss":
			return Color("2A3544")
		"Satin_Obsidian":
			return Color("2D3647")
		"Satin_Platinum":
			return Color("DAE2EC")
		"Dark_Steel":
			return Color("4A5566")
		"Door_Seam":
			return Color("2B3544")
		"Side_Glass":
			# Internal glass tag in the opaque batched trim shader.
			return Color(0.29, 0.53, 0.70, 0.50)
		"Windshield_Glass":
			return Color(0.36, 0.67, 0.83, 0.25)
		"LED_Ice_White":
			return Color(0.98, 0.99, 1.0, 0.68)
		"Ruby_LED":
			return Color(0.98, 0.25, 0.32, 0.68)
		"Amber_Lens":
			return Color(1.0, 0.52, 0.12, 0.68)
		_:
			return Color("323B4A")


static func _get_baked_trim_material() -> Material:
	if _baked_trim_mat == null:
		if _trim_shader == null:
			_trim_shader = Shader.new()
			_trim_shader.code = """shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx, fog_disabled;
varying vec3 v_mpos;
varying vec3 v_mnorm;
void vertex() {
	v_mpos = VERTEX;
	v_mnorm = normalize(NORMAL);
}
void fragment() {
	vec3 srgb = clamp(COLOR.rgb, vec3(0.0), vec3(1.0));
	vec3 c_lin = mix(srgb / 12.92, pow((srgb + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), srgb));
	float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float inner_rim = smoothstep(0.18, 0.88, 1.0 - ndv);
	float under_ao = mix(0.68, 1.0, smoothstep(0.06, 0.72, v_mpos.y));
	float norm_ao = mix(0.76, 1.05, smoothstep(-0.50, 0.90, v_mnorm.y));
	bool is_glass = COLOR.a < 0.58;
	bool is_lamp = COLOR.a >= 0.58 && COLOR.a < 0.78;
	vec3 rich_edge = c_lin * 0.62;
	ALBEDO = clamp(mix(c_lin, rich_edge, inner_rim * (is_glass ? 0.26 : 0.36)) * under_ao * norm_ao, vec3(0.0), vec3(1.5));
	float sheen = pow(1.0 - ndv, 2.0);
	if (is_glass) {
		// Reflected sky and tinted interior appearance without transparent overdraw.
		float side = smoothstep(0.35, 0.8, abs(v_mnorm.x));
		float across = mix(v_mpos.x * 0.66, v_mpos.z * 0.34, side);
		float height = clamp((v_mpos.y - 1.30) / 1.45, 0.0, 1.0);
		float sky = smoothstep(0.05, 0.96, height + 0.17 * v_mnorm.y);
		float band = across - 0.42 * height;
		float r = (band + 0.26) / 0.29;
		float g = (band - 0.37) / 0.13;
		float reflection = exp(-r*r);
		float glint = exp(-g*g);
		vec3 deep = c_lin * 0.44 + vec3(0.012, 0.035, 0.065);
		vec3 sky_color = mix(c_lin, vec3(0.29, 0.59, 0.83), 0.62);
		vec3 glass = mix(deep, sky_color, sky * 0.73 + 0.12);
		// Broad softbox reflection plus a narrow white-blue highlight;
		// widths remain legible at the actual gameplay camera scale.
		float highlight = clamp(reflection * 0.48 + glint * 0.65 + sheen * 0.18, 0.0, 0.82);
		glass = mix(glass, vec3(0.72, 0.90, 1.0), highlight);
		float top_lip = smoothstep(0.79, 0.91, height) * (1.0 - smoothstep(0.95, 1.0, height));
		glass = mix(glass, vec3(0.56, 0.81, 0.96), top_lip * 0.25);
		ALBEDO = glass;
		EMISSION = glass * 0.19;
	} else if (is_lamp) {
		ALBEDO = c_lin * mix(0.92, 1.14, smoothstep(-0.30, 0.95, v_mnorm.y));
		EMISSION = c_lin * 0.14;
	}
	ROUGHNESS = is_glass ? 0.14 : (is_lamp ? 0.32 : 0.60);
	SPECULAR = is_glass ? 0.75 : (is_lamp ? 0.38 : 0.18);
}
"""
		var sm := ShaderMaterial.new()
		sm.shader = _trim_shader
		sm.resource_name = "CoachBakedTrim3D"
		_baked_trim_mat = sm
	return _baked_trim_mat


static func _get_baked_glass_material() -> StandardMaterial3D:
	if _baked_glass_mat == null:
		_baked_glass_mat = StandardMaterial3D.new()
		_baked_glass_mat.resource_name = "CoachBakedGlass"
		_baked_glass_mat.albedo_color = Color("5790B1")
		_baked_glass_mat.metallic = 0.0
		_baked_glass_mat.roughness = 0.26
		_baked_glass_mat.metallic_specular = 0.45
		_baked_glass_mat.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
		_baked_glass_mat.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT
		_baked_glass_mat.disable_fog = true
	return _baked_glass_mat


static func _get_baked_arrow_clay_material() -> StandardMaterial3D:
	if _baked_arrow_clay_mat == null:
		_baked_arrow_clay_mat = StandardMaterial3D.new()
		_baked_arrow_clay_mat.resource_name = "RoofArrowClay3D"
		_baked_arrow_clay_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_baked_arrow_clay_mat.vertex_color_use_as_albedo = true
		_baked_arrow_clay_mat.vertex_color_is_srgb = true
		_baked_arrow_clay_mat.albedo_color = Color.WHITE
		_baked_arrow_clay_mat.disable_fog = true
	return _baked_arrow_clay_mat


static func _append_oriented_tri(
	st: SurfaceTool,
	v0: Vector3,
	v1: Vector3,
	v2: Vector3,
	n0: Vector3,
	n1: Vector3,
	n2: Vector3,
	outward_n: Vector3,
	col: Color,
	use_color: bool
) -> void:
	if (v2 - v0).cross(v1 - v0).dot(outward_n) >= 0.0:
		if use_color: st.set_color(col)
		st.set_normal(n0); st.add_vertex(v0)
		if use_color: st.set_color(col)
		st.set_normal(n1); st.add_vertex(v1)
		if use_color: st.set_color(col)
		st.set_normal(n2); st.add_vertex(v2)
	else:
		if use_color: st.set_color(col)
		st.set_normal(n0); st.add_vertex(v0)
		if use_color: st.set_color(col)
		st.set_normal(n2); st.add_vertex(v2)
		if use_color: st.set_color(col)
		st.set_normal(n1); st.add_vertex(v1)


static func _append_compact_wheel_to_st(
	st: SurfaceTool,
	aabb: AABB,
	xf: Transform3D,
	sides: int,
	tire_col: Color,
	rim_col: Color,
	include_both_hubs: bool
) -> void:
	var center := aabb.position + aabb.size * 0.5
	var half_w := maxf(0.05, aabb.size.x * 0.5)
	var radius := maxf(0.08, maxf(aabb.size.y, aabb.size.z) * 0.5)
	var hub_r := radius * 0.60
	var hub_protrude := 0.022
	var n_basis := xf.basis.inverse().transposed()
	var n_neg_x := (n_basis * Vector3(-1.0, 0.0, 0.0)).normalized()
	var n_pos_x := (n_basis * Vector3(1.0, 0.0, 0.0)).normalized()

	var ring_l: Array[Vector3] = []
	var ring_r: Array[Vector3] = []
	var hub_l: Array[Vector3] = []
	var hub_r_pts: Array[Vector3] = []
	var rad_n: Array[Vector3] = []
	ring_l.resize(sides)
	ring_r.resize(sides)
	hub_l.resize(sides)
	hub_r_pts.resize(sides)
	rad_n.resize(sides)

	for i in sides:
		var ang := (TAU * float(i)) / float(sides)
		var cy := cos(ang)
		var cz := sin(ang)
		ring_l[i] = xf * (center + Vector3(-half_w, cy * radius, cz * radius))
		ring_r[i] = xf * (center + Vector3(half_w, cy * radius, cz * radius))
		hub_l[i] = xf * (center + Vector3(-half_w - hub_protrude, cy * hub_r, cz * hub_r))
		hub_r_pts[i] = xf * (center + Vector3(half_w + hub_protrude, cy * hub_r, cz * hub_r))
		rad_n[i] = (n_basis * Vector3(0.0, cy, cz)).normalized()

	for i in sides:
		var nxt := (i + 1) % sides
		var fn_tread := ((rad_n[i] + rad_n[nxt]) * 0.5).normalized()
		_append_oriented_tri(st, ring_l[i], ring_l[nxt], ring_r[nxt], rad_n[i], rad_n[nxt], rad_n[nxt], fn_tread, tire_col, true)
		_append_oriented_tri(st, ring_l[i], ring_r[nxt], ring_r[i], rad_n[i], rad_n[nxt], rad_n[i], fn_tread, tire_col, true)

	for i in range(1, sides - 1):
		_append_oriented_tri(st, ring_l[0], ring_l[i], ring_l[i + 1], n_neg_x, n_neg_x, n_neg_x, n_neg_x, tire_col, true)
		_append_oriented_tri(st, ring_r[0], ring_r[i + 1], ring_r[i], n_pos_x, n_pos_x, n_pos_x, n_pos_x, tire_col, true)

	var draw_neg_hub := include_both_hubs or center.x <= 0.0
	var draw_pos_hub := include_both_hubs or center.x >= 0.0
	if draw_neg_hub:
		for i in range(1, sides - 1):
			_append_oriented_tri(st, hub_l[0], hub_l[i], hub_l[i + 1], n_neg_x, n_neg_x, n_neg_x, n_neg_x, rim_col, true)
	if draw_pos_hub:
		for i in range(1, sides - 1):
			_append_oriented_tri(st, hub_r_pts[0], hub_r_pts[i + 1], hub_r_pts[i], n_pos_x, n_pos_x, n_pos_x, n_pos_x, rim_col, true)


static func _append_surface_to_st(
	st: SurfaceTool,
	src_mesh: Mesh,
	surf_idx: int,
	xf: Transform3D,
	vert_col: Color,
	use_color: bool,
	cull_underside: bool = false
) -> void:
	var arrs := src_mesh.surface_get_arrays(surf_idx)
	if arrs.size() <= Mesh.ARRAY_VERTEX or arrs[Mesh.ARRAY_VERTEX] == null:
		return
	var verts: PackedVector3Array = arrs[Mesh.ARRAY_VERTEX]
	if verts.is_empty():
		return
	var norms: PackedVector3Array = arrs[Mesh.ARRAY_NORMAL] if arrs.size() > Mesh.ARRAY_NORMAL and arrs[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
	var indices: PackedInt32Array = arrs[Mesh.ARRAY_INDEX] if arrs.size() > Mesh.ARRAY_INDEX and arrs[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	var n_basis := xf.basis.inverse().transposed()
	var count := indices.size() if not indices.is_empty() else verts.size()
	var has_norms := not norms.is_empty()
	for k in range(0, count - 2, 3):
		var i0 := indices[k] if not indices.is_empty() else k
		var i1 := indices[k + 1] if not indices.is_empty() else k + 1
		var i2 := indices[k + 2] if not indices.is_empty() else k + 2
		var p0 := xf * verts[i0]
		var p1 := xf * verts[i1]
		var p2 := xf * verts[i2]
		if cull_underside:
			var c_y := (p0.y + p1.y + p2.y) * 0.3333333
			if c_y < 0.72:
				var f_n := (p2 - p0).cross(p1 - p0).normalized()
				if f_n.y < -0.68:
					continue
		for vi_idx in 3:
			var vi := i0 if vi_idx == 0 else (i1 if vi_idx == 1 else i2)
			var vp := p0 if vi_idx == 0 else (p1 if vi_idx == 1 else p2)
			if has_norms and vi < norms.size():
				st.set_normal((n_basis * norms[vi]).normalized())
			if use_color:
				st.set_color(vert_col)
			st.add_vertex(vp)


static func _commit_surface_to_mesh(dest: ArrayMesh, st: SurfaceTool, mat: Material) -> void:
	st.index()
	var arrs := st.commit_to_arrays()
	if arrs.size() > Mesh.ARRAY_VERTEX and arrs[Mesh.ARRAY_VERTEX] != null and not (arrs[Mesh.ARRAY_VERTEX] as PackedVector3Array).is_empty():
		var si := dest.get_surface_count()
		dest.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrs)
		if mat != null:
			dest.surface_set_material(si, mat)


## Single body colour; functional glass, tyres, lights and grilles remain trim.
static func _is_body_paint_material(mname: String) -> bool:
	return mname in ["Light_Jade_Metallic", "Satin_Platinum", "Satin_Obsidian"]


# The supplied coach faces +X; normalize to the established +Z coach
# envelope. Existing route, parking, camera and capacity math is unchanged.
static func _build_busjam_coach_meshes() -> bool:
	var packed:=_get_packed_model(BUSJAM_MODEL_PATH)
	if packed==null:return false
	var inst:=packed.instantiate()
	var parts:=inst.find_children("*","MeshInstance3D",true,false)
	if parts.is_empty():
		inst.free()
		return false
	var normalizer:=Transform3D(Basis(Vector3.UP,-PI/2.0).scaled(Vector3(GLB_FULL_WIDTH/1.6,GLB_HEIGHT/1.275,GLB_LENGTH/3.30)),Vector3(0,0,-GLB_LENGTH*0.02/3.30))
	var paint:=SurfaceTool.new();paint.begin(Mesh.PRIMITIVE_TRIANGLES)
	var trim:=SurfaceTool.new();trim.begin(Mesh.PRIMITIVE_TRIANGLES)
	var static_paint:=SurfaceTool.new();static_paint.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tires:=SurfaceTool.new();tires.begin(Mesh.PRIMITIVE_TRIANGLES)
	var arrow:=SurfaceTool.new();arrow.begin(Mesh.PRIMITIVE_TRIANGLES)
	_baked_wheel_transforms.clear()
	_busjam_wheel_meshes.clear()
	var wheel_keys:Dictionary={"Wheel_FL":"Wheel_L_1","Wheel_FR":"Wheel_R_1","Wheel_RL":"Wheel_L_2","Wheel_RR":"Wheel_R_2"}
	var arrow_anchor:=Vector3(0,GLB_HEIGHT-0.08,0.50)
	for n in parts:
		var mi:=n as MeshInstance3D
		if mi.mesh==null:continue
		var xf:=normalizer*_get_relative_xf(mi,inst)
		var nm:=String(mi.name)
		if nm.begins_with("RoofArrow"):
			xf.origin-=arrow_anchor
			for si in mi.mesh.get_surface_count():
				_append_surface_to_st(arrow,mi.mesh,si,xf,Color("F4F5FF") if nm=="RoofArrow" else Color("17202C"),true)
			continue
		if nm.begins_with("Wheel_"):
			if nm.ends_with("_Hub"):continue
			var key:String=wheel_keys.get(nm,"")
			if key.is_empty():continue
			var center:=xf*mi.mesh.get_aabb().get_center()
			var pivot:=Transform3D(Basis.IDENTITY,center)
			var wheel_tire:=SurfaceTool.new();wheel_tire.begin(Mesh.PRIMITIVE_TRIANGLES)
			var wheel_hub:=SurfaceTool.new();wheel_hub.begin(Mesh.PRIMITIVE_TRIANGLES)
			for si in mi.mesh.get_surface_count():
				_append_surface_to_st(tires,mi.mesh,si,xf,Color.WHITE,false)
				_append_surface_to_st(wheel_tire,mi.mesh,si,pivot.affine_inverse()*xf,Color.WHITE,false)
			var hub:=inst.find_child(nm+"_Hub",true,false) as MeshInstance3D
			if hub!=null:
				var hx:=normalizer*_get_relative_xf(hub,inst)
				for si in hub.mesh.get_surface_count():
					_append_surface_to_st(static_paint,hub.mesh,si,hx,Color.WHITE,false)
					_append_surface_to_st(wheel_hub,hub.mesh,si,pivot.affine_inverse()*hx,Color.WHITE,false)
			var wheel:=ArrayMesh.new()
			_commit_surface_to_mesh(wheel,wheel_hub,_get_paint_material("blue"))
			_commit_surface_to_mesh(wheel,wheel_tire,_busjam_tire_material("blue"))
			_busjam_wheel_meshes[key]=wheel
			_baked_wheel_transforms[key]=pivot
			continue
		for si in mi.mesh.get_surface_count():
			var mat:=mi.mesh.surface_get_material(si)
			var mat_name:=String(mat.resource_name) if mat!=null else ""
			if mat_name=="Mat_BusBlue":
				_append_surface_to_st(paint,mi.mesh,si,xf,Color.WHITE,false)
				_append_surface_to_st(static_paint,mi.mesh,si,xf,Color.WHITE,false)
			else:
				var col:=Color("263951")
				if nm.begins_with("Headlight"):col=Color("C9E9FF")
				elif nm.begins_with("Taillight"):col=Color("EF303E")
				_append_surface_to_st(trim,mi.mesh,si,xf,col,true)
	var trim_mat:=StandardMaterial3D.new()
	trim_mat.vertex_color_use_as_albedo=true
	trim_mat.vertex_color_is_srgb=true
	trim_mat.roughness=0.57
	var moving:=ArrayMesh.new()
	_commit_surface_to_mesh(moving,paint,_get_paint_material("blue"))
	_commit_surface_to_mesh(moving,trim,trim_mat)
	var parked:=ArrayMesh.new()
	_commit_surface_to_mesh(parked,static_paint,_get_paint_material("blue"))
	parked.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,moving.surface_get_arrays(1))
	parked.surface_set_material(1,trim_mat)
	_commit_surface_to_mesh(parked,tires,_busjam_tire_material("blue"))
	var arrow_mesh:=ArrayMesh.new()
	_commit_surface_to_mesh(arrow_mesh,arrow,_get_baked_arrow_clay_material())
	inst.free()
	if moving.get_surface_count()!=2 or parked.get_surface_count()!=3 or _busjam_wheel_meshes.size()!=4:return false
	_baked_moving_body_mesh=moving
	_baked_static_coach_mesh=parked
	_busjam_arrow_mesh=arrow_mesh
	_baked_arrow_transform=Transform3D(Basis.IDENTITY,arrow_anchor)
	_baked_wheel_mesh=_busjam_wheel_meshes.values()[0]
	print("BUSJAM_COACH_BAKED ",parked.get_aabb())
	return true


static func _ensure_baked_meshes() -> void:
	if _baked_meshes_ready:
		return
	if _build_busjam_coach_meshes():
		_baked_arrow_mesh=_build_sculpted_arrow_mesh() # retain existing car arrow
		if not _build_imported_car_meshes():
			_build_car_baked_meshes(Color("262C38"),Color("C3CBD6"))
		_baked_meshes_ready=true
		return
	var packed: PackedScene = _get_packed_model(OPT_MODEL_PATH)
	if packed == null:
		packed = _get_packed_model(SRC_MODEL_PATH)
	if packed == null:
		push_error("[BusVisual3D] Failed to load luxury coach GLB!")
		return

	var inst := packed.instantiate()
	var body_mi: MeshInstance3D = null
	var arrow_mi: MeshInstance3D = null
	var wheel_mis: Dictionary = {}
	for node in inst.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		if mi.name == "Body" or mi.name == "Body_Light_Jade_Metallic":
			body_mi = mi
		elif mi.name.begins_with("Roof_Arrow"):
			arrow_mi = mi
		elif mi.name in ["Wheel_L_1", "Wheel_L_2", "Wheel_L_3", "Wheel_R_1", "Wheel_R_2", "Wheel_R_3"]:
			wheel_mis[String(mi.name)] = mi

	var st_paint := SurfaceTool.new(); st_paint.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_trim_move := SurfaceTool.new(); st_trim_move.begin(Mesh.PRIMITIVE_TRIANGLES)

	if body_mi != null:
		var body_xf := _get_relative_xf(body_mi, inst)
		for s in body_mi.mesh.get_surface_count():
			var mat := body_mi.mesh.surface_get_material(s)
			var mname := mat.resource_name if mat != null else ""
			if _is_body_paint_material(mname):
				_append_surface_to_st(st_paint, body_mi.mesh, s, body_xf, Color.WHITE, false, true)
			else:
				_append_surface_to_st(st_trim_move, body_mi.mesh, s, body_xf, _get_calibrated_trim_color(mname), true, true)

	# Partition long Side_Glass band into 4 flush individual windows with body-sloped pillars
	for sx in [-1.0, 1.0]:
		for pz in [-1.42, 0.02, 1.46]:
			var rings: Array = []
			for z_end in [pz - 0.135, pz + 0.135]:
				var r_pts: Array[Vector3] = [
					Vector3(sx * 1.04, 1.51, z_end),
					Vector3(sx * 1.168, 1.51, z_end),
					Vector3(sx * 1.161, 1.98, z_end),
					Vector3(sx * 1.112, 2.71, z_end),
					Vector3(sx * 1.04, 2.71, z_end),
				]
				rings.append(r_pts)
			_append_loft_slices(st_paint, rings, Color.WHITE, false, true)

	# Mirror stems/faces + explicit window panes are TRIM geometry, so they must be
	# baked into the moving AND the static trim surface.
	_append_coach_side_details(st_trim_move)
	for sx in [-1.0, 1.0]:
		var m_rings: Array = []
		for z_end in [2.67, 2.81]:
			var m_pts: Array[Vector3] = [
				Vector3(sx * 1.32, 2.09, z_end),
				Vector3(sx * 1.44, 2.09, z_end),
				Vector3(sx * 1.43, 2.43, z_end),
				Vector3(sx * 1.32, 2.43, z_end),
			]
			m_rings.append(m_pts)
		_append_loft_slices(st_paint, m_rings, Color.WHITE, false, true)

	# Build MovingBodyMesh (2 draws: Paint + Vertex-Colored Trim/Glass)
	var moving_mesh := ArrayMesh.new()
	_commit_surface_to_mesh(moving_mesh, st_paint, _get_paint_material("blue"))
	_commit_surface_to_mesh(moving_mesh, st_trim_move, _get_baked_trim_material())
	_baked_moving_body_mesh = moving_mesh

	# Build StaticCoachMesh (2 draws: Paint + Vertex-Colored Trim/Glass/All 6 Compact Wheels)
	var st_static_trim := SurfaceTool.new(); st_static_trim.begin(Mesh.PRIMITIVE_TRIANGLES)
	if body_mi != null:
		var body_xf := _get_relative_xf(body_mi, inst)
		for s in body_mi.mesh.get_surface_count():
			var mat := body_mi.mesh.surface_get_material(s)
			var mname := mat.resource_name if mat != null else ""
			if not _is_body_paint_material(mname):
				_append_surface_to_st(st_static_trim, body_mi.mesh, s, body_xf, _get_calibrated_trim_color(mname), true, true)

	var tire_col := _get_calibrated_trim_color("Premium_Satin_Rubber")
	var rim_col := Color("C3CBD6")
	_baked_wheel_transforms.clear()
	var sample_wheel_mi: MeshInstance3D = null
	for w_name in wheel_mis.keys():
		var w_mi: MeshInstance3D = wheel_mis[w_name]
		if sample_wheel_mi == null:
			sample_wheel_mi = w_mi
		var w_xf := _get_relative_xf(w_mi, inst)
		_baked_wheel_transforms[w_name] = w_xf
		_append_compact_wheel_to_st(st_static_trim, w_mi.mesh.get_aabb(), w_xf, 24, tire_col, rim_col, false)

	_append_coach_side_details(st_static_trim)

	var static_mesh := ArrayMesh.new()
	_commit_surface_to_mesh(static_mesh, st_paint, _get_paint_material("blue"))
	_commit_surface_to_mesh(static_mesh, st_static_trim, _get_baked_trim_material())
	_baked_static_coach_mesh = static_mesh

	# Build single compact spinning WheelMesh (1 surface, 12-sided beveled cylinder + dual rim caps)
	if sample_wheel_mi != null:
		var st_wheel := SurfaceTool.new(); st_wheel.begin(Mesh.PRIMITIVE_TRIANGLES)
		var centered_aabb := sample_wheel_mi.mesh.get_aabb()
		centered_aabb.position.x = -centered_aabb.size.x * 0.5
		_append_compact_wheel_to_st(st_wheel, centered_aabb, Transform3D.IDENTITY, 24, tire_col, rim_col, true)
		var w_mesh := ArrayMesh.new()
		_commit_surface_to_mesh(w_mesh, st_wheel, _get_baked_trim_material())
		_baked_wheel_mesh = w_mesh

	# Build sculpted 3D rounded porcelain/clay rooftop arrow pointing strictly +Z
	_baked_arrow_transform = Transform3D(Basis.IDENTITY, Vector3(0.0, 3.155, 0.14))
	_baked_arrow_mesh = _build_sculpted_arrow_mesh()

	# Build sculpted toy 3D Car meshes (Surface 0 = Paint, Surface 1 = Trim+Glass(+Wheels))
	if not _build_imported_car_meshes():
		_build_car_baked_meshes(tire_col, rim_col)

	inst.free()
	_baked_meshes_ready = true


static func _append_loft_quad(
	st: SurfaceTool,
	v00: Vector3,
	v10: Vector3,
	v11: Vector3,
	v01: Vector3,
	out_hint: Vector3,
	c0: Color,
	c1: Color,
	use_color: bool,
	smooth_n00: Vector3 = Vector3.ZERO,
	smooth_n10: Vector3 = Vector3.ZERO,
	smooth_n11: Vector3 = Vector3.ZERO,
	smooth_n01: Vector3 = Vector3.ZERO
) -> void:
	var n0 := smooth_n00 if smooth_n00.length_squared() > 0.001 else out_hint
	var n1 := smooth_n10 if smooth_n10.length_squared() > 0.001 else out_hint
	var n2 := smooth_n11 if smooth_n11.length_squared() > 0.001 else out_hint
	var n3 := smooth_n01 if smooth_n01.length_squared() > 0.001 else out_hint
	if use_color:
		# Tri 0: v00 -> v10 -> v11 (base c0 -> top c1)
		if (v11 - v00).cross(v10 - v00).dot(out_hint) >= 0.0:
			st.set_color(c0); st.set_normal(n0); st.add_vertex(v00)
			st.set_color(c0); st.set_normal(n1); st.add_vertex(v10)
			st.set_color(c1); st.set_normal(n2); st.add_vertex(v11)
			st.set_color(c0); st.set_normal(n0); st.add_vertex(v00)
			st.set_color(c1); st.set_normal(n2); st.add_vertex(v11)
			st.set_color(c1); st.set_normal(n3); st.add_vertex(v01)
		else:
			st.set_color(c0); st.set_normal(n0); st.add_vertex(v00)
			st.set_color(c1); st.set_normal(n2); st.add_vertex(v11)
			st.set_color(c0); st.set_normal(n1); st.add_vertex(v10)
			st.set_color(c0); st.set_normal(n0); st.add_vertex(v00)
			st.set_color(c1); st.set_normal(n3); st.add_vertex(v01)
			st.set_color(c1); st.set_normal(n2); st.add_vertex(v11)
	else:
		_append_oriented_tri(st, v00, v10, v11, n0, n1, n2, out_hint, Color.WHITE, false)
		_append_oriented_tri(st, v00, v11, v01, n0, n2, n3, out_hint, Color.WHITE, false)


static func _build_sculpted_arrow_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Restore the original 0.836-wide head and 0.36-wide shaft, with
	# a clean seven-corner outline so the bevel and cap cannot self-intersect.
	var base_pts: Array[Vector2] = [
		Vector2(-0.180, -1.364),
		Vector2(-0.180, 0.286),
		Vector2(-0.418, 0.286),
		Vector2(0.0, 1.408),
		Vector2(0.418, 0.286),
		Vector2(0.180, 0.286),
		Vector2(0.180, -1.364),
	]
	var n := base_pts.size()
	var miters: Array[Vector2] = []
	miters.resize(n)
	for i in n:
		var p_prev: Vector2 = base_pts[(i - 1 + n) % n]
		var p_curr: Vector2 = base_pts[i]
		var p_next: Vector2 = base_pts[(i + 1) % n]
		var e1: Vector2 = (p_curr - p_prev).normalized()
		var e2: Vector2 = (p_next - p_curr).normalized()
		var n1 := Vector2(-e1.y, e1.x)
		var n2 := Vector2(-e2.y, e2.x)
		var m := n1 + n2
		if m.length_squared() < 0.0001:
			m = n1
		else:
			m = m.normalized()
		var dot_m := maxf(0.55, n1.dot(m))
		miters[i] = m / dot_m

	var r_skirt: Array[Vector2] = []
	var r_wall: Array[Vector2] = []
	var r_bevel: Array[Vector2] = []
	var r_crown: Array[Vector2] = []
	for i in n:
		var p := base_pts[i]
		var m := miters[i]
		r_skirt.append(p + m * 0.032)
		r_wall.append(p)
		r_bevel.append(p - m * 0.014)
		var c_pt := p - m * 0.025
		if is_zero_approx(p.x):
			c_pt.x = 0.0
		r_crown.append(c_pt)

	var col_skirt_bot := Color("142239")
	var col_skirt_top := Color("14263A")
	var col_wall_bot := Color("B6C9DF")
	var col_bevel := Color("E2EDFA")
	var col_crown := Color.WHITE

	for i in n:
		var ni := (i + 1) % n
		var e_dir: Vector2 = (r_wall[ni] - r_wall[i]).normalized()
		var out_xz := Vector3(-e_dir.y, 0.0, e_dir.x)
		# Baked directional shading stays readable under the mobile renderer.
		var edge_light := clampf(out_xz.dot(Vector3(-0.65, 0.0, 0.76)) * 0.5 + 0.5, 0.0, 1.0)
		var side_col := col_wall_bot.lerp(Color("C8DAEE"), edge_light)
		var bevel_col := col_bevel.lerp(Color.WHITE, edge_light)

		# 1. Contrasting raised base collar
		var sb0 := Vector3(r_skirt[i].x, -0.02, r_skirt[i].y)
		var sb1 := Vector3(r_skirt[ni].x, -0.02, r_skirt[ni].y)
		var st0 := Vector3(r_skirt[i].x, 0.095, r_skirt[i].y)
		var st1 := Vector3(r_skirt[ni].x, 0.095, r_skirt[ni].y)
		_append_loft_quad(st, sb0, sb1, st1, st0, out_xz, col_skirt_bot, col_skirt_top, true)

		# Crisp Ultra-Thin Dark Hairline Top Edge bridging Skirt to Arrow Body
		var wb0 := Vector3(r_wall[i].x, 0.10, r_wall[i].y)
		var wb1 := Vector3(r_wall[ni].x, 0.10, r_wall[ni].y)
		_append_loft_quad(st, st0, st1, wb1, wb0, Vector3.UP, col_skirt_top, col_skirt_top, true)

		# 2. Porcelain Bevel Wall (0.10 -> 0.24)
		var bv0 := Vector3(r_bevel[i].x, 0.24, r_bevel[i].y)
		var bv1 := Vector3(r_bevel[ni].x, 0.24, r_bevel[ni].y)
		var b_out := (out_xz * 0.86 + Vector3.UP * 0.50).normalized()
		_append_loft_quad(st, wb0, wb1, bv1, bv0, b_out, side_col, bevel_col, true)

		# 3. Sculpted Rounded Upper Shoulder (0.24 -> 0.31)
		var cr0 := Vector3(r_crown[i].x, 0.31, r_crown[i].y)
		var cr1 := Vector3(r_crown[ni].x, 0.31, r_crown[ni].y)
		var c_out := (out_xz * 0.52 + Vector3.UP * 0.85).normalized()
		_append_loft_quad(st, bv0, bv1, cr1, cr0, c_out, bevel_col, col_crown, true)

	# Cap Glossy Top Crown via Geometry2D.triangulate_polygon
	var poly := PackedVector2Array(r_crown)
	var tris := Geometry2D.triangulate_polygon(poly)
	for t in range(0, tris.size(), 3):
		var p0 := r_crown[tris[t]]
		var p1 := r_crown[tris[t + 1]]
		var p2 := r_crown[tris[t + 2]]
		var v0 := Vector3(p0.x, 0.31, p0.y)
		var v1 := Vector3(p1.x, 0.31, p1.y)
		var v2 := Vector3(p2.x, 0.31, p2.y)
		var n0 := Vector3(p0.x * 0.18, 1.0, (p0.y - 0.04) * 0.14).normalized()
		var n1 := Vector3(p1.x * 0.18, 1.0, (p1.y - 0.04) * 0.14).normalized()
		var n2 := Vector3(p2.x * 0.18, 1.0, (p2.y - 0.04) * 0.14).normalized()
		_append_oriented_tri(st, v0, v1, v2, n0, n1, n2, Vector3.UP, col_crown, true)

	var a_mesh := ArrayMesh.new()
	_commit_surface_to_mesh(a_mesh, st, _get_baked_arrow_clay_material())
	return a_mesh


static func _make_rounded_rect_ring(
	half_w: float,
	y_bot: float,
	y_top: float,
	z: float,
	r_top: float,
	r_bot: float
) -> Array[Vector3]:
	var rt := minf(r_top, minf(half_w * 0.85, (y_top - y_bot) * 0.45))
	var rb := minf(r_bot, minf(half_w * 0.85, (y_top - y_bot) * 0.45))
	var ring: Array[Vector3] = []
	# 12 pts CCW in XY plane when looking down +Z
	ring.append(Vector3(half_w - rb, y_bot, z))
	ring.append(Vector3(half_w - rb * 0.28, y_bot + rb * 0.28, z))
	ring.append(Vector3(half_w, y_bot + rb, z))
	ring.append(Vector3(half_w, y_top - rt, z))
	ring.append(Vector3(half_w - rt * 0.28, y_top - rt * 0.28, z))
	ring.append(Vector3(half_w - rt, y_top, z))
	ring.append(Vector3(-half_w + rt, y_top, z))
	ring.append(Vector3(-half_w + rt * 0.28, y_top - rt * 0.28, z))
	ring.append(Vector3(-half_w, y_top - rt, z))
	ring.append(Vector3(-half_w, y_bot + rb, z))
	ring.append(Vector3(-half_w + rb * 0.28, y_bot + rb * 0.28, z))
	ring.append(Vector3(-half_w + rb, y_bot, z))
	return ring


static func _append_loft_slices(
	st: SurfaceTool,
	slices: Array,
	col: Color,
	use_color: bool,
	cap_ends: bool = true
) -> void:
	if slices.size() < 2:
		return
	var ring_len: int = (slices[0] as Array).size()
	var center := Vector3.ZERO
	var total_pts := 0
	for s_arr in slices:
		for p in (s_arr as Array):
			center += (p as Vector3)
			total_pts += 1
	center /= maxf(1.0, float(total_pts))

	for s_idx in range(slices.size() - 1):
		var ra: Array = slices[s_idx]
		var rb: Array = slices[s_idx + 1]
		for i in ring_len:
			var ni := (i + 1) % ring_len
			var a0: Vector3 = ra[i]
			var a1: Vector3 = ra[ni]
			var b1: Vector3 = rb[ni]
			var b0: Vector3 = rb[i]
			var q_mid := (a0 + a1 + b1 + b0) * 0.25
			var out_n := (q_mid - center)
			if out_n.length_squared() < 0.0001:
				out_n = Vector3.UP
			else:
				out_n = out_n.normalized()
			var f_n := (b0 - a0).cross(a1 - a0)
			if f_n.length_squared() > 0.00001:
				f_n = f_n.normalized()
				if f_n.dot(out_n) < 0.0:
					f_n = -f_n
			else:
				f_n = out_n
			_append_loft_quad(st, a0, a1, b1, b0, f_n, col, col, use_color)

	if cap_ends:
		var first_r: Array = slices[0]
		var last_r: Array = slices[slices.size() - 1]
		var fc := Vector3.ZERO
		var lc := Vector3.ZERO
		for p in first_r: fc += (p as Vector3)
		for p in last_r: lc += (p as Vector3)
		fc /= float(ring_len)
		lc /= float(ring_len)
		for i in ring_len:
			var ni := (i + 1) % ring_len
			_append_oriented_tri(st, fc, first_r[i], first_r[ni], Vector3.BACK * -1.0, Vector3.BACK * -1.0, Vector3.BACK * -1.0, Vector3(0.0, 0.0, -1.0), col, use_color)
			_append_oriented_tri(st, lc, last_r[i], last_r[ni], Vector3(0.0, 0.0, 1.0), Vector3(0.0, 0.0, 1.0), Vector3(0.0, 0.0, 1.0), Vector3(0.0, 0.0, 1.0), col, use_color)


## Coach side detailing: mirror stems and reflective faces plus four clearly
## separated window panes.
##
## The baked GLB carries one CONTINUOUS Side_Glass band (x = +/-1.158, y 1.33..2.78,
## z -3.10..+2.93) whose header dips to y ~= 2.09 over the middle of the bus. Under the
## 62-degree gameplay camera a vertical surface is foreshortened to ~47%, so that band
## collapses into a thin sliver and the window partition stops reading at all.
##
## These panes are placed proud of the baked glass (x = +/-1.168) and use a taller, more
## uniform vertical span, so the four partitions stay legible from the top-down view.
##
## Coordinates are GLB-local: +Z is the nose, +Y is up, +/-X are the flanks.
static func _append_coach_side_details(st: SurfaceTool) -> void:
	var col_black := _get_calibrated_trim_color("Black_Gloss")
	var col_glass := _get_calibrated_trim_color("Side_Glass")
	for sx in [-1.0, 1.0]:
		# Four flush-sloped window panes + crisp dark sills aligned cleanly inside cabin contour
		var bays := [[-2.95, -1.555], [-1.285, -0.115], [0.155, 1.325], [1.595, 2.35]]
		for bay in bays:
			var z0: float = bay[0]
			var z1: float = bay[1]
			var g_rings: Array = []
			for z_end in [z0, z1]:
				var g_pts: Array[Vector3] = [
					Vector3(sx * 1.06, 1.57, z_end),
					Vector3(sx * 1.161, 1.57, z_end),
					Vector3(sx * 1.157, 1.98, z_end),
					Vector3(sx * 1.127, 2.64, z_end),
					Vector3(sx * 1.06, 2.64, z_end),
				]
				g_rings.append(g_pts)
			_append_loft_slices(st, g_rings, col_glass, true, false)

		# Sleek dark lower & upper rubber window frame molding
		for mold in [[1.50, 1.57, 1.166, 1.162], [2.63, 2.72, 1.131, 1.104]]:
			var m_rings: Array = []
			for z_end in [-2.96, 2.36]:
				var m_pts: Array[Vector3] = [
					Vector3(sx * 1.05, mold[0], z_end),
					Vector3(sx * mold[2], mold[0], z_end),
					Vector3(sx * mold[3], mold[1], z_end),
					Vector3(sx * 1.05, mold[1], z_end),
				]
				m_rings.append(m_pts)
			_append_loft_slices(st, m_rings, col_black, true, false)

		# Compact sleek A-pillar side mirror arm + recessed reflective mirror lens
		_append_box_to_st(st, Vector3(sx * 1.25, 2.25, 2.74), Vector3(0.10, 0.042, 0.042), col_black, true)
		_append_box_to_st(st, Vector3(sx * 1.38, 2.26, 2.666), Vector3(0.052, 0.145, 0.008), col_glass, true)


static func _append_box_to_st(
	st: SurfaceTool,
	center: Vector3,
	half_extents: Vector3,
	col: Color,
	use_color: bool,
	tilt_x_rad: float = 0.0
) -> void:
	var xf := Transform3D(Basis(Vector3.RIGHT, tilt_x_rad), center)
	var hx := half_extents.x
	var hy := half_extents.y
	var hz := half_extents.z
	var pts: Array[Vector3] = [
		xf * Vector3(-hx, -hy, -hz), xf * Vector3(hx, -hy, -hz),
		xf * Vector3(hx, hy, -hz), xf * Vector3(-hx, hy, -hz),
		xf * Vector3(-hx, -hy, hz), xf * Vector3(hx, -hy, hz),
		xf * Vector3(hx, hy, hz), xf * Vector3(-hx, hy, hz),
	]
	var nb := xf.basis
	_append_loft_quad(st, pts[3], pts[2], pts[6], pts[7], nb * Vector3.UP, col, col, use_color)
	_append_loft_quad(st, pts[0], pts[4], pts[5], pts[1], nb * Vector3.DOWN, col, col, use_color)
	_append_loft_quad(st, pts[4], pts[7], pts[6], pts[5], nb * Vector3.BACK, col, col, use_color) # +Z front
	_append_loft_quad(st, pts[1], pts[2], pts[3], pts[0], nb * Vector3.FORWARD, col, col, use_color) # -Z rear
	_append_loft_quad(st, pts[0], pts[3], pts[7], pts[4], nb * Vector3.LEFT, col, col, use_color)
	_append_loft_quad(st, pts[1], pts[5], pts[6], pts[2], nb * Vector3.RIGHT, col, col, use_color)


## Bake the supplied racing car into the existing two-surface renderer.
## Source model: No Limits, CC BY 4.0. Original geometry retained, normalized
## and optimized for gameplay. All colour variants share the same mesh.
# The car has a separate finish; coaches keep their established matte shader.
static func _get_car_paint_material(col_key: String) -> Material:
	var key := "car:" + col_key
	if _paint_materials.has(key):
		return _paint_materials[key]
	if _car_paint_shader == null:
		_car_paint_shader = Shader.new()
		_car_paint_shader.code = """shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx, fog_disabled;
uniform vec4 albedo_color : source_color = vec4(1.0);
varying vec3 local_normal;
varying vec3 local_pos;
void vertex() {
	local_normal = NORMAL;
	local_pos = VERTEX;
}
void fragment() {
	vec3 n = normalize(local_normal);
	float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float inner_rim = smoothstep(0.30, 0.92, 1.0 - ndv);
	float under_ao = mix(0.65, 1.0, smoothstep(0.12, 0.96, local_pos.y));
	float norm_ao = mix(0.72, 1.10, smoothstep(-0.25, 0.82, n.y));
	vec3 base = albedo_color.rgb;
	vec3 sculpted = base * (1.0 - inner_rim * 0.16) * under_ao * norm_ao;
	// Two broad-to-crisp studio highlights reveal the existing hood, roof and fender curvature.
	// Use symmetric local normals so vehicles facing different directions remain equally legible.
	float shoulder = dot(vec3(abs(n.x), n.y, n.z), normalize(vec3(0.59, 0.80, 0.10)));
	float broad = smoothstep(0.52, 0.97, shoulder);
	float edge = smoothstep(0.88, 0.985, shoulder);
	float grazing = pow(1.0 - ndv, 3.4);
	ALBEDO = mix(sculpted, vec3(0.94, 0.97, 1.0), clamp(broad * 0.045 + edge * 0.085 + grazing * 0.045, 0.0, 0.17));
	ROUGHNESS = 0.34;
	SPECULAR = 0.43;
	METALLIC = 0.025;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = _car_paint_shader
	mat.resource_name = "VintageSatinClay_" + col_key
	var car_color: Color = busjam_color(col_key)
	if car_color==Color.WHITE:car_color=COLOR_PALETTE.get(col_key,COLOR_PALETTE["blue"])
	mat.set_shader_parameter("albedo_color",car_color)
	_paint_materials[key] = mat
	return mat


## Alpha encodes part identity in the opaque trim batch, not transparency.
## Glass < .60, lamps .60-.78, alloys .78-.94, rubber/plastic >= .94.
static func _get_car_trim_material() -> Material:
	if _car_trim_mat != null:
		return _car_trim_mat
	var shader := Shader.new()
	shader.code = """shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx, fog_disabled, cull_disabled;
varying vec3 local_pos;
varying vec3 local_normal;
void vertex() {
	local_pos = VERTEX;
	local_normal = NORMAL;
	// Micro depth bias on exterior glass/lamp lenses prevents coplanar flicker cleanly.
	if (COLOR.a < 0.78) {
		VERTEX += normalize(NORMAL) * 0.0025;
	}
}
void fragment() {
	vec3 n = normalize(local_normal);
	vec3 srgb = clamp(COLOR.rgb, vec3(0.0), vec3(1.0));
	vec3 base = mix(srgb / 12.92, pow((srgb + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), srgb));
	float facing = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float inner_rim = smoothstep(0.18, 0.88, 1.0 - facing);
	float under_ao = mix(0.72, 1.0, smoothstep(0.10, 0.75, local_pos.y));
	float top = smoothstep(-0.35, 0.95, n.y);
	float rim = pow(1.0 - facing, 2.0);
	ALBEDO = mix(base, base * 0.64, inner_rim * 0.30) * mix(0.78, 1.08, top) * under_ao;
	ROUGHNESS = 0.68;
	SPECULAR = 0.18;
	if (COLOR.a < 0.60) {
		// Calibrated to normalized Porsche greenhouse height (y ~ 1.28 .. 1.94)
		float h = clamp((local_pos.y - 1.28) / 0.66, 0.0, 1.0);
		float across = mix(local_pos.x * 0.75, local_pos.z * 0.44, smoothstep(0.25, 0.85, abs(n.x)));
		float band = across - h * 0.40;
		float r = (band + 0.24) / 0.26;
		float g = (band - 0.34) / 0.13;
		vec3 deep = vec3(0.04, 0.11, 0.19);
		vec3 sky_color = vec3(0.19, 0.44, 0.68);
		vec3 glass = mix(deep, sky_color, h * 0.70 + top * 0.18 + 0.08);
		float hl = clamp(exp(-r * r) * 0.26 + exp(-g * g) * 0.34 + rim * 0.12, 0.0, 0.56);
		glass = mix(glass, vec3(0.74, 0.90, 1.0), hl);
		ALBEDO = glass;
		EMISSION = glass * 0.14;
		ROUGHNESS = 0.16;
		SPECULAR = 0.68;
	} else if (COLOR.a < 0.78) {
		ALBEDO = base * mix(0.92, 1.14, top);
		EMISSION = base * 0.16;
		ROUGHNESS = 0.30;
		SPECULAR = 0.36;
	} else if (COLOR.a < 0.94) {
		ALBEDO = mix(base * mix(0.72, 1.18, top), vec3(0.68, 0.76, 0.86), rim * 0.10);
		ROUGHNESS = 0.48;
		SPECULAR = 0.28;
		METALLIC = 0.14;
	}
}
"""
	_car_trim_mat = ShaderMaterial.new()
	_car_trim_mat.shader = shader
	_car_trim_mat.resource_name = "PorscheReflectiveDetails"
	return _car_trim_mat


## Preserve the source triangles. Separate the alloy wheel faces from the
## outer rubber by radial location; skip internal under-hood backing meshes
## that otherwise bleed through the curved hood and fenders.
static func _append_car_detail_surface(st: SurfaceTool, mi: MeshInstance3D, si: int, xf: Transform3D, wheel: bool) -> void:
	var arr := mi.mesh.surface_get_arrays(si)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var box := mi.mesh.get_aabb()
	var centre := box.get_center()
	var radius := maxf(box.size.y, box.size.z) * 0.5
	var normal_basis := xf.basis.inverse().transposed()
	var count := indices.size() if not indices.is_empty() else verts.size()
	var nm := String(mi.name)
	for k in range(0, count - 2, 3):
		var ids := [indices[k], indices[k + 1], indices[k + 2]] if not indices.is_empty() else [k, k + 1, k + 2]
		var c := (verts[ids[0]] + verts[ids[1]] + verts[ids[2]]) / 3.0
		# Skip coplanar hood center-stripe / under-hood backing tris that bleed through the painted hood,
		# plus inner quarter-intake liner tris that stipple in 3/4 view (leaving the carbon rear wing intact).
		if not wheel and nm in ["Object_9", "Object_11", "Object_17"]:
			if c.z > 1.42 and c.z < 2.95 and c.y > 0.74 and absf(c.x) < 0.80:
				continue
		if not wheel and nm == "Object_18":
			if absf(c.x) > 0.85 and c.z > -1.80 and c.z < -0.20 and c.y > 0.70 and c.y < 1.32:
				continue
		var col := Color("3A4556")
		if wheel:
			var rad := Vector2(c.y - centre.y, c.z - centre.z).length() / maxf(radius, 0.001)
			var outer := absf(c.x - centre.x) / maxf(box.size.x * 0.5, 0.001)
			col = Color(0.76, 0.83, 0.90, 0.86) if rad < 0.72 and outer > 0.32 else Color("272E3A")
		elif nm == "Object_9":
			if c.z > 2.13 and c.y > 0.70 and absf(c.x) > 0.63:
				col = Color(0.84, 0.90, 0.96, 0.86)
			else:
				col = Color("2E3846")
		elif nm == "Object_8":
			col = Color("344052") if c.y > 1.15 else Color("2A3342")
		elif nm == "Object_20":
			# Crisp bright LED lens optics inside clean satin dark headlamp bucket
			col = Color(0.98, 0.99, 1.0, 0.68) if c.z > 2.50 else Color("28313E")
		elif nm == "Object_21":
			col = Color(0.98, 0.22, 0.28, 0.68) if (c.z < -2.80 and c.y > 0.72) else Color("2D3645")
		elif nm == "Object_18":
			col = Color("303A4A") if c.y > 1.15 else Color("344052")
		elif nm == "Object_2":
			col = Color("2E3846")
		else:
			col = Color(0.30, 0.36, 0.45, 0.86)
		for idx in ids:
			st.set_normal((normal_basis * norms[idx]).normalized())
			st.set_color(col)
			st.add_vertex(xf * verts[idx])


# Single opaque material: vertex alpha is a part ID, not transparency.
# This keeps glass, lamps and polished metal in the existing one-draw trim batch.
static func _get_vintage_polished_trim_material() -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = """shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx, fog_disabled;
varying vec3 local_normal;
varying vec3 local_pos;
void vertex() {
	local_normal = NORMAL;
	local_pos = VERTEX;
}
void fragment() {
	vec3 n = normalize(local_normal);
	float facing = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float rim = pow(1.0 - facing, 2.5);
	float top = smoothstep(-0.35, 0.95, n.y);
	vec3 srgb = clamp(COLOR.rgb, vec3(0.0), vec3(1.0));
	vec3 base = mix(srgb / 12.92, pow((srgb + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), srgb));
	ALBEDO = base * mix(0.75, 1.08, top);
	ROUGHNESS = 0.65;
	SPECULAR = 0.22;
	if (COLOR.a < 0.60) {
		float h = smoothstep(1.45, 2.60, local_pos.y);
		float along = mix(local_pos.x * 0.82, local_pos.z * 0.48, smoothstep(0.25, 0.85, abs(n.x))) - h * 0.40;
		float band = (along + 0.20) / 0.20;
		float stripe = exp(-band * band);
		vec3 glass = mix(vec3(0.025, 0.055, 0.105), vec3(0.16, 0.33, 0.51), h * 0.65 + top * 0.22);
		glass = mix(glass, vec3(0.69, 0.85, 1.0), clamp(stripe * 0.22 + rim * 0.12, 0.0, 0.35));
		ALBEDO = glass;
		EMISSION = glass * 0.08;
		ROUGHNESS = 0.20;
		SPECULAR = 0.58;
	} else if (COLOR.a < 0.78) {
		ALBEDO = base * mix(0.92, 1.12, top);
		EMISSION = base * 0.12;
		ROUGHNESS = 0.27;
		SPECULAR = 0.45;
	} else if (COLOR.a < 0.94) {
		ALBEDO = mix(base * mix(0.65, 1.18, top), vec3(0.78, 0.86, 0.96), rim * 0.18);
		ROUGHNESS = 0.30;
		SPECULAR = 0.52;
		METALLIC = 0.20;
	}
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.resource_name = "VintagePolishedDetails"
	return mat


static func _build_vintage_car_meshes() -> bool:
	var packed:=_get_packed_model(CAR_MODEL_PATH)
	if packed==null:return false
	var inst:=packed.instantiate()
	var parts:=inst.find_children("*","MeshInstance3D",true,false)
	if parts.is_empty():
		inst.free()
		return false
	# Rotate +X source forward into +Z, then fit the known vehicle envelope.
	var rotation:=Transform3D(Basis(Vector3.UP,-PI/2.0),Vector3.ZERO)
	var bounds:=AABB()
	var first:=true
	for node in parts:
		var mi:=node as MeshInstance3D
		if mi.mesh==null or String(mi.name).begins_with("RoofArrow"):continue
		var box:=rotation*_get_relative_xf(mi,inst)*mi.mesh.get_aabb()
		bounds=box if first else bounds.merge(box)
		first=false
	if first or bounds.size.x<=0.0 or bounds.size.z<=0.0:
		inst.free()
		return false
	# Existing capacity calibration retains the short vehicle's footprint.
	var fit:=Vector3(GLB_FULL_WIDTH/bounds.size.x, 2.75/bounds.size.y, GLB_LENGTH/bounds.size.z)
	var model_center:=bounds.get_center()
	model_center.y=bounds.position.y
	var normalizer:=Transform3D(rotation.basis.scaled(fit),-model_center*fit)
	var paint:=SurfaceTool.new();paint.begin(Mesh.PRIMITIVE_TRIANGLES)
	var trim:=SurfaceTool.new();trim.begin(Mesh.PRIMITIVE_TRIANGLES)
	var static_paint:=SurfaceTool.new();static_paint.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tires:=SurfaceTool.new();tires.begin(Mesh.PRIMITIVE_TRIANGLES)
	var arrow:=SurfaceTool.new();arrow.begin(Mesh.PRIMITIVE_TRIANGLES)
	_baked_car_wheel_transforms.clear()
	_baked_car_wheel_meshes.clear()
	var wheel_keys:Dictionary={"Wheel_FL":"Wheel_L_1","Wheel_FR":"Wheel_R_1","Wheel_RL":"Wheel_L_2","Wheel_RR":"Wheel_R_2"}
	var arrow_anchor:=normalizer*Vector3(-0.08,1.03,0.0)
	for n in parts:
		var mi:=n as MeshInstance3D
		if mi.mesh==null:continue
		var xf:=normalizer*_get_relative_xf(mi,inst)
		var nm:=String(mi.name)
		if nm.begins_with("RoofArrow"):
			xf.origin-=arrow_anchor
			for si in mi.mesh.get_surface_count():
				_append_surface_to_st(arrow,mi.mesh,si,xf,Color("F4F5FF") if nm=="RoofArrow" else Color("17202C"),true)
			continue
		if nm.begins_with("Wheel_"):
			if nm.ends_with("_Hub"):continue
			var key:String=wheel_keys.get(nm,"")
			if key.is_empty():continue
			var center:=xf*mi.mesh.get_aabb().get_center()
			var pivot:=Transform3D(Basis.IDENTITY,center)
			var wheel_tire:=SurfaceTool.new();wheel_tire.begin(Mesh.PRIMITIVE_TRIANGLES)
			var wheel_hub:=SurfaceTool.new();wheel_hub.begin(Mesh.PRIMITIVE_TRIANGLES)
			for si in mi.mesh.get_surface_count():
				_append_surface_to_st(tires,mi.mesh,si,xf,Color.WHITE,false)
				_append_surface_to_st(wheel_tire,mi.mesh,si,pivot.affine_inverse()*xf,Color.WHITE,false)
			var hub:=inst.find_child(nm+"_Hub",true,false) as MeshInstance3D
			if hub!=null:
				var hx:=normalizer*_get_relative_xf(hub,inst)
				for si in hub.mesh.get_surface_count():
					_append_surface_to_st(static_paint,hub.mesh,si,hx,Color.WHITE,false)
					_append_surface_to_st(wheel_hub,hub.mesh,si,pivot.affine_inverse()*hx,Color.WHITE,false)
			var wheel:=ArrayMesh.new()
			_commit_surface_to_mesh(wheel,wheel_hub,_get_car_paint_material("blue"))
			_commit_surface_to_mesh(wheel,wheel_tire,_busjam_tire_material("blue"))
			_baked_car_wheel_meshes[key]=wheel
			_baked_car_wheel_transforms[key]=pivot
			continue
		for si in mi.mesh.get_surface_count():
			var mat:=mi.mesh.surface_get_material(si)
			var mat_name:=String(mat.resource_name) if mat!=null else ""
			# Keep the imported sculpted panels intact; distinguish their hardware and glazing
			# inside the same opaque trim batch so details stay readable at mobile scale.
			var is_bumper := nm in ["FrontBumper", "RearBumper"]
			if mat_name.begins_with("Mat_Car_") and not is_bumper:
				_append_surface_to_st(paint,mi.mesh,si,xf,Color.WHITE,false)
				_append_surface_to_st(static_paint,mi.mesh,si,xf,Color.WHITE,false)
			else:
				var col := Color("263951")
				if is_bumper or nm.ends_with("_Bezel") or nm == "FrontGrilleFrame" or nm == "HoodEmblem":
					col = Color(0.65, 0.72, 0.80, 0.86)
				elif nm.begins_with("Headlight"):
					col = Color(0.85, 0.95, 1.0, 0.68)
				elif nm.begins_with("Taillight"):
					col = Color(0.98, 0.21, 0.25, 0.68)
				elif mat_name == "Mat_CarGlass" and nm != "FrontGrilleCore":
					col = Color(0.16, 0.30, 0.46, 0.48)
				_append_surface_to_st(trim,mi.mesh,si,xf,col,true)
	var trim_mat := _get_vintage_polished_trim_material()
	var moving:=ArrayMesh.new()
	_commit_surface_to_mesh(moving,paint,_get_car_paint_material("blue"))
	_commit_surface_to_mesh(moving,trim,trim_mat)
	var parked:=ArrayMesh.new()
	_commit_surface_to_mesh(parked,static_paint,_get_car_paint_material("blue"))
	parked.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,moving.surface_get_arrays(1))
	parked.surface_set_material(1,trim_mat)
	_commit_surface_to_mesh(parked,tires,_busjam_tire_material("blue"))
	var arrow_mesh:=ArrayMesh.new()
	_commit_surface_to_mesh(arrow_mesh,arrow,_get_baked_arrow_clay_material())
	inst.free()
	if moving.get_surface_count()!=2 or parked.get_surface_count()!=3 or _baked_car_wheel_meshes.size()!=4:return false
	_baked_moving_car_mesh=moving
	_baked_static_car_mesh=parked
	_vintage_arrow_mesh=arrow_mesh
	_baked_car_arrow_transform=Transform3D(Basis.IDENTITY,arrow_anchor)
	print("VINTAGE_CAR_BAKED ",parked.get_aabb())
	return true


static func _build_imported_car_meshes() -> bool:
	if _build_vintage_car_meshes():return true
	var packed := _get_packed_model(LEGACY_CAR_MODEL_PATH)
	if packed == null:
		push_error("[BusVisual3D] Racing car GLB missing; using previous car")
		return false
	var inst := packed.instantiate()
	var parts := inst.find_children("*", "MeshInstance3D", true, false)
	if parts.is_empty():
		inst.free()
		return false
	var bounds := AABB()
	var first := true
	for node in parts:
		var mi := node as MeshInstance3D
		var box := _get_relative_xf(mi, inst) * mi.mesh.get_aabb()
		bounds = box if first else bounds.merge(box)
		first = false
	# Uniform scaling preserves the Porsche proportions while matching the coach's
	# footprint, so a car fills its board slot exactly like a bus does.
	var fit := minf(CAR_TARGET_SIZE.x / bounds.size.x, CAR_TARGET_SIZE.z / bounds.size.z)
	var normalizer := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * fit), Vector3.ZERO)
	var paint := SurfaceTool.new()
	paint.begin(Mesh.PRIMITIVE_TRIANGLES)
	var trim := SurfaceTool.new()
	trim.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wheels: Array[MeshInstance3D] = []
	_baked_car_wheel_transforms.clear()
	_baked_car_wheel_meshes.clear()
	for node in parts:
		var mi := node as MeshInstance3D
		if mi.name.begins_with("Wheel_"):
			wheels.append(mi)
			continue
		var xf := normalizer * _get_relative_xf(mi, inst)
		for si in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(si)
			var name_key := mat.resource_name if mat != null else ""
			if name_key in ["Meshesbeat1Mtl", "Meshpart1Mtl"]:
				_append_surface_to_st(paint, mi.mesh, si, xf, Color.WHITE, false)
			elif name_key in ["Meshesrear21Mtl", "Meshesneon11Mtl", "Meshestowhooks1Mtl"] or mi.name in ["Object_8", "Object_9", "Object_11", "Object_17", "Object_18", "Object_20", "Object_21"]:
				_append_car_detail_surface(trim, mi, si, xf, false)
			else:
				var col := Color("3A4556")
				match name_key:
					"Mesheswindows21Mtl": col = Color(0.32, 0.57, 0.76, 0.25)
					"Meshespart11Mtl": col = Color(0.68, 0.75, 0.84, 0.86)
					"21Mtl": col = Color("313C4E")
					"Meshesdash41Mtl": col = Color("384354")
					_: col = Color("323D4D")
				_append_surface_to_st(trim, mi.mesh, si, xf, col, true)
	var moving := ArrayMesh.new()
	_commit_surface_to_mesh(moving, paint, _get_car_paint_material("blue"))
	_commit_surface_to_mesh(moving, trim, _get_car_trim_material())
	if moving.get_surface_count() != 2 or wheels.size() != 4:
		inst.free()
		return false
	# Reuse the imported wheel geometry. Each wheel rotates around its own
	# centre rather than substituting a coach wheel or spinning about the origin.
	var static_trim := SurfaceTool.new()
	static_trim.begin(Mesh.PRIMITIVE_TRIANGLES)
	var body_arrays := moving.surface_get_arrays(1)
	var body_vertices: PackedVector3Array = body_arrays[Mesh.ARRAY_VERTEX]
	var body_normals: PackedVector3Array = body_arrays[Mesh.ARRAY_NORMAL]
	var body_colors: PackedColorArray = body_arrays[Mesh.ARRAY_COLOR]
	var body_indices: PackedInt32Array = body_arrays[Mesh.ARRAY_INDEX]
	for index in body_indices:
		static_trim.set_normal(body_normals[index])
		static_trim.set_color(body_colors[index])
		static_trim.add_vertex(body_vertices[index])
	for mi in wheels:
		var xf := normalizer * _get_relative_xf(mi, inst)
		var centre := xf * mi.mesh.get_aabb().get_center()
		var pivot_xf := Transform3D(Basis.IDENTITY, centre)
		var local_xf := pivot_xf.affine_inverse() * xf
		var wheel := SurfaceTool.new()
		wheel.begin(Mesh.PRIMITIVE_TRIANGLES)
		for si in mi.mesh.get_surface_count():
			_append_car_detail_surface(wheel, mi, si, local_xf, true)
			_append_car_detail_surface(static_trim, mi, si, xf, true)
		var wm := ArrayMesh.new()
		_commit_surface_to_mesh(wm, wheel, _get_car_trim_material())
		_baked_car_wheel_meshes[String(mi.name)] = wm
		_baked_car_wheel_transforms[String(mi.name)] = pivot_xf
	var parked := ArrayMesh.new()
	# Copy the paint arrays directly; body remains identical while moving.
	parked.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, moving.surface_get_arrays(0))
	parked.surface_set_material(0, _get_car_paint_material("blue"))
	_commit_surface_to_mesh(parked, static_trim, _get_car_trim_material())
	_baked_moving_car_mesh = moving
	_baked_static_car_mesh = parked
	_baked_car_arrow_transform = Transform3D(Basis.IDENTITY.scaled(Vector3(0.74, 0.94, 0.69)), Vector3(0.0, bounds.end.y * fit + 0.035, -0.42))
	inst.free()
	return true


static func _build_car_baked_meshes(tire_col: Color, rim_col: Color) -> void:
	var st_paint := SurfaceTool.new()
	st_paint.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_trim_move := SurfaceTool.new()
	st_trim_move.begin(Mesh.PRIMITIVE_TRIANGLES)

	# 5% narrower width than original crossover dimensions cleanly
	const W5 := 0.95

	# 1. Sleek Rounded Toy Compact Crossover Lower Body (+Z forward, centered around z = 0)
	# Rear trunk (-3.31..-1.95 = 1.36m) is 0.85x of front hood (+1.71..+3.31 = 1.60m)
	var lower_slices := [
		_make_rounded_rect_ring(0.86 * W5, 0.54, 0.96, -3.31, 0.22, 0.18),
		_make_rounded_rect_ring(1.08 * W5, 0.46, 1.12, -3.10, 0.26, 0.20),
		_make_rounded_rect_ring(1.18 * W5, 0.43, 1.28, -2.35, 0.28, 0.22),
		_make_rounded_rect_ring(1.20 * W5, 0.42, 1.39, -1.83, 0.30, 0.24),
		_make_rounded_rect_ring(1.20 * W5, 0.42, 1.39, 1.55, 0.30, 0.24),
		_make_rounded_rect_ring(1.16 * W5, 0.44, 1.22, 2.55, 0.28, 0.22),
		_make_rounded_rect_ring(1.04 * W5, 0.48, 1.02, 3.11, 0.24, 0.20),
		_make_rounded_rect_ring(0.80 * W5, 0.58, 0.86, 3.31, 0.18, 0.16),
	]
	_append_loft_slices(st_paint, lower_slices, Color.WHITE, false, true)

	# 2. Sleek Tapered Greenhouse & Smooth Roof Crown (z = -1.98 to +1.71, flat roof -1.60..+0.79)
	var cabin_slices := [
		_make_rounded_rect_ring(0.92 * W5, 1.32, 1.54, -1.98, 0.22, 0.08),
		_make_rounded_rect_ring(0.98 * W5, 1.34, 2.30, -1.60, 0.26, 0.08),
		_make_rounded_rect_ring(0.98 * W5, 1.34, 2.32, 0.79, 0.26, 0.08),
		_make_rounded_rect_ring(1.06 * W5, 1.34, 1.40, 1.71, 0.16, 0.06),
	]
	_append_loft_slices(st_paint, cabin_slices, Color.WHITE, false, true)

	# Painted body-color window pillars splitting side windows cleanly into 3 clearly separated panes
	for sx in [-1.0, 1.0]:
		_append_box_to_st(st_paint, Vector3(sx * 0.96 * W5, 1.81, -0.19), Vector3(0.062 * W5, 0.31, 0.115), Color.WHITE, false)
		_append_box_to_st(st_paint, Vector3(sx * 0.96 * W5, 1.81, -1.08), Vector3(0.062 * W5, 0.31, 0.105), Color.WHITE, false)

	# Same-colour bumper shells and mirror housings share the paint mesh.
	_append_box_to_st(st_paint, Vector3(0.0, 0.54, 3.21), Vector3(0.94 * W5, 0.13, 0.12), Color.WHITE, false)
	_append_box_to_st(st_paint, Vector3(0.0, 0.56, -3.23), Vector3(0.90 * W5, 0.13, 0.11), Color.WHITE, false)
	for sx in [-1.0, 1.0]:
		_append_box_to_st(st_paint, Vector3(sx * 1.24 * W5, 1.44, 1.40), Vector3(0.065 * W5, 0.155, 0.15), Color.WHITE, false)

	# 3. Clean Flush Glass Panes, Silver Bumpers, Recessed Grille & Bright Headlights/Taillights
	var st_car_static_trim := SurfaceTool.new()
	st_car_static_trim.begin(Mesh.PRIMITIVE_TRIANGLES)

	var col_glass := _get_calibrated_trim_color("Windshield_Glass")
	var col_side_glass := _get_calibrated_trim_color("Side_Glass")
	var col_bezel := _get_calibrated_trim_color("Black_Gloss")
	var col_bumper := _get_calibrated_trim_color("Satin_Platinum")
	var col_chassis := _get_calibrated_trim_color("Door_Seam")
	var col_head := _get_calibrated_trim_color("LED_Ice_White")
	var col_tail := _get_calibrated_trim_color("Ruby_LED")

	for st_t in [st_trim_move, st_car_static_trim]:
		# Clean recessed underbody chassis shadow plate (stays strictly inside lower hull width)
		_append_box_to_st(st_t, Vector3(0.0, 0.42, 0.0), Vector3(1.00 * W5, 0.09, 2.86), col_chassis, true)

		# Flush Raked Front Windshield & Sloped Rear Tailgate Glass (tilted directly along cabin slope)
		_append_box_to_st(st_t, Vector3(0.0, 1.85, 1.25), Vector3(0.84 * W5, 0.055, 0.54), col_glass, true, 0.77)
		_append_box_to_st(st_t, Vector3(0.0, 1.82, -1.79), Vector3(0.74 * W5, 0.24, 0.06), col_glass, true, -0.58)

		# 3 Flush Side Windows cleanly framed by body-painted B & C pillars (clearly visible partition)
		for sx in [-1.0, 1.0]:
			_append_box_to_st(st_t, Vector3(sx * 0.986 * W5, 1.80, 0.26), Vector3(0.024 * W5, 0.27, 0.34), col_side_glass, true)
			_append_box_to_st(st_t, Vector3(sx * 0.986 * W5, 1.80, -0.64), Vector3(0.024 * W5, 0.27, 0.33), col_side_glass, true)
			# Body-coloured mirror housing is in the paint mesh; arm and face are trim.
			# Oversized for the clay/toy art style so it reads at the gameplay zoom.
			_append_box_to_st(st_t, Vector3(sx * 1.08 * W5, 1.40, 1.46), Vector3(0.08 * W5, 0.035, 0.045), col_bezel, true)
			_append_box_to_st(st_t, Vector3(sx * 1.24 * W5, 1.44, 1.243), Vector3(0.052 * W5, 0.135, 0.007), col_glass, true)
			_append_box_to_st(st_t, Vector3(sx * 0.986 * W5, 1.80, -1.39), Vector3(0.024 * W5, 0.26, 0.20), col_side_glass, true)

		# Rounded Satin Platinum Front & Rear Bumpers + Compact Front Grille
		_append_box_to_st(st_t, Vector3(0.0, 0.80, 3.26), Vector3(0.50 * W5, 0.14, 0.055), col_bumper, true)
		_append_box_to_st(st_t, Vector3(0.0, 0.80, 3.28), Vector3(0.42 * W5, 0.095, 0.045), col_bezel, true)

		# Crisp Ice-White Headlights & Ruby-Red Taillights
		for sx in [-1.0, 1.0]:
			_append_box_to_st(st_t, Vector3(sx * 0.78 * W5, 0.86, 3.19), Vector3(0.18 * W5, 0.11, 0.08), col_head, true)
			_append_box_to_st(st_t, Vector3(sx * 0.76 * W5, 0.88, -3.21), Vector3(0.18 * W5, 0.10, 0.08), col_tail, true)

	# Moving Car Mesh (Paint + Trim/Glass)
	var car_moving := ArrayMesh.new()
	_commit_surface_to_mesh(car_moving, st_paint, _get_paint_material("blue"))
	_commit_surface_to_mesh(car_moving, st_trim_move, _get_baked_trim_material())
	_baked_moving_car_mesh = car_moving

	# Static Car Mesh = Moving Trim + 4 Compact Tucked Wheels (stay flush with fender skirt for clean silhouette)
	_baked_car_wheel_transforms.clear()
	var wheel_aabb := AABB(Vector3(-0.15 * W5, -0.40, -0.40), Vector3(0.30 * W5, 0.80, 0.80))
	var wheel_coords := {
		"Wheel_L_1": Vector3(-0.92 * W5, 0.42, 2.03),
		"Wheel_R_1": Vector3(0.92 * W5, 0.42, 2.03),
		"Wheel_L_2": Vector3(-0.92 * W5, 0.42, -1.95),
		"Wheel_R_2": Vector3(0.92 * W5, 0.42, -1.95),
	}
	for wn in wheel_coords.keys():
		var w_xf := Transform3D(Basis.IDENTITY, wheel_coords[wn])
		_baked_car_wheel_transforms[wn] = w_xf
		_append_compact_wheel_to_st(st_car_static_trim, wheel_aabb, w_xf, 24, tire_col, rim_col, false)

	var car_static := ArrayMesh.new()
	_commit_surface_to_mesh(car_static, st_paint, _get_paint_material("blue"))
	_commit_surface_to_mesh(car_static, st_car_static_trim, _get_baked_trim_material())
	_baked_static_car_mesh = car_static

	_baked_car_arrow_transform = Transform3D(
		Basis.IDENTITY.scaled(Vector3(0.84, 0.96, 0.78)),
		Vector3(0.0, 2.315, -0.40)
	)


func _build_coach_instance() -> void:
	if _coach_instance != null and is_instance_valid(_coach_instance):
		return
	_ensure_baked_meshes()
	if _baked_static_coach_mesh == null:
		return

	_coach_instance = Node3D.new()
	_coach_instance.name = "CoachModel"
	visual_root.add_child(_coach_instance)

	_front_wheels.clear()
	_rear_wheels.clear()
	_paint_surface_idx = 0

	# Stationary combined mesh (2 draw calls total: Paint, Trim+Wheels)
	var use_car := _is_car_variant and _baked_static_car_mesh != null
	_body_mesh = MeshInstance3D.new()
	_body_mesh.name = "StaticBody"
	_body_mesh.mesh = _baked_static_car_mesh if use_car else _baked_static_coach_mesh
	_body_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_coach_instance.add_child(_body_mesh)

	# Moving body mesh (shown only while vehicle is actively driving)
	_moving_body_mesh = MeshInstance3D.new()
	_moving_body_mesh.name = "MovingBody"
	_moving_body_mesh.mesh = _baked_moving_car_mesh if use_car else _baked_moving_body_mesh
	_moving_body_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_moving_body_mesh.visible = false
	_coach_instance.add_child(_moving_body_mesh)

	_wheels_root = Node3D.new()
	_wheels_root.name = "DynamicWheels"
	_wheels_root.visible = false
	_coach_instance.add_child(_wheels_root)

	if _baked_wheel_mesh != null:
		var wheel_map: Dictionary = _baked_car_wheel_transforms if use_car else _baked_wheel_transforms
		var wheel_names := ["Wheel_L_1", "Wheel_R_1", "Wheel_L_2", "Wheel_R_2"] if use_car or not _busjam_wheel_meshes.is_empty() else ["Wheel_L_1", "Wheel_R_1", "Wheel_L_2", "Wheel_L_3", "Wheel_R_2", "Wheel_R_3"]
		for w_name in wheel_names:
			var wi := MeshInstance3D.new()
			wi.name = w_name
			wi.mesh = _baked_car_wheel_meshes.get(w_name,_baked_wheel_mesh) if use_car else _busjam_wheel_meshes.get(w_name,_baked_wheel_mesh)
			wi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if wheel_map.has(w_name):
				wi.transform = wheel_map[w_name]
			_wheels_root.add_child(wi)
			if w_name == "Wheel_L_1" or w_name == "Wheel_R_1":
				_front_wheels.append(wi)
			else:
				_rear_wheels.append(wi)

	if _baked_arrow_mesh != null:
		var ra := MeshInstance3D.new()
		ra.name = "RoofArrow"
		ra.mesh = _vintage_arrow_mesh if use_car and _vintage_arrow_mesh!=null else (_busjam_arrow_mesh if not use_car and _busjam_arrow_mesh!=null else _baked_arrow_mesh)
		ra.transform = _baked_car_arrow_transform if use_car else _baked_arrow_transform
		ra.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_coach_instance.add_child(ra)
		_roof_arrow_node = ra
		_roof_arrow_outline = null

	_moving_mode = false


func _find_paint_surface_index(mi: MeshInstance3D) -> void:
	_paint_surface_idx = 0
	if mi.mesh == null:
		return
	for s in mi.mesh.get_surface_count():
		var m := mi.mesh.surface_get_material(s)
		if m != null and m.resource_name == "Light_Jade_Metallic":
			_paint_surface_idx = s
			return


static func _get_packed_model(path: String) -> PackedScene:
	if _cached_packed_models.has(path):
		return _cached_packed_models[path]
	if not ResourceLoader.exists(path):
		return null
	var ps := ResourceLoader.load(path) as PackedScene
	if ps != null:
		_cached_packed_models[path] = ps
	return ps


static func _get_paint_material(col_key: String) -> Material:
	if _paint_materials.has(col_key):
		return _paint_materials[col_key]
	if _paint_shader == null:
		_paint_shader = Shader.new()
		_paint_shader.code = """shader_type spatial;
render_mode diffuse_lambert, specular_disabled, fog_disabled;
uniform vec4 albedo_color : source_color = vec4(1.0);
varying vec3 v_mpos;
varying vec3 v_mnorm;
void vertex() {
	v_mpos = VERTEX;
	v_mnorm = normalize(NORMAL);
}
void fragment() {
	vec3 base = albedo_color.rgb;
	float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float inner_rim = smoothstep(0.18, 0.88, 1.0 - ndv);
	float under_ao = mix(0.66, 1.0, smoothstep(0.06, 0.72, v_mpos.y));
	float norm_ao = mix(0.76, 1.05, smoothstep(-0.50, 0.90, v_mnorm.y));
	vec3 rich_core = base * 0.70;
	ALBEDO = clamp(mix(base, rich_core, inner_rim * 0.28) * under_ao * norm_ao, vec3(0.0), vec3(1.5));
	ROUGHNESS = 0.92;
	SPECULAR = 0.0;
}
"""
	var col: Color = busjam_color(col_key)
	if col == Color.WHITE:
		col = COLOR_PALETTE.get(col_key, COLOR_PALETTE["blue"])
	var mat := ShaderMaterial.new()
	mat.shader = _paint_shader
	mat.resource_name = "CoachPaint_%s" % col_key
	mat.set_shader_parameter("albedo_color", col)
	_paint_materials[col_key] = mat
	return mat


static func _get_shared_trim_material(mname: String, src_mat: Material) -> Material:
	if _trim_materials.has(mname):
		return _trim_materials[mname]

	if mname == "Roof_Arrow_White":
		if _arrow_material == null:
			_arrow_material = StandardMaterial3D.new()
			_arrow_material.resource_name = "Roof_Arrow_White"
			_arrow_material.albedo_color = Color("FFFFFF")
			_arrow_material.metallic = 0.0
			_arrow_material.roughness = 0.72
			_arrow_material.metallic_specular = 0.06
			_arrow_material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
			_arrow_material.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT
			_arrow_material.emission_enabled = false
		_trim_materials[mname] = _arrow_material
		return _arrow_material

	var mat := src_mat.duplicate() as StandardMaterial3D
	if mat == null:
		return src_mat
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mat.metallic_specular = 0.0

	match mname:
		"Premium_Satin_Rubber", "Recessed_Tread", "Molded_Sidewall_Ribs":
			mat.albedo_color = Color("262C38")
			mat.metallic = 0.0
			mat.roughness = 0.92
		"Diamond_Cut_Alloy":
			mat.albedo_color = Color("E4EAF2")
			mat.metallic = 0.08
			mat.roughness = 0.76
		"Polished_Rim_Lip":
			mat.albedo_color = Color("F0F5FA")
			mat.metallic = 0.08
			mat.roughness = 0.74
		"Black_Gloss":
			mat.albedo_color = Color("252D3B")
			mat.metallic = 0.0
			mat.roughness = 0.82
		"Satin_Obsidian":
			mat.albedo_color = Color("2D3647")
			mat.metallic = 0.0
			mat.roughness = 0.85
		"Satin_Platinum":
			mat.albedo_color = Color("D4DCE6")
			mat.metallic = 0.05
			mat.roughness = 0.78
		"Dark_Steel":
			mat.albedo_color = Color("525C6B")
			mat.metallic = 0.04
			mat.roughness = 0.82
		"Door_Seam":
			mat.albedo_color = Color("242D3C")
			mat.metallic = 0.0
			mat.roughness = 0.92
		"Side_Glass", "Windshield_Glass":
			mat.albedo_color = Color("2E4260")
			mat.metallic = 0.0
			mat.roughness = 0.72
		"LED_Ice_White":
			mat.albedo_color = Color("FFFFFF")
			mat.metallic = 0.0
			mat.roughness = 0.65
			mat.emission_enabled = false
		"Ruby_LED":
			mat.albedo_color = Color("FF4655")
			mat.metallic = 0.0
			mat.roughness = 0.65
			mat.emission_enabled = false
		"Amber_Lens":
			mat.albedo_color = Color("FF801C")
			mat.metallic = 0.0
			mat.roughness = 0.65
			mat.emission_enabled = false

	_trim_materials[mname] = mat
	return mat


static func _get_arrow_outline_material() -> StandardMaterial3D:
	if _arrow_outline_material == null:
		_arrow_outline_material = StandardMaterial3D.new()
		_arrow_outline_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_arrow_outline_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_arrow_outline_material.albedo_color = Color(0.08, 0.12, 0.22, 0.52)
	return _arrow_outline_material


func set_bus_color(p_color_id: String, p_is_mystery: bool = false) -> void:
	color_id = p_color_id.to_lower()
	is_mystery = p_is_mystery
	if _body_mesh == null:
		return
	var mat_key := "mystery" if is_mystery else color_id
	var mat := _get_car_paint_material(mat_key) if _is_car_variant else _get_paint_material(mat_key)
	_body_mesh.set_surface_override_material(_paint_surface_idx, mat)
	if _moving_body_mesh != null:
		_moving_body_mesh.set_surface_override_material(_paint_surface_idx, mat)
	if (_is_car_variant and _vintage_arrow_mesh!=null) or (not _is_car_variant and not _busjam_wheel_meshes.is_empty()):
		_body_mesh.set_surface_override_material(2,_busjam_tire_material(mat_key))
		for wheel in _front_wheels+_rear_wheels:
			wheel.set_surface_override_material(0,mat)
			wheel.set_surface_override_material(1,_busjam_tire_material(mat_key))
	_last_highlight = 1.0


## Project the roof arrow into the camera-facing plane. Its heading still
## communicates the legal board direction, without perspective foreshortening.
func align_roof_arrow_to_camera(camera: Camera3D, screen_forward: Vector2) -> void:
	if not is_instance_valid(_roof_arrow_node) or not arrow_visible or screen_forward.length_squared() < 0.001:
		return
	var cam_basis := camera.global_basis.orthonormalized()
	var z := (cam_basis.x * screen_forward.x - cam_basis.y * screen_forward.y).normalized()
	var y := cam_basis.z.normalized()
	var x := y.cross(z).normalized()
	# A small presentation tilt reveals the real extruded side wall. The
	# projected heading remains identical, so the directional cue never skews.
	var pitch := deg_to_rad(9.0)
	z = z.rotated(x, pitch)
	y = y.rotated(x, pitch)
	var anchor := _baked_car_arrow_transform if _is_car_variant else _baked_arrow_transform
	var s := global_basis.get_scale() * anchor.basis.get_scale()
	_roof_arrow_node.global_basis = Basis(x * s.x, y * s.y, z * s.z)
	var parent_3d := _roof_arrow_node.get_parent() as Node3D
	# Move ONLY along the viewing ray, so the arrow retains its exact screen
	# position and silhouette. A conservative bound prevents either end of
	# a tilted arrow from disappearing behind the roof, including on cars.
	var anchor_world := parent_3d.to_global(anchor.origin)
	var view_axis := cam_basis.z
	var body_bounds := _body_mesh.mesh.get_aabb()
	var body_center := _body_mesh.to_global(body_bounds.get_center())
	var body_half := body_bounds.size * 0.5
	var body_basis := _body_mesh.global_basis
	var nearest_body := body_center.dot(view_axis) + absf(body_basis.x.dot(view_axis)) * body_half.x + absf(body_basis.y.dot(view_axis)) * body_half.y + absf(body_basis.z.dot(view_axis)) * body_half.z
	var arrow_bounds: AABB = _roof_arrow_node.mesh.get_aabb()
	var arrow_basis := _roof_arrow_node.global_basis
	var arrow_half := arrow_bounds.size * 0.5
	var arrow_center := anchor_world + arrow_basis * arrow_bounds.get_center()
	var backmost_arrow := arrow_center.dot(view_axis) - absf(arrow_basis.x.dot(view_axis)) * arrow_half.x - absf(arrow_basis.y.dot(view_axis)) * arrow_half.y - absf(arrow_basis.z.dot(view_axis)) * arrow_half.z
	_roof_arrow_node.global_position = anchor_world + view_axis * maxf(0.0, nearest_body - backmost_arrow + s.y * 0.035)

func set_arrow_visible(p_vis: bool) -> void:
	arrow_visible = p_vis
	if _roof_arrow_node != null:
		_roof_arrow_node.visible = p_vis
	if _roof_arrow_outline != null:
		_roof_arrow_outline.visible = p_vis


func set_highlight(intensity: float) -> void:
	if is_equal_approx(intensity, _last_highlight) or _body_mesh == null:
		return
	_last_highlight = intensity
	if intensity <= 1.02:
		set_bus_color(color_id, is_mystery)
		return
	var key := "mystery" if is_mystery else color_id
	var base_mat := _get_car_paint_material(key) if _is_car_variant else _get_paint_material(key)
	var boost := clampf((intensity - 1.0) * 0.45, 0.0, 0.28)
	if base_mat is ShaderMaterial:
		var base_sm := base_mat as ShaderMaterial
		if not (_highlight_mat is ShaderMaterial) or (_highlight_mat as ShaderMaterial).shader != base_sm.shader:
			_highlight_mat = base_sm.duplicate() as ShaderMaterial
		var base_col: Color = base_sm.get_shader_parameter("albedo_color")
		(_highlight_mat as ShaderMaterial).set_shader_parameter("albedo_color", base_col.lightened(boost))
	elif base_mat is StandardMaterial3D:
		var base_std := base_mat as StandardMaterial3D
		if not (_highlight_mat is StandardMaterial3D):
			_highlight_mat = base_std.duplicate() as StandardMaterial3D
		(_highlight_mat as StandardMaterial3D).albedo_color = base_std.albedo_color.lightened(boost)
		(_highlight_mat as StandardMaterial3D).emission_enabled = false
	_body_mesh.set_surface_override_material(_paint_surface_idx, _highlight_mat)
	if _moving_body_mesh != null:
		_moving_body_mesh.set_surface_override_material(_paint_surface_idx, _highlight_mat)


func play_boarding_bounce() -> void:
	if _bounce_tween != null and _bounce_tween.is_valid():
		_bounce_tween.kill()
	# Bus_PassengerIn is 8 frames at 60 Hz (0.133333 s).
	# The previous negative bounce was clamped away by the ground constraint.
	# Retrigger from the current pose rather than snapping during rapid boarding.
	var start_height := clampf(_bounce_y, 0.0, 0.045)
	_bounce_tween = create_tween()
	_bounce_tween.tween_method(func(v: float):
		_bounce_y = v
		_apply_visual_root_transform()
	, start_height, 0.045, 3.0 / 60.0).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_bounce_tween.tween_method(func(v: float):
		_bounce_y = v
		_apply_visual_root_transform()
	, 0.045, 0.0, 5.0 / 60.0).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)


func set_vip_pose(altitude_units: float, pitch_rad: float, bank_rad: float) -> void:
	_vip_altitude = altitude_units
	_vip_pitch = pitch_rad
	_vip_bank = bank_rad
	_apply_visual_root_transform()


func set_drift_pose(bank_rad: float) -> void:
	if is_equal_approx(_drift_bank, bank_rad):
		return
	_drift_bank = bank_rad
	_apply_visual_root_transform()


func _apply_visual_root_transform() -> void:
	if visual_root == null:
		return
	var cfg: Dictionary = VARIANT_CONFIGS.get(variant_name, VARIANT_CONFIGS["medium"])
	var u_scale: float = float(cfg.get("uniform_scale", 1.0))
	visual_root.scale = Vector3(u_scale, u_scale, u_scale)
	visual_root.position = Vector3(0.0, maxf(0.0, _vip_altitude + _bounce_y), 0.0)
	visual_root.rotation = Vector3(_vip_pitch + _blocked_pitch, MODEL_FORWARD_YAW_OFFSET, _vip_bank + _drift_bank)


func _set_moving_mode(active: bool) -> void:
	if _moving_mode == active:
		return
	_moving_mode = active
	if _body_mesh != null:
		_body_mesh.visible = not active
	if _moving_body_mesh != null:
		_moving_body_mesh.visible = active
	if _wheels_root != null:
		_wheels_root.visible = active


func update_motion(delta: float, world_pos: Vector3, yaw_rad: float, is_moving: bool) -> void:
	if not _has_prev_pose:
		_has_prev_pose = true
		_prev_world_pos = world_pos
		_prev_yaw = yaw_rad
		_set_moving_mode(false)
		return

	if not is_moving and absf(_steer_rad) < 0.005:
		_prev_world_pos = world_pos
		_prev_yaw = yaw_rad
		_set_moving_mode(false)
		return

	_set_moving_mode(true)

	var disp := world_pos - _prev_world_pos
	disp.y = 0.0
	# Godot forward direction at yaw_rad is (-sin(yaw_rad), 0, -cos(yaw_rad))
	var fwd := Vector3(-sin(yaw_rad), 0.0, -cos(yaw_rad))
	var signed_dist: float = disp.dot(fwd)

	var eff_radius: float = maxf(0.05, WHEEL_RADIUS * scale.y)
	if absf(signed_dist) > 0.0005:
		# Inside VisualRoot (rotated PI around Y), GLB +Z is forward -> positive X rotation rolls forward
		_wheel_spin_rad = fmod(_wheel_spin_rad + (signed_dist / eff_radius), TAU)

	var target_steer := 0.0
	if delta > 0.0001 and absf(signed_dist) > 0.001:
		var yaw_delta := angle_difference(_prev_yaw, yaw_rad)
		var yaw_rate := yaw_delta / delta
		var dir_sign := 1.0 if signed_dist >= 0.0 else -1.0
		target_steer = clampf(yaw_rate * 0.14 * dir_sign, -0.46, 0.46)

	var blend := clampf(delta * 14.0, 0.0, 1.0)
	_steer_rad = lerpf(_steer_rad, target_steer, blend)

	for fw in _front_wheels:
		if is_instance_valid(fw):
			fw.rotation = Vector3(_wheel_spin_rad, _steer_rad, 0.0)
	for rw in _rear_wheels:
		if is_instance_valid(rw):
			rw.rotation = Vector3(_wheel_spin_rad, 0.0, 0.0)

	_prev_world_pos = world_pos
	_prev_yaw = yaw_rad


# Offline startup cache: the procedural builders remain the fallback.
static func export_startup_bake() -> Dictionary:
	return {
		"_paint_materials": _paint_materials,
		"_trim_materials": _trim_materials,
		"_arrow_material": _arrow_material,
		"_arrow_outline_material": _arrow_outline_material,
		"_baked_trim_mat": _baked_trim_mat,
		"_paint_shader": _paint_shader,
		"_trim_shader": _trim_shader,
		"_car_paint_shader": _car_paint_shader,
		"_car_trim_mat": _car_trim_mat,
		"_baked_arrow_clay_mat": _baked_arrow_clay_mat,
		"_baked_glass_mat": _baked_glass_mat,
		"_baked_static_coach_mesh": _baked_static_coach_mesh,
		"_baked_moving_body_mesh": _baked_moving_body_mesh,
		"_baked_static_car_mesh": _baked_static_car_mesh,
		"_baked_moving_car_mesh": _baked_moving_car_mesh,
		"_baked_wheel_mesh": _baked_wheel_mesh,
		"_baked_arrow_mesh": _baked_arrow_mesh,
		"_busjam_arrow_mesh": _busjam_arrow_mesh,
		"_vintage_arrow_mesh": _vintage_arrow_mesh,
		"_vintage_polish_version": VINTAGE_POLISH_VERSION,
		"_busjam_wheel_meshes": _busjam_wheel_meshes,
		"_baked_wheel_transforms": _baked_wheel_transforms,
		"_baked_car_wheel_meshes": _baked_car_wheel_meshes,
		"_baked_car_wheel_transforms": _baked_car_wheel_transforms,
		"_baked_arrow_transform": _baked_arrow_transform,
		"_baked_car_arrow_transform": _baked_car_arrow_transform,
	}

static func install_startup_bake(data: Dictionary) -> bool:
	for key in ["_paint_materials", "_trim_materials", "_arrow_material", "_arrow_outline_material", "_baked_trim_mat", "_paint_shader", "_trim_shader", "_car_paint_shader", "_car_trim_mat", "_baked_arrow_clay_mat", "_baked_glass_mat", "_baked_static_coach_mesh", "_baked_moving_body_mesh", "_baked_static_car_mesh", "_baked_moving_car_mesh", "_baked_wheel_mesh", "_baked_arrow_mesh", "_baked_wheel_transforms", "_baked_car_wheel_meshes", "_baked_car_wheel_transforms", "_baked_arrow_transform", "_baked_car_arrow_transform"]:
		if not data.has(key): return false
	_paint_materials = data["_paint_materials"]
	_trim_materials = data["_trim_materials"]
	_arrow_material = data["_arrow_material"]
	_arrow_outline_material = data["_arrow_outline_material"]
	_baked_trim_mat = data["_baked_trim_mat"]
	_paint_shader = data["_paint_shader"]
	_trim_shader = data["_trim_shader"]
	_car_paint_shader = data["_car_paint_shader"]
	_car_trim_mat = data["_car_trim_mat"]
	_baked_arrow_clay_mat = data["_baked_arrow_clay_mat"]
	_baked_glass_mat = data["_baked_glass_mat"]
	_baked_static_coach_mesh = data["_baked_static_coach_mesh"]
	_baked_moving_body_mesh = data["_baked_moving_body_mesh"]
	_baked_static_car_mesh = data["_baked_static_car_mesh"]
	_baked_moving_car_mesh = data["_baked_moving_car_mesh"]
	_baked_wheel_mesh = data["_baked_wheel_mesh"]
	_baked_arrow_mesh = data["_baked_arrow_mesh"]
	_busjam_arrow_mesh=data.get("_busjam_arrow_mesh")
	_vintage_arrow_mesh=data.get("_vintage_arrow_mesh")
	_busjam_wheel_meshes=data.get("_busjam_wheel_meshes",{})
	_baked_wheel_transforms = data["_baked_wheel_transforms"]
	_baked_car_wheel_meshes = data["_baked_car_wheel_meshes"]
	_baked_car_wheel_transforms = data["_baked_car_wheel_transforms"]
	_baked_arrow_transform = data["_baked_arrow_transform"]
	_baked_car_arrow_transform = data["_baked_car_arrow_transform"]
	if _vintage_arrow_mesh==null or int(data.get("_vintage_polish_version", 0)) != VINTAGE_POLISH_VERSION:
		_car_paint_shader = null
		for key in _paint_materials.keys():
			if String(key).begins_with("car:"):_paint_materials.erase(key)
		if not _build_vintage_car_meshes():return false
	_baked_meshes_ready = _baked_static_coach_mesh != null and _baked_static_car_mesh != null
	return _baked_meshes_ready
