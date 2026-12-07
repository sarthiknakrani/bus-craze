extends Node
class_name CarJamStage3D

## Synchronized 3D Presentation Layer for CarJamLevel.
## Renders the 3D environment (screenshot_3d_background.glb + per-level 3D queue tracks)
## and real 3D BusVisual3D models through a unified elevated orthographic Camera3D.
## Uses smart dirty-frame SubViewport updates + shadow proxies for smooth 60+ FPS performance.

const BusVisual3DScene := preload("res://scenes/gameplay/bus_visual_3d.tscn")
const BusVisual3DClass := preload("res://scripts/gameplay/bus_visual_3d.gd")
const PassengerVisual3DClass := preload("res://scripts/gameplay/passenger_visual_3d.gd")
const BG_MODEL_PATH := "res://assets/models/screenshot_3d_background.glb"

# 3D passenger layout calibrated strictly inside inside-curb road bounds across L1..L6
# Reference passenger width 0.1516, calibrated through bay pitch 0.442 -> 1.46.
# Uniform scaling preserves the existing model's proportions.
# Retain the validated logical lane envelope; the larger visible crowd
# uses the explicitly requested 1.5x visual size without changing road or bus sizes.
const PASSENGER_PACKING_SCALE: float = 1.05 * (0.1516 * 1.46 / 0.442) / PassengerVisual3DClass.GLB_WIDTH
const PASSENGER_3D_SCALE: float = PASSENGER_PACKING_SCALE * 1.05 * 1.5
const PASSENGER_LANE_SPACING_3D: float = 0.42
const PASSENGER_HEAD_DIAMETER: float = 0.484
const PASSENGER_HEAD_DEPTH: float = 0.4674
const PASSENGER_QUEUE_Y_L1: float = 0.000
const PASSENGER_QUEUE_Y_CUSTOM: float = 0.042

# Elevated angled 3D view: 62 deg pitch down from horizontal
const CAMERA_PITCH_DEG: float = 62.0
const CAMERA_DISTANCE: float = 45.0
const CAMERA_TARGET := Vector3(0.0, 0.0, -1.55)
const BASE_ORTHO_WIDTH: float = 15.7
const CANONICAL_2D_BUS_LENGTH: float = 96.14 * 0.80  # 20% smaller buses/cars cleanly on board & parking bays

# Background layout constants measured from screenshot_3d_background.glb
const BG_BAY_ANGLE_DEG: float = -20.22
const BG_PUZZLE_FLOOR_Y: float = -0.015
const BG_APRON_Y: float = 0.004
const DZ_UPPER: float = -1.15 # Shifts upper track, passengers, feeders & upper bushes ~26 px upward (390x844 ref)
const DZ_PARKING: float = -1.32 # Shifts parking road, bays, threshold & light-gray top up to reduce gap cleanly
const TRACK_SCALE_MULT: float = 0.90 # 10% track size reduction across Level 1..6
const L1_TRACK_PIVOT := Vector3(0.03, 0.0, -7.45 + DZ_PARKING)
const BG_OVAL_CENTER := Vector3(0.03, 0.0, L1_TRACK_PIVOT.z + ((-10.77 + DZ_UPPER) - L1_TRACK_PIVOT.z) * TRACK_SCALE_MULT)
const BG_OVAL_RX: float = 3.84 * TRACK_SCALE_MULT
const BG_OVAL_RZ: float = 2.31 * TRACK_SCALE_MULT
const PROC_ROAD_HW: float = 0.98 * TRACK_SCALE_MULT
# Shared curb trim only: never changes road surface or passenger path width.
const CURB_TRIM_SCALE: float = 0.85

# Compact parking bays (-10% size, 8 slots) matching original -20.22 deg (\) slant
const BAY_SPACING_3D: float = 1.46 # Wider gaps; individual bay dimensions remain unchanged.
const BAY_WIDTH_3D: float = 1.008 * 1.05
const BAY_LENGTH_3D: float = 1.89 * 1.05
const BAY_CENTER_Z: float = -5.181818 + DZ_PARKING

static var _cached_bg_meshes: Dictionary = {} # node_name -> ArrayMesh
static var _cached_glb_curb_grid: Dictionary = {} # Vector2i -> Array[[pos2d, tang2d]]
static var _cached_glb_curb_ready: bool = false
static var _cached_apron_curbs: Dictionary = {} # node_name -> ArrayMesh (z >= -7.30 only)
static var _cached_apron_grass: Dictionary = {} # node_name -> ArrayMesh (z >= -8.85 only for L2..6 under MeadowCover)
static var _cached_bg_mats: Dictionary = {} # mat_name -> StandardMaterial3D
static var _cached_grass_tex: ImageTexture = null
const GardenTheme = preload("res://scripts/gameplay/garden_theme_profile.gd")
static var _garden_theme_materials: Dictionary = {}
var active_garden_theme_id: String = "rose"

static var _cached_puzzle_floor_tex: ImageTexture = null
static var _cached_level_tracks: Dictionary = {} # level_id -> Dictionary of meshes & 3D splines
static var _cached_level_garden: Dictionary = {} # level_id -> Dictionary of batched park pathway/bush/flower meshes
static var _cached_plus_pedestal_mesh: ArrayMesh = null
static var _cached_plus_pedestal_mat: StandardMaterial3D = null
static var _cached_vip_text_3d_mesh: ArrayMesh = null
static var _cached_bay_state_meshes: Dictionary = {} # state_key -> ArrayMesh (Floor+CurbSide+CurbTop+Stop merged)
static var _cached_bay_vcol_mat: StandardMaterial3D = null
static var _cached_bus_shadow_mesh: QuadMesh = null
static var _cached_bus_shadow_mat: StandardMaterial3D = null
static var _cached_bg_packed: PackedScene = null

var sub_viewport: SubViewport
var display_sprite: Sprite2D
var world_3d_root: Node3D
var camera_3d: Camera3D
var sun_light: DirectionalLight3D
var fill_light: DirectionalLight3D
var world_env: WorldEnvironment
var bg_root: Node3D
var buses_root: Node3D
var passengers_root: Node3D

var _gl_queue_asphalt: MeshInstance3D = null
var _gl_grass_details: Array[Node3D] = []
var _gl_curb_nodes: Array[MeshInstance3D] = []
var _gl_grass_nodes: Array[MeshInstance3D] = []
var _meadow_cover: MeshInstance3D = null
var _custom_track_root: Node3D = null
var _custom_garden_root: Node3D = null
var _l1_garden_root: Node3D = null
var _l1_throat_ext: Node3D = null
var _premium_bays_root: Node3D = null
var _bay_3d_slots: Array[Dictionary] = []
var _bay_slot_states: Dictionary = {} # int slot_id -> [unlocked, state, is_plus]

var _active_track_level_id: int = 1
var _active_loop_3d: Array[Vector3] = []
# Measured Level 1 ellipse length in ground units, not projected pixels.
const REFERENCE_LOOP_GROUND_LENGTH := 17.66
var active_loop_ground_length: float = REFERENCE_LOOP_GROUND_LENGTH

var _active_feeder_left_3d: Array[Vector3] = []
var _active_feeder_right_3d: Array[Vector3] = []
var _active_feeder_main_3d: Array[Vector3] = []
var _active_feeder_center_3d: Array[Vector3] = []

var _bus_nodes: Dictionary = {} # int vehicle_id -> BusVisual3D
var _bus_contact_shadow_mm: MultiMeshInstance3D = null
var _bus_shadows_scratch: Array[Transform3D] = []
var _bus_shadow_dirty: bool = true
var _prev_bus_state: Dictionary = {} # vid -> Array snapshot for dirty detection
var _prev_bus_local: Dictionary = {} # vid -> [position, rotation, scale, vip_alt_px, hl, want_arrow, visible, color_id, is_mystery, in_park, dispatched, bounce]
var _bus_layout_dirty: bool = true
var _last_canvas_xf: Transform2D = Transform2D.IDENTITY
var _pass_color_batches: Dictionary = {} # String color_id -> Array[MultiMeshInstance3D] (6 parts + 1 idle merged at index 6)
var _pass_contact_shadow_mm: MultiMeshInstance3D = null
var _pass_sun_shadow_mm: MultiMeshInstance3D = null
var _pass_stage_epoch: int = 1
var _prev_pass_signature: int = -1
var _scratch_part_xforms: Array[Transform3D] = []
var _pass_color_scratch: Dictionary = {} # color_id -> [Array[Transform3D] x 7] reused across frames
var _pass_contact_shadows_scratch: Array[Transform3D] = []

# Per-frame cached orthographic projection vectors (eliminates 200+ redundant camera Basis math ops per frame)
var _cam_proj_vp_sz: Vector2 = Vector2.ZERO
var _cam_proj_zero_ground: Vector3 = Vector3.ZERO
var _cam_proj_px_dx: Vector3 = Vector3.ZERO
var _cam_proj_px_dy: Vector3 = Vector3.ZERO
var _cam_proj_ray_dir_norm_y: Vector3 = Vector3.ZERO
var _cam_proj_valid: bool = false
var _bg_markers: Dictionary = {} # String name -> Vector3 local pos
var _has_bg_glb: bool = false
var _last_vp_size: Vector2 = Vector2.ZERO
var _supersample: float = 1.0
var _dirty_frames: int = 3
# Preserve native pixel density first, and retain edge AA in every tier.
# Sustained GPU pressure can reduce resolution modestly without jagged curbs.
const REA_RENDER_RATIOS := [1.0, 1.0, 0.96, 0.92, 0.90, 0.88, 0.85]
const REA_AA_ENABLED := [true, true, true, true, true, true, true]
var _rea_quality_tier: int = 1
var _rea_quality_elapsed: float = 0.0
var _rea_quality_frames: int = 0
var _rea_quality_low_windows: int = 0
var _rea_quality_high_windows: int = 0
var _rea_low_quality: bool = false
var _rea_idle_clock: float = 0.0

func _rea_apply_quality_tier(tier: int) -> void:
	_rea_quality_tier = clampi(tier, 0, REA_RENDER_RATIOS.size() - 1)
	_rea_low_quality = _rea_quality_tier >= 4
	if sub_viewport != null:
		sub_viewport.msaa_3d = Viewport.MSAA_2X if REA_AA_ENABLED[_rea_quality_tier] else Viewport.MSAA_DISABLED
		if _last_vp_size.x > 1.0 and _last_vp_size.y > 1.0:
			update_viewport_size(_last_vp_size)
		mark_dirty(3)

func _rea_evaluate_quality_window(fps: float) -> void:
	_rea_quality_low_windows = _rea_quality_low_windows + 1 if fps < 49.0 else 0
	_rea_quality_high_windows = _rea_quality_high_windows + 1 if fps >= 57.0 else 0
	if _rea_quality_low_windows >= 4 and _rea_quality_tier < REA_RENDER_RATIOS.size() - 1:
		_rea_quality_low_windows = 0
		_rea_apply_quality_tier(_rea_quality_tier + 1)
	elif _rea_quality_high_windows >= 5 and _rea_quality_tier > 1:
		_rea_quality_high_windows = 0
		_rea_apply_quality_tier(_rea_quality_tier - 1)

func _rea_update_quality(delta: float) -> void:
	if delta <= 0.0 or DisplayServer.get_name()=="headless":
		return
	_rea_quality_elapsed += delta
	_rea_quality_frames += 1
	if _rea_quality_elapsed < 1.5:
		return
	var fps := float(_rea_quality_frames) / _rea_quality_elapsed
	_rea_quality_elapsed = 0.0
	_rea_quality_frames = 0
	_rea_evaluate_quality_window(fps)

func setup(parent_level: Node2D) -> void:
	sub_viewport = SubViewport.new()
	sub_viewport.name = "Bus3DViewport"
	sub_viewport.transparent_bg = false
	sub_viewport.own_world_3d = true
	sub_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	sub_viewport.msaa_3d = Viewport.MSAA_2X
	sub_viewport.size = Vector2i(468, 1012)
	parent_level.add_child(sub_viewport)

	world_3d_root = Node3D.new()
	world_3d_root.name = "World3D"
	world_3d_root.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	sub_viewport.add_child(world_3d_root)

	_setup_lighting_and_env()
	_setup_camera()
	_setup_background_glb()

	buses_root = Node3D.new()
	buses_root.name = "Buses3D"
	buses_root.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	world_3d_root.add_child(buses_root)
	_setup_bus_contact_shadows()

	passengers_root = Node3D.new()
	passengers_root.name = "Passengers3D"
	passengers_root.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	world_3d_root.add_child(passengers_root)
	_setup_passenger_shadow_multimeshes()

	display_sprite = Sprite2D.new()
	display_sprite.name = "Bus3DLayer"
	display_sprite.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	display_sprite.centered = false
	display_sprite.z_as_relative = false
	display_sprite.z_index = -5
	display_sprite.texture = sub_viewport.get_texture()
	display_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	parent_level.add_child(display_sprite)
	mark_dirty(4)


func mark_dirty(frames: int = 2) -> void:
	_dirty_frames = maxi(_dirty_frames, frames)
	if sub_viewport != null and sub_viewport.render_target_update_mode != SubViewport.UPDATE_ONCE:
		sub_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func has_background_glb() -> bool:
	return _has_bg_glb


func _setup_lighting_and_env() -> void:
	world_env = WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("DCE3EE")

	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("F8FBFF")
	env.ambient_light_energy = 0.54
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED

	# Clean bright balanced toy-studio lighting (matte diorama colors + soft sculptural shading)
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.tonemap_exposure = 1.0
	env.glow_enabled = false
	env.adjustment_enabled = false
	world_env.environment = env
	world_3d_root.add_child(world_env)

	sun_light = DirectionalLight3D.new()
	sun_light.name = "KeySunLight"
	sun_light.light_color = Color("FFFDF8")
	sun_light.light_energy = 0.44
	sun_light.rotation_degrees = Vector3(-76.0, 0.0, 0.0)
	# Disable expensive real-time PCF shadow map pass in GL Compatibility; lightweight baked ground contact shadows are used instead
	sun_light.shadow_enabled = false
	world_3d_root.add_child(sun_light)

	fill_light = DirectionalLight3D.new()
	fill_light.name = "CoolFillLight"
	fill_light.light_color = Color("EDF4FF")
	fill_light.light_energy = 0.22
	fill_light.rotation_degrees = Vector3(-50.0, 180.0, 0.0)
	fill_light.shadow_enabled = false
	world_3d_root.add_child(fill_light)


func _setup_camera() -> void:
	camera_3d = Camera3D.new()
	camera_3d.name = "GameplayCamera3D"
	camera_3d.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera_3d.size = 33.5
	camera_3d.near = 1.0
	camera_3d.far = 120.0
	camera_3d.keep_aspect = Camera3D.KEEP_HEIGHT
	var rad_pitch := deg_to_rad(CAMERA_PITCH_DEG)
	camera_3d.position = CAMERA_TARGET + Vector3(0.0, CAMERA_DISTANCE * sin(rad_pitch), CAMERA_DISTANCE * cos(rad_pitch))
	camera_3d.rotation_degrees = Vector3(-CAMERA_PITCH_DEG, 0.0, 0.0)
	world_3d_root.add_child(camera_3d)


func _setup_background_glb() -> void:
	if _cached_bg_packed == null:
		if not ResourceLoader.exists(BG_MODEL_PATH):
			push_warning("[CarJamStage3D] Background GLB not found: %s" % BG_MODEL_PATH)
			return
		_cached_bg_packed = ResourceLoader.load(BG_MODEL_PATH) as PackedScene
	var packed := _cached_bg_packed
	if packed == null:
		push_warning("[CarJamStage3D] Failed to load background GLB: %s" % BG_MODEL_PATH)
		return

	bg_root = packed.instantiate() as Node3D
	if bg_root == null:
		return
	bg_root.name = "Background3D"
	world_3d_root.add_child(bg_root)
	_has_bg_glb = true

	_bg_markers.clear()
	var marker_names := [
		"PuzzleCenter", "QueueExit", "QueueEntry"
	]
	for m_name in marker_names:
		var m_node := bg_root.find_child(m_name, true, false) as Node3D
		if m_node != null:
			var pos: Vector3 = m_node.position
			if m_name == "QueueEntry":
				pos.z += DZ_UPPER
			elif m_name == "QueueExit":
				pos.z += DZ_PARKING
			_bg_markers[m_name] = pos
	_bg_markers["VIP"] = Vector3(-3.5 * BAY_SPACING_3D, 0.0, BAY_CENTER_Z)
	for bi in range(1, 8):
		_bg_markers["Bay_%02d" % bi] = Vector3((-3.5 + float(bi)) * BAY_SPACING_3D, 0.0, BAY_CENTER_Z)

	_gl_curb_nodes.clear()
	_gl_grass_nodes.clear()
	_gl_grass_details.clear()
	_prepare_background_meshes(bg_root)
	_build_side_wing_extensions()
	_build_meadow_cover_and_custom_root()
	_build_l1_throat_extension()
	_build_premium_3d_parking_bays()


func _build_l1_throat_extension() -> void:
	_l1_throat_ext = Node3D.new()
	_l1_throat_ext.name = "L1ThroatExtension"
	var z_top := L1_TRACK_PIVOT.z + ((-7.52 + DZ_UPPER) - L1_TRACK_PIVOT.z) * TRACK_SCALE_MULT - 0.12
	var z_bot := -7.25 + DZ_PARKING
	var z_tuck := z_bot + 0.35
	if z_bot > z_top + 0.01:
		var st_road := SurfaceTool.new(); st_road.begin(Mesh.PRIMITIVE_TRIANGLES)
		var st_base := SurfaceTool.new(); st_base.begin(Mesh.PRIMITIVE_TRIANGLES)
		var st_bevel := SurfaceTool.new(); st_bevel.begin(Mesh.PRIMITIVE_TRIANGLES)
		var st_top := SurfaceTool.new(); st_top.begin(Mesh.PRIMITIVE_TRIANGLES)
		var rw := 1.14 * TRACK_SCALE_MULT
		var rx0 := L1_TRACK_PIVOT.x - rw
		var rx1 := L1_TRACK_PIVOT.x + rw
		var z_mid_l1 := z_bot - 0.14
		_append_double_sided_quad(
			st_road,
			Vector3(rx0, 0.001, z_top),
			Vector3(rx1, 0.001, z_top),
			Vector3(rx1, 0.001, z_mid_l1),
			Vector3(rx0, 0.001, z_mid_l1),
			Vector3.UP
		)
		_append_double_sided_quad(
			st_road,
			Vector3(rx0, 0.001, z_mid_l1),
			Vector3(rx1, 0.001, z_mid_l1),
			Vector3(rx1, -0.002, z_tuck),
			Vector3(rx0, -0.002, z_tuck),
			Vector3.UP
		)
		# Match exact GLB QueueAndApronCurbs height profile (y = 0.0 .. 0.135) seamlessly at -10% width
		for sx in [-1.0, 1.0]:
			var cx: float = L1_TRACK_PIVOT.x + sx * 1.32 * TRACK_SCALE_MULT
			var z0: float = z_top + 0.02
			var z1: float = z_bot
			if z1 > z0 + 0.005:
				var bw := 0.042 * CURB_TRIM_SCALE
				var tw := 0.030 * CURB_TRIM_SCALE
				var bi0 := Vector3(cx - bw, 0.000, z0); var bi1 := Vector3(cx - bw, 0.000, z1)
				var bo0 := Vector3(cx + bw, 0.000, z0); var bo1 := Vector3(cx + bw, 0.000, z1)
				var mi0 := Vector3(cx - bw, 0.055 * CURB_TRIM_SCALE, z0); var mi1 := Vector3(cx - bw, 0.055 * CURB_TRIM_SCALE, z1)
				var mo0 := Vector3(cx + bw, 0.055 * CURB_TRIM_SCALE, z0); var mo1 := Vector3(cx + bw, 0.055 * CURB_TRIM_SCALE, z1)
				var ti0 := Vector3(cx - tw, 0.105 * CURB_TRIM_SCALE, z0); var ti1 := Vector3(cx - tw, 0.105 * CURB_TRIM_SCALE, z1)
				var to0 := Vector3(cx + tw, 0.105 * CURB_TRIM_SCALE, z0); var to1 := Vector3(cx + tw, 0.105 * CURB_TRIM_SCALE, z1)
				var hi0 := Vector3(cx - tw, 0.135 * CURB_TRIM_SCALE, z0); var hi1 := Vector3(cx - tw, 0.135 * CURB_TRIM_SCALE, z1)
				var ho0 := Vector3(cx + tw, 0.135 * CURB_TRIM_SCALE, z0); var ho1 := Vector3(cx + tw, 0.135 * CURB_TRIM_SCALE, z1)
				_append_double_sided_quad(st_base, bo0, mo0, mo1, bo1, Vector3.RIGHT)
				_append_double_sided_quad(st_base, bi0, bi1, mi1, mi0, Vector3.LEFT)
				_append_double_sided_quad(st_bevel, mo0, to0, to1, mo1, Vector3(1, 1, 0).normalized())
				_append_double_sided_quad(st_bevel, mi0, mi1, ti1, ti0, Vector3(-1, 1, 0).normalized())
				_append_double_sided_quad(st_top, to0, ho0, ho1, to1, Vector3.RIGHT)
				_append_double_sided_quad(st_top, ti0, ti1, hi1, hi0, Vector3.LEFT)
				_append_double_sided_quad(st_top, hi0, hi1, ho1, ho0, Vector3.UP)
		for spec in [
			{"name": "L1ThroatAsphalt", "mesh": st_road.commit(), "mat": _get_named_bg_mat("QueueAsphalt")},
			{"name": "L1ThroatCurbBase", "mesh": st_base.commit(), "mat": _get_named_bg_mat("CurbBase")},
			{"name": "L1ThroatCurbBevel", "mesh": st_bevel.commit(), "mat": _get_named_bg_mat("CurbBevel")},
			{"name": "L1ThroatCurbTop", "mesh": st_top.commit(), "mat": _get_named_bg_mat("CurbTop")},
		]:
			if spec["mesh"] != null and spec["mesh"].get_surface_count() > 0:
				var mi := MeshInstance3D.new()
				mi.name = spec["name"]
				mi.mesh = spec["mesh"]
				mi.material_override = spec["mat"]
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				_l1_throat_ext.add_child(mi)
	bg_root.add_child(_l1_throat_ext)


static func _get_bay_3d_mat(key: String) -> StandardMaterial3D:
	var cache_key := "Bay3D_%s" % key
	if _cached_bg_mats.has(cache_key):
		return _cached_bg_mats[cache_key]
	var sm := StandardMaterial3D.new()
	sm.resource_name = cache_key
	var col := Color.WHITE
	var rough := 0.56
	var spec := 0.18
	var metal := 0.0
	match key:
		"FloorVip":
			col = Color("46371F"); rough = 0.85; spec = 0.05
		"FloorOpen":
			col = Color("3B4254"); rough = 0.86; spec = 0.05
		"FloorActive":
			col = Color("2F454A"); rough = 0.84; spec = 0.06
		"FloorLocked":
			col = Color("4D5468"); rough = 0.88; spec = 0.04
		"CurbTopVip":
			col = Color("FFD44F"); rough = 0.40; spec = 0.28; metal = 0.15
		"CurbSideVip":
			col = Color("C48316"); rough = 0.48; spec = 0.22; metal = 0.12
		"CurbTopOpen":
			col = Color("F3F6FC"); rough = 0.48; spec = 0.20
		"CurbSideOpen":
			col = Color("8F9DB5"); rough = 0.60; spec = 0.12
		"CurbTopLocked":
			col = Color("9DA7BD"); rough = 0.62; spec = 0.10
		"CurbSideLocked":
			col = Color("667087"); rough = 0.72; spec = 0.06
		"StopVip":
			col = Color("FFE066"); rough = 0.38; spec = 0.26; metal = 0.12
		"StopFree":
			col = Color("F7BA34"); rough = 0.44; spec = 0.22
		"StopActive":
			col = Color("3CE866"); rough = 0.42; spec = 0.24
		"StopLocked":
			col = Color("7D879E"); rough = 0.65; spec = 0.08
		"PlusCollar":
			col = Color("F4F8FF"); rough = 0.46; spec = 0.18
		"PlusSkirt":
			col = Color("198637"); rough = 0.54; spec = 0.16
		"PlusTop":
			col = Color("37E562"); rough = 0.44; spec = 0.22
		"PlusCrossTop":
			col = Color("FFFFFF"); rough = 0.42; spec = 0.18
		"PlusCrossSide":
			col = Color("D4E0EE"); rough = 0.56; spec = 0.12
		"PlusShadow":
			col = Color("262B38"); rough = 0.95; spec = 0.0
	sm.albedo_color = col
	sm.metallic = metal
	sm.roughness = rough
	sm.metallic_specular = spec
	sm.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX if spec > 0.02 else BaseMaterial3D.SPECULAR_DISABLED
	sm.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT
	sm.disable_fog = true
	_cached_bg_mats[cache_key] = sm
	return sm


static func _get_plus_pedestal_mat() -> StandardMaterial3D:
	if _cached_plus_pedestal_mat == null:
		_cached_plus_pedestal_mat = StandardMaterial3D.new()
		_cached_plus_pedestal_mat.resource_name = "PlusPedestalBaked"
		_cached_plus_pedestal_mat.vertex_color_use_as_albedo = true
		_cached_plus_pedestal_mat.vertex_color_is_srgb = true
		_cached_plus_pedestal_mat.albedo_color = Color.WHITE
		_cached_plus_pedestal_mat.metallic = 0.0
		_cached_plus_pedestal_mat.roughness = 0.72
		_cached_plus_pedestal_mat.metallic_specular = 0.08
		_cached_plus_pedestal_mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		_cached_plus_pedestal_mat.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT
		_cached_plus_pedestal_mat.disable_fog = true
	return _cached_plus_pedestal_mat


static func _append_colored_octagon_disc(st: SurfaceTool, center: Vector3, r_bot: float, r_top: float, y0: float, y1: float, col: Color) -> void:
	var sides := 8
	for i in range(sides):
		var a0 := (float(i) / float(sides)) * TAU + PI / 8.0
		var a1 := (float(i + 1) / float(sides)) * TAU + PI / 8.0
		var b0 := center + Vector3(cos(a0) * r_bot, y0, sin(a0) * r_bot)
		var b1 := center + Vector3(cos(a1) * r_bot, y0, sin(a1) * r_bot)
		var t0 := center + Vector3(cos(a0) * r_top, y1, sin(a0) * r_top)
		var t1 := center + Vector3(cos(a1) * r_top, y1, sin(a1) * r_top)
		var tc := center + Vector3(0.0, y1, 0.0)
		var n_side := Vector3(cos((a0 + a1) * 0.5), 0.35, sin((a0 + a1) * 0.5)).normalized()
		st.set_color(col); st.set_normal(n_side); st.add_vertex(b0)
		st.set_color(col); st.set_normal(n_side); st.add_vertex(t0)
		st.set_color(col); st.set_normal(n_side); st.add_vertex(t1)
		st.set_color(col); st.set_normal(n_side); st.add_vertex(b0)
		st.set_color(col); st.set_normal(n_side); st.add_vertex(t1)
		st.set_color(col); st.set_normal(n_side); st.add_vertex(b1)
		st.set_color(col); st.set_normal(Vector3.UP); st.add_vertex(tc)
		st.set_color(col); st.set_normal(Vector3.UP); st.add_vertex(t1)
		st.set_color(col); st.set_normal(Vector3.UP); st.add_vertex(t0)


static func _append_colored_bay_beveled_box(
	st: SurfaceTool,
	center: Vector3, axis_x: Vector3, axis_z: Vector3,
	lx0: float, lx1: float, lz0: float, lz1: float,
	y_base: float, y_bevel: float, y_top: float, inset: float,
	col_side: Color, col_top: Color
) -> void:
	var x_min := minf(lx0, lx1)
	var x_max := maxf(lx0, lx1)
	var z_min := minf(lz0, lz1)
	var z_max := maxf(lz0, lz1)
	var ix0 := minf(x_min + inset, (x_min + x_max) * 0.5)
	var ix1 := maxf(x_max - inset, (x_min + x_max) * 0.5)
	var iz0 := minf(z_min + inset, (z_min + z_max) * 0.5)
	var iz1 := maxf(z_max - inset, (z_min + z_max) * 0.5)
	var b00 := center + axis_x * x_min - axis_z * z_min + Vector3(0.0, y_base, 0.0)
	var b10 := center + axis_x * x_max - axis_z * z_min + Vector3(0.0, y_base, 0.0)
	var b11 := center + axis_x * x_max - axis_z * z_max + Vector3(0.0, y_base, 0.0)
	var b01 := center + axis_x * x_min - axis_z * z_max + Vector3(0.0, y_base, 0.0)
	var m00 := Vector3(b00.x, center.y + y_bevel, b00.z)
	var m10 := Vector3(b10.x, center.y + y_bevel, b10.z)
	var m11 := Vector3(b11.x, center.y + y_bevel, b11.z)
	var m01 := Vector3(b01.x, center.y + y_bevel, b01.z)
	var t00 := center + axis_x * ix0 - axis_z * iz0 + Vector3(0.0, y_top, 0.0)
	var t10 := center + axis_x * ix1 - axis_z * iz0 + Vector3(0.0, y_top, 0.0)
	var t11 := center + axis_x * ix1 - axis_z * iz1 + Vector3(0.0, y_top, 0.0)
	var t01 := center + axis_x * ix0 - axis_z * iz1 + Vector3(0.0, y_top, 0.0)
	var n_back := (-axis_z).normalized()
	var n_front := axis_z.normalized()
	var n_left := (-axis_x).normalized()
	var n_right := axis_x.normalized()
	for quad in [
		[b01, m01, m11, b11, n_back, col_side],
		[b10, m10, m00, b00, n_front, col_side],
		[b00, m00, m01, b01, n_left, col_side],
		[b11, m11, m10, b10, n_right, col_side],
		[m01, t01, t11, m11, (n_back + Vector3.UP).normalized(), col_side],
		[m10, t10, t00, m00, (n_front + Vector3.UP).normalized(), col_side],
		[m00, t00, t01, m01, (n_left + Vector3.UP).normalized(), col_side],
		[m11, t11, t10, m10, (n_right + Vector3.UP).normalized(), col_side],
		[t01, t11, t10, t00, Vector3.UP, col_top],
	]:
		st.set_color(quad[5])
		_append_double_sided_quad(st, quad[0], quad[1], quad[2], quad[3], quad[4])


static func _append_colored_beveled_squircle(
	st: SurfaceTool,
	axis_x: Vector3,
	axis_z: Vector3,
	half_sz: float,
	corner_r: float,
	inset: float,
	y_bot: float,
	y_top: float,
	col_side: Color,
	col_top: Color
) -> void:
	# Generate 16 perimeter points forming a crisp rounded square aligned with bay axes
	var r_b: float = clampf(corner_r, 0.01, half_sz * 0.48)
	var r_t: float = clampf(corner_r - inset * 0.65, 0.008, (half_sz - inset) * 0.48)
	var inner_b: float = half_sz - r_b
	var inner_t: float = maxf(0.01, (half_sz - inset) - r_t)
	var segs: int = 8
	var ring_b: Array[Vector3] = []
	var ring_t: Array[Vector3] = []
	var corner_centers: Array[Vector2] = [
		Vector2(1.0, 1.0),
		Vector2(-1.0, 1.0),
		Vector2(-1.0, -1.0),
		Vector2(1.0, -1.0),
	]
	for ci in range(4):
		var sc: Vector2 = corner_centers[ci]
		var base_ang: float = float(ci) * (PI * 0.5)
		for si in range(segs + 1):
			var a: float = base_ang + (float(si) / float(segs)) * (PI * 0.5)
			var ca := cos(a)
			var sa := sin(a)
			var bx := sc.x * inner_b + ca * r_b
			var bz := sc.y * inner_b + sa * r_b
			var tx := sc.x * inner_t + ca * r_t
			var tz := sc.y * inner_t + sa * r_t
			ring_b.append(axis_x * bx - axis_z * bz + Vector3(0.0, y_bot, 0.0))
			ring_t.append(axis_x * tx - axis_z * tz + Vector3(0.0, y_top, 0.0))

	var n_pts := ring_b.size()
	var top_center := Vector3(0.0, y_top, 0.0)
	for i in range(n_pts):
		var j := (i + 1) % n_pts
		var b0 := ring_b[i]
		var b1 := ring_b[j]
		var t0 := ring_t[i]
		var t1 := ring_t[j]
		var side_out := ((b0 + b1) * 0.5 - Vector3(0.0, y_bot, 0.0)).normalized()
		st.set_color(col_side)
		_append_double_sided_quad(st, b0, t0, t1, b1, side_out + Vector3.UP * 0.35)
		st.set_color(col_top)
		st.set_normal(Vector3.UP); st.add_vertex(top_center)
		st.set_normal(Vector3.UP); st.add_vertex(t0)
		st.set_normal(Vector3.UP); st.add_vertex(t1)


static func _get_plus_pedestal_mesh() -> ArrayMesh:
	if _cached_plus_pedestal_mesh != null:
		return _cached_plus_pedestal_mesh
	var bay_rot: float = deg_to_rad(BG_BAY_ANGLE_DEG)
	var axis_x := Vector3(cos(bay_rot), 0.0, sin(bay_rot))
	var axis_z := Vector3(-sin(bay_rot), 0.0, cos(bay_rot))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Crisp 3D green '+' symbol cleanly atop dark slot pocket floor (zero white/green block behind it)
	_append_colored_bay_beveled_box(st, Vector3.ZERO, axis_x, axis_z, -0.185, 0.185, -0.056, 0.056, 0.008, 0.044, 0.058, 0.011, Color("199141"), Color("5CEB82"))
	_append_colored_bay_beveled_box(st, Vector3.ZERO, axis_x, axis_z, -0.056, 0.056, -0.185, 0.185, 0.008, 0.045, 0.059, 0.011, Color("199141"), Color("5CEB82"))
	_cached_plus_pedestal_mesh = _commit_indexed_st(st)
	return _cached_plus_pedestal_mesh


static func prewarm_static_assets(level_id: int = 1, shape_def: RefCounted = null) -> void:
	if _cached_bg_packed == null and ResourceLoader.exists(BG_MODEL_PATH):
		_cached_bg_packed = ResourceLoader.load(BG_MODEL_PATH) as PackedScene
	if _cached_bg_packed != null and _cached_bg_meshes.is_empty():
		var inst := _cached_bg_packed.instantiate()
		if inst != null:
			_ensure_glb_curb_spine(inst)
			_prewarm_bg_meshes_walk(inst)
			inst.free()
	for k in ["vip_idle", "vip_active", "locked", "open_idle", "open_active"]:
		_get_bay_state_mesh(k)
	_get_bay_vcol_mat()
	_get_plus_pedestal_mesh()
	_get_plus_pedestal_mat()
	_get_grass_texture()
	for k in ["Foundation", "Grass", "QueueAsphalt", "ParkingAsphalt", "PuzzleFloor", "CurbBase", "CurbBevel", "CurbTop"]:
		_get_named_bg_mat(k)
	if level_id >= 2 and shape_def != null:
		var t_data := _get_or_build_level_track_3d(level_id, shape_def)
		_get_or_build_level_garden_props(level_id, t_data["loop_3d"], t_data["feeder_left_3d"], t_data["feeder_right_3d"], t_data["feeder_main_3d"], t_data["feeder_center_3d"])
	else:
		_get_or_build_level_garden_props(1, [], [], [], [])


static func _ensure_glb_curb_spine(root_node: Node) -> void:
	if _cached_glb_curb_ready or root_node == null:
		return
	var curb_top_mi := root_node.find_child("QueueAndApronCurbs__CurbTop", true, false) as MeshInstance3D
	if curb_top_mi == null or curb_top_mi.mesh == null:
		_cached_glb_curb_ready = true
		return
	var cal := _build_calibrated_bg_mesh(curb_top_mi.name, curb_top_mi.mesh)
	if cal.get_surface_count() <= 0:
		_cached_glb_curb_ready = true
		return
	var verts := cal.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var edge_counts := {}
	var edge_pts := {}
	if true:
		_build_curb_spine_from_top_node(root_node)
		return


static func _calibrate_curb_vert(vv: Vector3) -> Vector3:
	var oz := vv.z
	if oz < -19.5:
		vv.z -= 2.0
	var t_blend := clampf((-7.42 - oz) / 0.70, 0.0, 1.0)
	vv.z += lerpf(DZ_PARKING, DZ_UPPER, t_blend)
	if oz < -7.42:
		var b10 := clampf((-7.45 - oz) / 0.85, 0.0, 1.0)
		var sc10 := lerpf(1.0, TRACK_SCALE_MULT, b10)
		vv.x = L1_TRACK_PIVOT.x + (vv.x - L1_TRACK_PIVOT.x) * sc10
		vv.z = L1_TRACK_PIVOT.z + (vv.z - L1_TRACK_PIVOT.z) * sc10
	return vv


static func _thin_glb_curb_mesh(src_mesh: ArrayMesh, width_scale: float = 0.44 * CURB_TRIM_SCALE) -> ArrayMesh:
	if src_mesh == null or _cached_glb_curb_grid.is_empty():
		return src_mesh
	var new_mesh := ArrayMesh.new()
	var shrink := 1.0 - clampf(width_scale, 0.15, 1.0)
	for s in src_mesh.get_surface_count():
		var arrs := src_mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrs[Mesh.ARRAY_VERTEX]
		var uvs: PackedVector2Array = arrs[Mesh.ARRAY_TEX_UV] if arrs.size() > Mesh.ARRAY_TEX_UV and arrs[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var out_v := PackedVector3Array()
		out_v.resize(verts.size())
		for vi in verts.size():
			var v := verts[vi]
			var p2 := Vector2(v.x, v.z)
			var cell := Vector2i(int(floor(p2.x / 0.30)), int(floor(p2.y / 0.30)))
			var best_d2 := 0.0484 # 0.22^2
			var best_cp := Vector2.ZERO
			var best_ta := Vector2.RIGHT
			var hit := false
			var ortho_d2 := 0.0225 # 0.15^2 for perpendicular leg at corners
			var ortho_cp := Vector2.ZERO
			var ortho_ta := Vector2.ZERO
			var has_ortho := false
			var nearby_entries: Array = []
			for gx in range(cell.x - 1, cell.x + 2):
				for gz in range(cell.y - 1, cell.y + 2):
					var ck := Vector2i(gx, gz)
					if not _cached_glb_curb_grid.has(ck): continue
					for entry in _cached_glb_curb_grid[ck]:
						var cp: Vector2 = entry[0]
						var d2 := p2.distance_squared_to(cp)
						if d2 < 0.0484:
							nearby_entries.append([d2, cp, entry[1]])
						if d2 < best_d2:
							best_d2 = d2
							best_cp = cp
							best_ta = entry[1]
							hit = true
			if hit:
				for ne in nearby_entries:
					var ta2: Vector2 = ne[2]
					if absf(best_ta.dot(ta2)) < 0.35 and float(ne[0]) < ortho_d2:
						ortho_d2 = float(ne[0])
						ortho_cp = ne[1]
						ortho_ta = ta2
						has_ortho = true
				var rel := p2 - best_cp
				var lat := rel - best_ta * rel.dot(best_ta)
				if has_ortho:
					var o_rel := p2 - ortho_cp
					var o_lat := o_rel - ortho_ta * o_rel.dot(ortho_ta)
					if lat.length_squared() > 1e-8:
						var lat_u := lat.normalized()
						lat += o_lat - lat_u * o_lat.dot(lat_u)
					else:
						lat += o_lat
				var np := p2 - lat * shrink
				v = Vector3(np.x, v.y, np.y)
			v.y *= CURB_TRIM_SCALE
			out_v[vi] = v
		for ti in out_v.size() / 3:
			var a := out_v[ti * 3]; var b := out_v[ti * 3 + 1]; var c := out_v[ti * 3 + 2]
			var fn := (c - a).cross(b - a)
			fn = fn.normalized() if fn.length_squared() > 1e-10 else Vector3.UP
			if absf(fn.y) > 0.92:
				fn = Vector3.UP
			for k in 3:
				var idx := ti * 3 + k
				st.set_normal(fn)
				if idx < uvs.size():
					st.set_uv(uvs[idx])
				st.add_vertex(out_v[idx])
		var mat := src_mesh.surface_get_material(s)
		if mat != null:
			st.set_material(mat)
		new_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, st.commit_to_arrays())
		if mat != null:
			new_mesh.surface_set_material(s, mat)
	return new_mesh


static var _cached_curb_spine_v2_ready: bool = false


static func _build_curb_spine_from_top_node(root_node: Node) -> void:
	if _cached_curb_spine_v2_ready or root_node == null:
		return
	var top_mi := root_node.find_child("QueueAndApronCurbs__CurbTop", true, false) as MeshInstance3D
	if top_mi == null or top_mi.mesh == null:
		return
	var cal_mesh: ArrayMesh = _build_calibrated_bg_mesh(top_mi.name, top_mi.mesh)
	_cached_bg_meshes[String(top_mi.name) + "_raw_cal"] = cal_mesh
	if cal_mesh.get_surface_count() == 0:
		return
	var verts: PackedVector3Array = cal_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	_cached_glb_curb_grid.clear()
	var edge_counts := {}
	var edge_pts := {}
	for t in verts.size() / 3:
		var a := verts[t * 3]
		var b := verts[t * 3 + 1]
		var c := verts[t * 3 + 2]
		if a.y > 0.125 and b.y > 0.125 and c.y > 0.125:
			var qa := Vector2i(int(round(a.x * 1000.0)), int(round(a.z * 1000.0)))
			var qb := Vector2i(int(round(b.x * 1000.0)), int(round(b.z * 1000.0)))
			var qc := Vector2i(int(round(c.x * 1000.0)), int(round(c.z * 1000.0)))
			for pair in [[qa, qb, a, b, c], [qb, qc, b, c, a], [qc, qa, c, a, b]]:
				var p0: Vector2i = pair[0]; var p1: Vector2i = pair[1]
				if p0 == p1: continue
				var swap := (p1.x < p0.x) or (p1.x == p0.x and p1.y < p0.y)
				var k0 := p1 if swap else p0
				var k1 := p0 if swap else p1
				var ks := "%d,%d_%d,%d" % [k0.x, k0.y, k1.x, k1.y]
				edge_counts[ks] = int(edge_counts.get(ks, 0)) + 1
				if not edge_pts.has(ks):
					var e0 := Vector2(pair[2].x, pair[2].z)
					var e1 := Vector2(pair[3].x, pair[3].z)
					var e2 := Vector2(pair[4].x, pair[4].z)
					var et := (e1 - e0).normalized()
					var to_in := e2 - (e0 + e1) * 0.5
					var in_dir := to_in - et * to_in.dot(et)
					in_dir = in_dir.normalized() if in_dir.length_squared() > 1e-8 else Vector2(-et.y, et.x)
					edge_pts[ks] = [e0, e1, in_dir]

	var boundary_segs: Array = []
	var seg_buckets := {}
	for ks in edge_counts.keys():
		if int(edge_counts[ks]) == 1:
			var seg: Array = edge_pts[ks]
			boundary_segs.append(seg)
			var seg0: Vector2 = seg[0]; var seg1: Vector2 = seg[1]
			var seg_len := seg0.distance_to(seg1)
			var b_steps := maxi(1, int(ceil(seg_len / 0.25)))
			for bs_i in range(b_steps + 1):
				var bpt := seg0.lerp(seg1, float(bs_i) / float(b_steps))
				var bkey := Vector2i(int(floor(bpt.x / 0.30)), int(floor(bpt.y / 0.30)))
				if not seg_buckets.has(bkey):
					seg_buckets[bkey] = []
				var blist: Array = seg_buckets[bkey]
				if not blist.has(seg):
					blist.append(seg)

	for s_i in boundary_segs:
		var a0: Vector2 = s_i[0]; var a1: Vector2 = s_i[1]
		var in_dir: Vector2 = s_i[2]
		var seg_vec := a1 - a0
		var seg_len := seg_vec.length()
		if seg_len < 1e-4: continue
		var ta := seg_vec / seg_len
		var sub_steps := maxi(1, int(ceil(seg_len / 0.05)))
		for st_i in range(sub_steps):
			var mi := a0.lerp(a1, (float(st_i) + 0.5) / float(sub_steps))
			var bi := Vector2i(int(floor(mi.x / 0.30)), int(floor(mi.y / 0.30)))
			var best_d := 0.16
			var best_pr := Vector2.ZERO
			var found := false
			for gx in range(bi.x - 1, bi.x + 2):
				for gz in range(bi.y - 1, bi.y + 2):
					var bk := Vector2i(gx, gz)
					if not seg_buckets.has(bk): continue
					for s_j in seg_buckets[bk]:
						var b0: Vector2 = s_j[0]; var b1: Vector2 = s_j[1]
						var ab := b1 - b0
						var ab_l2 := ab.length_squared()
						if ab_l2 < 1e-8: continue
						if absf(ta.dot(ab / sqrt(ab_l2))) < 0.70: continue
						var u := clampf((mi - b0).dot(ab) / ab_l2, 0.0, 1.0)
						var pr := b0 + ab * u
						var d := mi.distance_to(pr)
						# Only match strictly into the interior of the solid curb top (never across empty grass/road)
						if d > 0.04 and d < best_d and (pr - mi).normalized().dot(in_dir) > 0.70:
							best_d = d
							best_pr = pr
							found = true
			if found:
				var cp := (mi + best_pr) * 0.5
				var ck := Vector2i(int(floor(cp.x / 0.30)), int(floor(cp.y / 0.30)))
				if not _cached_glb_curb_grid.has(ck):
					_cached_glb_curb_grid[ck] = []
				(_cached_glb_curb_grid[ck] as Array).append([cp, ta])
	_cached_curb_spine_v2_ready = true
	_cached_glb_curb_ready = true


static func _prewarm_bg_meshes_walk(node: Node) -> void:
	if not _cached_curb_spine_v2_ready:
		_build_curb_spine_from_top_node(node)
	for c in node.get_children():
		if c is MeshInstance3D:
			var mi := c as MeshInstance3D
			var key := String(mi.name)
			if mi.mesh != null and not _cached_bg_meshes.has(key):
				var rebuilt := _build_calibrated_bg_mesh(mi.name, mi.mesh)
				if key.begins_with("QueueAndApronCurbs"):
					rebuilt = _thin_glb_curb_mesh(rebuilt, 0.44 * CURB_TRIM_SCALE)
				_cached_bg_meshes[key] = rebuilt
				if key.begins_with("QueueAndApronCurbs") and not _cached_apron_curbs.has(key):
					_cached_apron_curbs[key] = _filter_apron_curb_mesh(rebuilt)
				elif key.begins_with("GrassTerrain") and not _cached_apron_grass.has(key):
					_cached_apron_grass[key] = _filter_mesh_min_z(rebuilt, -8.85)
		_prewarm_bg_meshes_walk(c)


static func _append_bay_beveled_box(
	st_side: SurfaceTool, st_top: SurfaceTool,
	center: Vector3, axis_x: Vector3, axis_z: Vector3,
	lx0: float, lx1: float, lz0: float, lz1: float,
	y_base: float, y_bevel: float, y_top: float, inset: float
) -> void:
	var x_min := minf(lx0, lx1)
	var x_max := maxf(lx0, lx1)
	var z_min := minf(lz0, lz1)
	var z_max := maxf(lz0, lz1)
	var ix0 := x_min + inset
	var ix1 := x_max - inset
	var iz0 := z_min + inset
	var iz1 := z_max - inset
	if ix1 <= ix0 or iz1 <= iz0:
		ix0 = (x_min + x_max) * 0.5
		ix1 = ix0
		iz0 = (z_min + z_max) * 0.5
		iz1 = iz0

	var b00 := center + axis_x * x_min - axis_z * z_min + Vector3(0.0, y_base, 0.0)
	var b10 := center + axis_x * x_max - axis_z * z_min + Vector3(0.0, y_base, 0.0)
	var b11 := center + axis_x * x_max - axis_z * z_max + Vector3(0.0, y_base, 0.0)
	var b01 := center + axis_x * x_min - axis_z * z_max + Vector3(0.0, y_base, 0.0)

	var m00 := Vector3(b00.x, center.y + y_bevel, b00.z)
	var m10 := Vector3(b10.x, center.y + y_bevel, b10.z)
	var m11 := Vector3(b11.x, center.y + y_bevel, b11.z)
	var m01 := Vector3(b01.x, center.y + y_bevel, b01.z)

	var t00 := center + axis_x * ix0 - axis_z * iz0 + Vector3(0.0, y_top, 0.0)
	var t10 := center + axis_x * ix1 - axis_z * iz0 + Vector3(0.0, y_top, 0.0)
	var t11 := center + axis_x * ix1 - axis_z * iz1 + Vector3(0.0, y_top, 0.0)
	var t01 := center + axis_x * ix0 - axis_z * iz1 + Vector3(0.0, y_top, 0.0)

	var n_back := (-axis_z).normalized()
	var n_front := axis_z.normalized()
	var n_left := (-axis_x).normalized()
	var n_right := axis_x.normalized()

	# Vertical perimeter walls (y_base -> y_bevel)
	_append_double_sided_quad(st_side, b01, m01, m11, b11, n_back)
	_append_double_sided_quad(st_side, b10, m10, m00, b00, n_front)
	_append_double_sided_quad(st_side, b00, m00, m01, b01, n_left)
	_append_double_sided_quad(st_side, b11, m11, m10, b10, n_right)

	# Sloped chamfer bevels (y_bevel -> y_top)
	_append_double_sided_quad(st_side, m01, t01, t11, m11, (n_back + Vector3.UP).normalized())
	_append_double_sided_quad(st_side, m10, t10, t00, m00, (n_front + Vector3.UP).normalized())
	_append_double_sided_quad(st_side, m00, t00, t01, m01, (n_left + Vector3.UP).normalized())
	_append_double_sided_quad(st_side, m11, t11, t10, m10, (n_right + Vector3.UP).normalized())

	# Flat top face
	_append_double_sided_quad(st_top, t01, t11, t10, t00, Vector3.UP)


static func _build_octagon_disc_mesh(center: Vector3, r_bot: float, r_top: float, y0: float, y1: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 8
	for i in range(sides):
		var a0 := (float(i) / float(sides)) * TAU + PI / 8.0
		var a1 := (float(i + 1) / float(sides)) * TAU + PI / 8.0
		var b0 := center + Vector3(cos(a0) * r_bot, y0, sin(a0) * r_bot)
		var b1 := center + Vector3(cos(a1) * r_bot, y0, sin(a1) * r_bot)
		var t0 := center + Vector3(cos(a0) * r_top, y1, sin(a0) * r_top)
		var t1 := center + Vector3(cos(a1) * r_top, y1, sin(a1) * r_top)
		var tc := center + Vector3(0.0, y1, 0.0)
		var n_side := Vector3(cos((a0 + a1) * 0.5), 0.35, sin((a0 + a1) * 0.5)).normalized()
		_append_double_sided_quad(st, b0, t0, t1, b1, n_side)
		_append_oriented_tri(st, tc, t0, t1, Vector3.UP)
	return _commit_indexed_st(st)


static func _get_bay_vcol_mat() -> StandardMaterial3D:
	if _cached_bay_vcol_mat == null:
		_cached_bay_vcol_mat = StandardMaterial3D.new()
		_cached_bay_vcol_mat.resource_name = "Bay3DBaked"
		_cached_bay_vcol_mat.vertex_color_use_as_albedo = true
		_cached_bay_vcol_mat.vertex_color_is_srgb = true
		_cached_bay_vcol_mat.albedo_color = Color.WHITE
		_cached_bay_vcol_mat.metallic = 0.0
		_cached_bay_vcol_mat.roughness = 0.52
		_cached_bay_vcol_mat.metallic_specular = 0.16
		_cached_bay_vcol_mat.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
		_cached_bay_vcol_mat.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT
		_cached_bay_vcol_mat.disable_fog = true
	return _cached_bay_vcol_mat


static func _append_bay_cap(
	st: SurfaceTool,
	axis_x: Vector3,
	axis_z: Vector3,
	cx: float,
	cz: float,
	r_mid: float,
	a_start: float,
	a_end: float,
	y_bot: float,
	y_top: float,
	inset: float,
	col_side: Color,
	col_top: Color
) -> void:
	var cap_segs := 8
	var r_top := maxf(0.005, r_mid - inset)
	var center_t := axis_x * cx - axis_z * cz + Vector3(0.0, y_top, 0.0)
	var ring_b: Array[Vector3] = []
	var ring_t: Array[Vector3] = []
	var ring_n: Array[Vector3] = []
	for k in range(cap_segs + 1):
		var a := lerpf(a_start, a_end, float(k) / float(cap_segs))
		var ca := cos(a)
		var sa := sin(a)
		ring_b.append(axis_x * (cx + ca * r_mid) - axis_z * (cz + sa * r_mid) + Vector3(0.0, y_bot, 0.0))
		ring_t.append(axis_x * (cx + ca * r_top) - axis_z * (cz + sa * r_top) + Vector3(0.0, y_top, 0.0))
		var rn := (axis_x * ca - axis_z * sa + Vector3.UP * 0.40).normalized()
		ring_n.append(rn)
	for k in range(cap_segs):
		st.set_color(col_side)
		st.set_normal(ring_n[k]); st.add_vertex(ring_b[k])
		st.set_normal(ring_n[k + 1]); st.add_vertex(ring_b[k + 1])
		st.set_normal(ring_n[k + 1]); st.add_vertex(ring_t[k + 1])
		st.set_normal(ring_n[k]); st.add_vertex(ring_b[k])
		st.set_normal(ring_n[k + 1]); st.add_vertex(ring_t[k + 1])
		st.set_normal(ring_n[k]); st.add_vertex(ring_t[k])
		st.set_color(col_top)
		st.set_normal(Vector3.UP); st.add_vertex(center_t)
		st.set_normal(Vector3.UP); st.add_vertex(ring_t[k + 1])
		st.set_normal(Vector3.UP); st.add_vertex(ring_t[k])


static func _append_rounded_bay_frame(
	st: SurfaceTool,
	axis_x: Vector3,
	axis_z: Vector3,
	hw: float,
	hl: float,
	cw: float,
	corner_r: float,
	y_bot: float,
	y_mid: float,
	y_top: float,
	inset: float,
	col_side: Color,
	col_top: Color
) -> void:
	# Smooth 70% upper perimeter border (bottom 30% open toward puzzle entrance) with rounded corner arcs & end-caps
	var r_out: float = clampf(corner_r, 0.03, minf(hw, hl) * 0.45)
	var half_w := cw * 0.5
	var r_mid: float = maxf(0.02, r_out - half_w)
	var xm: float = hw - half_w
	var zm_top: float = hl - half_w
	var z_cut: float = -hl + 0.30 * (2.0 * hl) # Cut bottom 30% of the bay border cleanly
	z_cut = minf(z_cut, hl - r_out - 0.04)

	var spine_pts: Array[Vector2] = []
	var spine_ns: Array[Vector2] = []
	var push_seg := func(p0: Vector2, p1: Vector2, n: Vector2, steps: int, include_end: bool) -> void:
		for si in range(steps + (1 if include_end else 0)):
			var u := float(si) / float(steps)
			spine_pts.append(p0.lerp(p1, u))
			spine_ns.append(n)

	# 1. Right rail rising from bottom cutoff (z_cut) to top-right arc start
	push_seg.call(Vector2(xm, z_cut), Vector2(xm, hl - r_out), Vector2(1.0, 0.0), 4, false)
	# 2. Smooth Top-Right 90 deg arc (12 segments)
	var c_tr := Vector2(hw - r_out, hl - r_out)
	var arc_segs := 12
	for si in range(arc_segs + 1):
		var a := (float(si) / float(arc_segs)) * (PI * 0.5)
		var dir := Vector2(cos(a), sin(a))
		spine_pts.append(c_tr + dir * r_mid)
		spine_ns.append(dir)
	# 3. Top rail across to top-left arc start
	push_seg.call(Vector2(hw - r_out, zm_top), Vector2(-(hw - r_out), zm_top), Vector2(0.0, 1.0), 4, false)
	# 4. Smooth Top-Left 90 deg arc (12 segments)
	var c_tl := Vector2(-(hw - r_out), hl - r_out)
	for si in range(arc_segs + 1):
		var a := PI * 0.5 + (float(si) / float(arc_segs)) * (PI * 0.5)
		var dir := Vector2(cos(a), sin(a))
		spine_pts.append(c_tl + dir * r_mid)
		spine_ns.append(dir)
	# 5. Left rail down to bottom cutoff (z_cut)
	push_seg.call(Vector2(-xm, hl - r_out), Vector2(-xm, z_cut), Vector2(-1.0, 0.0), 4, true)

	var pts_out_b: Array[Vector3] = []
	var pts_out_t: Array[Vector3] = []
	var pts_in_t: Array[Vector3] = []
	var pts_in_b: Array[Vector3] = []
	var n_out_3d: Array[Vector3] = []
	var n_in_3d: Array[Vector3] = []

	for idx in range(spine_pts.size()):
		var cp := spine_pts[idx]
		var on := spine_ns[idx].normalized()
		var p_ob := cp + on * half_w
		var p_ot := cp + on * maxf(0.005, half_w - inset)
		var p_it := cp - on * maxf(0.005, half_w - inset * 0.75)
		var p_ib := cp - on * half_w
		pts_out_b.append(axis_x * p_ob.x - axis_z * p_ob.y + Vector3(0.0, y_bot, 0.0))
		pts_out_t.append(axis_x * p_ot.x - axis_z * p_ot.y + Vector3(0.0, y_top, 0.0))
		pts_in_t.append(axis_x * p_it.x - axis_z * p_it.y + Vector3(0.0, y_top, 0.0))
		pts_in_b.append(axis_x * p_ib.x - axis_z * p_ib.y + Vector3(0.0, y_mid, 0.0))
		n_out_3d.append((axis_x * on.x - axis_z * on.y + Vector3.UP * 0.42).normalized())
		n_in_3d.append((-axis_x * on.x + axis_z * on.y + Vector3.UP * 0.42).normalized())

	for i in range(spine_pts.size() - 1):
		var j := i + 1
		st.set_color(col_side)
		st.set_normal(n_out_3d[i]); st.add_vertex(pts_out_b[i])
		st.set_normal(n_out_3d[i]); st.add_vertex(pts_out_t[i])
		st.set_normal(n_out_3d[j]); st.add_vertex(pts_out_t[j])
		st.set_normal(n_out_3d[i]); st.add_vertex(pts_out_b[i])
		st.set_normal(n_out_3d[j]); st.add_vertex(pts_out_t[j])
		st.set_normal(n_out_3d[j]); st.add_vertex(pts_out_b[j])

		st.set_normal(n_in_3d[i]); st.add_vertex(pts_in_t[i])
		st.set_normal(n_in_3d[i]); st.add_vertex(pts_in_b[i])
		st.set_normal(n_in_3d[j]); st.add_vertex(pts_in_b[j])
		st.set_normal(n_in_3d[i]); st.add_vertex(pts_in_t[i])
		st.set_normal(n_in_3d[j]); st.add_vertex(pts_in_b[j])
		st.set_normal(n_in_3d[j]); st.add_vertex(pts_in_t[j])

		st.set_color(col_top)
		_append_quad(st, pts_out_t[i], pts_in_t[i], pts_in_t[j], pts_out_t[j], Vector3.UP)

	# Smooth semicircular caps at both bottom-30% rail endings
	_append_bay_cap(st, axis_x, axis_z, xm, z_cut, half_w, 0.0, -PI, y_bot, y_top, inset, col_side, col_top)
	_append_bay_cap(st, axis_x, axis_z, -xm, z_cut, half_w, 0.0, -PI, y_bot, y_top, inset, col_side, col_top)


static func _append_rounded_bay_floor(
	st: SurfaceTool,
	axis_x: Vector3,
	axis_z: Vector3,
	hw: float,
	hl: float,
	r_corner: float,
	y: float,
	col: Color
) -> void:
	var r := clampf(r_corner, 0.02, minf(hw, hl) * 0.45)
	var ox := hw - r
	var oz := hl - r
	var segs := 8
	var signs: Array[Vector2] = [Vector2(1.0, 1.0), Vector2(-1.0, 1.0), Vector2(-1.0, -1.0), Vector2(1.0, -1.0)]
	var ring: Array[Vector3] = []
	for ci in range(4):
		var sc: Vector2 = signs[ci]
		var base_a: float = float(ci) * (PI * 0.5)
		for si in range(segs + 1):
			var a := base_a + (float(si) / float(segs)) * (PI * 0.5)
			var px := sc.x * ox + cos(a) * r
			var pz := sc.y * oz + sin(a) * r
			ring.append(axis_x * px - axis_z * pz + Vector3(0.0, y, 0.0))
	var center := Vector3(0.0, y, 0.0)
	st.set_color(col)
	for i in range(ring.size()):
		var j := (i + 1) % ring.size()
		st.set_normal(Vector3.UP); st.add_vertex(center)
		st.set_normal(Vector3.UP); st.add_vertex(ring[i])
		st.set_normal(Vector3.UP); st.add_vertex(ring[j])


static func _poly_signed_area_xz(pts: Array[Vector2]) -> float:
	var a := 0.0
	var n := pts.size()
	for i in range(n):
		var p0 := pts[i]
		var p1 := pts[(i + 1) % n]
		a += p0.x * p1.y - p1.x * p0.y
	return a * 0.5


static func _offset_loop_miter(pts: Array[Vector2], dist: float, is_hole: bool = false) -> Array[Vector2]:
	var loop: Array[Vector2] = pts.duplicate()
	if _poly_signed_area_xz(loop) < 0.0:
		loop.reverse()
	var n := loop.size()
	var out: Array[Vector2] = []
	out.resize(n)
	for i in range(n):
		var p_prev := loop[(i - 1 + n) % n]
		var p_curr := loop[i]
		var p_next := loop[(i + 1) % n]
		var e1 := (p_curr - p_prev).normalized()
		var e2 := (p_next - p_curr).normalized()
		# For CCW loop (signed_area > 0), exterior normal is (+e.y, -e.x); hole inward is opposite
		var n1 := Vector2(-e1.y, e1.x) if is_hole else Vector2(e1.y, -e1.x)
		var n2 := Vector2(-e2.y, e2.x) if is_hole else Vector2(e2.y, -e2.x)
		var m := n1 + n2
		if m.length_squared() < 1e-6:
			m = n1
		else:
			m = m.normalized()
		var dm := maxf(0.45, n1.dot(m))
		out[i] = p_curr + m * (dist / dm)
	return out


static func _append_extruded_ring_walls(
	st: SurfaceTool,
	bot_pts: Array[Vector2],
	bev_pts: Array[Vector2],
	top_pts: Array[Vector2],
	y_bot: float,
	y_bev: float,
	y_top: float,
	col_side: Color,
	col_bevel: Color,
	is_hole: bool = false
) -> void:
	var n := bot_pts.size()
	for i in range(n):
		var ni := (i + 1) % n
		var e := (bot_pts[ni] - bot_pts[i]).normalized()
		var n_xz := Vector2(-e.y, e.x) if is_hole else Vector2(e.y, -e.x)
		var n_wall := Vector3(n_xz.x, 0.14, n_xz.y).normalized()
		var n_chamfer := Vector3(n_xz.x * 0.72, 0.69, n_xz.y * 0.72).normalized()

		var b0 := Vector3(bot_pts[i].x, y_bot, bot_pts[i].y)
		var b1 := Vector3(bot_pts[ni].x, y_bot, bot_pts[ni].y)
		var m0 := Vector3(bev_pts[i].x, y_bev, bev_pts[i].y)
		var m1 := Vector3(bev_pts[ni].x, y_bev, bev_pts[ni].y)
		var t0 := Vector3(top_pts[i].x, y_top, top_pts[i].y)
		var t1 := Vector3(top_pts[ni].x, y_top, top_pts[ni].y)

		st.set_color(col_side)
		_append_double_sided_quad(st, b0, b1, m1, m0, n_wall)
		st.set_color(col_bevel)
		_append_double_sided_quad(st, m0, m1, t1, t0, n_chamfer)


static func _append_up_tris(st: SurfaceTool, pts: Array[Vector2], tris: PackedInt32Array, y_val: float, col: Color) -> void:
	st.set_color(col)
	st.set_normal(Vector3.UP)
	for t in range(0, tris.size(), 3):
		var pa := pts[tris[t]]
		var pb := pts[tris[t + 1]]
		var pc := pts[tris[t + 2]]
		var va := Vector3(pa.x, y_val, pa.y)
		var vb := Vector3(pb.x, y_val, pb.y)
		var vc := Vector3(pc.x, y_val, pc.y)
		if (vc - va).cross(vb - va).y >= 0.0:
			st.add_vertex(va); st.add_vertex(vb); st.add_vertex(vc)
		else:
			st.add_vertex(va); st.add_vertex(vc); st.add_vertex(vb)


static func _append_solid_3d_poly(
	st: SurfaceTool,
	poly_in: Array[Vector2],
	bevel_in: float,
	y_sh: float,
	y_bot: float,
	y_bev: float,
	y_top: float,
	col_sh: Color,
	col_side: Color,
	col_bevel: Color,
	col_top: Color
) -> void:
	var pts: Array[Vector2] = poly_in.duplicate()
	if _poly_signed_area_xz(pts) < 0.0:
		pts.reverse()
	var sh_pts := _offset_loop_miter(pts, 0.011, false)
	var bev_pts := _offset_loop_miter(pts, -bevel_in * 0.40, false)
	var top_pts := _offset_loop_miter(pts, -bevel_in, false)

	_append_up_tris(st, sh_pts, Geometry2D.triangulate_polygon(PackedVector2Array(sh_pts)), y_sh, col_sh)
	_append_extruded_ring_walls(st, pts, bev_pts, top_pts, y_bot, y_bev, y_top, col_side, col_bevel, false)
	_append_up_tris(st, top_pts, Geometry2D.triangulate_polygon(PackedVector2Array(top_pts)), y_top, col_top)


static func _get_vip_text_3d_mesh() -> ArrayMesh:
	if _cached_vip_text_3d_mesh != null:
		return _cached_vip_text_3d_mesh

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Horizontal front-view sculpted 3D "VIP" block letters centered cleanly atop VIP Bay 0
	var y_sh := 0.006
	var y_bot := 0.007
	var y_bev := 0.052
	var y_top := 0.068
	var bev := 0.013
	var col_sh := Color("2C1F0C")
	var col_side := Color("AF6A09")
	var col_bevel := Color("E5A424")
	var col_top := Color("FFE875")

	# 1. Letter 'V' (x in [-0.340, -0.090], upright z in [-0.155 top, +0.155 bottom])
	var v_poly: Array[Vector2] = [
		Vector2(-0.340, -0.155),
		Vector2(-0.268, -0.155),
		Vector2(-0.215, 0.044),
		Vector2(-0.162, -0.155),
		Vector2(-0.090, -0.155),
		Vector2(-0.182, 0.155),
		Vector2(-0.248, 0.155),
	]
	_append_solid_3d_poly(st, v_poly, bev, y_sh, y_bot, y_bev, y_top, col_sh, col_side, col_bevel, col_top)

	# 2. Letter 'I' (x in [-0.040, +0.032], upright z in [-0.155, +0.155])
	var i_poly: Array[Vector2] = [
		Vector2(-0.040, -0.155),
		Vector2(0.032, -0.155),
		Vector2(0.032, 0.155),
		Vector2(-0.040, 0.155),
	]
	_append_solid_3d_poly(st, i_poly, bev, y_sh, y_bot, y_bev, y_top, col_sh, col_side, col_bevel, col_top)

	# 3. Letter 'P' (x in [+0.084, +0.328], clean manifold outer + hole bevels + non-overlapping top quads)
	var p_outer: Array[Vector2] = [
		Vector2(0.084, -0.155),
		Vector2(0.258, -0.155),
		Vector2(0.304, -0.136),
		Vector2(0.328, -0.094),
		Vector2(0.328, -0.006),
		Vector2(0.304, 0.036),
		Vector2(0.258, 0.055),
		Vector2(0.152, 0.055),
		Vector2(0.152, 0.155),
		Vector2(0.084, 0.155),
	]
	var p_hole: Array[Vector2] = [
		Vector2(0.152, -0.093),
		Vector2(0.236, -0.093),
		Vector2(0.254, -0.077),
		Vector2(0.260, -0.050),
		Vector2(0.254, -0.023),
		Vector2(0.236, -0.007),
		Vector2(0.152, -0.007),
	]
	if _poly_signed_area_xz(p_outer) < 0.0: p_outer.reverse()
	if _poly_signed_area_xz(p_hole) < 0.0: p_hole.reverse()

	var po_sh := _offset_loop_miter(p_outer, 0.011, false)
	var ph_sh := _offset_loop_miter(p_hole, 0.011, true)
	var po_bev := _offset_loop_miter(p_outer, -bev * 0.40, false)
	var po_top := _offset_loop_miter(p_outer, -bev, false)
	var ph_bev := _offset_loop_miter(p_hole, -bev * 0.40, true)
	var ph_top := _offset_loop_miter(p_hole, -bev, true)

	# Helper to triangulate a polygonal ring with 1 inner hole using an explicit bridge vertex cut
	var append_holed_cap := func(outer_pts: Array[Vector2], hole_pts: Array[Vector2], y_val: float, col_cap: Color) -> void:
		# Find closest vertex pair on bottom-left (x min, z max) to cut cleanly without crossing edges
		var idx_o := 0
		var idx_h := 0
		var min_d := 1e9
		for oi in outer_pts.size():
			for hi in hole_pts.size():
				var d := outer_pts[oi].distance_squared_to(hole_pts[hi])
				if d < min_d:
					min_d = d; idx_o = oi; idx_h = hi
		var merged: Array[Vector2] = []
		for step in range(outer_pts.size() + 1):
			merged.append(outer_pts[(idx_o + step) % outer_pts.size()])
		# Traverse hole in opposite direction so bridge connects seamlessly
		for step in range(hole_pts.size() + 1):
			merged.append(hole_pts[(idx_h - step + hole_pts.size() * 2) % hole_pts.size()])
		_append_up_tris(st, merged, Geometry2D.triangulate_polygon(PackedVector2Array(merged)), y_val, col_cap)

	append_holed_cap.call(po_sh, ph_sh, y_sh, col_sh)
	_append_extruded_ring_walls(st, p_outer, po_bev, po_top, y_bot, y_bev, y_top, col_side, col_bevel, false)
	_append_extruded_ring_walls(st, p_hole, ph_bev, ph_top, y_bot, y_bev, y_top, col_side, col_bevel, true)
	append_holed_cap.call(po_top, ph_top, y_top, col_top)

	st.index()
	_cached_vip_text_3d_mesh = st.commit()
	return _cached_vip_text_3d_mesh


static func _get_bay_state_mesh(state_key: String) -> ArrayMesh:
	if _cached_bay_state_meshes.has(state_key):
		return _cached_bay_state_meshes[state_key]

	var bay_rot: float = deg_to_rad(BG_BAY_ANGLE_DEG)
	var axis_x := Vector3(cos(bay_rot), 0.0, sin(bay_rot))
	var axis_z := Vector3(-sin(bay_rot), 0.0, cos(bay_rot))
	var hw: float = BAY_WIDTH_3D * 0.51
	var hl: float = BAY_LENGTH_3D * 0.54
	var cw: float = 0.052

	var c_floor := Color("3D4557")
	var c_side := Color("9AA8C0")
	var c_top := Color("F7FAFF")
	match state_key:
		"vip_idle":
			c_floor = Color("523D1E"); c_side = Color("D08C16"); c_top = Color("FFD94F")
		"vip_active":
			c_floor = Color("365232"); c_side = Color("1D9E4A"); c_top = Color("5AEF82")
		"locked":
			# Neutral dark asphalt pad inside (green background removed) + vivid green open-bottom border
			c_floor = Color("3D4557"); c_side = Color("199141"); c_top = Color("5CEB82")
		"open_active":
			c_floor = Color("2F4B4D"); c_side = Color("279B58"); c_top = Color("5AF086")
		_:
			c_floor = Color("3D4557"); c_side = Color("9AA8C0"); c_top = Color("F7FAFF")

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# 1. Smooth rounded dark floor pad
	_append_rounded_bay_floor(st, axis_x, axis_z, hw - cw * 0.5, hl - cw * 0.5, 0.088, 0.004, c_floor)

	# 2. Smooth 70% upper beveled border (bottom 30% open cleanly at puzzle entry)
	_append_rounded_bay_frame(st, axis_x, axis_z, hw, hl, cw, 0.095, 0.002, 0.014, 0.058, 0.014, c_side, c_top)

	st.index()
	var m := st.commit()
	_cached_bay_state_meshes[state_key] = m
	return m


func _build_premium_3d_parking_bays() -> void:
	if bg_root == null:
		return
	if _premium_bays_root != null and is_instance_valid(_premium_bays_root):
		_premium_bays_root.queue_free()
	_bay_3d_slots.clear()
	_bay_slot_states.clear()

	_premium_bays_root = Node3D.new()
	_premium_bays_root.name = "Premium3DParkingBays"
	bg_root.add_child(_premium_bays_root)

	var bay_mat := _get_bay_vcol_mat()
	var plus_mesh := _get_plus_pedestal_mesh()
	var plus_mat := _get_plus_pedestal_mat()

	for si in range(8):
		var bay_node := Node3D.new()
		bay_node.name = "Bay3D_%d" % si
		var center := Vector3((-3.5 + float(si)) * BAY_SPACING_3D, BG_APRON_Y, BAY_CENTER_Z)
		bay_node.position = center
		_premium_bays_root.add_child(bay_node)

		# 1 shared merged draw call per parking bay
		var bay_body := MeshInstance3D.new()
		bay_body.name = "BayBody"
		bay_body.material_override = bay_mat
		bay_body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bay_node.add_child(bay_body)

		# 1 shared merged draw call per locked slot
		var plus_node := MeshInstance3D.new()
		plus_node.name = "PlusPedestal"
		plus_node.mesh = plus_mesh
		plus_node.material_override = plus_mat
		plus_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bay_node.add_child(plus_node)

		var vip_text_node: MeshInstance3D = null
		if si == 0:
			vip_text_node = MeshInstance3D.new()
			vip_text_node.name = "VIPText3D"
			vip_text_node.mesh = _get_vip_text_3d_mesh()
			vip_text_node.material_override = bay_mat
			vip_text_node.position = Vector3(-0.06, 0.0, -0.18)
			vip_text_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			bay_node.add_child(vip_text_node)

		_bay_3d_slots.append({
			"body": bay_body,
			"plus": plus_node,
			"vip_text": vip_text_node,
		})
		_apply_bay_3d_visual(si, (si != 6 and si != 7), 0, (si == 6 or si == 7))


func _apply_bay_3d_visual(si: int, is_unlocked: bool, slot_state: int, _is_plus: bool) -> void:
	if si < 0 or si >= _bay_3d_slots.size():
		return
	var entry: Dictionary = _bay_3d_slots[si]
	var body_mi := entry["body"] as MeshInstance3D
	var plus_node := entry["plus"] as Node3D
	var vip_text := entry.get("vip_text", null) as Node3D

	var is_vip := (si == 0)
	var is_locked := (not is_unlocked) and (not is_vip)
	var is_active := (slot_state == 1 or slot_state == 2) # RESERVED or OCCUPIED

	if plus_node != null:
		plus_node.visible = is_locked
	if vip_text != null:
		vip_text.visible = not is_active

	var key := "open_idle"
	if is_vip:
		key = "vip_active" if is_active else "vip_idle"
	elif is_locked:
		key = "locked"
	elif is_active:
		key = "open_active"
	body_mi.mesh = _get_bay_state_mesh(key)


func sync_parking_slots(slot_views: Array, parking_mgr: Object = null) -> void:
	if not _has_bg_glb or _bay_3d_slots.is_empty():
		return
	var changed := false
	for si in range(mini(slot_views.size(), _bay_3d_slots.size())):
		var sv = slot_views[si]
		var unl := (si == 0 or si <= 5)
		var st_val := 0
		var is_p := (si == 6 or si == 7)
		if parking_mgr != null and parking_mgr.has_method("get_slot"):
			var slot_obj = parking_mgr.get_slot(si)
			if slot_obj != null:
				unl = bool(slot_obj.is_unlocked)
				st_val = int(slot_obj.state)
				is_p = (int(slot_obj.bay_kind) == CarJamParkingManager.BayKind.PLUS)
		elif sv != null:
			unl = bool(sv.is_unlocked)
			st_val = int(sv.slot_state)
			is_p = (int(sv.bay_kind) == CarJamParkingManager.BayKind.PLUS)
		var prev = _bay_slot_states.get(si, null)
		if prev == null or prev[0] != unl or prev[1] != st_val or prev[2] != is_p:
			_bay_slot_states[si] = [unl, st_val, is_p]
			_apply_bay_3d_visual(si, unl, st_val, is_p)
			changed = true
	if changed:
		mark_dirty(2)


static func _create_world_uv_plane(sz: Vector2, world_pos: Vector3, uv_scale: float = 0.22) -> ArrayMesh:
	var hx: float = sz.x * 0.5
	var hz: float = sz.y * 0.5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var v0 := Vector3(-hx, 0.0, -hz)
	var v1 := Vector3(hx, 0.0, -hz)
	var v2 := Vector3(hx, 0.0, hz)
	var v3 := Vector3(-hx, 0.0, hz)
	var uv0 := Vector2((world_pos.x - hx) * uv_scale, (world_pos.z - hz) * uv_scale)
	var uv1 := Vector2((world_pos.x + hx) * uv_scale, (world_pos.z - hz) * uv_scale)
	var uv2 := Vector2((world_pos.x + hx) * uv_scale, (world_pos.z + hz) * uv_scale)
	var uv3 := Vector2((world_pos.x - hx) * uv_scale, (world_pos.z + hz) * uv_scale)
	st.set_normal(Vector3.UP); st.set_uv(uv0); st.add_vertex(v0)
	st.set_normal(Vector3.UP); st.set_uv(uv1); st.add_vertex(v1)
	st.set_normal(Vector3.UP); st.set_uv(uv2); st.add_vertex(v2)
	st.set_normal(Vector3.UP); st.set_uv(uv0); st.add_vertex(v0)
	st.set_normal(Vector3.UP); st.set_uv(uv2); st.add_vertex(v2)
	st.set_normal(Vector3.UP); st.set_uv(uv3); st.add_vertex(v3)
	return st.commit()


func _build_meadow_cover_and_custom_root() -> void:
	# Keep GLB GrassTerrain intact along curved apron shoulders; plug only the L1 oval + upper feeder cutout.
	var st_mc := SurfaceTool.new()
	st_mc.begin(Mesh.PRIMITIVE_TRIANGLES)
	var add_uv_rect := func(x0: float, x1: float, z0: float, z1: float, y_v: float) -> void:
		st_mc.set_normal(Vector3.UP); st_mc.set_uv(Vector2(x0 * 0.22, z0 * 0.22)); st_mc.add_vertex(Vector3(x0, y_v, z0))
		st_mc.set_normal(Vector3.UP); st_mc.set_uv(Vector2(x1 * 0.22, z0 * 0.22)); st_mc.add_vertex(Vector3(x1, y_v, z0))
		st_mc.set_normal(Vector3.UP); st_mc.set_uv(Vector2(x1 * 0.22, z1 * 0.22)); st_mc.add_vertex(Vector3(x1, y_v, z1))
		st_mc.set_normal(Vector3.UP); st_mc.set_uv(Vector2(x0 * 0.22, z0 * 0.22)); st_mc.add_vertex(Vector3(x0, y_v, z0))
		st_mc.set_normal(Vector3.UP); st_mc.set_uv(Vector2(x1 * 0.22, z1 * 0.22)); st_mc.add_vertex(Vector3(x1, y_v, z1))
		st_mc.set_normal(Vector3.UP); st_mc.set_uv(Vector2(x0 * 0.22, z1 * 0.22)); st_mc.add_vertex(Vector3(x0, y_v, z1))
	add_uv_rect.call(-24.0, 24.0, -32.0, -10.25, 0.036)
	add_uv_rect.call(-24.0, -4.35, -10.25, -7.33 + DZ_PARKING, 0.036)
	add_uv_rect.call(4.35, 24.0, -10.25, -7.33 + DZ_PARKING, 0.036)
	add_uv_rect.call(-4.35, -1.29, -10.25, -7.33 + DZ_PARKING, 0.036)
	add_uv_rect.call(1.37, 4.35, -10.25, -7.33 + DZ_PARKING, 0.036)
	add_uv_rect.call(-1.29, 1.37, -10.25, -7.85 + DZ_PARKING, 0.036)
	_meadow_cover = MeshInstance3D.new()
	_meadow_cover.name = "MeadowCover"
	_meadow_cover.mesh = st_mc.commit()
	_meadow_cover.material_override = _get_named_bg_mat("Grass")
	_meadow_cover.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_meadow_cover.visible = false
	bg_root.add_child(_meadow_cover)

	_custom_track_root = Node3D.new()
	_custom_track_root.name = "ProceduralTrack3D"
	_custom_track_root.visible = false
	bg_root.add_child(_custom_track_root)

	_custom_garden_root = Node3D.new()
	_custom_garden_root.name = "ProceduralGarden3D"
	_custom_garden_root.visible = false
	bg_root.add_child(_custom_garden_root)

	_l1_garden_root = Node3D.new()
	_l1_garden_root.name = "Level1Pathways3D"
	_populate_garden_meshes(_l1_garden_root, _get_or_build_level_garden_props(1, [], [], [], []))
	bg_root.add_child(_l1_garden_root)


func _build_side_wing_extensions() -> void:
	var wings := Node3D.new()
	wings.name = "SideWingExtensions"
	bg_root.add_child(wings)

	# Helper to append a world-UV XZ quad cleanly (no code duplication across wings/borders)
	var append_uv_quad := func(st: SurfaceTool, x0: float, x1: float, y_v: float, z0: float, z1: float) -> void:
		st.set_normal(Vector3.UP); st.set_uv(Vector2(x0 * 0.22, z0 * 0.22)); st.add_vertex(Vector3(x0, y_v, z0))
		st.set_normal(Vector3.UP); st.set_uv(Vector2(x1 * 0.22, z0 * 0.22)); st.add_vertex(Vector3(x1, y_v, z0))
		st.set_normal(Vector3.UP); st.set_uv(Vector2(x1 * 0.22, z1 * 0.22)); st.add_vertex(Vector3(x1, y_v, z1))
		st.set_normal(Vector3.UP); st.set_uv(Vector2(x0 * 0.22, z0 * 0.22)); st.add_vertex(Vector3(x0, y_v, z0))
		st.set_normal(Vector3.UP); st.set_uv(Vector2(x1 * 0.22, z1 * 0.22)); st.add_vertex(Vector3(x1, y_v, z1))
		st.set_normal(Vector3.UP); st.set_uv(Vector2(x0 * 0.22, z1 * 0.22)); st.add_vertex(Vector3(x0, y_v, z1))

	# Seamless edge-to-edge bottom courtyard floor (zero green side lines, zero beige side/top borders)
	var specs := [
		{"name": "GrassWings", "size": Vector2(36.0, 24.0), "x": 23.6, "y": -0.004, "z": -16.5 + DZ_UPPER, "mat": _get_named_bg_mat("Grass")},
		{"name": "ApronWings", "size": Vector2(36.0, 4.98), "x": 24.6, "y": -0.002, "z": -4.784 + DZ_PARKING, "mat": _get_named_bg_mat("ParkingAsphalt")},
		{"name": "FloorWings", "size": Vector2(37.2, 29.5), "x": 24.4, "y": BG_PUZZLE_FLOOR_Y + 0.001, "z": 11.7 + DZ_PARKING * 0.5, "mat": _get_named_bg_mat("PuzzleFloor")},
	]
	for sp in specs:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var sz: Vector2 = sp["size"]
		var hx: float = sz.x * 0.5
		var hz: float = sz.y * 0.5
		var y_v: float = sp["y"]
		var z_c: float = sp["z"]
		for sign_x in [-1.0, 1.0]:
			var x_c: float = sign_x * float(sp["x"])
			append_uv_quad.call(st, x_c - hx, x_c + hx, y_v, z_c - hz, z_c + hz)
		var mi := MeshInstance3D.new()
		mi.name = sp["name"]
		mi.mesh = st.commit()
		mi.material_override = sp["mat"]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		wings.add_child(mi)

	# Seamless floor bridge covering the hidden PuzzleThreshold strip cleanly right under apron curb
	var st_floor_ext := SurfaceTool.new()
	st_floor_ext.begin(Mesh.PRIMITIVE_TRIANGLES)
	append_uv_quad.call(st_floor_ext, -44.0, 44.0, BG_PUZZLE_FLOOR_Y + 0.001, -2.30 + DZ_PARKING, -1.68 + DZ_PARKING)
	var floor_bridge := MeshInstance3D.new()
	floor_bridge.name = "CourtyardSeamlessBridge"
	floor_bridge.mesh = st_floor_ext.commit()
	floor_bridge.material_override = _get_named_bg_mat("PuzzleFloor")
	floor_bridge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wings.add_child(floor_bridge)

	# Full-width 2x-thinner polished 3D threshold divider between parking apron and courtyard floor
	var st_div_base := SurfaceTool.new(); st_div_base.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_div_bevel := SurfaceTool.new(); st_div_bevel.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_div_top := SurfaceTool.new(); st_div_top.begin(Mesh.PRIMITIVE_TRIANGLES)
	var div_z := -2.29 + DZ_PARKING
	_append_thin_apron_divider(st_div_base, st_div_bevel, st_div_top, -44.0, 44.0, div_z)
	for dspec in [
		{"name": "ApronDividerCurbBase", "mesh": st_div_base.commit(), "mat": _get_named_bg_mat("CurbBase")},
		{"name": "ApronDividerCurbBevel", "mesh": st_div_bevel.commit(), "mat": _get_named_bg_mat("CurbBevel")},
		{"name": "ApronDividerCurb", "mesh": st_div_top.commit(), "mat": _get_named_bg_mat("CurbTop")},
	]:
		var dmi := MeshInstance3D.new()
		dmi.name = dspec["name"]
		dmi.mesh = dspec["mesh"]
		dmi.material_override = dspec["mat"]
		dmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		wings.add_child(dmi)


func _prepare_background_meshes(node: Node) -> void:
	if node == bg_root and not _cached_curb_spine_v2_ready:
		_build_curb_spine_from_top_node(bg_root)
	for c in node.get_children():
		if c is CollisionObject3D or c is CollisionShape3D:
			c.queue_free()
			continue
		if c is MeshInstance3D:
			var mi := c as MeshInstance3D
			var key := String(mi.name)
			if _cached_bg_meshes.has(key):
				mi.mesh = _cached_bg_meshes[key]
			elif mi.mesh != null:
				var rebuilt := _build_calibrated_bg_mesh(mi.name, mi.mesh)
				if key.begins_with("QueueAndApronCurbs"):
					rebuilt = _thin_glb_curb_mesh(rebuilt, 0.44 * CURB_TRIM_SCALE)
				_cached_bg_meshes[key] = rebuilt
				mi.mesh = rebuilt
			# Disable background shadow casting: buses cast shadows onto background with 216 proxy tris instead of 40k+ bg tris
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

			if key.begins_with("PassengerQueue"):
				_gl_queue_asphalt = mi
			elif key.begins_with("ParkingMarkings") or key.begins_with("VIPMarking") or key.begins_with("PuzzleThreshold"):
				# Replaced cleanly by multi-layered 3D architectural bays, 3D horizontal VIP text, & borderless courtyard floor
				mi.visible = false
			elif key.begins_with("QueueAndApronCurbs"):
				_gl_curb_nodes.append(mi)
				if not _cached_apron_curbs.has(key) and mi.mesh != null:
					_cached_apron_curbs[key] = _filter_apron_curb_mesh(mi.mesh)
			elif key.begins_with("GrassTerrain"):
				_gl_grass_nodes.append(mi)
				if not _cached_apron_grass.has(key) and mi.mesh != null:
					_cached_apron_grass[key] = _filter_mesh_min_z(mi.mesh, -8.85)
			elif key.begins_with("GrassDetails") or key.begins_with("Bushes") or key.begins_with("FlowerBeds") or key.begins_with("Flowers"):
				_gl_grass_details.append(mi)
		_prepare_background_meshes(c)


static func _filter_apron_curb_mesh(src_mesh: Mesh) -> ArrayMesh:
	return _filter_mesh_min_z(src_mesh, -7.38 + DZ_PARKING, -1.52, 1.60, -7.30 + DZ_PARKING)


static func _filter_mesh_min_z(
	src_mesh: Mesh, min_z: float,
	throat_x0: float = 0.0, throat_x1: float = -1.0, throat_min_z: float = 0.0
) -> ArrayMesh:
	var new_mesh := ArrayMesh.new()
	var use_throat := (throat_x1 > throat_x0)
	for s in src_mesh.get_surface_count():
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var arrs := src_mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrs[Mesh.ARRAY_VERTEX]
		var norms: PackedVector3Array = arrs[Mesh.ARRAY_NORMAL] if arrs.size() > Mesh.ARRAY_NORMAL and arrs[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
		var indices: PackedInt32Array = arrs[Mesh.ARRAY_INDEX] if arrs.size() > Mesh.ARRAY_INDEX and arrs[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var tri_count: int = indices.size() / 3 if not indices.is_empty() else verts.size() / 3
		for ti in tri_count:
			var i0: int = indices[ti * 3] if not indices.is_empty() else ti * 3
			var i1: int = indices[ti * 3 + 1] if not indices.is_empty() else ti * 3 + 1
			var i2: int = indices[ti * 3 + 2] if not indices.is_empty() else ti * 3 + 2
			var p0 := verts[i0]; var p1 := verts[i1]; var p2 := verts[i2]
			var cut_z := min_z
			if use_throat:
				var cx := (p0.x + p1.x + p2.x) / 3.0
				var minx := minf(p0.x, minf(p1.x, p2.x))
				var maxx := maxf(p0.x, maxf(p1.x, p2.x))
				if cx >= throat_x0 and cx <= throat_x1 and (maxx - minx) < 1.2:
					cut_z = throat_min_z
			var pts_in: Array[Vector3] = [p0, p1, p2]
			var nms_in: Array[Vector3] = [
				norms[i0] if i0 < norms.size() else Vector3.UP,
				norms[i1] if i1 < norms.size() else Vector3.UP,
				norms[i2] if i2 < norms.size() else Vector3.UP,
			]
			# Exact Sutherland-Hodgman plane clip (z >= cut_z) -> zero sawtooth triangle edges!
			var pts_out: Array[Vector3] = []
			var nms_out: Array[Vector3] = []
			for k in 3:
				var k_next := (k + 1) % 3
				var pa := pts_in[k]
				var pb := pts_in[k_next]
				var na := nms_in[k]
				var nb := nms_in[k_next]
				var in_a := pa.z >= cut_z
				var in_b := pb.z >= cut_z
				if in_a:
					pts_out.append(pa)
					nms_out.append(na)
				if in_a != in_b:
					var dz := pb.z - pa.z
					var t := clampf((cut_z - pa.z) / dz, 0.0, 1.0) if absf(dz) > 1e-6 else 0.5
					pts_out.append(pa.lerp(pb, t))
					var nn := na.lerp(nb, t)
					nms_out.append(nn.normalized() if nn.length_squared() > 1e-6 else Vector3.UP)
			if pts_out.size() >= 3:
				for t_i in range(1, pts_out.size() - 1):
					st.set_normal(nms_out[0]); st.add_vertex(pts_out[0])
					st.set_normal(nms_out[t_i]); st.add_vertex(pts_out[t_i])
					st.set_normal(nms_out[t_i + 1]); st.add_vertex(pts_out[t_i + 1])
		var mat := src_mesh.surface_get_material(s)
		var out_arrays := st.commit_to_arrays()
		if not out_arrays[Mesh.ARRAY_VERTEX].is_empty():
			var si := new_mesh.get_surface_count()
			new_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out_arrays)
			if mat != null:
				new_mesh.surface_set_material(si, mat)
	return new_mesh


static func _build_parking_bays_stencil_mesh(slot_indices: Array[int], mat: Material) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Original GLB bays tilt -20.22 deg (\ top-left): +lz along (-sin(abs), -cos(abs)), +lx along (+cos(abs), -sin(abs))
	var bay_rot := deg_to_rad(BG_BAY_ANGLE_DEG)
	var axis_x := Vector3(cos(bay_rot), 0.0, sin(bay_rot))
	var axis_z := Vector3(-sin(bay_rot), 0.0, cos(bay_rot))
	var hw: float = BAY_WIDTH_3D * 0.5
	var hl: float = BAY_LENGTH_3D * 0.5
	var line_t: float = 0.042
	var y_top: float = 0.008
	for si in slot_indices:
		var center := Vector3((-3.5 + float(si)) * BAY_SPACING_3D, y_top, BAY_CENTER_Z)
		var segs := [
			# Top horizontal bar (closed back of bay)
			[-hw, hl, hw, hl - line_t],
			# Left vertical bar
			[-hw, hl, -hw + line_t, -hl],
			# Right vertical bar
			[hw - line_t, hl, hw, -hl],
			# Bottom-left lip (open entrance U-stencil matching GLB)
			[-hw, -hl + line_t, -hw * 0.28, -hl],
			# Bottom-right lip
			[hw * 0.28, -hl + line_t, hw, -hl],
		]
		for sg in segs:
			var lx0: float = float(sg[0]); var lz0: float = float(sg[1])
			var lx1: float = float(sg[2]); var lz1: float = float(sg[3])
			var a := center + axis_x * lx0 - axis_z * lz0
			var b := center + axis_x * lx1 - axis_z * lz0
			var c := center + axis_x * lx1 - axis_z * lz1
			var d := center + axis_x * lx0 - axis_z * lz1
			_append_double_sided_quad(st, a, b, c, d, Vector3.UP)
	if mat != null:
		st.set_material(mat)
	var out := st.commit()
	if mat != null and out.get_surface_count() > 0:
		out.surface_set_material(0, mat)
	return out


static func _build_calibrated_bg_mesh(node_name: String, src_mesh: Mesh) -> ArrayMesh:
	if node_name.begins_with("ParkingMarkings__VIPGold"):
		var vip_mat := _calibrate_bg_material(src_mesh.surface_get_material(0)) if src_mesh.get_surface_count() > 0 else _get_named_bg_mat("VIPGold")
		return _build_parking_bays_stencil_mesh([0], vip_mat)
	if node_name.begins_with("ParkingMarkings__BayWhite"):
		var white_mat := _calibrate_bg_material(src_mesh.surface_get_material(0)) if src_mesh.get_surface_count() > 0 else _get_named_bg_mat("BayWhite")
		return _build_parking_bays_stencil_mesh([1, 2, 3, 4, 5, 6, 7], white_mat)

	var new_mesh := ArrayMesh.new()
	var is_foliage := node_name.begins_with("Bushes") or node_name.begins_with("Flowers") or node_name.begins_with("FlowerBeds")
	var is_bushes := node_name.begins_with("Bushes")
	var is_flowers := node_name.begins_with("Flowers") or node_name.begins_with("FlowerBeds")
	var is_vip_text := node_name.begins_with("VIPMarking__VIPGold")
	var is_queue_asphalt := node_name.begins_with("PassengerQueue")
	var is_queue_curbs := node_name.begins_with("QueueAndApronCurbs")
	var is_apron := node_name.begins_with("BoardingApron")
	var is_threshold := node_name.begins_with("PuzzleThreshold")
	var is_puzzle_floor := node_name.begins_with("EmptyPuzzleFloor")
	var is_grass_terrain := node_name.begins_with("GrassTerrain")
	var is_grass_details := node_name.begins_with("GrassDetails")
	var is_foundation := node_name.begins_with("Foundation")
	for s in src_mesh.get_surface_count():
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var arrs := src_mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrs[Mesh.ARRAY_VERTEX]
		var uvs: PackedVector2Array = arrs[Mesh.ARRAY_TEX_UV] if arrs.size() > Mesh.ARRAY_TEX_UV and arrs[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
		var indices: PackedInt32Array = arrs[Mesh.ARRAY_INDEX] if arrs.size() > Mesh.ARRAY_INDEX and arrs[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var tri_count: int = indices.size() / 3 if not indices.is_empty() else verts.size() / 3

		if is_foliage:
			var shift_z: float = DZ_UPPER if is_bushes else (DZ_PARKING if is_flowers else 0.0)
			for ti in tri_count:
				var i0: int = indices[ti * 3] if not indices.is_empty() else ti * 3
				var i1: int = indices[ti * 3 + 1] if not indices.is_empty() else ti * 3 + 1
				var i2: int = indices[ti * 3 + 2] if not indices.is_empty() else ti * 3 + 2
				var v0 := verts[i0]; var v1 := verts[i1]; var v2 := verts[i2]
				v0.z += shift_z; v1.z += shift_z; v2.z += shift_z
				var fn := (v2 - v0).cross(v1 - v0)
				fn = fn.normalized() if fn.length_squared() > 1e-10 else Vector3.UP
				st.set_normal(fn)
				if i0 < uvs.size(): st.set_uv(uvs[i0])
				st.add_vertex(v0)
				st.set_normal(fn)
				if i1 < uvs.size(): st.set_uv(uvs[i1])
				st.add_vertex(v1)
				st.set_normal(fn)
				if i2 < uvs.size(): st.set_uv(uvs[i2])
				st.add_vertex(v2)
		else:
			for ti in tri_count:
				var i0: int = indices[ti * 3] if not indices.is_empty() else ti * 3
				var i1: int = indices[ti * 3 + 1] if not indices.is_empty() else ti * 3 + 1
				var i2: int = indices[ti * 3 + 2] if not indices.is_empty() else ti * 3 + 2
				var v0 := verts[i0]
				var v1 := verts[i1]
				var v2 := verts[i2]
				if is_vip_text:
					# Recenter & size "VIP" floor text crisply atop VIP Bay 0 recessed dock floor
					var old_cx := -4.75
					var old_cz := -5.181818
					var new_cx := -3.5 * BAY_SPACING_3D
					v0.x = new_cx + (v0.x - old_cx) * 0.86
					v1.x = new_cx + (v1.x - old_cx) * 0.86
					v2.x = new_cx + (v2.x - old_cx) * 0.86
					v0.y += 0.008
					v1.y += 0.008
					v2.y += 0.008
					v0.z = BAY_CENTER_Z + (v0.z - old_cz) * 0.86
					v1.z = BAY_CENTER_Z + (v1.z - old_cz) * 0.86
					v2.z = BAY_CENTER_Z + (v2.z - old_cz) * 0.86
				elif is_queue_asphalt:
					var orig_zs := [v0.z, v1.z, v2.z]
					var vs_a := [v0, v1, v2]
					for vi in 3:
						var oz := float(orig_zs[vi])
						var vv: Vector3 = vs_a[vi]
						vv.z += DZ_UPPER
						if oz < -19.5: vv.z -= 2.0
						if oz > -7.42: vv.z = minf(vv.z, -7.28 + DZ_PARKING)
						var b10 := clampf((-7.45 - oz) / 0.85, 0.0, 1.0)
						var sc10 := lerpf(1.0, TRACK_SCALE_MULT, b10)
						vv.x = L1_TRACK_PIVOT.x + (vv.x - L1_TRACK_PIVOT.x) * sc10
						vv.z = L1_TRACK_PIVOT.z + (vv.z - L1_TRACK_PIVOT.z) * sc10
						var z_fade := -7.45 + DZ_PARKING
						if vv.z > z_fade:
							var ft := clampf((vv.z - z_fade) / 0.25, 0.0, 1.0)
							vv.y = lerpf(maxf(vv.y, 0.001), -0.002, ft)
						else:
							vv.y = maxf(vv.y, 0.001)
						vs_a[vi] = vv
					v0 = vs_a[0]; v1 = vs_a[1]; v2 = vs_a[2]
				elif is_queue_curbs:
					v0 = _calibrate_curb_vert(v0)
					v1 = _calibrate_curb_vert(v1)
					v2 = _calibrate_curb_vert(v2)
				elif is_apron or is_threshold:
					v0.z += DZ_PARKING
					v1.z += DZ_PARKING
					v2.z += DZ_PARKING
				elif is_puzzle_floor:
					if v0.z < -2.0: v0.z += DZ_PARKING
					if v1.z < -2.0: v1.z += DZ_PARKING
					if v2.z < -2.0: v2.z += DZ_PARKING
				elif is_grass_terrain:
					# Shift upper oval/feeder cutout 1:1 with DZ_UPPER and scale -10% ONLY around the inner track cutout,
					# preserving full outer terrain width so zero side foundation gaps appear on any level.
					for vi in 3:
						var vv: Vector3 = v0 if vi == 0 else (v1 if vi == 1 else v2)
						var oz := vv.z
						var t_blend := clampf((oz + 8.2) / 1.0, 0.0, 1.0)
						var zs: float = lerpf(DZ_UPPER, DZ_PARKING, t_blend)
						if oz < -18.0: zs -= 2.5
						vv.z += zs
						var b10 := clampf((-7.45 - oz) / 0.85, 0.0, 1.0)
						var edge_preserve := clampf((absf(vv.x - L1_TRACK_PIVOT.x) - 5.8) / 1.8, 0.0, 1.0)
						var sc_x := lerpf(lerpf(1.0, TRACK_SCALE_MULT, b10), 1.0, edge_preserve)
						var sc_z := lerpf(1.0, TRACK_SCALE_MULT, b10)
						vv.x = L1_TRACK_PIVOT.x + (vv.x - L1_TRACK_PIVOT.x) * sc_x
						if absf(vv.x) > 7.2:
							vv.x = signf(vv.x) * maxf(absf(vv.x), 8.25)
						vv.z = L1_TRACK_PIVOT.z + (vv.z - L1_TRACK_PIVOT.z) * sc_z
						if vi == 0: v0 = vv
						elif vi == 1: v1 = vv
						else: v2 = vv
				elif is_grass_details:
					var cz_g := (v0.z + v1.z + v2.z) / 3.0
					var gz_shift: float = DZ_UPPER if cz_g < -7.45 else DZ_PARKING
					v0.z += gz_shift; v1.z += gz_shift; v2.z += gz_shift
				elif is_foundation:
					if v0.z < -18.0: v0.z -= 2.5
					if v1.z < -18.0: v1.z -= 2.5
					if v2.z < -18.0: v2.z -= 2.5
					v0.y -= 0.08; v1.y -= 0.08; v2.y -= 0.08
				var fn := (v2 - v0).cross(v1 - v0)
				if fn.length_squared() > 1e-10:
					fn = fn.normalized()
				else:
					fn = Vector3.UP
				if absf(fn.y) > 0.92:
					fn = Vector3.UP
				st.set_normal(fn)
				if is_grass_terrain or is_puzzle_floor:
					st.set_uv(Vector2(v0.x * 0.22, v0.z * 0.22))
				elif i0 < uvs.size():
					st.set_uv(uvs[i0])
				st.add_vertex(v0)
				st.set_normal(fn)
				if is_grass_terrain or is_puzzle_floor:
					st.set_uv(Vector2(v1.x * 0.22, v1.z * 0.22))
				elif i1 < uvs.size():
					st.set_uv(uvs[i1])
				st.add_vertex(v1)
				st.set_normal(fn)
				if is_grass_terrain or is_puzzle_floor:
					st.set_uv(Vector2(v2.x * 0.22, v2.z * 0.22))
				elif i2 < uvs.size():
					st.set_uv(uvs[i2])
				st.add_vertex(v2)

		var mat := src_mesh.surface_get_material(s)
		var calibrated := _calibrate_bg_material(mat)
		if calibrated != null:
			st.set_material(calibrated)
		var out_arrays := st.commit_to_arrays()
		new_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out_arrays)
		if calibrated != null:
			new_mesh.surface_set_material(s, calibrated)
	return new_mesh


# Gameplay-only palette: preserve the approved preview's texture detail
# and baked lighting. These are material-space colors, not screenshot RGB.
static func _palette_tint(source: Color, original: Color, target: Color, contrast: float) -> Color:
	var delta := (source.get_luminance() - original.get_luminance()) * contrast
	return Color(clampf(target.r + delta, 0.0, 1.0), clampf(target.g + delta, 0.0, 1.0), clampf(target.b + delta, 0.0, 1.0), source.a)


static func _get_grass_texture() -> ImageTexture:
	if _cached_grass_tex != null:
		return _cached_grass_tex
	var sz: int = 256
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	# Original procedural texture pattern, retinted to the approved pink meadow.
	var base_a := Color("7EC644")
	var base_b := Color("72BA3A")
	for py in range(sz):
		var fy: float = float(py) / float(sz)
		for px in range(sz):
			var fx: float = float(px) / float(sz)
			var organic: float = 0.5 + 0.5 * (sin(TAU * fx * 2.0 + cos(TAU * fy * 2.0)) * 0.65 + sin(TAU * (fx - fy) * 3.0) * 0.35)
			var col: Color = base_a.lerp(base_b, clampf(organic, 0.0, 1.0))
			img.set_pixel(px, py, col)

	# Preserve the original subtle tileable tuft pattern.
	var blade_dark := Color("63AA2E")
	var blade_light := Color("91D456")
	var seed_val: int = 49157
	for _i in range(210):
		seed_val = (seed_val * 1103515245 + 12345) & 0x7fffffff
		var bx: int = seed_val % sz
		seed_val = (seed_val * 1103515245 + 12345) & 0x7fffffff
		var by: int = seed_val % sz
		var is_hl: bool = (_i % 3 == 0)
		var bcol: Color = blade_light if is_hl else blade_dark
		for dy in range(3):
			img.set_pixel((bx - dy + sz) % sz, (by - dy + sz) % sz, bcol)
			img.set_pixel((bx + dy + 1) % sz, (by - dy + sz) % sz, bcol)
	for y in sz:
		for x in sz:
			img.set_pixel(x, y, _palette_tint(img.get_pixel(x, y), Color("78C03F"), Color("E1ABAA"), 0.75))
	img.generate_mipmaps()
	_cached_grass_tex = ImageTexture.create_from_image(img)
	return _cached_grass_tex


static func _get_puzzle_floor_texture() -> ImageTexture:
	if _cached_puzzle_floor_tex != null:
		return _cached_puzzle_floor_tex
	var sz: int = 256
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	# Ultra-clean, bright neutral matte toy courtyard surface (<2.5% contrast variation so all 8 bus colors pop)
	var c_base := Color("DDD9D1")
	var c_soft := Color("D4D0C8")
	var c_speck := Color("CCC8C0")
	for py in range(sz):
		var fy: float = float(py) / float(sz)
		for px in range(sz):
			var fx: float = float(px) / float(sz)
			var wave: float = 0.5 + 0.5 * (sin(TAU * fx + cos(TAU * fy)) * 0.6 + cos(TAU * (fx + fy) * 2.0) * 0.4)
			var col: Color = c_base.lerp(c_soft, clampf(wave * 0.72, 0.0, 1.0))
			img.set_pixel(px, py, col)

	# Very subtle soft courtyard stone micro-specks without any grid lines or high-contrast patterns
	var seed_p: int = 7331
	for _i in range(180):
		seed_p = (seed_p * 1103515245 + 12345) & 0x7fffffff
		var sx: int = seed_p % sz
		seed_p = (seed_p * 1103515245 + 12345) & 0x7fffffff
		var sy: int = seed_p % sz
		img.set_pixel(sx, sy, c_speck)
		img.set_pixel((sx + 1) % sz, sy, c_speck)
	for y in sz:
		for x in sz:
			img.set_pixel(x, y, _palette_tint(img.get_pixel(x, y), Color("D9D5CD"), Color("BFC4D8"), 0.4))
	img.generate_mipmaps()
	_cached_puzzle_floor_tex = ImageTexture.create_from_image(img)
	return _cached_puzzle_floor_tex


static func _get_named_bg_mat(mname: String) -> StandardMaterial3D:
	if _cached_bg_mats.has(mname):
		return _cached_bg_mats[mname]
	var sm := StandardMaterial3D.new()
	sm.resource_name = mname
	var c := Color.WHITE
	match mname:
		"Foundation": c = Color("B8C2D4")
		"Grass":
			sm.albedo_color = Color.WHITE
			sm.albedo_texture = _get_grass_texture()
			sm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			sm.metallic = 0.0
			sm.roughness = 1.0
			sm.metallic_specular = 0.0
			sm.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
			sm.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT
			_cached_bg_mats[mname] = sm
			return sm
		"PuzzleFloor":
			sm.albedo_color = Color.WHITE
			sm.albedo_texture = _get_puzzle_floor_texture()
			sm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			sm.metallic = 0.0
			sm.roughness = 1.0
			sm.metallic_specular = 0.0
			sm.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
			sm.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT
			_cached_bg_mats[mname] = sm
			return sm
		"QueueAsphalt": c = Color("6E6D7C")
		"ParkingAsphalt": c = Color("6B6D7D")
		"CurbBase": c = Color("747987")
		"CurbBevel": c = Color("C9CED8")
		"CurbTop": c = Color("FFF9EF")
		"Pathway": c = Color("D9B1AF")
		"PathwayEdge": c = Color("B88F98")
		"VIPGold": c = Color("FFD94A")
		"BayWhite": c = Color("FFFFFF")
		"LeafDeep": c = Color("B95180")
		"LeafMid": c = Color("E68CA8")
		"LeafLight": c = Color("FFD1D8")
		"TreeTrunk": c = Color("8C542B")
		"TreeShadow": c = Color("C18C93")
		"PlantDark": c = Color("AF5578")
		"FlowerPink": c = Color("F9D3DC")
		"FlowerRed": c = Color("E38BA9")
		"FlowerOrange": c = Color("F0B3C5")
		"FlowerCenter": c = Color("F6E1AF")
		"FlowerCream": c = Color("FFF0EF")
		"GrassTuft": c = Color("D49C9D")
	sm.albedo_color = c
	sm.metallic = 0.0
	sm.roughness = 1.0
	sm.metallic_specular = 0.0
	sm.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	sm.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT
	if mname in ["CurbTop", "CurbBevel"]:
		sm.roughness = 0.57
		sm.metallic_specular = 0.20
		sm.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	_cached_bg_mats[mname] = sm
	return sm


static func _calibrate_bg_material(src_mat: Material) -> StandardMaterial3D:
	if not (src_mat is StandardMaterial3D):
		return null
	var mname := src_mat.resource_name
	if mname in [
		"Foundation", "Grass", "QueueAsphalt", "ParkingAsphalt", "PuzzleFloor",
		"CurbBase", "CurbBevel", "CurbTop", "Pathway", "PathwayEdge", "VIPGold", "BayWhite",
		"LeafDeep", "LeafMid", "LeafLight", "TreeTrunk", "TreeShadow", "PlantDark", "FlowerPink",
		"FlowerRed", "FlowerOrange", "FlowerCenter", "FlowerCream", "GrassTuft"
	]:
		return _get_named_bg_mat(mname)
	var sm := src_mat.duplicate() as StandardMaterial3D
	sm.metallic = 0.0
	sm.roughness = 1.0
	sm.metallic_specular = 0.0
	sm.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	sm.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT
	return sm


# ------------------------------------------------------------------------------
# PER-LEVEL 3D TRACK GEOMETRY BUILDER (Levels 2..6 keep unique shapes in 3D!)
# ------------------------------------------------------------------------------

# Theme materials are shared only by theme + source role, never mutated in
# place. Cached geometry retains its original material. Instance overrides
# cover both GLB surfaces and the generated meadow/wings/flower meshes.
static func _garden_material(base: Material, profile: Dictionary) -> Material:
	if not base is StandardMaterial3D:
		return base
	var role := base.resource_name
	if profile.id == "rose" or role not in ["Grass","GrassTuft","Pathway","PathwayEdge","FlowerPink","FlowerRed","FlowerOrange","FlowerCream","FlowerCenter"]:
		return base
	var key := String(profile.id) + ":" + role
	if _garden_theme_materials.has(key):
		return _garden_theme_materials[key]
	var mat := base.duplicate() as StandardMaterial3D
	mat.resource_name = role
	match role:
		"Grass":
			# Recolor the existing tileable texture by luminance, retaining
			# its blade detail and UVs, not multiplying pink RGB channels.
			var img := _get_grass_texture().get_image()
			var target := Color(profile.ground)
			for y in img.get_height():
				for x in img.get_width():
					img.set_pixel(x,y,_palette_tint(img.get_pixel(x,y),Color("E1ABAA"),target,0.85))
			img.generate_mipmaps()
			mat.albedo_texture = ImageTexture.create_from_image(img)
			mat.albedo_color = Color.WHITE
		"GrassTuft","PathwayEdge": mat.albedo_color = Color(profile.tuft)
		"Pathway": mat.albedo_color = Color(profile.ground).lightened(0.12)
		"FlowerPink","FlowerCream": mat.albedo_color = Color(profile.flower)
		"FlowerRed","FlowerOrange": mat.albedo_color = Color(profile.accent)
		"FlowerCenter": mat.albedo_color = Color("F6E1AF")
	_garden_theme_materials[key] = mat
	return mat


func _apply_garden_theme(level_id: int) -> void:
	var profile := GardenTheme.for_level(level_id)
	active_garden_theme_id = String(profile.id)
	if bg_root == null:
		return
	_apply_garden_theme_node(bg_root,profile)


func _apply_garden_theme_node(node: Node, profile: Dictionary) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.material_override != null:
			var role := mi.material_override.resource_name
			if role in ["Grass","GrassTuft","Pathway","PathwayEdge","FlowerPink","FlowerRed","FlowerOrange","FlowerCream","FlowerCenter"]:
				mi.material_override = _garden_material(_get_named_bg_mat(role),profile)
		elif mi.mesh != null:
			for i in mi.mesh.get_surface_count():
				var base := mi.mesh.surface_get_material(i)
				var themed := _garden_material(base,profile)
				if themed != base:
					mi.set_surface_override_material(i,themed)
				elif mi.get_surface_override_material(i) != null and base is StandardMaterial3D and base.resource_name in ["Grass","GrassTuft","Pathway","PathwayEdge","FlowerPink","FlowerRed","FlowerOrange","FlowerCream","FlowerCenter"]:
					mi.set_surface_override_material(i,null)
	for child in node.get_children():
		_apply_garden_theme_node(child,profile)


func set_track_shape_for_level(shape_def: RefCounted) -> void:
	if not _has_bg_glb:
		return
	var lvl_id: int = int(shape_def.level_id) if (shape_def != null and "level_id" in shape_def) else 1
	_active_track_level_id = lvl_id

	if lvl_id <= 1 or shape_def == null or shape_def.main_curve == null:
		if _gl_queue_asphalt != null:
			_gl_queue_asphalt.visible = true
		for curb_mi in _gl_curb_nodes:
			var key := String(curb_mi.name)
			if _cached_bg_meshes.has(key):
				curb_mi.mesh = _cached_bg_meshes[key]
		for grass_mi in _gl_grass_nodes:
			var g_key := String(grass_mi.name)
			if _cached_bg_meshes.has(g_key):
				grass_mi.mesh = _cached_bg_meshes[g_key]
		for gd in _gl_grass_details:
			var gd_name := String(gd.name)
			# Hide old faceted GLB bushes/flowers so Level 1 displays our sculpted 3D garden trees & blossoms cleanly
			gd.visible = gd_name.begins_with("GrassDetails")
		if _meadow_cover != null:
			_meadow_cover.visible = false
		if _custom_track_root != null:
			_custom_track_root.visible = false
		if _custom_garden_root != null:
			_custom_garden_root.visible = false
		if _l1_garden_root != null:
			_l1_garden_root.visible = true
		if _l1_throat_ext != null:
			_l1_throat_ext.visible = true
		_active_loop_3d = []
		active_loop_ground_length = REFERENCE_LOOP_GROUND_LENGTH
		_active_feeder_left_3d.clear()
		_active_feeder_right_3d.clear()
		_active_feeder_main_3d.clear()
		_active_feeder_center_3d.clear()
		_apply_garden_theme(lvl_id)
		mark_dirty(3)
		return

	if _l1_throat_ext != null:
		_l1_throat_ext.visible = false
	if _l1_garden_root != null:
		_l1_garden_root.visible = false

	# Level 2..6: hide Level 1 oval asphalt & keep ONLY the apron curb rim (z >= -7.30)
	if _gl_queue_asphalt != null:
		_gl_queue_asphalt.visible = false
	for curb_mi in _gl_curb_nodes:
		var key := String(curb_mi.name)
		if _cached_apron_curbs.has(key):
			curb_mi.mesh = _cached_apron_curbs[key]
	for grass_mi in _gl_grass_nodes:
		var g_key := String(grass_mi.name)
		if _cached_bg_meshes.has(g_key):
			grass_mi.mesh = _cached_bg_meshes[g_key]
	for gd in _gl_grass_details:
		gd.visible = false
	if _meadow_cover != null:
		_meadow_cover.visible = true

	var data: Dictionary = _get_or_build_level_track_3d(lvl_id, shape_def)
	_active_loop_3d = data["loop_3d"]
	active_loop_ground_length=0.0
	for i in _active_loop_3d.size():
		active_loop_ground_length+=_active_loop_3d[i].distance_to(_active_loop_3d[(i+1)%_active_loop_3d.size()])
	active_loop_ground_length=maxf(0.1,active_loop_ground_length)

	_active_feeder_left_3d = data["feeder_left_3d"]
	_active_feeder_right_3d = data["feeder_right_3d"]
	_active_feeder_main_3d = data["feeder_main_3d"]
	_active_feeder_center_3d = data["feeder_center_3d"]

	if _custom_track_root != null:
		for ch in _custom_track_root.get_children():
			ch.queue_free()
		for spec in [
			{"name": "ProcQueueAsphalt", "mesh": data["asphalt_mesh"], "mat": _get_named_bg_mat("QueueAsphalt")},
			{"name": "ProcCurbBase", "mesh": data["curb_base_mesh"], "mat": _get_named_bg_mat("CurbBase")},
			{"name": "ProcCurbBevel", "mesh": data["curb_bevel_mesh"], "mat": _get_named_bg_mat("CurbBevel")},
			{"name": "ProcCurbTop", "mesh": data["curb_top_mesh"], "mat": _get_named_bg_mat("CurbTop")},
		]:
			if spec["mesh"] != null:
				var mi := MeshInstance3D.new()
				mi.name = spec["name"]
				mi.mesh = spec["mesh"]
				mi.material_override = spec["mat"]
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				_custom_track_root.add_child(mi)
		_custom_track_root.visible = true

	if _custom_garden_root != null:
		var gdata := _get_or_build_level_garden_props(lvl_id, _active_loop_3d, _active_feeder_left_3d, _active_feeder_right_3d, _active_feeder_main_3d, _active_feeder_center_3d)
		_populate_garden_meshes(_custom_garden_root, gdata)
		_custom_garden_root.visible = true
	_apply_garden_theme(lvl_id)
	mark_dirty(3)


static func _populate_garden_meshes(parent_root: Node3D, gdata: Dictionary) -> void:
	for ch in parent_root.get_children():
		ch.queue_free()
	var specs: Array = [
		["ParkPathEdge", "PathwayEdge"],
		["ParkPathTop", "Pathway"],
		["ParkFlowerPink", "FlowerPink"],
		["ParkFlowerRed", "FlowerRed"],
		["ParkFlowerOrange", "FlowerOrange"],
		["ParkFlowerCream", "FlowerCream"],
		["ParkFlowerCenter", "FlowerCenter"],
	]
	for entry in specs:
		var key_name: String = entry[0]
		var mat_name: String = entry[1]
		var m: Variant = gdata.get(key_name, null)
		if m is ArrayMesh and (m as ArrayMesh).get_surface_count() > 0:
			var mi := MeshInstance3D.new()
			mi.name = key_name
			mi.mesh = m as ArrayMesh
			mi.material_override = _get_named_bg_mat(mat_name)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent_root.add_child(mi)


static func _append_tapered_cyl(st: SurfaceTool, center: Vector3, r_bot: float, r_top: float, h: float, segs: int = 10, cap_top: bool = true) -> void:
	for i in range(segs):
		var a0 := (float(i) / float(segs)) * TAU
		var a1 := (float(i + 1) / float(segs)) * TAU
		var c0 := cos(a0); var s0 := sin(a0)
		var c1 := cos(a1); var s1 := sin(a1)
		var b0 := center + Vector3(c0 * r_bot, 0.0, s0 * r_bot)
		var b1 := center + Vector3(c1 * r_bot, 0.0, s1 * r_bot)
		var t0 := center + Vector3(c0 * r_top, h, s0 * r_top)
		var t1 := center + Vector3(c1 * r_top, h, s1 * r_top)
		var n_side := Vector3(cos((a0 + a1) * 0.5), 0.28, sin((a0 + a1) * 0.5)).normalized()
		_append_double_sided_quad(st, b0, t0, t1, b1, n_side)
		if cap_top:
			_append_oriented_tri(st, center + Vector3(0.0, h, 0.0), t0, t1, Vector3.UP)


static func _append_sculpted_garden_tree(
	_st_shadow: SurfaceTool, st_trunk: SurfaceTool,
	st_deep: SurfaceTool, st_mid: SurfaceTool, st_light: SurfaceTool,
	pos: Vector3, sc: float, is_pine: bool
) -> void:
	# Visible tall warm wooden cedar trunk supporting the canopy cleanly above lawn (zero tree shadow on grass)
	var trunk_h: float = (0.58 if is_pine else 0.72) * sc
	_append_tapered_cyl(st_trunk, pos, 0.165 * sc, 0.115 * sc, trunk_h, 10, true)

	if is_pine:
		# Sculpted 3-tier toy-3D pine tree matching Loading Screen silhouette
		_append_tapered_cyl(st_deep, pos + Vector3(0.0, 0.42 * sc, 0.0), 0.54 * sc, 0.20 * sc, 0.42 * sc, 12, true)
		_append_tapered_cyl(st_mid, pos + Vector3(0.0, 0.72 * sc, 0.0), 0.44 * sc, 0.14 * sc, 0.38 * sc, 12, true)
		_append_tapered_cyl(st_light, pos + Vector3(0.0, 1.00 * sc, 0.0), 0.30 * sc, 0.04 * sc, 0.34 * sc, 12, true)
	else:
		# Sculpted lush multi-puff oak tree raised cleanly on cedar trunk
		_append_tapered_cyl(st_deep, pos + Vector3(0.0, 0.50 * sc, 0.0), 0.46 * sc, 0.52 * sc, 0.18 * sc, 12, true)
		_append_dome_lobe(st_deep, pos + Vector3(0.0, 0.66 * sc, 0.0), 0.52 * sc, 0.36 * sc, 0.50 * sc)
		_append_dome_lobe(st_mid, pos + Vector3(-0.20 * sc, 0.74 * sc, 0.12 * sc), 0.34 * sc, 0.30 * sc, 0.34 * sc)
		_append_dome_lobe(st_mid, pos + Vector3(0.22 * sc, 0.76 * sc, -0.08 * sc), 0.32 * sc, 0.30 * sc, 0.32 * sc)
		_append_dome_lobe(st_light, pos + Vector3(-0.02 * sc, 0.90 * sc, 0.02 * sc), 0.28 * sc, 0.24 * sc, 0.28 * sc)


static func _is_pt_clear_of_tracks(p: Vector3, lvl_id: int, loop_pts: Array[Vector3], feeders: Array, min_dist: float) -> bool:
	if lvl_id <= 1:
		# Level 1 GLB oval centered at BG_OVAL_CENTER (RX=3.84, RZ=2.31) + feeder on upper right
		var dx: float = (p.x - BG_OVAL_CENTER.x) / (BG_OVAL_RX + 1.55)
		var dz: float = (p.z - BG_OVAL_CENTER.z) / (BG_OVAL_RZ + 1.45)
		if (dx * dx + dz * dz) <= 1.0:
			return false
		if p.x > 3.2 and p.z < -11.5:
			return false
		if absf(p.x) < 1.85 and p.z > -10.8:
			return false
		return true
	if _dist_to_polyline_xz(p, loop_pts) < min_dist:
		return false
	for f_poly in feeders:
		if _dist_to_polyline_xz(p, f_poly) < min_dist:
			return false
	return true


static func _append_dome_lobe(st: SurfaceTool, center: Vector3, rx: float, ry: float, rz: float) -> void:
	var rings: int = 6
	var segs: int = 12
	for r in range(rings):
		var phi0: float = (float(r) / float(rings)) * (PI * 0.5)
		var phi1: float = (float(r + 1) / float(rings)) * (PI * 0.5)
		var y0: float = sin(phi0)
		var y1: float = sin(phi1)
		var cr0: float = cos(phi0)
		var cr1: float = cos(phi1)
		for s in range(segs):
			var th0: float = (float(s) / float(segs)) * TAU
			var th1: float = (float(s + 1) / float(segs)) * TAU
			var n00 := Vector3(cos(th0) * cr0, y0, sin(th0) * cr0).normalized()
			var n10 := Vector3(cos(th1) * cr0, y0, sin(th1) * cr0).normalized()
			var n11 := Vector3(cos(th1) * cr1, y1, sin(th1) * cr1).normalized()
			var n01 := Vector3(cos(th0) * cr1, y1, sin(th0) * cr1).normalized()
			var p00 := center + Vector3(n00.x * rx, n00.y * ry, n00.z * rz)
			var p10 := center + Vector3(n10.x * rx, n10.y * ry, n10.z * rz)
			var p11 := center + Vector3(n11.x * rx, n11.y * ry, n11.z * rz)
			var p01 := center + Vector3(n01.x * rx, n01.y * ry, n01.z * rz)
			st.set_normal(n00); st.add_vertex(p00)
			st.set_normal(n10); st.add_vertex(p10)
			st.set_normal(n11); st.add_vertex(p11)
			st.set_normal(n00); st.add_vertex(p00)
			st.set_normal(n11); st.add_vertex(p11)
			st.set_normal(n01); st.add_vertex(p01)


static func _append_flower_blossom(st_petal: SurfaceTool, st_center: SurfaceTool, pos: Vector3, radius: float) -> void:
	for k in range(5):
		var ang: float = float(k) * (TAU / 5.0)
		var pc := pos + Vector3(cos(ang) * radius * 0.56, 0.0, sin(ang) * radius * 0.56)
		var pr: float = radius * 0.42
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var side := Vector3(-dir.z, 0.0, dir.x)
		var v0 := pc - dir * (pr * 0.7) - side * (pr * 0.65)
		var v1 := pc + dir * (pr * 0.9) - side * (pr * 0.45)
		var v2 := pc + dir * (pr * 0.9) + side * (pr * 0.45)
		var v3 := pc - dir * (pr * 0.7) + side * (pr * 0.65)
		_append_double_sided_quad(st_petal, v0, v1, v2, v3, Vector3.UP)
	var cr: float = radius * 0.36
	var c0 := pos + Vector3(-cr, 0.008, -cr)
	var c1 := pos + Vector3(cr, 0.008, -cr)
	var c2 := pos + Vector3(cr, 0.008, cr)
	var c3 := pos + Vector3(-cr, 0.008, cr)
	_append_double_sided_quad(st_center, c0, c1, c2, c3, Vector3.UP)


static func _get_or_build_level_garden_props(lvl_id: int, loop_pts: Array[Vector3], f_left: Array[Vector3], f_right: Array[Vector3], f_main: Array[Vector3], f_center: Array[Vector3] = []) -> Dictionary:
	if _cached_level_garden.has(lvl_id):
		return _cached_level_garden[lvl_id]

	var st_path_edge := SurfaceTool.new(); st_path_edge.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_path_top := SurfaceTool.new(); st_path_top.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_tree_shadow := SurfaceTool.new(); st_tree_shadow.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_tree_trunk := SurfaceTool.new(); st_tree_trunk.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_leaf_deep := SurfaceTool.new(); st_leaf_deep.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_leaf_mid := SurfaceTool.new(); st_leaf_mid.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_leaf_light := SurfaceTool.new(); st_leaf_light.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_f_pink := SurfaceTool.new(); st_f_pink.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_f_red := SurfaceTool.new(); st_f_red.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_f_orange := SurfaceTool.new(); st_f_orange.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_f_cream := SurfaceTool.new(); st_f_cream.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_f_center := SurfaceTool.new(); st_f_center.begin(Mesh.PRIMITIVE_TRIANGLES)

	var closed_loop: Array[Vector3] = loop_pts.duplicate()
	if not closed_loop.is_empty():
		closed_loop.append(loop_pts[0])
	var feeders: Array = []
	if not f_left.is_empty(): feeders.append(f_left)
	if not f_right.is_empty(): feeders.append(f_right)
	if not f_main.is_empty(): feeders.append(f_main)
	if not f_center.is_empty(): feeders.append(f_center)

	var y_ground: float = 0.037

	# Sculpted toy-3D garden trees (layered pines & multi-lobe canopy trees) + blossoms across Levels 1..6
	var flower_sts: Array = [st_f_cream, st_f_pink, st_f_red, st_f_orange]
	var candidates: Array[Vector2] = [
		Vector2(-5.45, -16.6), Vector2(-5.20, -13.6), Vector2(-5.15, -10.8), Vector2(-4.45, -9.25),
		Vector2(5.45, -16.6), Vector2(5.20, -13.6), Vector2(5.15, -10.8), Vector2(4.45, -9.25),
		Vector2(-3.65, -16.9), Vector2(3.65, -16.9),
		Vector2(-2.95, -9.45), Vector2(2.95, -9.45), Vector2(-7.05, -14.8), Vector2(7.05, -14.8),
	]
	var placed_idx: int = 0
	for bi in range(candidates.size()):
		var c2: Vector2 = candidates[bi]
		var pt3 := Vector3(c2.x, y_ground, c2.y)
		if not _is_pt_clear_of_tracks(pt3, lvl_id, closed_loop, feeders, PROC_ROAD_HW + 0.86):
			continue
		if absf(absf(c2.x) - 6.35) < 0.68:
			continue
		var sc_b: float = 0.86 + float((bi + lvl_id) % 3) * 0.14
		# Tree meshes are intentionally omitted; retain the small flower accents.

		# Small colorful park flowers nestled near each tree trunk
		for fk in range(2):
			var ang_f: float = float(placed_idx * 2 + fk) * 1.45
			var fp := Vector3(c2.x + cos(ang_f) * 0.68 * sc_b, y_ground + 0.035, c2.y + sin(ang_f) * 0.62 * sc_b)
			if fp.z <= -8.95 and absf(absf(fp.x) - 6.35) >= 0.45 and _is_pt_clear_of_tracks(fp, lvl_id, closed_loop, feeders, PROC_ROAD_HW + 0.52):
				var f_st: SurfaceTool = flower_sts[(placed_idx + fk) % flower_sts.size()]
				_append_flower_blossom(f_st, st_f_center, fp, 0.14 + float(fk) * 0.022)
		placed_idx += 1

	var out := {
		"ParkPathEdge": _commit_indexed_st(st_path_edge),
		"ParkPathTop": _commit_indexed_st(st_path_top),
		"ParkTreeShadow": _commit_indexed_st(st_tree_shadow),
		"ParkTreeTrunk": _commit_indexed_st(st_tree_trunk),
		"ParkBushDeep": _commit_indexed_st(st_leaf_deep),
		"ParkBushMid": _commit_indexed_st(st_leaf_mid),
		"ParkBushLight": _commit_indexed_st(st_leaf_light),
		"ParkFlowerPink": _commit_indexed_st(st_f_pink),
		"ParkFlowerRed": _commit_indexed_st(st_f_red),
		"ParkFlowerOrange": _commit_indexed_st(st_f_orange),
		"ParkFlowerCream": _commit_indexed_st(st_f_cream),
		"ParkFlowerCenter": _commit_indexed_st(st_f_center),
	}
	if lvl_id > 6:
		for cached_id in _cached_level_garden.keys():
			if int(cached_id) > 6 and int(cached_id) != lvl_id:
				_cached_level_garden.erase(cached_id)
	_cached_level_garden[lvl_id] = out
	return out


const L26_Z_OFFSET: float = 0.08


static func _map_2d_pt_to_3d(p: Vector2, mid_x: float, max_y: float, s: Vector2) -> Vector3:
	return Vector3((p.x - mid_x) * s.x, 0.0, (-8.56 + DZ_UPPER + L26_Z_OFFSET) + (p.y - max_y) * s.y)


static func _resample_curve_2d(c: Curve2D, step_px: float, is_closed: bool) -> Array[Vector2]:
	var out: Array[Vector2] = []
	if c == null:
		return out
	var length := c.get_baked_length()
	if length <= 0.1:
		return out
	var n := maxi(16, int(round(length / step_px)))
	for i in range(n if is_closed else n + 1):
		var d := (float(i) / float(n)) * length
		out.append(c.sample_baked(d))
	return out


static func _build_feeder_3d_samples(c: Curve2D, mid_x: float, max_y: float, s: Vector2) -> Array[Vector3]:
	var raw := _resample_curve_2d(c, 4.0, false)
	var mapped: Array[Vector3] = []
	for p2 in raw:
		var p3 := _map_2d_pt_to_3d(p2, mid_x, max_y, s)
		# Keep sufficient road behind the portrait frame for a short
		# staged queue. Do not truncate the line at its first visible row.
		if p3.x < -15.0 or p3.x > 15.0 or p3.z < -29.0:
			continue
		mapped.append(p3)
	# If the authored curve starts inside the staging envelope, extend
	# its outer tangent. This changes only the hidden continuation,
	# keeping the visible sweep and the merge endpoint intact.
	if mapped.size() >= 2:
		var d0 := (mapped[0] - mapped[1]).normalized()
		if d0.length_squared() > 0.5:
			for k in 100:
				var p: Vector3 = mapped[0]
				if absf(p.x)>=15.0 or p.z<=-29.0 or p.z>=-7.0:
					break
				mapped.push_front(p+d0*0.25)
	elif raw.size() >= 2:
		var p_end := _map_2d_pt_to_3d(raw[raw.size() - 1], mid_x, max_y, s)
		var p_prev := _map_2d_pt_to_3d(raw[0], mid_x, max_y, s)
		var dir := (p_prev - p_end).normalized()
		for k in range(12, -1, -1):
			mapped.append(p_end + dir * (float(k) * 0.85))
	return mapped


# World-space feeder approach. Keep the existing merge and its terminal
# tangent, but route the upstream queue from the upper edge of the stage.
# Reject approaches which cross the loop or bend too tightly for four lanes.
# Round only high-curvature stretches, with a bounded displacement.
# The road and passenger paths are rebuilt from the same resulting points.
static func _round_physical_loop(points: Array[Vector3]) -> Array[Vector3]:
	if points.size()<16:
		return points
	var result := points.duplicate()
	var n := points.size()
	var bottom := -INF
	for p in points:
		bottom=maxf(bottom,p.z)
	# Estimate bend radius over a real world-distance neighborhood.
	for iteration in 3:
		var next := result.duplicate()
		for i in n:
			var left := i
			var right := i
			var dl := 0.0
			var dr := 0.0
			for j in range(1,mini(floori(float(n)/4.0),32)):
				var index := posmod(i-j,n)
				dl+=result[index].distance_to(result[left])
				left=index
				if dl>=0.44:
					break
			for j in range(1,mini(floori(float(n)/4.0),32)):
				var index := posmod(i+j,n)
				dr+=result[index].distance_to(result[right])
				right=index
				if dr>=0.44:
					break
			var a: Vector3 = result[i]-result[left]
			var b: Vector3 = result[right]-result[i]
			var angle := a.angle_to(b)
			if angle<0.001:
				continue
			var radius := (dl+dr)*0.5/angle
			if radius>=1.18:
				continue
			var weight := clampf((1.18-radius)/1.18,0.0,1.0)*0.72
			var smoothed: Vector3 = result[left].lerp(result[right],dl/maxf(0.00001,dl+dr))
			var candidate: Vector3 = result[i].lerp(smoothed,weight)
			var displacement := candidate-points[i]
			if displacement.length()>0.28:
				candidate=points[i]+displacement.normalized()*0.28
			next[i]=candidate
		result=next
	var new_bottom := -INF
	for p in result:
		new_bottom=maxf(new_bottom,p.z)
	for i in n:
		result[i].z+=bottom-new_bottom
	return result

static func _attach_feeder_to_loop(path: Array[Vector3],loop: Array[Vector3]) -> Array[Vector3]:
	if path.size()<2 or loop.is_empty():
		return path
	var endpoint: Vector3 = path.back()
	var best: Vector3 = endpoint
	var nearest := INF
	for i in loop.size():
		var a: Vector3 = loop[i]
		var b: Vector3 = loop[(i+1)%loop.size()]
		var d := b-a
		var u := clampf((endpoint-a).dot(d)/maxf(0.000001,d.length_squared()),0,1)
		var point := a+d*u
		var gap := point.distance_squared_to(endpoint)
		if gap<nearest:
			nearest=gap
			best=point
	var shift := best-endpoint
	var result := path.duplicate()
	var distance := 0.0
	for i in range(path.size()-1,-1,-1):
		if i<path.size()-1:
			distance+=path[i].distance_to(path[i+1])
		if distance>=2.2:
			break
		var t := 1.0-distance/2.2
		result[i]+=shift*t*t*(3.0-2.0*t)
	return result


static func _reference_feeder_approach(path: Array[Vector3],loop: Array[Vector3],side: float) -> Array[Vector3]:
	if path.size()<8 or loop.size()<8:
		return path
	var closed := loop.duplicate()
	closed.append(loop[0])
	var extent := 0.0
	for p in loop:
		extent=maxf(extent,absf(p.x))
	var x := side*clampf(extent+2.05,6.15,6.95)
	var start := Vector3(x,0,-26.5)
	var best: Array[Vector3] = []
	var best_score := -INF
	var distance := 0.0
	for i in range(path.size()-2,2,-1):
		distance+=path[i].distance_to(path[i+1])
		if distance<2.0 or i%8!=0:
			continue
		if distance>5.6:
			break
		var join := path[i]
		if absf(join.x)>7.25 or join.x*side<0.0:
			continue
		if _dist_to_polyline_xz(join,closed)<PROC_ROAD_HW*1.75:
			continue
		var tangent := (path[i+1]-path[i-1]).normalized()
		for handle in [1.6,2.3,3.0]:
			var c1 := Vector3(x,0,join.z-3.2)
			var c2 := join-tangent*float(handle)
			var approach: Array[Vector3] = []
			var minimum := INF
			var valid := true
			# Dense, ordered samples feed the same asphalt and lane paths.
			for k in range(101):
				var t := float(k)/100.0
				var inv := 1.0-t
				var q := start*inv*inv*inv+c1*3.0*inv*inv*t+c2*3.0*inv*t*t+join*t*t*t
				if _dist_to_polyline_xz(q,closed)<PROC_ROAD_HW*1.75:
					valid=false
					break
				approach.append(q)
			if not valid:
				continue
			for j in range(1,approach.size()-1):
				var a := approach[j]-approach[j-1]
				var b := approach[j+1]-approach[j]
				var angle := a.angle_to(b)
				if angle>0.0001:
					minimum=minf(minimum,minf(a.length(),b.length())/angle)
			# Road half width is 0.882; prefer a generous shoulder radius.
			if minimum<PROC_ROAD_HW*1.15:
				continue
			var score := minimum-absf(join.x-x)*0.05
			if score>best_score:
				best_score=score
				best=approach
				for j in range(i+1,path.size()):
					best.append(path[j])
	return best if not best.is_empty() else path


static func _dist_to_polyline_xz(pt: Vector3, poly: Array[Vector3]) -> float:
	var best_sq := 1e9
	for i in range(poly.size() - 1):
		var a := Vector2(poly[i].x, poly[i].z)
		var b := Vector2(poly[i + 1].x, poly[i + 1].z)
		var p := Vector2(pt.x, pt.z)
		var ab := b - a
		var ab_sq := ab.length_squared()
		var t := clampf((p - a).dot(ab) / ab_sq, 0.0, 1.0) if ab_sq > 1e-6 else 0.0
		var d_sq := p.distance_squared_to(a + ab * t)
		if d_sq < best_sq:
			best_sq = d_sq
	return sqrt(best_sq)


static func _commit_indexed_st(st: SurfaceTool) -> ArrayMesh:
	st.index()
	return st.commit()


static func _append_oriented_tri(st: SurfaceTool, v0: Vector3, v1: Vector3, v2: Vector3, outward_n: Vector3) -> void:
	st.set_normal(outward_n)
	if (v2 - v0).cross(v1 - v0).dot(outward_n) >= 0.0:
		st.add_vertex(v0)
		st.set_normal(outward_n); st.add_vertex(v1)
		st.set_normal(outward_n); st.add_vertex(v2)
	else:
		st.add_vertex(v0)
		st.set_normal(outward_n); st.add_vertex(v2)
		st.set_normal(outward_n); st.add_vertex(v1)


static func _append_quad(st: SurfaceTool, v0: Vector3, v1: Vector3, v2: Vector3, v3: Vector3, n: Vector3) -> void:
	_append_oriented_tri(st, v0, v1, v2, n)
	_append_oriented_tri(st, v0, v2, v3, n)


static func _append_double_sided_quad(st: SurfaceTool, v0: Vector3, v1: Vector3, v2: Vector3, v3: Vector3, n: Vector3) -> void:
	_append_oriented_tri(st, v0, v1, v2, n)
	_append_oriented_tri(st, v0, v2, v3, n)


## Build a 2x-thinner, sleekly chamfered 3-tier threshold strip separating
## ParkingAsphalt (y ~ 0.000) and PuzzleFloor (y ~ -0.015) with zero floating gap.
static func _append_thin_apron_divider(
	st_base: SurfaceTool, st_bevel: SurfaceTool, st_top: SurfaceTool,
	x0: float, x1: float, div_z: float
) -> void:
	var bw := 0.021 * CURB_TRIM_SCALE
	var mw := 0.015 * CURB_TRIM_SCALE
	var tw := 0.010 * CURB_TRIM_SCALE
	var p_in_bot := Vector3(0.0, -0.002, div_z - bw)
	var p_in_mid := Vector3(0.0, 0.016 * CURB_TRIM_SCALE, div_z - mw)
	var p_in_top := Vector3(0.0, 0.030 * CURB_TRIM_SCALE, div_z - tw)
	var p_out_top := Vector3(0.0, 0.030 * CURB_TRIM_SCALE, div_z + tw)
	var p_out_mid := Vector3(0.0, 0.014 * CURB_TRIM_SCALE, div_z + mw)
	var p_out_bot := Vector3(0.0, -0.016, div_z + bw)

	var make_edge := func(p_a: Vector3, p_b: Vector3) -> Array[Vector3]:
		return [
			Vector3(x0, p_a.y, p_a.z),
			Vector3(x1, p_a.y, p_a.z),
			Vector3(x1, p_b.y, p_b.z),
			Vector3(x0, p_b.y, p_b.z),
		]

	# Lower/upper seating skirt grounded directly into asphalt & courtyard floor
	var q_in_base: Array[Vector3] = make_edge.call(p_in_bot, p_in_mid)
	_append_double_sided_quad(st_base, q_in_base[0], q_in_base[3], q_in_base[2], q_in_base[1], Vector3(0.0, 0.65, -0.76).normalized())
	var q_out_base: Array[Vector3] = make_edge.call(p_out_bot, p_out_mid)
	_append_double_sided_quad(st_base, q_out_base[0], q_out_base[1], q_out_base[2], q_out_base[3], Vector3(0.0, 0.55, 0.84).normalized())

	# Satin chamfer shoulders
	var q_in_bev: Array[Vector3] = make_edge.call(p_in_mid, p_in_top)
	_append_double_sided_quad(st_bevel, q_in_bev[0], q_in_bev[3], q_in_bev[2], q_in_bev[1], Vector3(0.0, 0.85, -0.52).normalized())
	var q_out_bev: Array[Vector3] = make_edge.call(p_out_mid, p_out_top)
	_append_double_sided_quad(st_bevel, q_out_bev[0], q_out_bev[1], q_out_bev[2], q_out_bev[3], Vector3(0.0, 0.82, 0.57).normalized())

	# Crisp thin white crown
	var q_top: Array[Vector3] = make_edge.call(p_in_top, p_out_top)
	_append_double_sided_quad(st_top, q_top[0], q_top[3], q_top[2], q_top[1], Vector3.UP)


static func _append_curb_run(
	st_base: SurfaceTool, st_bevel: SurfaceTool, st_top: SurfaceTool,
	pts: Array[Vector3], out_dirs: Array[Vector3], is_closed: bool
) -> void:
	var n := pts.size()
	if n < 2:
		return
	var seg_count := n if is_closed else n - 1
	for i in seg_count:
		var i0 := i
		var i1 := (i + 1) % n
		var p0 := pts[i0]
		var p1 := pts[i1]
		var o0 := out_dirs[i0]
		var o1 := out_dirs[i1]

		# Thin sleek sculpted 3D curbs across loop, feeders, throat & divider
		var bw := 0.042 * CURB_TRIM_SCALE
		var tw := 0.030 * CURB_TRIM_SCALE
		# Inner and outer faces for CurbBase
		var bi0 := p0 - o0 * bw; bi0.y = 0.028
		var bi1 := p1 - o1 * bw; bi1.y = 0.028
		var bo0 := p0 + o0 * bw; bo0.y = 0.028
		var bo1 := p1 + o1 * bw; bo1.y = 0.028

		var mi0 := p0 - o0 * bw; mi0.y = lerpf(0.028, 0.072, CURB_TRIM_SCALE)
		var mi1 := p1 - o1 * bw; mi1.y = lerpf(0.028, 0.072, CURB_TRIM_SCALE)
		var mo0 := p0 + o0 * bw; mo0.y = lerpf(0.028, 0.072, CURB_TRIM_SCALE)
		var mo1 := p1 + o1 * bw; mo1.y = lerpf(0.028, 0.072, CURB_TRIM_SCALE)

		var ti0 := p0 - o0 * tw; ti0.y = lerpf(0.028, 0.110, CURB_TRIM_SCALE)
		var ti1 := p1 - o1 * tw; ti1.y = lerpf(0.028, 0.110, CURB_TRIM_SCALE)
		var to0 := p0 + o0 * tw; to0.y = lerpf(0.028, 0.110, CURB_TRIM_SCALE)
		var to1 := p1 + o1 * tw; to1.y = lerpf(0.028, 0.110, CURB_TRIM_SCALE)

		var hi0 := p0 - o0 * tw; hi0.y = lerpf(0.028, 0.138, CURB_TRIM_SCALE)
		var hi1 := p1 - o1 * tw; hi1.y = lerpf(0.028, 0.138, CURB_TRIM_SCALE)
		var ho0 := p0 + o0 * tw; ho0.y = lerpf(0.028, 0.138, CURB_TRIM_SCALE)
		var ho1 := p1 + o1 * tw; ho1.y = lerpf(0.028, 0.138, CURB_TRIM_SCALE)

		var n_out := ((o0 + o1) * 0.5).normalized()
		var n_in := -n_out
		var n_b_out := (n_out + Vector3.UP).normalized()
		var n_b_in := (n_in + Vector3.UP).normalized()

		# Outer & inner walls
		_append_double_sided_quad(st_base, bo0, mo0, mo1, bo1, n_out)
		_append_double_sided_quad(st_base, bi0, bi1, mi1, mi0, n_in)
		# Bevels
		_append_double_sided_quad(st_bevel, mo0, to0, to1, mo1, n_b_out)
		_append_double_sided_quad(st_bevel, mi0, mi1, ti1, ti0, n_b_in)
		# Top white band + top edges
		_append_double_sided_quad(st_top, to0, ho0, ho1, to1, n_out)
		_append_double_sided_quad(st_top, ti0, ti1, hi1, hi0, n_in)
		_append_double_sided_quad(st_top, hi0, hi1, ho1, ho0, Vector3.UP)


# Reference data: Bus Fever Party 1.3.5, 21 numbered conveyor prefabs.
# Median length/capacity = 0.151786627 Unity units. Queue spacing = 0.17.
# Convert with the existing parking-bay calibration, not a model rescale.
const REFERENCE_UNIT_RATIO: float = BAY_SPACING_3D / 0.442
const REFERENCE_LOOP_PITCH: float = 0.15178662703304152 * REFERENCE_UNIT_RATIO
const REFERENCE_QUEUE_PITCH: float = 0.17 * REFERENCE_UNIT_RATIO
const REFERENCE_GROUP_PITCH: float = 0.13 * REFERENCE_UNIT_RATIO

static func reference_row_budget(shape_def: RefCounted, available_rows: int) -> int:
	# Use the same road centerline that the renderer actually uses. Level 1
	# is the original GLB ellipse; all later levels use generated geometry.
	var points: Array[Vector3] = []
	if shape_def.level_id == 1:
		for i in 192:
			var a := TAU * float(i) / 192.0
			points.append(BG_OVAL_CENTER + Vector3(cos(a)*BG_OVAL_RX,0.0,sin(a)*BG_OVAL_RZ))
	else:
		points = _get_or_build_level_track_3d(shape_def.level_id,shape_def)["loop_3d"]
	if points.size() < 3:
		return maxi(1,mini(available_rows,shape_def.total_loop_slots))
	var center_len := 0.0
	var lengths := PackedFloat32Array([0.0,0.0,0.0,0.0])
	var last: Array[Vector3] = []
	var first: Array[Vector3] = []
	for i in points.size():
		var tangent := (points[(i+1)%points.size()] - points[(i-1+points.size())%points.size()]).normalized()
		var normal := Vector3(-tangent.z,0,tangent.x)
		var positions: Array[Vector3] = []
		for lane in 4:
			positions.append(points[i]+normal*((float(lane)-1.5)*PASSENGER_LANE_SPACING_3D))
			if i>0:
				lengths[lane]+=positions[lane].distance_to(last[lane])
		if i==0:
			first=positions
		last=positions
		center_len+=points[i].distance_to(points[(i+1)%points.size()])
	for lane in 4:
		lengths[lane]+=first[lane].distance_to(last[lane])
	var shortest: float = lengths[0]
	for lane in 4:
		shortest=minf(shortest,lengths[lane])
	var head_clearance := maxf(PASSENGER_HEAD_DIAMETER*PASSENGER_PACKING_SCALE+0.008,REFERENCE_GROUP_PITCH)
	# Polygon corners need a small chord-clearance allowance beyond average arc pitch.
	if shape_def.level_id!=1:
		head_clearance+=0.021 if shape_def.kind==TrackShapeDefinition.ShapeKind.ROUNDED_SQUARE else 0.011
	# Independent reconstruction: original ratio sets desired density;
	# shortest lane imposes a physical upper bound. Do not import prefab IDs.
	var desired := roundi(center_len/REFERENCE_LOOP_PITCH)
	var safe := floori(shortest/head_clearance) + 1
	return maxi(1,mini(available_rows,mini(desired,safe)))


static func _get_or_build_level_track_3d(lvl_id: int, shape_def: RefCounted) -> Dictionary:
	if _cached_level_tracks.has(lvl_id):
		return _cached_level_tracks[lvl_id]

	var main_2d := _resample_curve_2d(shape_def.main_curve, 3.5, true)
	var min_x := 1e9; var max_x := -1e9
	var min_y := 1e9; var max_y := -1e9
	for p in main_2d:
		min_x = minf(min_x, p.x); max_x = maxf(max_x, p.x)
		min_y = minf(min_y, p.y); max_y = maxf(max_y, p.y)
	var mid_x := (min_x + max_x) * 0.5
	# Geometry profile: reference screen footprint is a calibration, not a
	# copied prefab. Both road mesh and passenger anchors use these axes.
	# Preserve larger existing shapes; give compact shapes more usable width.
	var span_x := maxf(1.0,max_x-min_x)
	var span_y := maxf(1.0,max_y-min_y)
	var old_scale := minf(8.6/span_x,5.20/span_y)*TRACK_SCALE_MULT
	if shape_def.reference_span.x>0.0:
		var width := clampf(shape_def.reference_span.x*REFERENCE_UNIT_RATIO,4.8,8.6)
		var depth := clampf(shape_def.reference_span.y*REFERENCE_UNIT_RATIO,3.0,5.20)
		old_scale=minf(minf(width/span_x,depth/span_y)*1.30,minf(8.6/span_x,5.20/span_y))
	var old_width := span_x*old_scale
	var old_depth := span_y*old_scale
	var target_width := clampf(maxf(old_width,6.45),6.45,8.6)
	var target_depth := clampf(maxf(old_depth,4.65),4.65,5.20)
	var s := Vector2(target_width/span_x,target_depth/span_y)

	var loop_3d: Array[Vector3] = []
	for p in main_2d:
		loop_3d.append(_map_2d_pt_to_3d(p, mid_x, max_y, s))
	loop_3d=_round_physical_loop(loop_3d)

	var feeder_left_3d: Array[Vector3] = []
	var feeder_right_3d: Array[Vector3] = []
	var feeder_main_3d: Array[Vector3] = []
	var feeder_center_3d: Array[Vector3] = []
	var f_curves: Dictionary = shape_def.feeder_curves
	if f_curves.has("center"):
		feeder_center_3d = _build_feeder_3d_samples(f_curves["center"], mid_x, max_y, s)
	if f_curves.has("left"):
		feeder_left_3d = _build_feeder_3d_samples(f_curves["left"], mid_x, max_y, s)
	if f_curves.has("right"):
		feeder_right_3d = _build_feeder_3d_samples(f_curves["right"], mid_x, max_y, s)
	if f_curves.has("main"):
		feeder_main_3d = _build_feeder_3d_samples(f_curves["main"], mid_x, max_y, s)
	feeder_left_3d=_attach_feeder_to_loop(feeder_left_3d,loop_3d)
	feeder_right_3d=_attach_feeder_to_loop(feeder_right_3d,loop_3d)
	feeder_center_3d=_attach_feeder_to_loop(feeder_center_3d,loop_3d)
	feeder_main_3d=_attach_feeder_to_loop(feeder_main_3d,loop_3d)
	# Top-entry approach for side feeders when the measured exterior corridor
	# permits it. Keep the authored center approach and main alias.
	if not feeder_left_3d.is_empty():
		feeder_left_3d=_reference_feeder_approach(feeder_left_3d,loop_3d,-1.0)
	if not feeder_right_3d.is_empty():
		feeder_right_3d=_reference_feeder_approach(feeder_right_3d,loop_3d,1.0)
	if f_curves.has("main"):
		if f_curves.has("left") and is_same(f_curves["main"],f_curves["left"]):
			feeder_main_3d=feeder_left_3d
		elif f_curves.has("right") and is_same(f_curves["main"],f_curves["right"]):
			feeder_main_3d=feeder_right_3d

	var st_road := SurfaceTool.new(); st_road.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_base := SurfaceTool.new(); st_base.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_bevel := SurfaceTool.new(); st_bevel.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_top := SurfaceTool.new(); st_top.begin(Mesh.PRIMITIVE_TRIANGLES)

	# 1. Main loop road + inner/outer curb points
	var n := loop_3d.size()
	var loop_in_dirs: Array[Vector3] = []
	var inner_pts: Array[Vector3] = []
	var outer_pts: Array[Vector3] = []
	for i in n:
		var p_prev := loop_3d[(i - 1 + n) % n]
		var p_next := loop_3d[(i + 1) % n]
		var t := (p_next - p_prev).normalized()
		var n_in := Vector3(-t.z, 0.0, t.x).normalized()
		loop_in_dirs.append(n_in)
		inner_pts.append(loop_3d[i] + n_in * PROC_ROAD_HW)
		outer_pts.append(loop_3d[i] - n_in * PROC_ROAD_HW)

	for i in n:
		var i1 := (i + 1) % n
		var v_i0 := inner_pts[i]; v_i0.y = 0.042
		var v_i1 := inner_pts[i1]; v_i1.y = 0.042
		var v_o0 := outer_pts[i]; v_o0.y = 0.042
		var v_o1 := outer_pts[i1]; v_o1.y = 0.042
		_append_double_sided_quad(st_road, v_o0, v_o1, v_i1, v_i0, Vector3.UP)

	# Closed inner curb island
	var inner_curb_dirs: Array[Vector3] = []
	for i in n:
		inner_curb_dirs.append(-loop_in_dirs[i])
	_append_curb_run(st_base, st_bevel, st_top, inner_pts, inner_curb_dirs, true)

	# QueueExit gateway throat apron bridge (ramps flush beneath BoardingApron surface for zero visible seam line)
	var z_apron_curb := -7.2725 + DZ_PARKING
	var apron_l_x := -1.268
	var apron_r_x := 1.348
	var bridge_z0: float = -8.74 + DZ_UPPER + L26_Z_OFFSET
	var bridge_z_ramp := -7.75 + DZ_PARKING
	_append_double_sided_quad(
		st_road,
		Vector3(apron_l_x - 0.04, 0.042, bridge_z0 - 0.55),
		Vector3(apron_r_x + 0.04, 0.042, bridge_z0 - 0.55),
		Vector3(apron_r_x + 0.02, 0.042, bridge_z_ramp),
		Vector3(apron_l_x - 0.02, 0.042, bridge_z_ramp),
		Vector3.UP
	)
	_append_double_sided_quad(
		st_road,
		Vector3(apron_l_x - 0.02, 0.042, bridge_z_ramp),
		Vector3(apron_r_x + 0.02, 0.042, bridge_z_ramp),
		Vector3(apron_r_x - 0.04, -0.002, z_apron_curb + 0.22),
		Vector3(apron_l_x + 0.04, -0.002, z_apron_curb + 0.22),
		Vector3.UP
	)

	# Collect active feeder polylines for road & curb exclusion
	var feeders_list: Array[Array] = []
	if not feeder_left_3d.is_empty():
		feeders_list.append(feeder_left_3d)
	if not feeder_right_3d.is_empty():
		feeders_list.append(feeder_right_3d)
	if not feeder_center_3d.is_empty():
		feeders_list.append(feeder_center_3d)
	if feeders_list.is_empty() and not feeder_main_3d.is_empty():
		feeders_list.append(feeder_main_3d)

	# Outer loop curb runs (omit QueueExit throat & feeder merge openings)
	# Also track the exact bottom-most left and right throat lip vertices to weld seamlessly to apron!
	var left_lip_pt := Vector3(apron_l_x, 0.0, bridge_z0)
	var left_lip_dir := Vector3(-1, 0, 0)
	var has_left_lip := false
	var right_lip_pt := Vector3(apron_r_x, 0.0, bridge_z0)
	var right_lip_dir := Vector3(1, 0, 0)
	var has_right_lip := false

	var cur_run_pts: Array[Vector3] = []
	var cur_run_dirs: Array[Vector3] = []
	for i in range(n + 1):
		var idx := i % n
		var op := outer_pts[idx]
		var blocked := (op.x > (apron_l_x + 0.03) and op.x < (apron_r_x - 0.03) and op.z > (-9.45 + DZ_UPPER + L26_Z_OFFSET))
		if not blocked:
			for f_poly in feeders_list:
				if _dist_to_polyline_xz(op, f_poly) < PROC_ROAD_HW + 0.02:
					blocked = true
					break
		if blocked:
			if cur_run_pts.size() >= 2:
				_append_curb_run(st_base, st_bevel, st_top, cur_run_pts, cur_run_dirs, false)
			cur_run_pts.clear()
			cur_run_dirs.clear()
		else:
			if op.z > (-9.45 + DZ_UPPER + L26_Z_OFFSET):
				if op.x <= (apron_l_x + 0.03) and (not has_left_lip or op.z > left_lip_pt.z):
					has_left_lip = true
					left_lip_pt = op
					left_lip_dir = -loop_in_dirs[idx]
				elif op.x >= (apron_r_x - 0.03) and (not has_right_lip or op.z > right_lip_pt.z):
					has_right_lip = true
					right_lip_pt = op
					right_lip_dir = -loop_in_dirs[idx]
			cur_run_pts.append(op)
			cur_run_dirs.append(-loop_in_dirs[idx])
	if cur_run_pts.size() >= 2:
		_append_curb_run(st_base, st_bevel, st_top, cur_run_pts, cur_run_dirs, false)

	# Smoothly curved seamless throat bridge curbs connecting loop rims flush into BoardingApron horizontal curbs
	var apron_l := Vector3(apron_l_x, 0.0, z_apron_curb)
	var apron_r := Vector3(apron_r_x, 0.0, z_apron_curb)
	if has_left_lip:
		var weld_l: Array[Vector3] = []
		var weld_ld: Array[Vector3] = []
		var p_ctrl_l := Vector3(lerpf(left_lip_pt.x, apron_l.x, 0.45), 0.0, lerpf(left_lip_pt.z, apron_l.z, 0.72))
		for k in range(7):
			var u := float(k) / 6.0
			var inv := 1.0 - u
			var pt := left_lip_pt * (inv * inv) + p_ctrl_l * (2.0 * inv * u) + apron_l * (u * u)
			weld_l.append(pt)
		for k in range(7):
			var dir_seg: Vector3 = (weld_l[mini(6, k + 1)] - weld_l[maxi(0, k - 1)])
			dir_seg.y = 0.0
			var n_seg := Vector3(-dir_seg.z, 0.0, dir_seg.x).normalized() if dir_seg.length_squared() > 1e-6 else Vector3.LEFT
			if n_seg.dot(Vector3.LEFT) < 0.0:
				n_seg = -n_seg
			weld_ld.append(left_lip_dir if k == 0 else n_seg)
		_append_curb_run(st_base, st_bevel, st_top, weld_l, weld_ld, false)
	if has_right_lip:
		var weld_r: Array[Vector3] = []
		var weld_rd: Array[Vector3] = []
		var p_ctrl_r := Vector3(lerpf(right_lip_pt.x, apron_r.x, 0.45), 0.0, lerpf(right_lip_pt.z, apron_r.z, 0.72))
		for k in range(7):
			var u := float(k) / 6.0
			var inv := 1.0 - u
			var pt := right_lip_pt * (inv * inv) + p_ctrl_r * (2.0 * inv * u) + apron_r * (u * u)
			weld_r.append(pt)
		for k in range(7):
			var dir_seg: Vector3 = (weld_r[mini(6, k + 1)] - weld_r[maxi(0, k - 1)])
			dir_seg.y = 0.0
			var n_seg := Vector3(-dir_seg.z, 0.0, dir_seg.x).normalized() if dir_seg.length_squared() > 1e-6 else Vector3.RIGHT
			if n_seg.dot(Vector3.RIGHT) < 0.0:
				n_seg = -n_seg
			weld_rd.append(right_lip_dir if k == 0 else n_seg)
		_append_curb_run(st_base, st_bevel, st_top, weld_r, weld_rd, false)

	# 2. Feeder roads & curbs
	var closed_loop_poly := loop_3d.duplicate()
	if not closed_loop_poly.is_empty():
		closed_loop_poly.append(loop_3d[0])

	for f_poly in feeders_list:
		var fn := f_poly.size()
		if fn < 2:
			continue
		var f_l: Array[Vector3] = []
		var f_r: Array[Vector3] = []
		var f_dirs: Array[Vector3] = []
		for i in fn:
			var p0: Vector3 = f_poly[maxi(0, i - 1)]
			var p1: Vector3 = f_poly[mini(fn - 1, i + 1)]
			var t := (p1 - p0).normalized()
			var rn := Vector3(-t.z, 0.0, t.x).normalized()
			f_dirs.append(rn)
			f_l.append(f_poly[i] - rn * PROC_ROAD_HW)
			f_r.append(f_poly[i] + rn * PROC_ROAD_HW)

		for i in range(fn - 1):
			var a0 := f_l[i]; a0.y = 0.041
			var a1 := f_l[i + 1]; a1.y = 0.041
			var b0 := f_r[i]; b0.y = 0.041
			var b1 := f_r[i + 1]; b1.y = 0.041
			_append_double_sided_quad(st_road, a0, b0, b1, a1, Vector3.UP)

		for side in [-1, 1]:
			var s_pts := f_l if side == -1 else f_r
			var r_pts: Array[Vector3] = []
			var r_dirs: Array[Vector3] = []
			for i in fn:
				var sp: Vector3 = s_pts[i]
				if _dist_to_polyline_xz(sp, closed_loop_poly) < PROC_ROAD_HW + 0.02:
					if r_pts.size() >= 2:
						_append_curb_run(st_base, st_bevel, st_top, r_pts, r_dirs, false)
					r_pts.clear()
					r_dirs.clear()
				else:
					r_pts.append(sp)
					r_dirs.append(f_dirs[i] * float(side))
			if r_pts.size() >= 2:
				_append_curb_run(st_base, st_bevel, st_top, r_pts, r_dirs, false)

	var out := {
		"asphalt_mesh": _commit_indexed_st(st_road),
		"curb_base_mesh": _commit_indexed_st(st_base),
		"curb_bevel_mesh": _commit_indexed_st(st_bevel),
		"curb_top_mesh": _commit_indexed_st(st_top),
		"loop_3d": loop_3d,
		"feeder_left_3d": feeder_left_3d,
		"feeder_right_3d": feeder_right_3d,
		"feeder_main_3d": feeder_main_3d,
		"feeder_center_3d": feeder_center_3d,
	}
	if lvl_id > 6:
		for cached_id in _cached_level_tracks.keys():
			if int(cached_id) > 6 and int(cached_id) != lvl_id:
				_cached_level_tracks.erase(cached_id)
	_cached_level_tracks[lvl_id] = out
	return out


func update_viewport_size(vp_size: Vector2) -> void:
	if vp_size.x <= 1.0 or vp_size.y <= 1.0 or sub_viewport == null:
		return
	var vp_aspect: float = vp_size.x / vp_size.y
	if camera_3d != null:
		# Smooth continuous vertical framing across 9:21, 9:20, 9:19.5, 9:16, 3:4 tablets & landscape
		camera_3d.size = clampf(maxf(33.3, BASE_ORTHO_WIDTH / maxf(vp_aspect, 0.36)), 33.3, 39.5)

	# canvas_items keeps the gameplay coordinates logical, even when the
	# parent is rendering many more physical pixels. Match that backing
	# resolution within a bounded budget instead of enlarging a small 3D
	# texture with bilinear filtering. Keep 2x MSAA and the existing layout.
	var mobile := OS.has_feature("mobile") or OS.get_name() in ["Android", "iOS"]
	var minimum_scale := 1.0
	var maximum_scale := 3.0
	var pixel_budget := 1800000.0 if mobile else 2200000.0
	var parent_canvas := sub_viewport.get_parent() as CanvasItem
	var backing_size := vp_size
	if is_instance_valid(parent_canvas):
		var parent_view := parent_canvas.get_viewport()
		if is_instance_valid(parent_view) and parent_view.get_texture() != null:
			backing_size = parent_view.get_texture().get_size()
	# get_texture() can still report the old backing size on the first
	# resize. The viewport's screen transform is the actual canvas density.
	var native_scale := minf(backing_size.x / vp_size.x, backing_size.y / vp_size.y)
	if is_instance_valid(parent_canvas):
		var screen_scale:=parent_canvas.get_viewport().get_stretch_transform().get_scale().abs()
		native_scale=maxf(native_scale,minf(screen_scale.x,screen_scale.y))
	var budget_scale := sqrt(pixel_budget / maxf(1.0, vp_size.x * vp_size.y))
	var next_scale := maxf(0.75, minf(clampf(native_scale, minimum_scale, maximum_scale), budget_scale))
	# Scale only the 3D backing resolution; sprite projection remains unchanged.
	next_scale = maxf(0.75, next_scale * float(REA_RENDER_RATIOS[_rea_quality_tier]))
	var target_sz := Vector2i(
		maxi(64, int(round(vp_size.x * next_scale))),
		maxi(64, int(round(vp_size.y * next_scale)))
	)
	if vp_size.is_equal_approx(_last_vp_size) and sub_viewport.size == target_sz:
		return
	_last_vp_size = vp_size
	_supersample = next_scale
	if sub_viewport.size != target_sz:
		sub_viewport.size = target_sz
	_prev_bus_state.clear()
	_prev_bus_local.clear()
	_bus_layout_dirty = true
	_bus_shadow_dirty = true
	if display_sprite != null:
		display_sprite.scale = vp_size / Vector2(target_sz)
	mark_dirty(2)


func _unproject_to_canvas(world_pt: Vector3) -> Vector2:
	if camera_3d == null:
		return Vector2.ZERO
	var vp_sz: Vector2 = _last_vp_size if (_last_vp_size.x > 1.0 and _last_vp_size.y > 1.0) else Vector2(390.0, 844.0)
	var cam_xf: Transform3D = camera_3d.global_transform
	var rel: Vector3 = world_pt - cam_xf.origin
	var cam_x: float = rel.dot(cam_xf.basis.x)
	var cam_y: float = rel.dot(cam_xf.basis.y)
	var world_h: float = maxf(0.1, camera_3d.size)
	var world_w: float = world_h * (vp_sz.x / maxf(1.0, vp_sz.y))
	return Vector2(
		(0.5 + cam_x / world_w) * vp_sz.x,
		(0.5 - cam_y / world_h) * vp_sz.y
	)


func _unproject_array(arr3d: Array[Vector3]) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p3 in arr3d:
		out.append(_unproject_to_canvas(p3))
	return out


## Match the parked car's length while preserving the coach's proportions.
## The coach's elevated mirrors may extend over the painted rim, but its body
## stays inside the bay and its full width clears the neighboring vehicles.
func get_parking_fit_scale(use_car: bool, canvas_scale: float) -> float:
	# Car and coach now share one model footprint, so they share ONE bay fit: a car parked
	# in a bay ends up exactly as big as the bus parked in the next bay.
	var model_size := BusVisual3DClass.parking_model_size(use_car)
	var coach_size := BusVisual3DClass.parking_model_size(false)
	var inner_w := BAY_WIDTH_3D * 1.02 - 0.104
	var inner_l := BAY_LENGTH_3D * 1.08 - 0.104
	# Fill the bay LENGTH first. The painted slot is long and narrow, so pinning the fit to
	# the width would leave every parked vehicle visibly short inside its own bay. The
	# coach's elevated mirrors may overhang the painted rim - only the body has to stay in.
	var length_scale := inner_l / maxf(0.01, coach_size.z * BusVisual3DClass.BUS_LENGTH_SCALE)
	var body_scale := inner_w / maxf(0.01, BusVisual3DClass.GLB_BODY_WIDTH * BusVisual3DClass.BUS_WIDTH_SCALE)
	var model_scale := minf(length_scale, body_scale) * 0.98
	# The neighbouring parked vehicle is the hard limit for the full width (mirrors included).
	var neighbor_width := BAY_SPACING_3D * cos(deg_to_rad(BG_BAY_ANGLE_DEG)) - 0.04
	var mirror_limit := neighbor_width / maxf(0.01, model_size.x * BusVisual3DClass.BUS_WIDTH_SCALE)
	model_scale = minf(model_scale, mirror_limit)
	var px_per_unit := _last_vp_size.y / maxf(0.1, camera_3d.size)
	return model_scale * BusVisual3DClass.GLB_LENGTH * px_per_unit / (CANONICAL_2D_BUS_LENGTH * maxf(0.01, canvas_scale))

func get_layout_anchors(parent_vp: Viewport) -> Dictionary:
	if parent_vp != null:
		update_viewport_size(parent_vp.get_visible_rect().size)
	if camera_3d == null or not _has_bg_glb or not camera_3d.is_inside_tree():
		return {}

	var vip_3d := Vector3(-3.5 * BAY_SPACING_3D, BG_APRON_Y, BAY_CENTER_Z)
	var vip_pos := _unproject_to_canvas(vip_3d)

	var bay_positions: Array[Vector2] = []
	for i in range(1, 8):
		var b_3d := Vector3((-3.5 + float(i)) * BAY_SPACING_3D, BG_APRON_Y, BAY_CENTER_Z)
		bay_positions.append(_unproject_to_canvas(b_3d))

	var puzzle_3d: Vector3 = _bg_markers.get("PuzzleCenter", Vector3(0.0, -0.015, 7.045455))
	var puzzle_pos := _unproject_to_canvas(puzzle_3d)
	var queue_exit_3d: Vector3 = _bg_markers.get("QueueExit", Vector3(0.04, 0.0, -7.272727 + DZ_PARKING))
	var queue_exit_pos := _unproject_to_canvas(queue_exit_3d)
	var queue_entry_3d: Vector3 = _bg_markers.get("QueueEntry", Vector3(6.71, 0.0, -19.886364 + DZ_UPPER))
	var queue_entry_pos := _unproject_to_canvas(queue_entry_3d)

	var puzzle_top_pos := _unproject_to_canvas(Vector3(0.0, BG_PUZZLE_FLOOR_Y, -2.05 + DZ_PARKING))
	var dep_road_pos := _unproject_to_canvas(Vector3(0.0, 0.0, -3.25 + DZ_PARKING))
	# Boarding runners cross INSIDE the grey apron, between its actual
	# upper curb and the first parking rim. The narrow strip must not be
	# bypassed across the grass merely to clear the projected coach roof.
	var curb_y := _unproject_to_canvas(Vector3(0.04, BG_APRON_Y, -7.2725 + DZ_PARKING)).y
	var apron_walkway_pos := Vector2(queue_exit_pos.x, curb_y)
	var bay_top:=INF
	for entry in _bay_3d_slots:
		var mi:MeshInstance3D=entry.body
		if not is_instance_valid(mi) or mi.mesh==null:continue
		var box:=mi.get_aabb()
		for corner in 8:
			bay_top=minf(bay_top,_unproject_to_canvas(mi.global_transform*box.get_endpoint(corner)).y)
	var unit_px:=_last_vp_size.y/maxf(0.1,camera_3d.size)
	if bay_top!=INF and bay_top>curb_y:
		# Stay in the upper third of the paved strip for roof clearance.
		apron_walkway_pos.y=lerpf(curb_y,bay_top,0.30)
	else:
		apron_walkway_pos.y=curb_y+unit_px*0.23

	var oval_pts := PackedVector2Array()
	var feeder_pts := PackedVector2Array()
	var feeder_left_pts := PackedVector2Array()
	var feeder_right_pts := PackedVector2Array()
	var feeder_center_pts := PackedVector2Array()

	if _active_track_level_id >= 2 and not _active_loop_3d.is_empty():
		oval_pts = _unproject_array(_active_loop_3d)
		feeder_left_pts = _unproject_array(_active_feeder_left_3d)
		feeder_right_pts = _unproject_array(_active_feeder_right_3d)
		feeder_center_pts = _unproject_array(_active_feeder_center_3d)
		feeder_pts = _unproject_array(_active_feeder_main_3d) if not _active_feeder_main_3d.is_empty() else (feeder_right_pts if not feeder_right_pts.is_empty() else feeder_left_pts)
	else:
		var n_oval := 48
		for k in n_oval:
			var ang := (float(k) / float(n_oval)) * TAU
			var pt_3d := BG_OVAL_CENTER + Vector3(cos(ang) * BG_OVAL_RX, 0.0, sin(ang) * BG_OVAL_RZ)
			oval_pts.append(_unproject_to_canvas(pt_3d))

		# Calibrated against the actual transformed PassengerQueue asphalt.
		# The old authored feeder cut across the inner grass at the merge.
		# These points are already in calibrated world space; do not apply
		# the GLB scale/offset a second time.
		var feeder_pts_3d: Array[Vector3] = [
			Vector3(6.42, 0.0, -26.0),
			Vector3(6.12, 0.0, -23.5),
			Vector3(6.00, 0.0, -21.7),
			Vector3(5.92, 0.0, -20.0),
			Vector3(5.72, 0.0, -18.0),
			Vector3(5.40, 0.0, -16.0),
			Vector3(5.07, 0.0, -14.5),
			Vector3(4.80, 0.0, -13.8),
			Vector3(4.48, 0.0, -13.25),
			Vector3(4.04, 0.0, -12.75),
			Vector3(3.69, 0.0, -12.24),
			Vector3(3.52, 0.0, -11.90),
			BG_OVAL_CENTER + Vector3(BG_OVAL_RX, 0.0, 0.0),
		]
		feeder_pts = _unproject_array(feeder_pts_3d)

	var px_per_unit: float = _last_vp_size.y / maxf(0.1, camera_3d.size) if _last_vp_size.y > 0.0 else 50.0
	var bay_spacing_px: float = absf(bay_positions[1].x - bay_positions[0].x) if bay_positions.size() >= 2 else (BAY_SPACING_3D * px_per_unit)

	var bay_rot := deg_to_rad(BG_BAY_ANGLE_DEG)
	var bay_forward := Vector3(sin(bay_rot), 0.0, -cos(bay_rot))
	var bay_screen_fwd := (_unproject_to_canvas(vip_3d + bay_forward) - vip_pos).normalized()
	return {
		"vip_pos": vip_pos,
		"bay_positions": bay_positions,
		"bay_angle_rad": Vector2.UP.angle_to(bay_screen_fwd),
		"bay_spacing_px": bay_spacing_px,
		"puzzle_center_pos": puzzle_pos,
		"puzzle_top_y": puzzle_top_pos.y,
		"queue_exit_pos": queue_exit_pos,
		"apron_walkway_pos": apron_walkway_pos,
		"queue_entry_pos": queue_entry_pos,
		"departure_road_y": dep_road_pos.y,
		"oval_points": oval_pts,
		"feeder_points": feeder_pts,
		"feeder_left_points": feeder_left_pts,
		"feeder_right_points": feeder_right_pts,
		"feeder_center_points": feeder_center_pts,
		"px_per_unit": px_per_unit,
	}


func _setup_bus_contact_shadows() -> void:
	if buses_root == null or _bus_contact_shadow_mm != null:
		return
	if _cached_bus_shadow_mesh == null:
		_cached_bus_shadow_mesh = QuadMesh.new()
		_cached_bus_shadow_mesh.size = Vector2(BusVisual3DClass.GLB_FULL_WIDTH * 0.80, BusVisual3DClass.GLB_LENGTH * 0.82)
		_cached_bus_shadow_mesh.orientation = PlaneMesh.FACE_Y
	if _cached_bus_shadow_mat == null:
		var w := 32
		var h := 64
		var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
		for y in h:
			var ny: float = absf((float(y) / float(h - 1)) * 2.0 - 1.0)
			for x in w:
				var nx: float = absf((float(x) / float(w - 1)) * 2.0 - 1.0)
				# Smooth rounded rectangle falloff matching coach footprint
				var q := Vector2(maxf(nx - 0.56, 0.0) / 0.44, maxf(ny - 0.72, 0.0) / 0.28)
				var d: float = q.length()
				var edge_x: float = clampf((1.0 - nx) / 0.24, 0.0, 1.0)
				var edge_y: float = clampf((1.0 - ny) / 0.16, 0.0, 1.0)
				var mask: float = minf(1.0 - smoothstep_scalar(0.0, 1.0, d), edge_x * edge_y)
				img.set_pixel(x, y, Color(0.14, 0.18, 0.28, mask * 0.16))
		_cached_bus_shadow_mat = StandardMaterial3D.new()
		_cached_bus_shadow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_cached_bus_shadow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_cached_bus_shadow_mat.albedo_texture = ImageTexture.create_from_image(img)
		_cached_bus_shadow_mat.albedo_color = Color.WHITE
		_cached_bus_shadow_mat.cull_mode = BaseMaterial3D.CULL_BACK
		_cached_bus_shadow_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _cached_bus_shadow_mesh
	mm.instance_count = 0
	mm.visible_instance_count = 0
	_bus_contact_shadow_mm = MultiMeshInstance3D.new()
	_bus_contact_shadow_mm.name = "BusContactShadows"
	_bus_contact_shadow_mm.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_bus_contact_shadow_mm.multimesh = mm
	_bus_contact_shadow_mm.material_override = _cached_bus_shadow_mat
	_bus_contact_shadow_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	buses_root.add_child(_bus_contact_shadow_mm)


static func smoothstep_scalar(edge0: float, edge1: float, x: float) -> float:
	var t: float = clampf((x - edge0) / maxf(0.0001, edge1 - edge0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


func clear_buses() -> void:
	for b in _bus_nodes.values():
		if is_instance_valid(b):
			b.queue_free()
	_bus_nodes.clear()
	_prev_bus_state.clear()
	_prev_bus_local.clear()
	_bus_layout_dirty = true
	_bus_shadow_dirty = true
	if _bus_contact_shadow_mm != null and _bus_contact_shadow_mm.multimesh != null:
		_bus_contact_shadow_mm.multimesh.visible_instance_count = 0
	mark_dirty(2)


func register_vehicle(vv: VehicleView, p_level_id: int = -1) -> BusVisual3DClass:
	if vv == null:
		return null
	if _bus_nodes.has(vv.vehicle_id) and is_instance_valid(_bus_nodes[vv.vehicle_id]):
		return _bus_nodes[vv.vehicle_id]

	var b3d := BusVisual3DScene.instantiate() as BusVisual3DClass
	b3d.name = "Bus3D_%d" % vv.vehicle_id
	buses_root.add_child(b3d)
	var use_lvl: int = p_level_id if p_level_id >= 1 else _active_track_level_id
	var variant := BusVisual3DClass.resolve_variant_for_vehicle(vv.vehicle_id, vv.vehicle_footprint, vv.vehicle_capacity, "", use_lvl)
	b3d.setup(vv.vehicle_color_id, variant, vv.is_mystery)
	b3d.calibrate_reference_dimensions(vv.vehicle_capacity)
	b3d.set_arrow_visible(vv._arrow_visible and not vv.is_in_parking)
	_bus_nodes[vv.vehicle_id] = b3d
	vv.set_meta("bus_3d", b3d)
	_bus_layout_dirty = true
	_bus_shadow_dirty = true
	mark_dirty(2)
	return b3d


func get_bus_3d(vehicle_id: int) -> BusVisual3DClass:
	var b = _bus_nodes.get(vehicle_id, null)
	return b if is_instance_valid(b) else null


func remove_vehicle(vehicle_id: int) -> void:
	var b = _bus_nodes.get(vehicle_id, null)
	if is_instance_valid(b):
		b.queue_free()
	_bus_nodes.erase(vehicle_id)
	_prev_bus_state.erase(vehicle_id)
	_prev_bus_local.erase(vehicle_id)
	_bus_shadow_dirty = true
	mark_dirty(1)


func sync_vehicles(delta: float, vehicle_views: Dictionary, parent_vp: Viewport, active_dispatches: Array, departing_id: int) -> void:
	if camera_3d == null or sub_viewport == null or parent_vp == null:
		return
	var vp_rect := parent_vp.get_visible_rect()
	update_viewport_size(vp_rect.size)
	_refresh_cam_proj_cache(vp_rect.size)
	var cur_canvas_xf := parent_vp.get_canvas_transform()
	if not cur_canvas_xf.is_equal_approx(_last_canvas_xf):
		_last_canvas_xf = cur_canvas_xf
		_bus_layout_dirty = true
	if display_sprite != null and _bus_layout_dirty:
		var inv_canvas := cur_canvas_xf.affine_inverse()
		display_sprite.position = inv_canvas * Vector2.ZERO
		var canvas_scale := inv_canvas.get_scale()
		display_sprite.scale = Vector2(canvas_scale.x / _supersample, canvas_scale.y / _supersample)

	var px_per_unit: float = vp_rect.size.y / maxf(0.1, camera_3d.size)
	if px_per_unit <= 0.001:
		return

	var active_ids := {}
	for d in active_dispatches:
		active_ids[d.get("vehicle_id", -1)] = true
	if departing_id != -1:
		active_ids[departing_id] = true

	var any_changed := not active_ids.is_empty() or _bus_layout_dirty

	var stale_ids: Array[int] = []
	for vid in _bus_nodes.keys():
		if not vehicle_views.has(vid) or not is_instance_valid(vehicle_views[vid]):
			stale_ids.append(vid)
	for vid in stale_ids:
		remove_vehicle(vid)
		any_changed = true

	for vid in vehicle_views.keys():
		var raw_vv = vehicle_views[vid]
		if not is_instance_valid(raw_vv):
			continue
		var vv: VehicleView = raw_vv
		var b3d := get_bus_3d(vid)
		if b3d == null:
			b3d = register_vehicle(vv)
			any_changed = true
		if b3d == null:
			continue

		var is_active: bool = active_ids.has(vid)
		var vip_alt_px: float = float(vv.get_meta("vip_altitude_px", 0.0))
		var drift_bank: float = 0.0
		var hl: float = maxf(vv.modulate.r, maxf(vv.modulate.g, vv.modulate.b))
		var want_arrow: bool = vv._arrow_visible and not vv.is_in_parking
		var bounce_active: bool = b3d.has_active_reaction()
		# Reaction transforms change each frame even while the logical bus is stationary.
		if bounce_active:
			any_changed = true
		var local_prev = _prev_bus_local.get(vid, null)
		if not _bus_layout_dirty and not is_active and not bounce_active and local_prev != null:
			var lp: Array = local_prev
			if (
				lp[0] == vv.position
				and is_equal_approx(float(lp[1]), vv.rotation)
				and lp[2] == vv.scale
				and is_equal_approx(float(lp[3]), vip_alt_px)
				and is_equal_approx(float(lp[4]), hl)
				and lp[5] == want_arrow
				and lp[6] == vv.visible
				and lp[7] == vv.vehicle_color_id
				and lp[8] == vv.is_mystery
				and lp[9] == vv.is_in_parking
				and lp[10] == vv.is_dispatched
				and lp[11] == bounce_active
				and (lp.size() <= 12 or is_equal_approx(float(lp[12]), drift_bank))
			):
				continue
		if local_prev == null:
			_prev_bus_local[vid] = [
				vv.position, vv.rotation, vv.scale, vip_alt_px, hl, want_arrow,
				vv.visible, vv.vehicle_color_id, vv.is_mystery, vv.is_in_parking, vv.is_dispatched, bounce_active,
				drift_bank
			]
		else:
			var lp: Array = local_prev
			lp[0] = vv.position
			lp[1] = vv.rotation
			lp[2] = vv.scale
			lp[3] = vip_alt_px
			lp[4] = hl
			lp[5] = want_arrow
			lp[6] = vv.visible
			lp[7] = vv.vehicle_color_id
			lp[8] = vv.is_mystery
			lp[9] = vv.is_in_parking
			lp[10] = vv.is_dispatched
			lp[11] = bounce_active
			if lp.size() <= 12:
				lp.append(drift_bank)
			else:
				lp[12] = drift_bank

		var screen_xf: Transform2D = vv.get_global_transform_with_canvas()
		var screen_pos: Vector2 = screen_xf.origin

		var shl: float = snappedf(hl, 0.01)
		var sx: float = snappedf(screen_pos.x, 0.1)
		var sy: float = snappedf(screen_pos.y, 0.1)
		var srot: float = snappedf(screen_xf.get_rotation(), 0.002)
		var sscale: float = snappedf(screen_xf.get_scale().x, 0.002)
		var salt: float = snappedf(vip_alt_px, 0.1)
		var prev = _prev_bus_state.get(vid, null)
		var state_changed: bool = (prev == null)
		if not state_changed:
			var parr: Array = prev
			state_changed = (
				parr[0] != vv.visible
				or parr[1] != vv.vehicle_color_id
				or parr[2] != vv.is_mystery
				or parr[3] != want_arrow
				or parr[4] != shl
				or parr[5] != sx
				or parr[6] != sy
				or parr[7] != srot
				or parr[8] != sscale
				or parr[9] != salt
				or parr[10] != vv.is_in_parking
				or parr[11] != vv.is_dispatched
				or parr[12] != bounce_active
			)
		if state_changed:
			if prev == null:
				_prev_bus_state[vid] = [
					vv.visible, vv.vehicle_color_id, vv.is_mystery, want_arrow,
					shl, sx, sy, srot, sscale, salt, vv.is_in_parking, vv.is_dispatched, bounce_active
				]
			else:
				var parr: Array = prev
				parr[0] = vv.visible
				parr[1] = vv.vehicle_color_id
				parr[2] = vv.is_mystery
				parr[3] = want_arrow
				parr[4] = shl
				parr[5] = sx
				parr[6] = sy
				parr[7] = srot
				parr[8] = sscale
				parr[9] = salt
				parr[10] = vv.is_in_parking
				parr[11] = vv.is_dispatched
				parr[12] = bounce_active
			any_changed = true
		elif not is_active and not _bus_layout_dirty and not bounce_active:
			continue

		b3d.visible = vv.visible
		if not vv.visible:
			continue

		if b3d.color_id != vv.vehicle_color_id or b3d.is_mystery != vv.is_mystery:
			b3d.set_bus_color(vv.vehicle_color_id, vv.is_mystery)
		if b3d.arrow_visible != want_arrow:
			b3d.set_arrow_visible(want_arrow)
		b3d.set_highlight(hl)

		var ground_y: float = BG_APRON_Y if (vv.is_in_parking or vv.is_dispatched) else BG_PUZZLE_FLOOR_Y
		var proj_pos: Vector2 = screen_pos
		var eff_alt_px: float = 0.0
		if vip_alt_px > 0.01 and vv.has_meta("vip_ground_canvas_pos"):
			var ground_cpos: Vector2 = vv.get_meta("vip_ground_canvas_pos")
			proj_pos = Vector2(screen_pos.x, ground_cpos.y)
			eff_alt_px = maxf(0.0, ground_cpos.y - screen_pos.y)
		var world_pos := _screen_to_ground_fast(proj_pos, ground_y)

		var native_fwd := Vector2(CarJamVehicleData.dir_to_vector(vv.vehicle_dir))
		var screen_fwd := screen_xf.basis_xform(native_fwd)
		if screen_fwd.length_squared() < 0.0001:
			screen_fwd = Vector2(0.0, -1.0)
		else:
			screen_fwd = screen_fwd.normalized() * 12.0
		var dir_3d: Vector3 = (screen_fwd.x * _cam_proj_px_dx + screen_fwd.y * _cam_proj_px_dy) if _cam_proj_valid else (_screen_to_ground(proj_pos + screen_fwd, ground_y, vp_rect.size) - world_pos)
		dir_3d.y = 0.0
		var yaw_rad: float = atan2(-dir_3d.x, -dir_3d.z) if dir_3d.length_squared() > 0.00001 else 0.0
		if vv.is_in_parking and not is_active and vip_alt_px <= 0.01:
			yaw_rad = -deg_to_rad(BG_BAY_ANGLE_DEG)

		var screen_scale: float = screen_xf.get_scale().x
		var vip_scale_boost: float = float(vv.get_meta("vip_scale_boost", 1.0))
		var base_screen_scale: float = screen_scale / maxf(0.1, vip_scale_boost)
		var desired_world_len: float = (CANONICAL_2D_BUS_LENGTH * base_screen_scale) / px_per_unit
		var u_scale: float = desired_world_len / BusVisual3DClass.GLB_LENGTH

		b3d.position = world_pos
		b3d.rotation = Vector3(0.0, yaw_rad, 0.0)
		b3d.scale = Vector3(u_scale * BusVisual3DClass.BUS_WIDTH_SCALE, u_scale, u_scale * BusVisual3DClass.BUS_LENGTH_SCALE) * b3d.rea_reference_axis_scale

		var vip_pitch: float = float(vv.get_meta("vip_pitch_rad", 0.0))
		var vip_bank: float = float(vv.get_meta("vip_bank_rad", 0.0))
		var cos_pitch := maxf(0.25, cos(deg_to_rad(CAMERA_PITCH_DEG)))
		var alt_3d_local: float = ((eff_alt_px / cos_pitch) / px_per_unit) / maxf(0.05, u_scale * b3d.rea_reference_axis_scale.y)
		b3d.set_vip_pose(alt_3d_local, vip_pitch, vip_bank)
		b3d.set_drift_pose(drift_bank)
		b3d.align_roof_arrow_to_camera(camera_3d, screen_fwd)

		var is_moving: bool = active_ids.has(vid) or (vv.is_dispatched and not vv.is_in_parking)
		b3d.update_motion(delta, world_pos, yaw_rad, is_moving)

		if vv.boarding_anchor != null and is_instance_valid(vv.boarding_anchor) and b3d.passenger_entry_anchor != null:
			var ep_w: Vector3 = b3d.passenger_entry_anchor.global_position
			var door_ground := Vector3(ep_w.x, BG_APRON_Y, ep_w.z)
			var door_canvas_px := _unproject_to_canvas(door_ground)
			vv.boarding_anchor.position = screen_xf.affine_inverse() * door_canvas_px

	_bus_layout_dirty = false
	if (any_changed or _bus_shadow_dirty) and _bus_contact_shadow_mm != null and _bus_contact_shadow_mm.multimesh != null:
		_bus_shadow_dirty = false
		_bus_shadows_scratch.clear()
		for b3d in _bus_nodes.values():
			if is_instance_valid(b3d) and b3d.visible:
				var bs: Vector3 = b3d.scale
				var is_car: bool = (b3d.variant_name == "car")
				var w_mult: float = 0.72 if is_car else 0.92
				var len_mult: float = 0.72 if is_car else 0.92
				var sh_pos := Vector3(b3d.position.x, b3d.position.y + 0.008, b3d.position.z)
				var sh_basis := Basis(Vector3.UP, b3d.rotation.y).scaled(Vector3(bs.x * w_mult, 1.0, bs.z * len_mult))
				_bus_shadows_scratch.append(Transform3D(sh_basis, sh_pos))
		var mm_bs := _bus_contact_shadow_mm.multimesh
		var bs_cnt := _bus_shadows_scratch.size()
		_ensure_mm_capacity(mm_bs, bs_cnt)
		mm_bs.visible_instance_count = bs_cnt
		for i in range(bs_cnt):
			mm_bs.set_instance_transform(i, _bus_shadows_scratch[i])
	if any_changed:
		_dirty_frames = maxi(_dirty_frames, 1)
	if _dirty_frames > 0:
		sub_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		_dirty_frames -= 1


func _refresh_cam_proj_cache(canvas_sz: Vector2) -> void:
	if camera_3d == null:
		_cam_proj_valid = false
		return
	var vp_sz: Vector2 = canvas_sz if (canvas_sz.x > 1.0 and canvas_sz.y > 1.0) else (_last_vp_size if (_last_vp_size.x > 1.0 and _last_vp_size.y > 1.0) else Vector2(390.0, 844.0))
	var cam_xf: Transform3D = camera_3d.global_transform
	var ray_dir: Vector3 = -cam_xf.basis.z
	if absf(ray_dir.y) <= 0.0001:
		_cam_proj_valid = false
		return
	var world_h: float = maxf(0.1, camera_3d.size)
	var world_w: float = world_h * (vp_sz.x / maxf(1.0, vp_sz.y))
	var ray_norm_y: Vector3 = ray_dir / ray_dir.y
	var gx: Vector3 = cam_xf.basis.x - ray_norm_y * cam_xf.basis.x.y
	var gy: Vector3 = cam_xf.basis.y - ray_norm_y * cam_xf.basis.y.y
	_cam_proj_vp_sz = vp_sz
	_cam_proj_ray_dir_norm_y = ray_norm_y
	_cam_proj_px_dx = gx * (world_w / vp_sz.x)
	_cam_proj_px_dy = gy * (-world_h / vp_sz.y)
	_cam_proj_zero_ground = cam_xf.origin - ray_norm_y * cam_xf.origin.y - _cam_proj_px_dx * (0.5 * vp_sz.x) - _cam_proj_px_dy * (0.5 * vp_sz.y)
	_cam_proj_valid = true


func _screen_to_ground_fast(canvas_pos: Vector2, ground_y: float = 0.0) -> Vector3:
	if not _cam_proj_valid:
		return _screen_to_ground(canvas_pos, ground_y)
	return _cam_proj_zero_ground + _cam_proj_px_dx * canvas_pos.x + _cam_proj_px_dy * canvas_pos.y + _cam_proj_ray_dir_norm_y * ground_y


func _screen_to_ground(canvas_pos: Vector2, ground_y: float = 0.0, canvas_sz: Vector2 = Vector2.ZERO) -> Vector3:
	if camera_3d == null:
		return Vector3.ZERO
	var vp_sz: Vector2 = canvas_sz if (canvas_sz.x > 1.0 and canvas_sz.y > 1.0) else (_last_vp_size if (_last_vp_size.x > 1.0 and _last_vp_size.y > 1.0) else Vector2(390.0, 844.0))
	var cam_xf: Transform3D = camera_3d.global_transform
	var world_h: float = maxf(0.1, camera_3d.size)
	var world_w: float = world_h * (vp_sz.x / maxf(1.0, vp_sz.y))
	var cam_x: float = (canvas_pos.x / vp_sz.x - 0.5) * world_w
	var cam_y: float = (0.5 - canvas_pos.y / vp_sz.y) * world_h
	var ray_origin: Vector3 = cam_xf.origin + cam_xf.basis.x * cam_x + cam_xf.basis.y * cam_y
	var ray_dir: Vector3 = -cam_xf.basis.z
	if absf(ray_dir.y) > 0.0001:
		var t: float = (ground_y - ray_origin.y) / ray_dir.y
		return ray_origin + ray_dir * t
	return Vector3(ray_origin.x, ground_y, ray_origin.z)


# ------------------------------------------------------------------------------
# HIGH-FPS BATCHED 3D GLB PASSENGER PRESENTATION (V1 Sharp MultiMesh Pipeline)
# ------------------------------------------------------------------------------

func _setup_passenger_shadow_multimeshes() -> void:
	if passengers_root == null:
		return
	if _pass_contact_shadow_mm == null:
		var mm_c := MultiMesh.new()
		mm_c.transform_format = MultiMesh.TRANSFORM_3D
		mm_c.mesh = PassengerVisual3DClass.get_contact_shadow_mesh()
		mm_c.instance_count = 384
		mm_c.visible_instance_count = 0
		_pass_contact_shadow_mm = MultiMeshInstance3D.new()
		_pass_contact_shadow_mm.name = "PassengersContactShadows"
		_pass_contact_shadow_mm.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		_pass_contact_shadow_mm.multimesh = mm_c
		_pass_contact_shadow_mm.material_override = PassengerVisual3DClass.get_contact_shadow_material()
		_pass_contact_shadow_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		passengers_root.add_child(_pass_contact_shadow_mm)

	if _pass_sun_shadow_mm == null:
		var mm_s := MultiMesh.new()
		mm_s.transform_format = MultiMesh.TRANSFORM_3D
		mm_s.mesh = PassengerVisual3DClass.get_shadow_proxy_mesh()
		mm_s.instance_count = 0
		mm_s.visible_instance_count = 0
		_pass_sun_shadow_mm = MultiMeshInstance3D.new()
		_pass_sun_shadow_mm.name = "PassengersSunShadowProxy"
		_pass_sun_shadow_mm.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		_pass_sun_shadow_mm.multimesh = mm_s
		_pass_sun_shadow_mm.material_override = PassengerVisual3DClass.get_shadow_proxy_material()
		_pass_sun_shadow_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_pass_sun_shadow_mm.visible = false
		passengers_root.add_child(_pass_sun_shadow_mm)


const BusJamPassengerPack := preload("res://scripts/gameplay/busjam_passenger_pack.gd")
var _busjam_pose_scratch: Dictionary = {}
# One upload per crowd color, rather than two RenderingServer calls per person.
var _busjam_upload_buffers: Dictionary = {}
var _shadow_upload_buffer: PackedFloat32Array = PackedFloat32Array()

static func _write_instance_transform(buffer:PackedFloat32Array, offset:int, xf:Transform3D) -> void:
	buffer[offset]=xf.basis.x.x
	buffer[offset+1]=xf.basis.y.x
	buffer[offset+2]=xf.basis.z.x
	buffer[offset+3]=xf.origin.x
	buffer[offset+4]=xf.basis.x.y
	buffer[offset+5]=xf.basis.y.y
	buffer[offset+6]=xf.basis.z.y
	buffer[offset+7]=xf.origin.y
	buffer[offset+8]=xf.basis.x.z
	buffer[offset+9]=xf.basis.y.z
	buffer[offset+10]=xf.basis.z.z
	buffer[offset+11]=xf.origin.z


func _ensure_color_batch(color_id: String) -> Array:
	var cid := color_id.to_lower()
	if _pass_color_batches.has(cid):
		return _pass_color_batches[cid]
	if BusJamPassengerPack.is_available() and passengers_root!=null:
		var mm:=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.use_custom_data=true
		mm.mesh=BusJamPassengerPack.get_mesh()
		mm.instance_count=64
		mm.visible_instance_count=0
		var mmi:=MultiMeshInstance3D.new()
		mmi.name="BusJamCrowd_"+cid
		mmi.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
		mmi.multimesh=mm
		mmi.material_override=BusJamPassengerPack.get_material(cid)
		mmi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		passengers_root.add_child(mmi)
		_pass_color_batches[cid]=[mmi]
		return [mmi]
	var base_meshes := PassengerVisual3DClass.get_base_part_meshes()
	var idle_mesh := PassengerVisual3DClass.get_idle_merged_mesh()
	var c_mat := PassengerVisual3DClass.get_color_material(cid)
	var batch: Array = []
	if base_meshes.size() == PassengerVisual3DClass.PART_NAMES.size() and passengers_root != null:
		for pi in range(base_meshes.size()):
			var pname: String = PassengerVisual3DClass.PART_NAMES[pi]
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = base_meshes[pi]
			mm.instance_count = 0
			mm.visible_instance_count = 0
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "Pass_%s_%s" % [cid, pname]
			mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			mmi.multimesh = mm
			mmi.material_override = c_mat
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			passengers_root.add_child(mmi)
			batch.append(mmi)
		if idle_mesh != null:
			var mm_i := MultiMesh.new()
			mm_i.transform_format = MultiMesh.TRANSFORM_3D
			mm_i.mesh = idle_mesh
			mm_i.instance_count = 0
			mm_i.visible_instance_count = 0
			var mmi_i := MultiMeshInstance3D.new()
			mmi_i.name = "Pass_%s_Idle" % cid
			mmi_i.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			mmi_i.multimesh = mm_i
			mmi_i.material_override = c_mat
			mmi_i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			passengers_root.add_child(mmi_i)
			batch.append(mmi_i)
	_pass_color_batches[cid] = batch
	return batch


func clear_passengers() -> void:
	_pass_stage_epoch += 1
	_prev_pass_signature = -1
	for batch in _pass_color_batches.values():
		for mmi in batch:
			if is_instance_valid(mmi) and mmi.multimesh != null:
				mmi.multimesh.visible_instance_count = 0
	if _pass_contact_shadow_mm != null and _pass_contact_shadow_mm.multimesh != null:
		_pass_contact_shadow_mm.multimesh.visible_instance_count = 0
	if _pass_sun_shadow_mm != null and _pass_sun_shadow_mm.multimesh != null:
		_pass_sun_shadow_mm.multimesh.visible_instance_count = 0
	mark_dirty(2)


func warm_passenger_colors(colors: Array) -> void:
	for c in colors:
		_ensure_color_batch(String(c))
	PassengerVisual3DClass._ensure_walk_lut()


func _ensure_mm_capacity(mm: MultiMesh, required_count: int) -> void:
	if required_count > mm.instance_count:
		var cap: int = maxi(required_count, ((required_count + 31) / 32) * 32)
		mm.instance_count = cap


## Exact screen position of a lane on the rendered ground plane. The boarding
## handoff must use the same metric as sync_passengers, not 2D lane offsets.
func get_passenger_lane_canvas(center_canvas: Vector2, heading_canvas: Vector2, lane: int) -> Vector2:
	var ground_y := PASSENGER_QUEUE_Y_L1 if _active_track_level_id <= 1 else PASSENGER_QUEUE_Y_CUSTOM
	var center := _screen_to_ground_fast(center_canvas, ground_y)
	var ahead := _screen_to_ground_fast(center_canvas + heading_canvas.normalized() * 12.0, ground_y)
	var tangent := (ahead - center).normalized()
	var normal := Vector3(-tangent.z, 0.0, tangent.x).normalized()
	return _unproject_to_canvas(center + normal * ((float(lane) - float(CarJamLevel.NUM_LANES - 1) * 0.5) * PASSENGER_LANE_SPACING_3D))


## VIP may collect only passengers whose rendered model is inside the screen.
## Use the last submitted pose, including merge blending, rather than a clamped
## feeder curve sample (which can make an off-screen passenger appear eligible).
func get_visible_vip_passenger_origin(pv: PassengerView, screen_rect: Rect2) -> Vector2:
	if not is_instance_valid(pv) or not pv._3d_init or pv._3d_culled or pv._3d_stage_epoch != _pass_stage_epoch:
		return Vector2.INF
	var origin := pv._3d_cached_xf.origin
	# Conservative full-body bounds also exclude clipped people at screen edges.
	var radius := Vector2(PassengerVisual3DClass.GLB_WIDTH, PassengerVisual3DClass.GLB_DEPTH).length() * 0.5 * PASSENGER_3D_SCALE
	var height := (PassengerVisual3DClass.GLB_HEIGHT + 0.08) * PASSENGER_3D_SCALE
	for x in [-radius, radius]:
		for z in [-radius, radius]:
			for y in [0.0, height]:
				if not screen_rect.has_point(_unproject_to_canvas(origin + Vector3(x, y, z))):
					return Vector2.INF
	return _unproject_to_canvas(origin)


func sync_passengers(delta: float, all_passengers, track_root: Node2D, parent_vp: Viewport, is_playing: bool, active_passengers = null) -> void:
	if camera_3d == null or sub_viewport == null or parent_vp == null or passengers_root == null:
		return
	if is_playing:
		_rea_update_quality(delta)
		_rea_idle_clock = fposmod(_rea_idle_clock + maxf(0.0, delta), PassengerVisual3DClass.IDLE_CLIP_DURATION)
	var vp_rect := parent_vp.get_visible_rect()
	var vp_sz := vp_rect.size
	var px_per_unit: float = vp_sz.y / maxf(0.1, camera_3d.size)
	var visible_crowd_rect := vp_rect.grow(px_per_unit * 1.65)
	if px_per_unit <= 0.001:
		return
	_refresh_cam_proj_cache(vp_sz)

	var has_track_xf := (track_root != null and is_instance_valid(track_root) and track_root.is_inside_tree())
	var track_canvas_xf: Transform2D = track_root.get_global_transform_with_canvas() if has_track_xf else Transform2D.IDENTITY
	var proj_sig: int = (
		(int(round(vp_sz.x)) * 73856093) ^
		(int(round(vp_sz.y)) * 19349663) ^
		(int(round(track_canvas_xf.origin.x * 100.0)) * 83492791) ^
		(int(round(track_canvas_xf.origin.y * 100.0)) * 297657976) ^
		int(round(camera_3d.size * 100.0))
	)
	var base_track_y: float = PASSENGER_QUEUE_Y_L1 if _active_track_level_id <= 1 else PASSENGER_QUEUE_Y_CUSTOM
	var cos_pitch: float = maxf(0.25, cos(deg_to_rad(CAMERA_PITCH_DEG)))

	for cid_key in _pass_color_scratch.keys():
		var col_lists_s: Array = _pass_color_scratch[cid_key]
		for pi in range(7):
			(col_lists_s[pi] as Array).clear()
	_pass_contact_shadows_scratch.clear()
	var use_busjam:=BusJamPassengerPack.is_available()
	for poses in _busjam_pose_scratch.values():poses.clear()
	var per_color_xforms := _pass_color_scratch
	var contact_shadows := _pass_contact_shadows_scratch
	var has_last_row: bool = false
	var last_r_key := Vector2i.ZERO
	var last_f_key := Vector2i.ZERO
	var last_center_3d := Vector3.ZERO
	var last_n_3d := Vector3.ZERO
	var last_target_yaw: float = 0.0
	var any_moving_or_animating: bool = false
	var sig: int = 17
	var inv_dt: float = 1.0 / maxf(0.001, delta) if delta > 0.0 else 0.0
	var yaw_lerp: float = 1.0 - exp(-maxf(delta, 0.0) * (28.0 if use_busjam else 18.0))

	if _scratch_part_xforms.size() < 6:
		_scratch_part_xforms.resize(6)

	var iter_list: Array = (active_passengers as Array) if (active_passengers is Array) else ((all_passengers as Array) if (all_passengers is Array) else ((all_passengers as Dictionary).values() if (all_passengers is Dictionary) else []))
	for p in iter_list:
		if p == null:
			continue
		if p.get("state", "") == "BOARDED":
			continue
		var raw_pv = p.get("view", null)
		if not is_instance_valid(raw_pv) or not (raw_pv is PassengerView):
			continue
		var pv: PassengerView = raw_pv
		if not pv.visible or pv.modulate.a <= 0.02 or not pv.is_inside_tree():
			continue

		var cid: String = pv._color_id if not pv._color_id.is_empty() else "blue"
		var has_tc: bool = pv._has_track_center and not pv._is_boarding and has_track_xf
		var tc_pos: Vector2 = pv._track_center_pos if has_tc else Vector2.ZERO
		var fd_dir: Vector2 = pv._facing_dir if has_tc else Vector2.ZERO
		# Ultra-fast settled path for stationary queued passengers (no Dictionary, no 3D raycast, no Basis)
		if (
			pv._3d_settled
			and has_tc
			and pv._3d_stage_epoch == _pass_stage_epoch
			and pv._3d_cached_proj_sig == proj_sig
			and pv._3d_cached_tc == tc_pos
			and pv._3d_cached_fd == fd_dir
			and pv._3d_cached_lane == pv._lane
			and pv._merge_blend_timer <= 0.001
		):
			if pv._3d_culled:
				continue
			var cached_cols = per_color_xforms.get(cid, null)
			if cached_cols == null:
				var arr0_c: Array[Transform3D] = []; var arr1_c: Array[Transform3D] = []
				var arr2_c: Array[Transform3D] = []; var arr3_c: Array[Transform3D] = []
				var arr4_c: Array[Transform3D] = []; var arr5_c: Array[Transform3D] = []
				var arr6_c: Array[Transform3D] = []
				cached_cols = [arr0_c, arr1_c, arr2_c, arr3_c, arr4_c, arr5_c, arr6_c]
				per_color_xforms[cid] = cached_cols
			# Animate the merged rest pose without six-part uploads or changing collision geometry.
			var idle_xf := pv._3d_cached_xf
			if not use_busjam and not _rea_low_quality:
				idle_xf = PassengerVisual3DClass.idle_rigid_pose(idle_xf, _rea_idle_clock, pv._phase_offset)
				if is_playing and delta > 0.0:
					any_moving_or_animating = true
			if use_busjam:
				(cached_cols[0] as Array).append(idle_xf)
				if not _busjam_pose_scratch.has(cid):_busjam_pose_scratch[cid]=[]
				_busjam_pose_scratch[cid].append(Color(0,0,0,1))
			else:
				(cached_cols[6] as Array).append(idle_xf)
			contact_shadows.append(pv._3d_cached_shadow_xf)
			sig = (sig * 16777619) ^ pv._3d_pose_hash
			continue

		var pv_uid: int = pv.get_instance_id()
		var ground_y: float = base_track_y
		var world_ground_pos: Vector3
		var target_yaw: float = 0.0
		var row_n_3d: Vector3 = Vector3.RIGHT

		if has_tc:
			var center_canvas: Vector2 = track_canvas_xf * tc_pos
			# Cull all four edges, with a conservative margin for the entire
			# row, raised head and animated limbs, before projecting or posing.
			if not visible_crowd_rect.has_point(center_canvas):
				pv._3d_stage_epoch = _pass_stage_epoch
				pv._3d_cached_proj_sig = proj_sig
				pv._3d_cached_tc = tc_pos
				pv._3d_cached_fd = fd_dir
				pv._3d_cached_lane = pv._lane
				pv._3d_culled = true
				pv._3d_settled = true
				continue

			var r_key := Vector2i(int(round(tc_pos.x * 16.0)), int(round(tc_pos.y * 16.0)))
			var f_key := Vector2i(int(round(fd_dir.x * 64.0)), int(round(fd_dir.y * 64.0)))
			var center_3d: Vector3
			var n_3d: Vector3
			if has_last_row and r_key == last_r_key and f_key == last_f_key:
				center_3d = last_center_3d
				n_3d = last_n_3d
				target_yaw = last_target_yaw
			else:
				center_3d = _screen_to_ground_fast(center_canvas, ground_y)
				var df: Vector2 = track_canvas_xf.basis_xform(fd_dir * 12.0)
				var dir_3d: Vector3 = (df.x * _cam_proj_px_dx + df.y * _cam_proj_px_dy) if _cam_proj_valid else (_screen_to_ground(center_canvas + df, ground_y, vp_sz) - center_3d)
				dir_3d.y = 0.0
				if dir_3d.length_squared() > 0.00001:
					dir_3d = dir_3d.normalized()
				else:
					dir_3d = Vector3(0.0, 0.0, 1.0)
				n_3d = Vector3(-dir_3d.z, 0.0, dir_3d.x).normalized()
				target_yaw = atan2(-dir_3d.x, -dir_3d.z)
				has_last_row = true
				last_r_key = r_key
				last_f_key = f_key
				last_center_3d = center_3d
				last_n_3d = n_3d
				last_target_yaw = target_yaw
			row_n_3d = n_3d
			world_ground_pos = center_3d + n_3d * ((float(pv._lane) - float(CarJamLevel.NUM_LANES - 1) * 0.5) * PASSENGER_LANE_SPACING_3D)
		else:
			var screen_pos: Vector2 = pv.get_global_transform_with_canvas().origin
			if screen_pos.y < -85.0 and not pv._is_boarding:
				continue

			world_ground_pos = _screen_to_ground_fast(screen_pos, ground_y)
			if pv._is_boarding:
				if _active_track_level_id >= 2:
					var bridge_start_z: float = -8.64 + DZ_UPPER
					var apron_t: float = clampf((world_ground_pos.z - bridge_start_z) / maxf(0.1, (-7.26 + DZ_PARKING) - bridge_start_z), 0.0, 1.0)
					ground_y = lerpf(base_track_y, BG_APRON_Y, apron_t * pv._board_ground_t)
				else:
					ground_y = lerpf(base_track_y, 0.0, pv._board_ground_t)
				if absf(ground_y - base_track_y) > 0.00001:
					if _cam_proj_valid:
						world_ground_pos += _cam_proj_ray_dir_norm_y * (ground_y - base_track_y)
					else:
						world_ground_pos = _screen_to_ground(screen_pos, ground_y, vp_sz)
			var fdir_delta := pv._facing_dir * 12.0
			var dir_3d: Vector3 = (fdir_delta.x * _cam_proj_px_dx + fdir_delta.y * _cam_proj_px_dy) if _cam_proj_valid else (_screen_to_ground(screen_pos + fdir_delta, ground_y, vp_sz) - world_ground_pos)
			dir_3d.y = 0.0
			if dir_3d.length_squared() > 0.00001:
				dir_3d = dir_3d.normalized()
				target_yaw = atan2(-dir_3d.x, -dir_3d.z)

		# Secondary 3D frustum cull
		if world_ground_pos.z < (-22.5 + DZ_UPPER) and not pv._is_boarding:
			if has_tc:
				pv._3d_stage_epoch = _pass_stage_epoch
				pv._3d_cached_proj_sig = proj_sig
				pv._3d_cached_tc = tc_pos
				pv._3d_cached_fd = fd_dir
				pv._3d_cached_lane = pv._lane
				pv._3d_culled = true
				pv._3d_settled = true
			continue

		if not pv._3d_init or pv._3d_stage_epoch != _pass_stage_epoch or pv._3d_culled:
			pv._3d_stage_epoch = _pass_stage_epoch
			pv._3d_init = true
			pv._3d_prev_pos = world_ground_pos
			pv._3d_yaw = target_yaw
			pv._3d_phase = pv._phase_offset
			pv._3d_walk_weight = 0.0
			pv._3d_rate = 1.0
			pv._3d_blend_offset = Vector3.ZERO
			pv._3d_last_mb_timer = pv._merge_blend_timer
			pv._3d_settled = false
			pv._3d_culled = false
			any_moving_or_animating = true
		else:
			var prev_rendered: Vector3 = pv._3d_prev_pos + pv._3d_blend_offset
			if pv._merge_blend_timer > pv._3d_last_mb_timer + 0.01:
				var new_bo: Vector3 = prev_rendered - world_ground_pos
				new_bo.y = 0.0
				# The feeder now enters along the loop tangent. Only retain a
				# small handoff ease, never drag a merged row back through
				# the following row. Keep the original yaw and walk easing.
				var handoff_limit := PASSENGER_LANE_SPACING_3D * 0.40
				if new_bo.length() > handoff_limit:
					new_bo = new_bo.normalized() * handoff_limit
				pv._3d_blend_offset = new_bo
			if pv._merge_blend_timer > 0.0 and delta > 0.0:
				pv._merge_blend_timer = maxf(0.0, pv._merge_blend_timer - delta)
			if pv._3d_blend_offset.length_squared() > 0.000004 and delta > 0.0:
				pv._3d_blend_offset = pv._3d_blend_offset.lerp(Vector3.ZERO, minf(1.0, delta * 9.5))
				if pv._3d_blend_offset.length_squared() <= 0.000004:
					pv._3d_blend_offset = Vector3.ZERO
				any_moving_or_animating = true
			else:
				pv._3d_blend_offset = Vector3.ZERO
			if delta > 0.0:
				pv._3d_yaw = lerp_angle(pv._3d_yaw, target_yaw, yaw_lerp)

		var prev_pos: Vector3 = pv._3d_prev_pos
		var cur_yaw: float = pv._3d_yaw
		var cur_phase: float = pv._3d_phase
		var walk_weight: float = pv._3d_walk_weight
		var cur_rate: float = pv._3d_rate
		var blend_offset: Vector3 = pv._3d_blend_offset

		var move_xz: float = Vector2(world_ground_pos.x - prev_pos.x, world_ground_pos.z - prev_pos.z).length()
		var yaw_diff: float = absf(angle_difference(cur_yaw, target_yaw))
		var is_walking: bool = (pv._is_boarding or is_playing) and not pv._is_waiting and move_xz > 0.0005

		if delta > 0.0:
			if is_walking:
				# Keep phase continuous and displacement-driven, but limit the
				# imported leg cadence independently of conveyor movement.
				cur_rate = move_xz * inv_dt / PassengerVisual3DClass.NOMINAL_WALK_SPEED_3D
				var phase_step:float=BusJamPassengerPack.stride_phase_delta(move_xz,delta) if use_busjam else PassengerVisual3DClass.stride_phase_delta(move_xz)
				cur_phase = fposmod(cur_phase + phase_step, 1.0)
				var blend_in:float=BusJamPassengerPack.STRIDE_BLEND_IN if use_busjam else PassengerVisual3DClass.WALK_BLEND_IN
				walk_weight = minf(1.0, walk_weight + delta / blend_in)
				any_moving_or_animating = true
			else:
				if walk_weight > 0.01:
					var blend_out:float=BusJamPassengerPack.STRIDE_BLEND_OUT if use_busjam else PassengerVisual3DClass.WALK_BLEND_OUT
					walk_weight = maxf(0.0, walk_weight - delta / blend_out)
					any_moving_or_animating = true
				else:
					walk_weight = 0.0
			if move_xz > 0.0005 or yaw_diff > 0.005:
				any_moving_or_animating = true

		pv._3d_prev_pos = world_ground_pos
		pv._3d_yaw = cur_yaw
		pv._3d_target_yaw = target_yaw
		pv._3d_phase = cur_phase
		pv._3d_walk_weight = walk_weight
		pv._3d_rate = cur_rate
		pv._3d_last_mb_timer = pv._merge_blend_timer

		var render_pos: Vector3 = world_ground_pos + blend_offset
		if has_tc and not pv._is_boarding and blend_offset.length_squared() > 0.0001:
			# Prevent linear merge-blend from pulling turning passengers over inner/outer curbs
			var local_lat := (render_pos - world_ground_pos).dot(row_n_3d)
			var clamped_lat := clampf(local_lat, -0.16, 0.16)
			if absf(local_lat - clamped_lat) > 0.0001:
				render_pos += row_n_3d * (clamped_lat - local_lat)
		var eff_scale: float = PASSENGER_3D_SCALE * (pv._board_scale if pv._is_boarding else 1.0)
		var alt_3d: float = (pv._board_jump_px / cos_pitch) / px_per_unit if pv._is_boarding else 0.0
		var model_origin := Vector3(render_pos.x, ground_y + alt_3d, render_pos.z)
		var base_xf := Transform3D(Basis(Vector3.UP, cur_yaw).scaled(Vector3(eff_scale, eff_scale, eff_scale)), model_origin)
		# Store the actual submitted pose for VIP visibility, including moving
		# passengers. The settled fast path already uses this same transform.
		pv._3d_cached_xf = base_xf
		pv._3d_culled = false

		var col_lists = per_color_xforms.get(cid, null)
		if col_lists == null:
			var arr0: Array[Transform3D] = []
			var arr1: Array[Transform3D] = []
			var arr2: Array[Transform3D] = []
			var arr3: Array[Transform3D] = []
			var arr4: Array[Transform3D] = []
			var arr5: Array[Transform3D] = []
			var arr6: Array[Transform3D] = []
			col_lists = [arr0, arr1, arr2, arr3, arr4, arr5, arr6]
			per_color_xforms[cid] = col_lists
		var col_lists_arr: Array = col_lists
		if use_busjam:
			# Keep the entire character root level; only the baked legs move.
			(col_lists_arr[0] as Array).append(base_xf)
			if not _busjam_pose_scratch.has(cid):_busjam_pose_scratch[cid]=[]
			_busjam_pose_scratch[cid].append(Color(cur_phase,walk_weight,0,1))
		elif walk_weight <= 0.001:
			# Stationary waiting passengers render as 1 merged rest-pose MultiMesh instance per person (6x fewer instances/draws)
			var idle_xf := base_xf
			if not _rea_low_quality:
				idle_xf = PassengerVisual3DClass.idle_rigid_pose(idle_xf, _rea_idle_clock, pv._phase_offset)
				if is_playing and delta > 0.0:
					any_moving_or_animating = true
			(col_lists_arr[6] as Array).append(idle_xf)
		else:
			PassengerVisual3DClass.write_part_transforms_for_pose(base_xf, cur_phase, walk_weight, _scratch_part_xforms)
			for pi in range(6):
				(col_lists_arr[pi] as Array).append(_scratch_part_xforms[pi])

		var jump_shrink: float = clampf(1.0 - alt_3d * 0.28, 0.45, 1.0)
		var shadow_s: float = eff_scale * jump_shrink
		var shadow_xf := Transform3D(
			Basis.IDENTITY.scaled(Vector3(shadow_s, 1.0, shadow_s)),
			Vector3(render_pos.x, ground_y + 0.005, render_pos.z)
		)
		contact_shadows.append(shadow_xf)
		var p_hash: int = pv_uid ^ (int(round(render_pos.x * 20.0)) << 4) ^ (int(round(render_pos.z * 20.0)) << 12) ^ int(round(cur_phase * 128.0))
		sig = (sig * 16777619) ^ p_hash

		if has_tc and delta > 0.0 and not pv._is_boarding and walk_weight == 0.0 and blend_offset == Vector3.ZERO and move_xz <= 0.0005 and yaw_diff <= 0.005 and pv._merge_blend_timer <= 0.001:
			pv._3d_cached_proj_sig = proj_sig
			pv._3d_cached_tc = tc_pos
			pv._3d_cached_fd = fd_dir
			pv._3d_cached_lane = pv._lane
			pv._3d_cached_shadow_xf = shadow_xf
			pv._3d_pose_hash = p_hash
			pv._3d_settled = true
		else:
			pv._3d_settled = false

	sig = (sig * 16777619) ^ contact_shadows.size()
	if any_moving_or_animating or sig != _prev_pass_signature:
		_prev_pass_signature = sig
		# Upload transforms to per-color MultiMeshInstance3D batches (6 walking parts + 1 idle merged pose)
		for cid_key in _pass_color_batches.keys():
			var batch: Array = _pass_color_batches[cid_key]
			var cid_lists = per_color_xforms.get(cid_key, null)
			if cid_lists == null:
				for mmi in batch:
					if is_instance_valid(mmi) and mmi.multimesh != null:
						mmi.multimesh.visible_instance_count = 0

		for cid_key in per_color_xforms.keys():
			var col_lists: Array = per_color_xforms[cid_key]
			var batch: Array = _ensure_color_batch(String(cid_key))
			for pi in range(mini(batch.size(), 7)):
				var xforms: Array = col_lists[pi]
				var cnt: int = xforms.size()
				var mmi: MultiMeshInstance3D = batch[pi]
				var mm := mmi.multimesh
				if cnt <= 0:
					mm.visible_instance_count = 0
					continue
				_ensure_mm_capacity(mm, cnt)
				mm.visible_instance_count = cnt
				if use_busjam and pi==0:
					var buffer:PackedFloat32Array=_busjam_upload_buffers.get(cid_key,PackedFloat32Array())
					if buffer.size()!=mm.instance_count*16:
						buffer.resize(mm.instance_count*16)
					var poses:Array=_busjam_pose_scratch[cid_key]
					for idx in cnt:
						var off:=idx*16
						_write_instance_transform(buffer,off,xforms[idx])
						var pose:Color=poses[idx]
						buffer[off+12]=pose.r
						buffer[off+13]=pose.g
						buffer[off+14]=0.0
						buffer[off+15]=1.0
					mm.buffer=buffer
					_busjam_upload_buffers[cid_key]=buffer
				else:
					for idx in cnt:
						mm.set_instance_transform(idx,xforms[idx])

		if _pass_contact_shadow_mm != null and _pass_contact_shadow_mm.multimesh != null:
			var sc_count := contact_shadows.size()
			var mm_c := _pass_contact_shadow_mm.multimesh
			_ensure_mm_capacity(mm_c, sc_count)
			mm_c.visible_instance_count = sc_count
			if use_busjam:
				if _shadow_upload_buffer.size()!=mm_c.instance_count*12:
					_shadow_upload_buffer.resize(mm_c.instance_count*12)
				for idx in sc_count:
					_write_instance_transform(_shadow_upload_buffer,idx*12,contact_shadows[idx])
				mm_c.buffer=_shadow_upload_buffer
			else:
				for idx in range(sc_count):
					mm_c.set_instance_transform(idx, contact_shadows[idx])

		mark_dirty(1)

	if _dirty_frames > 0 and sub_viewport != null:
		sub_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		_dirty_frames -= 1



# Offline startup cache: the procedural builders remain the fallback.
static func export_startup_bake() -> Dictionary:
	return {
		"_cached_bg_meshes": _cached_bg_meshes,
		"_cached_glb_curb_grid": _cached_glb_curb_grid,
		"_cached_glb_curb_ready": _cached_glb_curb_ready,
		"_cached_apron_curbs": _cached_apron_curbs,
		"_cached_apron_grass": _cached_apron_grass,
		"_cached_bg_mats": _cached_bg_mats,
		"_cached_grass_tex": _cached_grass_tex,
		"_cached_puzzle_floor_tex": _cached_puzzle_floor_tex,
		"_cached_plus_pedestal_mesh": _cached_plus_pedestal_mesh,
		"_cached_plus_pedestal_mat": _cached_plus_pedestal_mat,
		"_cached_bay_state_meshes": _cached_bay_state_meshes,
		"_cached_bay_vcol_mat": _cached_bay_vcol_mat,
		"_cached_curb_spine_v2_ready": _cached_curb_spine_v2_ready,
	}

static func install_startup_bake(data: Dictionary) -> bool:
	for key in ["_cached_bg_meshes", "_cached_glb_curb_grid", "_cached_glb_curb_ready", "_cached_apron_curbs", "_cached_apron_grass", "_cached_bg_mats", "_cached_grass_tex", "_cached_puzzle_floor_tex", "_cached_plus_pedestal_mesh", "_cached_plus_pedestal_mat", "_cached_bay_state_meshes", "_cached_bay_vcol_mat", "_cached_curb_spine_v2_ready"]:
		if not data.has(key): return false
	_cached_bg_meshes = data["_cached_bg_meshes"]
	_cached_glb_curb_grid = data["_cached_glb_curb_grid"]
	_cached_glb_curb_ready = data["_cached_glb_curb_ready"]
	_cached_apron_curbs = data["_cached_apron_curbs"]
	_cached_apron_grass = data["_cached_apron_grass"]
	_cached_bg_mats = data["_cached_bg_mats"]
	_cached_grass_tex = data["_cached_grass_tex"]
	_cached_puzzle_floor_tex = data["_cached_puzzle_floor_tex"]
	_cached_plus_pedestal_mesh = data["_cached_plus_pedestal_mesh"]
	_cached_plus_pedestal_mat = data["_cached_plus_pedestal_mat"]
	_cached_bay_state_meshes = data["_cached_bay_state_meshes"]
	_cached_bay_vcol_mat = data["_cached_bay_vcol_mat"]
	_cached_curb_spine_v2_ready = data["_cached_curb_spine_v2_ready"]
	return not _cached_bg_meshes.is_empty() and _cached_grass_tex != null

static func export_level_startup_bake(id: int) -> Dictionary:
	return {"track": _cached_level_tracks.get(id, {}), "garden": _cached_level_garden.get(id, {})}

static func install_level_startup_bake(id: int, data: Dictionary) -> bool:
	if not data.has("garden") or data["garden"].is_empty(): return false
	if id >= 2:
		if not data.has("track") or data["track"].is_empty(): return false
		var track: Dictionary = data["track"]
		for key in ["loop_3d","feeder_left_3d","feeder_right_3d","feeder_main_3d","feeder_center_3d"]:
			var points: Array[Vector3] = []
			points.assign(track[key])
			track[key] = points
		_cached_level_tracks[id] = track
	_cached_level_garden[id] = data["garden"]
	return true
