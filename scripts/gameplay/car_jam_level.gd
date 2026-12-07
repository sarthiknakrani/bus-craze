extends Node2D
class_name CarJamLevel

## Production-quality Car Jam single-level gameplay scene.
## Pure Godot 2D architecture with 2.5D pseudo-3D layered buses,
## exactly 4 parking slots, swept-footprint collision, and ordered passenger queue.


signal level_completed()
signal level_failed()

const TrackShapeDefinitionClass := preload("res://scripts/gameplay/track_shape_definition.gd")

var _is_level_ending: bool = false

# Metrics
const CELL_SIZE: float = 78.0
const BOARD_Y: float = 720.0
const PARKING_Y: float = 405.0
const PASSENGER_TRACK_Y: float = 195.0
const FUNNEL_Y: float = 315.0

# Level 1 Track Constants (Horizontally elongated stadium oval matching reference)
const L1_STRAIGHT_X: float = 72.0
const L1_R_CENTER: float = 54.0
const L1_H: float = 29.82
const L1_ROAD_HW: float = 32.0
const L1_GATEWAY_HW: float = 50.0

# Level 2 Oval & Feeder Constants (Proportionally scaled spacious track)
const L2_STRAIGHT_X: float = 52.0
const L2_R_CENTER: float = 56.0
const L2_H: float = 30.927946
const L2_ROAD_HW: float = 41.0
const L2_GATEWAY_HW: float = 56.0

# Colors
const COLOR_WORLD_BG := Color("D2D8EC")
const COLOR_GARDEN_BG := Color("9FC675")

# Hierarchy Nodes
var world_root: Node2D
var board_root: Node2D
var board_bg: BoardView
var platform_bg: Node2D
var parking_strip: Node2D
var vehicle_layer: Node2D
var board_effects: Node2D
var garden_bg: GardenBackgroundView

var parking_root: Node2D
var parking_slots_node: Node2D
var parked_vehicles_node: Node2D
var departure_road_y: float = 0.0

var passenger_track_root: Node2D
var passenger_track_bg: Node2D
var passenger_visuals: Node2D
var boarding_paths_root: Node2D
var boarding_effects: Node2D
var _bg_layer: CanvasLayer
var _bg_queue_exit_world: Vector2 = Vector2.ZERO
var _bg_apron_walkway_world: Vector2 = Vector2.ZERO

var transit_layer: Node2D
var camera_2d: Camera2D

# HUD Nodes
var hud: CanvasLayer
var safe_area_root: Control
var top_bar: Control
var booster_bar: Control
var pause_overlay: Control
var result_overlay: Control

# Feature C: VIP Slot Booster UI. Created programmatically in _setup_vip_overlay();
# visible only when the controller's vip_available_changed(true) signal fires.
var vip_overlay: Control
var vip_button: BaseButton
var _vip_lock_overlay: Control
var _vip_pending: bool = false
# Capture the visible cohort at vehicle selection, not after the flight.
var _vip_visible_selection: Dictionary = {}
var _vip_button_tween: Tween

# Bottom power-up bar: Arrange (bus-swap) + Jumble (random-permute) + VIP together.
# Created as a separate canvas layer anchored to the bottom of the screen; matches the
# layout seen in user's gameplay video where all 3 boosters sit in a row at the bottom.
var powerup_overlay: Control
var arrange_button: BaseButton
var jumble_button: BaseButton
var _pause_opened_ms: int = 0
var _restart_opened_ms: int = 0

# Arrange state: guards against double-activation during animation.
# The intelligent booster is one-tap; no pick-pair flow needed.

# Per-level star rating row + moves/ideal subtitle on the victory result panel.
# Created lazily by _render_star_row() so a level that fails before the stars signal
# fires never adds stray labels.
var _star_row_label: Label
var _star_subtitle_label: Label
var restart_confirm_overlay: Control
var _was_paused_before_confirm: bool = false

var level_title_label: Label
var result_title_label: Label
var result_btn: BaseButton
var result_btn_label: Label
var result_retry_btn: BaseButton
var result_home_btn: BaseButton
var result_subtitle_label: Label
var result_icon: TextureRect
var _result_outcome: String = ""  # "victory" or "failure" — guards which buttons are shown

const CoinCounterHUDClass := preload("res://scripts/ui/coin_counter_hud.gd")
const ClayStyle := preload("res://scripts/ui/style_helpers.gd")
const LevelCompletePopupClass := preload("res://scripts/ui/level_complete_popup.gd")
const OutOfSpacePopupClass := preload("res://scripts/ui/out_of_space_popup.gd")
const UiControls := preload("res://scripts/ui/matte_ui_controls.gd")
const VIPAirLiftClass := preload("res://scripts/gameplay/vip_airlift.gd")
const VIPFlyingRigClass := preload("res://scripts/gameplay/vip_flying_rig.gd")
const CarJamStage3DClass := preload("res://scripts/gameplay/car_jam_stage_3d.gd")

var coin_counter_wrapper: Control
var coin_counter_icon: Control
var coin_balance_label: Label
var victory_coin_counter: Control
var reward_badge: Control
var reward_badge_label: Label
var _session_run_id: String = ""
var _reward_claimed_for_session: bool = false
var _next_pressed: bool = false
var _celebration_tweens: Array[Tween] = []
var _firework_nodes: Array[Node] = []

var _result_panel: PanelContainer
var _result_scrim: ColorRect
var _failure_center: Control
var _out_of_space_popup: OutOfSpacePopupClass
var _victory_popup: LevelCompletePopupClass
var _fail_title_label: Label
var _fail_subtitle_label: Label
var _fail_reward_badge: Control
var _fail_reward_badge_label: Label
var _fail_btn: BaseButton
var _fail_btn_label: Label
var _victory_panel_style: StyleBoxFlat
var _failure_panel_style: StyleBoxFlat
var _failure_tweens: Array[Tween] = []
var _failure_temp_nodes: Array[Node] = []

var _toast_container: CenterContainer
var _toast_panel: PanelContainer
var _toast_label: Label
var _toast_tween: Tween
var _last_toast_time: float = -999.0

# Authoritative Controller
var controller: CarJamController
var vehicle_views: Dictionary = {} # int id -> VehicleView
var slot_views: Array[ParkingSlotView] = []
var stage_3d: CarJamStage3DClass

# Strict Passenger State Machine
enum PassengerState {
	PENDING,
	CIRCULATING,
	RESERVED,
	BOARDING,
	BOARDED
}

# Continuous Passenger Track State (4-Across Formation)
class PassengerRow extends RefCounted:
	var row_id: int = 0
	var progress: float = 0.0
	var target_dist: float = 0.0
	var is_feeder: bool = false
	var feeder_branch: int = 0 # 0 = Left, 1 = Right, 2 = Center
	var is_waiting: bool = false
	var current_speed: float = 190.0
	var reserved_slot = null # Dictionary slot in _circulating_slots when scheduled in batch
	var passengers: Array[Dictionary] = [] # {"id": int, "color_id": String, "lane": int, "view": PassengerView, "state": String}

func get_passenger_state(pid: int) -> String:
	var p = all_passengers.get(pid, null)
	return p.get("state", "") if p != null else ""

func set_passenger_state_local(pid: int, new_state: String) -> void:
	var p = all_passengers.get(pid, null)
	if p != null:
		p["state"] = new_state

const LANE_SPACING := 10.5
const LANE_SPACING_CURVE := 10.2
const ROW_SPACING := 13.6
const MIN_ROW_GAP := 13.8
const NUM_LANES := 4 # Four physical lanes, individual passenger ownership
const PASSENGER_SPACING := 13.8
const MAX_INITIAL_LOOP_PASSENGERS := 96
const MAX_LOOP_ROWS: int = int(MAX_INITIAL_LOOP_PASSENGERS / NUM_LANES) # 24 rows
const TOTAL_LOOP_SLOTS: int = 24
var total_loop_slots: int = 24
const SLOT_SPACING := 39.0

var _loop_distance_unwrapped: float = 0.0
var _prev_loop_distance_unwrapped: float = 0.0
var _circulating_slots: Array = []

static func passed_marker(from_prog: float, to_prog: float, marker: float, length: float) -> bool:
	if length <= 0.0:
		return false
	return floorf((to_prog - marker) / length) > floorf((from_prog - marker) / length)

static func _sort_row_progress_desc(a, b) -> bool:
	return a.progress > b.progress

static func _sort_vehicle_view_y(a, b) -> bool:
	return a.global_position.y < b.global_position.y

var passenger_track: Path2D
var feeder_track: Path2D
var feeder_track_left: Path2D
var feeder_track_right: Path2D
var current_track_shape_def: RefCounted = null
var _merge_prog_left: float = 0.0
var _merge_prog_right: float = 0.0

# Extended three-entry levels use real independent queues feeding one loop.
var _triple_feeders: Array[Dictionary] = []
var _feeder_rows_left: Array[PassengerRow] = []
var _feeder_rows_right: Array[PassengerRow] = []
var _pending_feeder_rows_left: Array[PassengerRow] = []
var _pending_feeder_rows_right: Array[PassengerRow] = []
var _lead_feeder_committed_left: bool = false
var _lead_feeder_committed_right: bool = false
var _feeder_starvation_timer_left: float = 0.0
var _feeder_starvation_timer_right: float = 0.0

var is_l2_dual_feeder_mode: bool = false
enum Level2FeederState { INITIAL_BOTH, SIMULTANEOUS_REFILL, LEFT_ONLY, RIGHT_ONLY, COMPLETE }
var l2_feeder_state: Level2FeederState = Level2FeederState.INITIAL_BOTH
var _l2_rows_entered_initial: int = 0

var all_passengers: Dictionary = {}
var circulating_ids: Array[int] = []
var _feeder_passengers: Array[Dictionary] = []
var _pending_feeder_passengers: Array[Dictionary] = []
var _circulating_rows: Array[PassengerRow] = []
var _feeder_rows: Array[PassengerRow] = []
var _pending_feeder_rows: Array[PassengerRow] = []
var _lead_feeder_committed: bool = false
var _tracks: Array[PassengerTrackState] = []
var is_dual_track_mode: bool = false

# Start-of-Level Passenger Entrance Stream
@export var enable_entrance_parade: bool = true
@export var randomize_bus_positions: bool = false
var force_entrance_parade: bool = false
var _entrance_active: bool = false
var _entrance_delay_timer: float = 0.0
var _entrance_spawn_quota: int = 0
var _speed_logged: bool = false
var slot_boarding_points: Dictionary = {}
var _platform_start_prog: float = 160.0
var _platform_end_prog: float = 510.0
var _merge_prog: float = 0.0
var _waiting_label: Label
var track_time: float = 0.0
var _last_board_landing_time: float = 0.0
var _oval_freed_capacity: int = 0
var _feeder_starvation_timer: float = 0.0
var _last_starvation_diagnostic: Dictionary = {}
var _vehicle_incoming_runners: Dictionary = {} # vehicle_id -> int
var _runner_spawn_timer: float = 0.0
const RUNNER_SPAWN_INTERVAL: float = 0.035
var _departure_queue: Array[Dictionary] = []
var _is_bus_departing: bool = false
var _departing_vehicle_id: int = -1
var _active_dispatches: Array[Dictionary] = []
## Routes that were validated before departure, keyed by vehicle id. The dispatch
## reuses them so a coach drives exactly the trajectory that was cleared for it.
var _prepared_routes: Dictionary = {}
var _reserved_departure: Dictionary = {}
# A tap blocked only by moving traffic remains a player-requested trip.
# Board occupancy and parking reservations are unchanged until it is legal.
var _pending_traffic_taps: Array[int] = []
var _traffic_tap_retry_time: float = 0.0
var _retrying_traffic_tap: int = -1
var _traffic_tap_still_waiting: bool = false

var _traffic_projection_key: Array = []
var _checking_departure_queue := false
var _traffic_layout_pending := false
var _traffic_layout_size := Vector2.ZERO
var _departure_retry_time := 0.0

# REA-inspired: a common physical cruise speed, calibrated to the existing
# Level 1 path rather than claiming the APK's unknown runtime world speed.
@export var use_constant_passenger_speed: bool = true
@export var passenger_cruise_speed_override: float = 0.0
const REFERENCE_CALIBRATION_PATH_LENGTH: float = 678.5836
@export var normal_lap_seconds: float = 5.17
@export var passenger_normal_speed: float = 221.0
@export var passenger_sprint_speed: float = 251.0
@export var passenger_entrance_speed: float = 288.0
@export var bus_movement_duration_multiplier: float = 1.0
@export var show_passenger_debug_overlay: bool = false
const TRACK_SPEED := 40.0

var _debug_overlay_layer: CanvasLayer
var _debug_overlay_label: Label
var _total_gate_crossings: int = 0
var _total_boarded_count: int = 0
var _just_resumed: bool = false
var _track_sprint_pointer: int = -1

# Precomputed 2px-step Curve2D lookup tables (eliminates per-frame sample_baked & Dict allocations)
const CURVE_LUT_STEP_PX: float = 2.0
var _curve_luts: Dictionary = {} # Curve2D instance_id -> {"pts": PackedVector2Array, "tangents": PackedVector2Array, "norms": PackedVector2Array, "len": float, "step": float, "count": int, "is_loop": bool}
var _tmp_lut_pos: Vector2 = Vector2.ZERO
var _tmp_lut_tan: Vector2 = Vector2.RIGHT
var _tmp_lut_norm: Vector2 = Vector2.DOWN
var _active_visual_passengers: Array[Dictionary] = []
var _active_boarding_anims: Array[Dictionary] = []
var _scratch_board_curve: Curve2D = Curve2D.new()

# All levels use the same average physical cruise speed. A longer road
# takes longer to circle, and resizing does not change world movement speed.
@export var entrance_speed_multiplier: float = 1.65
func get_effective_entrance_speed() -> float:
	return get_effective_normal_speed() * entrance_speed_multiplier

func get_effective_normal_speed() -> float:
	if passenger_cruise_speed_override > 0.0:
		return passenger_cruise_speed_override
	if passenger_track != null and passenger_track.curve != null:
		var track_len := _get_curve_len_cached(passenger_track.curve,true)
		var ground_len := CarJamStage3D.REFERENCE_LOOP_GROUND_LENGTH
		if is_instance_valid(stage_3d):
			ground_len=stage_3d.active_loop_ground_length
		var world_speed:=CarJamStage3D.REFERENCE_LOOP_GROUND_LENGTH / maxf(0.1,normal_lap_seconds)
		return track_len*world_speed/maxf(0.1,ground_len)
	return REFERENCE_CALIBRATION_PATH_LENGTH/maxf(0.1,normal_lap_seconds)

func _ensure_curve_lut(c: Curve2D, is_loop: bool = false) -> Dictionary:
	var cid: int = c.get_instance_id()
	var existing = _curve_luts.get(cid, null)
	if existing != null and existing["is_loop"] == is_loop:
		return existing
	return _build_curve_lut(c, is_loop)

func _build_curve_lut(c: Curve2D, is_loop: bool = false) -> Dictionary:
	if c == null:
		return {}
	var curve_len: float = c.get_baked_length()
	var count: int = maxi(2, int(ceil(curve_len / CURVE_LUT_STEP_PX)) + 1)
	var step: float = curve_len / float(count - 1) if curve_len > 0.0001 else 1.0
	var pts := PackedVector2Array()
	var tans := PackedVector2Array()
	var norms := PackedVector2Array()
	pts.resize(count)
	tans.resize(count)
	norms.resize(count)
	var span: float = minf(4.0, curve_len * 0.25)
	for i in range(count):
		var off: float = clampf(float(i) * step, 0.0, curve_len)
		var p0 := c.sample_baked(off)
		var off_fwd: float = fposmod(off + span, curve_len) if is_loop and curve_len > 0.0001 else minf(off + span, curve_len)
		var off_bwd: float = fposmod(off - span, curve_len) if is_loop and curve_len > 0.0001 else maxf(off - span, 0.0)
		var p_fwd := c.sample_baked(off_fwd)
		var p_bwd := c.sample_baked(off_bwd)
		var t_vec: Vector2 = (p_fwd - p_bwd).normalized() if p_fwd.distance_squared_to(p_bwd) > 0.00001 else Vector2.RIGHT
		pts[i] = p0
		tans[i] = t_vec
		norms[i] = Vector2(-t_vec.y, t_vec.x)
	var lut := {
		"pts": pts,
		"tangents": tans,
		"norms": norms,
		"len": curve_len,
		"step": step,
		"count": count,
		"is_loop": is_loop
	}
	_curve_luts[c.get_instance_id()] = lut
	return lut

func _rebuild_curve_luts() -> void:
	_curve_luts.clear()
	if passenger_track != null and passenger_track.curve != null:
		_build_curve_lut(passenger_track.curve, true)
	if feeder_track != null and feeder_track.curve != null:
		_build_curve_lut(feeder_track.curve, false)
	if feeder_track_left != null and feeder_track_left.curve != null:
		_build_curve_lut(feeder_track_left.curve, false)
	if feeder_track_right != null and feeder_track_right.curve != null:
		_build_curve_lut(feeder_track_right.curve, false)
	for branch in _triple_feeders:
		if is_instance_valid(branch.path) and branch.path.curve!=null:
			_build_curve_lut(branch.path.curve,false)
	for t in _tracks:
		if t.passenger_track != null and t.passenger_track.curve != null:
			_build_curve_lut(t.passenger_track.curve, true)
		if t.feeder_track != null and t.feeder_track.curve != null:
			_build_curve_lut(t.feeder_track.curve, false)

func _get_curve_len_cached(c: Curve2D, is_loop: bool = false) -> float:
	if c == null:
		return 0.0
	var lut := _ensure_curve_lut(c, is_loop)
	return float(lut.get("len", c.get_baked_length()))

func _sample_curve_lut_fast(c: Curve2D, offset: float, is_loop: bool = false) -> void:
	if c == null:
		_tmp_lut_pos = Vector2.ZERO
		_tmp_lut_tan = Vector2.RIGHT
		_tmp_lut_norm = Vector2.DOWN
		return
	var lut := _ensure_curve_lut(c, is_loop)
	var curve_len: float = lut["len"]
	if curve_len <= 0.0001:
		var pts0: PackedVector2Array = lut["pts"]
		_tmp_lut_pos = pts0[0] if pts0.size() > 0 else Vector2.ZERO
		_tmp_lut_tan = Vector2.RIGHT
		_tmp_lut_norm = Vector2.DOWN
		return
	var clamped_offset: float = fposmod(offset, curve_len) if is_loop else clampf(offset, 0.0, curve_len)
	var count: int = lut["count"]
	var f_idx: float = clamped_offset / float(lut["step"])
	var i0: int = mini(count - 2, maxi(0, int(f_idx)))
	var frac: float = clampf(f_idx - float(i0), 0.0, 1.0)
	var i1: int = i0 + 1
	var pts: PackedVector2Array = lut["pts"]
	var tans: PackedVector2Array = lut["tangents"]
	_tmp_lut_pos = pts[i0].lerp(pts[i1], frac)
	var t_lerp: Vector2 = tans[i0].lerp(tans[i1], frac)
	var t_len_sq: float = t_lerp.length_squared()
	if t_len_sq > 0.00001:
		t_lerp /= sqrt(t_len_sq)
	else:
		t_lerp = tans[i0]
	_tmp_lut_tan = t_lerp
	_tmp_lut_norm = Vector2(-t_lerp.y, t_lerp.x)

# Keep all gameplay markers, lane counts and slot IDs unchanged. Redistribute
# visual progress within each gate/merge interval according to the shortest
# lane arc length. This gives tight inner corners more physical row clearance.
@export var rea_loop_clearance_enabled: bool = true
# Only use physical ground metrics once the actual rendered paths have been
# projected back into the gameplay coordinate system. Authored paths before
# layout retain the legacy spacing fallback.
var _rea_ground_spacing_ready := false
const REA_ROW_HEAD_CLEARANCE: float = CarJamStage3D.REFERENCE_GROUP_PITCH

func _rea_ground_lanes(c: Curve2D, loop: bool) -> Array:
	var lut := _ensure_curve_lut(c,loop)
	if lut.has("rea_ground_lanes"):
		return lut["rea_ground_lanes"]
	if not _rea_ground_spacing_ready or not is_instance_valid(stage_3d):
		return []
	var xf := passenger_track_root.get_global_transform_with_canvas()
	var points: PackedVector2Array = lut.pts
	var tangents: PackedVector2Array = lut.tangents
	var y := CarJamStage3D.PASSENGER_QUEUE_Y_L1 if current_track_shape_def.level_id == 1 else CarJamStage3D.PASSENGER_QUEUE_Y_CUSTOM
	var lanes: Array = []
	for lane in NUM_LANES:
		var path := PackedVector2Array()
		path.resize(points.size())
		for i in points.size():
			var canvas := xf * points[i]
			var center := stage_3d._screen_to_ground_fast(canvas,y)
			var ahead := stage_3d._screen_to_ground_fast(canvas+xf.basis_xform(tangents[i])*12.0,y)
			var tangent := (ahead-center).normalized()
			var normal := Vector2(-tangent.z,tangent.x)
			path[i] = Vector2(center.x,center.z) + normal * ((float(lane)-float(NUM_LANES-1)*0.5)*CarJamStage3D.PASSENGER_LANE_SPACING_3D)
		lanes.append(path)
	lut["rea_ground_lanes"] = lanes
	return lanes

func _rea_ground_at(path: PackedVector2Array, off: float, step: float, length: float, loop: bool) -> Vector2:
	var s := fposmod(off,length) if loop else clampf(off,0.0,length)
	var f := s/step
	var i := clampi(int(floor(f)),0,path.size()-2)
	return path[i].lerp(path[i+1],clampf(f-float(i),0.0,1.0))

# Build a monotone per-lane map from real offset-curve arc length.
# Fixed gate/merge anchors maintain exact transaction handoff positions.
func _rea_lane_arc_map(path: PackedVector2Array, step: float, length: float, anchors: Array[float], strength: float, common: Dictionary) -> Dictionary:
	var logical := PackedFloat32Array([0.0])
	var physical := PackedFloat32Array([0.0])
	for seg in range(anchors.size()-1):
		var start := anchors[seg]
		var end := anchors[seg+1]
		var span := end-start
		if span <= 0.0001:
			continue
		var n := maxi(1,ceili(span/step))
		var accum := PackedFloat32Array([0.0])
		var prev := _rea_ground_at(path,start,step,length,true)
		var sum := 0.0
		for j in range(1,n+1):
			var off := start+span*float(j)/n
			var pos := _rea_ground_at(path,off,step,length,true)
			# A small floor keeps the map strictly increasing even at a
			# very tight inside corner or a repeated spline sample.
			sum += maxf(0.003,prev.distance_to(pos))
			accum.append(sum)
			prev=pos
		for j in range(1,n+1):
			var q := start+span*float(j)/n
			var raw := start+span*accum[j]/maxf(0.00001,sum)
			# Blend the new arc distribution with the previous row map in
			# logical space, never cross a gate/merge anchor.
			var old_logical := q
			if not common.is_empty():
				old_logical = _rea_inverse_loop_map(common,q,length)
			logical.append(end if j==n else lerpf(old_logical,raw,strength))
			physical.append(q)
	return {"logical":logical,"physical":physical}

func _rea_inverse_loop_map(mapping: Dictionary, physical: float, length: float) -> float:
	if physical >= length-0.00001:
		return length
	return _rea_map_loop_offset({"logical":mapping.physical,"physical":mapping.logical},physical,length)

func _rea_lane_map_metrics(paths: Array, maps: Array, length: float, step: float, pitch: float) -> Dictionary:
	var min_same := INF
	var max_same := 0.0
	var min_cross := INF
	var gap_cost := 0.0
	var count := 0
	for i in range(0,ceili(length),2):
		var a: Array[Vector2] = []
		var b: Array[Vector2] = []
		for lane in NUM_LANES:
			var map: Dictionary = maps[lane]
			a.append(_rea_ground_at(paths[lane],_rea_map_loop_offset(map,float(i),length),step,length,true))
			b.append(_rea_ground_at(paths[lane],_rea_map_loop_offset(map,float(i)-pitch,length),step,length,true))
			var dist := a[lane].distance_to(b[lane])
			min_same=minf(min_same,dist)
			max_same=maxf(max_same,dist)
			gap_cost+=pow(maxf(0.0,dist-REA_ROW_HEAD_CLEARANCE*1.28),2.0)
			count+=1
		for lane in range(NUM_LANES-1):
			min_cross=minf(min_cross,a[lane].distance_to(a[lane+1]))
			min_cross=minf(min_cross,a[lane].distance_to(b[lane+1]))
			min_cross=minf(min_cross,b[lane].distance_to(a[lane+1]))
	return {"min":min_same,"max":max_same,"cross":min_cross,"gap":gap_cost/maxi(1,count)}

# Ground-space common distribution: measure the tightest actual lane
# rather than a projected 2D normal. Gate/merge anchors stay fixed.
func _rea_ground_common_map(paths: Array,step: float,length: float,anchors: Array[float],strength: float) -> Dictionary:
	var logical := PackedFloat32Array([0.0])
	var physical := PackedFloat32Array([0.0])
	for seg in range(anchors.size()-1):
		var start := anchors[seg]
		var end := anchors[seg+1]
		var span := end-start
		if span<=0.00001:
			continue
		var n := maxi(1,ceili(span/step))
		var accum := PackedFloat32Array([0.0])
		var total := 0.0
		for i in range(1,n+1):
			var a := start+span*float(i-1)/n
			var b := start+span*float(i)/n
			var minimum := INF
			for lane in NUM_LANES:
				minimum=minf(minimum,_rea_ground_at(paths[lane],a,step,length,true).distance_to(_rea_ground_at(paths[lane],b,step,length,true)))
			total+=pow(maxf(0.003,minimum),strength)
			accum.append(total)
		for i in range(1,n+1):
			logical.append(end if i==n else start+span*accum[i]/maxf(total,0.00001))
			physical.append(start+span*float(i)/n)
	return {"logical":logical,"physical":physical}

func _rea_lane_candidate_score(m: Dictionary) -> float:
	# Prefer reference pitch while treating clearance deficits as a much
	# stronger penalty than empty space. Cross-lane safety is checked too.
	return m.max+1.8*m.gap-1.2*m.min+90.0*maxf(0.0,REA_ROW_HEAD_CLEARANCE-m.min)

# Reparameterize the existing curve using finite row chords. This
# redistributes logical phase, never model scale or passenger population.
func _rea_relax_lane_map(path: PackedVector2Array,old: Dictionary,step: float,length: float,pitch: float,anchors: Array[float],strength: float) -> Dictionary:
	var logical := PackedFloat32Array([0.0])
	var physical := PackedFloat32Array([0.0])
	for seg in range(anchors.size()-1):
		var start := anchors[seg]
		var end := anchors[seg+1]
		var span := end-start
		if span<=0.00001:
			continue
		var n := maxi(1,ceili(span/step))
		var accum := PackedFloat32Array([0.0])
		var total := 0.0
		for j in range(1,n+1):
			var q := start+span*(float(j)-0.5)/n
			var a := _rea_map_loop_offset(old,q-pitch*0.5,length)
			var b := _rea_map_loop_offset(old,q+pitch*0.5,length)
			var chord := _rea_ground_at(path,a,step,length,true).distance_to(_rea_ground_at(path,b,step,length,true))
			total+=pow(clampf(chord/CarJamStage3D.REFERENCE_LOOP_PITCH,0.45,1.65),strength)
			accum.append(total)
		for j in range(1,n+1):
			var q := start+span*float(j)/n
			logical.append(end if j==n else start+span*accum[j]/maxf(total,0.00001))
			physical.append(end if j==n else _rea_map_loop_offset(old,q,length))
	return {"logical":logical,"physical":physical}

func _rea_lane_refine_metrics(path: PackedVector2Array,mapping: Dictionary,length: float,step: float,pitch: float) -> Dictionary:
	var minimum := INF
	var close := 0
	var wide := 0
	var deficit := 0.0
	var count := 0
	var head := CarJamStage3D.PASSENGER_HEAD_DIAMETER*CarJamStage3D.PASSENGER_3D_SCALE
	var wide_limit := (head+0.012)*1.5
	for i in range(0,ceili(length),2):
		var a := _rea_ground_at(path,_rea_map_loop_offset(mapping,float(i),length),step,length,true)
		var b := _rea_ground_at(path,_rea_map_loop_offset(mapping,float(i)-pitch,length),step,length,true)
		var d := a.distance_to(b)
		minimum=minf(minimum,d)
		close+=int(d<head)
		wide+=int(d>wide_limit)
		deficit+=pow(maxf(0.0,head-d),2.0)
		count+=1
	return {"min":minimum,"close":close,"wide":wide,"score":float(close)*5.0+float(wide)+deficit*1200.0-3.0*minimum}

func _rea_build_lane_maps(c: Curve2D,length: float,slots: int,common: Dictionary) -> Array:
	var paths := _rea_ground_lanes(c,true)
	if paths.is_empty():
		return []
	var lut := _ensure_curve_lut(c,true)
	var step: float = lut.step
	var pitch := length/float(maxi(1,slots))
	var anchors: Array[float] = [0.0,length]
	if current_track_shape_def != null:
		anchors.append(fposmod(float(current_track_shape_def.gate_prog),length))
		for merge in current_track_shape_def.merge_progs.values():
			anchors.append(fposmod(float(merge),length))
	for branch in _triple_feeders:
		anchors.append(fposmod(float(branch.merge),length))
	anchors.sort()
	var unique: Array[float] = []
	for x in anchors:
		if unique.is_empty() or x-unique.back()>0.001:
			unique.append(x)
	if unique.back()<length:
		unique.append(length)
	var best: Array = []
	for lane in NUM_LANES:
		best.append(common)
	var baseline := _rea_lane_map_metrics(paths,best,length,step,pitch)
	var best_metrics := baseline
	# Choose a physically measured improvement rather than imposing a
	# blanket row offset. Preserve cross-lane clearance and gate anchors.
	for strength in [0.35,0.65,1.0]:
		var candidate: Array = []
		for lane in NUM_LANES:
			candidate.append(_rea_lane_arc_map(paths[lane],step,length,unique,strength,common))
		var m := _rea_lane_map_metrics(paths,candidate,length,step,pitch)
		if m.min < baseline.min-0.003 or m.cross < minf(baseline.cross,REA_ROW_HEAD_CLEARANCE)-0.008:
			continue
		if _rea_lane_candidate_score(m) < _rea_lane_candidate_score(best_metrics)-0.005:
			best=candidate
			best_metrics=m
	# Try physically measured shared maps and partially staggered lane maps.
	# Select only candidates which preserve lateral clearance and improve
	# the worst longitudinal separation relative to the existing mapping.
	for strength in [0.55,1.0,1.45]:
		var ground_common := _rea_ground_common_map(paths,step,length,unique,strength)
		for stagger in [0.0,0.35,0.7,1.0]:
			var candidate: Array = []
			for lane in NUM_LANES:
				candidate.append(ground_common if stagger==0.0 else _rea_lane_arc_map(paths[lane],step,length,unique,stagger,ground_common))
			var m := _rea_lane_map_metrics(paths,candidate,length,step,pitch)
			if m.min < baseline.min-0.003 or m.cross < minf(baseline.cross,REA_ROW_HEAD_CLEARANCE)-0.008:
				continue
			if _rea_lane_candidate_score(m) < _rea_lane_candidate_score(best_metrics)-0.005:
				best=candidate
				best_metrics=m
	# Refine only the compressed lanes, rather than disturbing already
	# healthy lanes. Reject new head-proximity samples, significant gap
	# growth and lateral clearance regressions.
	if best_metrics.min < REA_ROW_HEAD_CLEARANCE:
		for lane in NUM_LANES:
			var current := _rea_lane_refine_metrics(paths[lane],best[lane],length,step,pitch)
			if int(current.close)==0:
				continue
			for iteration in 5:
				var selected: Dictionary = {}
				var selected_m := current
				for strength in [0.25,0.5,0.8,1.15]:
					var candidate := _rea_relax_lane_map(paths[lane],best[lane],step,length,pitch,unique,strength)
					var m := _rea_lane_refine_metrics(paths[lane],candidate,length,step,pitch)
					if m.min<current.min-0.001 or m.close>current.close or m.wide>current.wide+maxi(3,int(current.close-m.close)):
						continue
					if m.score<selected_m.score-0.01:
						selected=candidate
						selected_m=m
				if selected.is_empty():
					break
				var candidate: Array = best.duplicate()
				candidate[lane]=selected
				var m := _rea_lane_map_metrics(paths,candidate,length,step,pitch)
				if m.cross<maxf(CarJamStage3D.PASSENGER_HEAD_DIAMETER*CarJamStage3D.PASSENGER_3D_SCALE,minf(best_metrics.cross,REA_ROW_HEAD_CLEARANCE)-0.001):
					break
				best=candidate
				best_metrics=m
				current=selected_m
	lut["rea_lane_metrics_before"]=baseline
	lut["rea_lane_metrics_after"]=best_metrics
	return best


func _rea_map_loop_offset(mapping: Dictionary, offset: float, length: float) -> float:
	var s := fposmod(offset, length)
	if mapping.is_empty():
		return s
	var logical: PackedFloat32Array = mapping.logical
	var physical: PackedFloat32Array = mapping.physical
	var lo := 0
	var hi := logical.size() - 1
	while hi - lo > 1:
		var mid := (lo + hi) >> 1
		if logical[mid] <= s:
			lo = mid
		else:
			hi = mid
	var f := clampf((s - logical[lo]) / maxf(0.00001, logical[hi] - logical[lo]), 0.0, 1.0)
	return lerpf(physical[lo], physical[hi], f)

func _rea_loop_clearance_score(c: Curve2D, mapping: Dictionary, length: float, pitch: float, lane_sp: float) -> float:
	var minimum := INF
	for i in range(0, ceili(length), 2):
		var a := _rea_map_loop_offset(mapping, float(i), length)
		var b := _rea_map_loop_offset(mapping, float(i) - pitch, length)
		_sample_curve_lut_fast(c, a, true)
		var pos_a := _tmp_lut_pos
		var normal_a := _tmp_lut_norm
		_sample_curve_lut_fast(c, b, true)
		for lane in NUM_LANES:
			var d := (float(lane) - float(NUM_LANES - 1) * 0.5) * lane_sp
			minimum = minf(minimum, (pos_a + normal_a * d).distance_to(_tmp_lut_pos + _tmp_lut_norm * d))
	return minimum

func _rea_build_loop_map(c: Curve2D, length: float, slots: int) -> Dictionary:
	var anchors: Array[float] = [0.0, length]
	if current_track_shape_def != null:
		anchors.append(fposmod(float(current_track_shape_def.gate_prog), length))
	if passenger_track != null and passenger_track.curve == c:
		if not _triple_feeders.is_empty():
			for branch in _triple_feeders:
				anchors.append(fposmod(float(branch.merge), length))
		elif is_l2_dual_feeder_mode:
			anchors.append(fposmod(_merge_prog_left, length))
			anchors.append(fposmod(_merge_prog_right, length))
		else:
			anchors.append(fposmod(_merge_prog, length))
	for t in _tracks:
		if t.passenger_track != null and t.passenger_track.curve == c:
			anchors.append(fposmod(t.gate_prog, length))
			anchors.append(fposmod(t.merge_prog, length))
	anchors.sort()
	var unique: Array[float] = []
	for a in anchors:
		if unique.is_empty() or a - unique.back() > 0.001:
			unique.append(a)
	if unique.back() < length:
		unique.append(length)
	var lane_sp: float = current_track_shape_def.lane_spacing if current_track_shape_def != null else LANE_SPACING
	var pitch := length / float(maxi(1, slots))
	var best: Dictionary = {}
	var best_score := _rea_loop_clearance_score(c, best, length, pitch, lane_sp)
	# Only adopt a mapping if the sampled worst-case clearance improves.
	for strength in [0.5, 1.0, 1.5]:
		var logical := PackedFloat32Array([0.0])
		var physical := PackedFloat32Array([0.0])
		for seg in range(unique.size() - 1):
			var start: float = unique[seg]
			var end: float = unique[seg + 1]
			var segment_len := end - start
			if segment_len <= 0.00001:
				continue
			var count := maxi(1, ceili(segment_len))
			var accum := PackedFloat32Array([0.0])
			_sample_curve_lut_fast(c, start, true)
			var prev_pos := _tmp_lut_pos
			var prev_normal := _tmp_lut_norm
			var metric := 0.0
			for j in range(1, count + 1):
				var ds := segment_len / float(count)
				var s := start + float(j) * ds
				_sample_curve_lut_fast(c, s, true)
				var minimum := INF
				for lane in NUM_LANES:
					var d := (float(lane) - float(NUM_LANES - 1) * 0.5) * lane_sp
					minimum = minf(minimum, (_tmp_lut_pos + _tmp_lut_norm * d).distance_to(prev_pos + prev_normal * d))
				var ratio := clampf(minimum / maxf(0.00001, ds), 0.35, 1.0)
				metric += ds * pow(ratio, float(strength))
				accum.append(metric)
				prev_pos = _tmp_lut_pos
				prev_normal = _tmp_lut_norm
			for j in range(1, count + 1):
				logical.append(end if j == count else start + segment_len * accum[j] / maxf(0.00001, metric))
				physical.append(end if j == count else start + segment_len * float(j) / float(count))
		var candidate := {"logical": logical, "physical": physical}
		var score := _rea_loop_clearance_score(c, candidate, length, pitch, lane_sp)
		if score > best_score + 0.05:
			best = candidate
			best_score = score
	return best

func _rea_loop_sample_offset(c: Curve2D, offset: float, lane: int = -1) -> float:
	if not rea_loop_clearance_enabled or c == null:
		return offset
	var lut := _ensure_curve_lut(c, true)
	var length: float = lut["len"]
	if length <= 0.001:
		return offset
	if not lut.has("rea_loop_map"):
		var slots := total_loop_slots
		for t in _tracks:
			if t.passenger_track != null and t.passenger_track.curve == c:
				slots = t.total_loop_slots
				break
		lut["rea_loop_map"] = _rea_build_loop_map(c, length, slots)
	if lane >= 0 and _rea_ground_spacing_ready:
		if not lut.has("rea_lane_maps"):
			lut["rea_lane_maps"] = _rea_build_lane_maps(c,length,total_loop_slots,lut["rea_loop_map"])
		var maps: Array = lut["rea_lane_maps"]
		if lane < maps.size():
			return _rea_map_loop_offset(maps[lane],offset,length)
	return _rea_map_loop_offset(lut["rea_loop_map"], offset, length)

func _place_row_from_curve_lut(c: Curve2D, offset: float, is_loop: bool, row: PassengerRow, waiting: bool, state_filter: String) -> void:
	var sp: float = current_track_shape_def.lane_spacing if current_track_shape_def != null else LANE_SPACING
	var sample_offset := _rea_loop_sample_offset(c, offset) if is_loop else offset
	_sample_curve_lut_fast(c, sample_offset, is_loop)
	var center_pos := _tmp_lut_pos
	if not is_loop and offset < 0.0:
		center_pos += _tmp_lut_tan * offset
	var norm := _tmp_lut_norm
	var tan := _tmp_lut_tan
	var in_queue_zone: bool = (not is_loop) and (state_filter == "FEEDER") and (offset <= maxf(0.0, _get_curve_len_cached(c, false) - 18.0))
	for p in row.passengers:
		if not state_filter.is_empty() and p["state"] != state_filter:
			continue
		var pv = p.get("view")
		if pv != null and is_instance_valid(pv):
			if is_loop and _rea_ground_spacing_ready:
				_sample_curve_lut_fast(c,_rea_loop_sample_offset(c,offset,int(p["lane"])),true)
				center_pos=_tmp_lut_pos
				norm=_tmp_lut_norm
				tan=_tmp_lut_tan
			var lane_offset: float = (float(p["lane"]) - float(NUM_LANES - 1) * 0.5) * sp
			# Keep the logical row aligned; ID-based jitter consumes clearance on corners.
			var run_stagger: float = 0.0
			pv.position = center_pos + norm * lane_offset + tan * run_stagger
			pv.set_track_center(center_pos)
			pv.set_movement_direction(tan)
			pv.set_in_feeder_queue(in_queue_zone)
			pv.set_waiting(waiting and in_queue_zone)

func _get_curve_point_and_normal(c: Curve2D, offset: float, is_loop: bool = false, lane: int = -1) -> Dictionary:
	var sample_offset := _rea_loop_sample_offset(c, offset, lane) if is_loop else offset
	_sample_curve_lut_fast(c, sample_offset, is_loop)
	return {"pos": _tmp_lut_pos, "tangent": _tmp_lut_tan, "normal": _tmp_lut_norm}

func _calc_lane_pos(center_pos: Vector2, normal: Vector2, lane: int) -> Vector2:
	var sp: float = current_track_shape_def.lane_spacing if current_track_shape_def != null else LANE_SPACING
	var lane_offset: float = (float(lane) - float(NUM_LANES - 1) * 0.5) * sp
	return center_pos + normal * lane_offset

func _place_passenger_on_track(pv: PassengerView, pt_info: Dictionary, lane: int, waiting: bool) -> void:
	if pv == null or not is_instance_valid(pv):
		return
	pv.position = _calc_lane_pos(pt_info["pos"], pt_info["normal"], lane)
	pv.set_track_center(pt_info["pos"])
	pv.set_movement_direction(pt_info["tangent"])
	pv.set_waiting(waiting)

func _find_leftmost_matching_slot(color_id: String) -> int:
	if controller == null or controller.parking == null:
		return -1
	for slot_idx in range(slot_views.size()):
		var slot = controller.parking.get_slot(slot_idx)
		if slot == null or slot.state != CarJamParkingManager.SlotState.OCCUPIED or slot.vehicle_id == -1:
			continue
		var v = controller.vehicles.get(slot.vehicle_id, null)
		if v == null or v.state != VehicleModel.VehicleState.PARKED:
			continue
		if v.color_id != color_id:
			continue
		var incoming: int = _vehicle_incoming_runners.get(v.id, 0)
		var remaining_seats: int = v.capacity - v.passenger_occupancy
		if (remaining_seats - incoming) > 0:
			return slot_idx
	return -1

func _clean_stale_reservations() -> void:
	var active_feeder_rows: Array[PassengerRow] = []
	if is_l2_dual_feeder_mode:
		active_feeder_rows = _feeder_rows_left + _feeder_rows_right + _pending_feeder_rows_left + _pending_feeder_rows_right
	else:
		active_feeder_rows = _feeder_rows + _pending_feeder_rows

	for s in _circulating_slots:
		if s["row"] != null:
			s["reserved_row"] = null
		elif s.get("reserved_row", null) != null:
			var r = s["reserved_row"]
			if not (r is PassengerRow) or not active_feeder_rows.has(r) or r.reserved_slot != s:
				s["reserved_row"] = null

func _get_first_unreserved_row(f_rows: Array[PassengerRow], p_rows: Array[PassengerRow]) -> PassengerRow:
	for r in f_rows:
		if r.reserved_slot == null:
			return r
	for r in p_rows:
		if r.reserved_slot == null:
			return r
	return null

func _schedule_feeder_batch(
	feeder_rows: Array[PassengerRow],
	pending_rows: Array[PassengerRow],
	merge_prog: float,
	track_len: float,
	loop_sp: float,
	max_quota: int = -1,
	require_vacancy_at_junction: bool = false,
	feeder_stop_pos: float = 0.0,
	f_len: float = 0.0
) -> int:
	# 1. Clear stale reservations on occupied slots, and keep sticky locks ONLY on rows already past feeder_stop_pos
	var valid_rows: Dictionary = {}
	for r in feeder_rows:
		valid_rows[r] = true
	var feeder_run_w: float = maxf(24.0, f_len - feeder_stop_pos) if f_len > 0.0 else 44.0
	var entry_window: float = maxf(68.0, feeder_run_w + 44.0) if require_vacancy_at_junction else maxf(108.0, feeder_run_w + 64.0)
	var min_runway: float = 0.0

	var locked_count: int = 0
	for s in _circulating_slots:
		var res_r = s.get("reserved_row", null)
		if s["row"] != null:
			if res_r is PassengerRow and res_r.reserved_slot == s:
				res_r.reserved_slot = null
			s["reserved_row"] = null
			continue
		if res_r is PassengerRow and valid_rows.has(res_r) and res_r.reserved_slot == s and res_r.progress > feeder_stop_pos + 0.5:
			var s_b: float = _loop_distance_unwrapped + float(s["index"]) * loop_sp
			var d_m: float = fposmod(merge_prog - s_b, track_len)
			if not require_vacancy_at_junction or d_m <= entry_window + 24.0 or (track_len - d_m) <= 18.0:
				locked_count += 1
				continue
		if res_r is PassengerRow and res_r.reserved_slot == s:
			res_r.reserved_slot = null
		s["reserved_row"] = null

	var all_waiting: Array[PassengerRow] = []
	for r in feeder_rows:
		if r.reserved_slot != null:
			var rs = r.reserved_slot
			if not (rs is Dictionary) or rs.get("reserved_row", null) != r:
				r.reserved_slot = null
		if r.reserved_slot == null:
			all_waiting.append(r)
	for r in pending_rows:
		r.reserved_slot = null
		all_waiting.append(r)

	if all_waiting.is_empty():
		return locked_count

	var empty_slots: Array[Dictionary] = []
	for s in _circulating_slots:
		if not _rea_slot_available(s) or s.get("reserved_row", null) != null:
			continue
		var slot_prog_s: float = fposmod(_loop_distance_unwrapped + float(s["index"]) * loop_sp, track_len)
		var dist_s: float = fposmod(merge_prog - slot_prog_s, track_len)
		if dist_s > entry_window or dist_s < min_runway:
			continue
		empty_slots.append(s)

	if empty_slots.is_empty():
		return locked_count

	if empty_slots.size() > 1:
		var slot_dists: Array[float] = []
		slot_dists.resize(empty_slots.size())
		for si in range(empty_slots.size()):
			var sp_s: float = fposmod(_loop_distance_unwrapped + float(empty_slots[si]["index"]) * loop_sp, track_len)
			slot_dists[si] = fposmod(merge_prog - sp_s, track_len)
		for a_i in range(1, empty_slots.size()):
			var key_slot: Dictionary = empty_slots[a_i]
			var key_d: float = slot_dists[a_i]
			var b_i: int = a_i - 1
			while b_i >= 0 and slot_dists[b_i] > key_d:
				empty_slots[b_i + 1] = empty_slots[b_i]
				slot_dists[b_i + 1] = slot_dists[b_i]
				b_i -= 1
			empty_slots[b_i + 1] = key_slot
			slot_dists[b_i + 1] = key_d

	var batch_size: int = mini(empty_slots.size(), all_waiting.size())
	if max_quota >= 0:
		batch_size = mini(batch_size, maxi(0, max_quota - locked_count))

	for k in range(batch_size):
		var target_slot: Dictionary = empty_slots[k]
		var row: PassengerRow = all_waiting[k]
		target_slot["reserved_row"] = row
		row.reserved_slot = target_slot

	return locked_count + batch_size

# Logical paths retain their complete authored geometry and merge offsets.
# Only the visible spawn threshold is calibrated to the active viewport.
var _visible_feeder_entries: Dictionary = {}
var _visible_feeder_stops: Dictionary = {}
var _feeder_spawn_points: Dictionary = {}


func _feeder_entry(curve: Curve2D) -> float:
	if curve == null:
		return 0.0
	return float(_visible_feeder_entries.get(curve.get_instance_id(), 0.0))


func _visible_feeder_entry(curve: Curve2D, stop: float) -> float:
	if not is_instance_valid(stage_3d) or not is_instance_valid(safe_area_root):
		return 0.0
	# Stage a real row before even its silhouette can enter the frame.
	# The visible tail moves continuously; no fake copies or scale fades.
	var frame := safe_area_root.get_global_rect()
	var px_per_unit := frame.size.y/maxf(0.1,stage_3d.camera_3d.size)
	var guard_rect := frame.grow(px_per_unit*0.85)
	var xf := passenger_track_root.get_global_transform_with_canvas()
	var first_visible := stop
	for i in range(maxi(1,ceili(curve.get_baked_length()))):
		var offset := float(i)
		var info := _get_curve_point_and_normal(curve,offset,false)
		var found := false
		for lane in [0,NUM_LANES-1]:
			var pos := stage_3d.get_passenger_lane_canvas(xf*Vector2(info["pos"]),xf.basis_xform(info["tangent"]),lane)
			if guard_rect.has_point(pos):
				found=true
				break
		if found:
			first_visible=offset
			break
	var spawn := clampf(first_visible-ROW_SPACING,0.0,stop)
	_feeder_spawn_points[curve.get_instance_id()]=spawn
	# A committed head may advance to the junction and then have to
	# wait again. Reserve a few hidden row pitches for that retreat.
	# This also prevents a fixed row-count cap from exposing a gap at
	# the screen edge while the leading row is approaching the merge.
	return maxf(0.0,spawn-(curve.get_baked_length()-stop)-ROW_SPACING)


func _feeder_spawn_point(curve: Curve2D) -> float:
	if curve==null:return 0.0
	return float(_feeder_spawn_points.get(curve.get_instance_id(),_feeder_entry(curve)))


# REA-inspired physical queue spacing: cache a conservative pitch at each
# feeder sample. The inner lane must not compress simply because the
# centreline has the same arc length. Keep the authored curve and lane width.
func _rea_feeder_pitch(curve: Curve2D, leader_progress: float) -> float:
	if curve == null or leader_progress <= 0.0:
		return ROW_SPACING
	var lut := _ensure_curve_lut(curve, false)
	if _rea_ground_spacing_ready:
		var lanes := _rea_ground_lanes(curve,false)
		if not lanes.is_empty():
			return _rea_physical_feeder_pitch(lut,lanes,leader_progress)
	var lane_sp: float = current_track_shape_def.lane_spacing if current_track_shape_def != null else LANE_SPACING
	if not lut.has("rea_pitch") or not is_equal_approx(float(lut.get("rea_lane_sp", -1.0)), lane_sp):
		var points: PackedVector2Array = lut["pts"]
		var normals: PackedVector2Array = lut["norms"]
		var step: float = lut["step"]
		var pitch := PackedFloat32Array()
		pitch.resize(points.size())
		var min_clearance := ROW_SPACING * 0.85
		var first_steps := maxi(1, ceili(ROW_SPACING / step))
		var max_steps := maxi(first_steps, ceili(ROW_SPACING * 2.5 / step))
		for i in points.size():
			pitch[i] = ROW_SPACING
			if i < first_steps:
				continue
			for back in range(first_steps, mini(i, max_steps) + 1):
				var clearance := INF
				for lane in NUM_LANES:
					var lateral := (float(lane) - float(NUM_LANES - 1) * 0.5) * lane_sp
					var a := points[i] + normals[i] * lateral
					var b := points[i - back] + normals[i - back] * lateral
					clearance = minf(clearance, a.distance_to(b))
				pitch[i] = maxf(ROW_SPACING, float(back) * step)
				if clearance >= min_clearance:
					break
		lut["rea_pitch"] = pitch
		lut["rea_lane_sp"] = lane_sp
	var values: PackedFloat32Array = lut["rea_pitch"]
	var index := clampi(floori(leader_progress / float(lut["step"])), 0, values.size() - 1)
	return maxf(values[index], values[mini(index + 1, values.size() - 1)])

func _rea_feeder_clearance(lanes: Array, a: float, b: float, step: float, length: float) -> float:
	var clearance := INF
	for lane in NUM_LANES:
		var p := _rea_ground_at(lanes[lane],a,step,length,false)
		var q := _rea_ground_at(lanes[lane],b,step,length,false)
		clearance=minf(clearance,p.distance_to(q))
		if lane<NUM_LANES-1:
			clearance=minf(clearance,p.distance_to(_rea_ground_at(lanes[lane+1],b,step,length,false)))
			clearance=minf(clearance,q.distance_to(_rea_ground_at(lanes[lane+1],a,step,length,false)))
	return clearance

func _rea_physical_feeder_pitch(lut: Dictionary, lanes: Array, progress: float) -> float:
	var step: float = lut.step
	var length: float = lut.len
	var ds := step*0.5
	if not lut.has("rea_physical_pitch"):
		var values := PackedFloat32Array()
		var n := ceili(length/ds)+1
		values.resize(n)
		var straight_unit: float = lanes[0][0].distance_to(lanes[0][mini(4,lanes[0].size()-1)])/maxf(step*mini(4,lanes[0].size()-1),0.001)
		var nominal := clampf(CarJamStage3D.REFERENCE_QUEUE_PITCH/maxf(straight_unit,0.001),3.0,ROW_SPACING*2.5)
		var lower := maxf(ds,nominal*0.75)
		var target := REA_ROW_HEAD_CLEARANCE+0.008
		for i in n:
			var a := minf(float(i)*ds,length)
			values[i]=nominal
			if a<lower:
				continue
			var back := lower
			var limit := minf(a,maxf(nominal*4.0,ROW_SPACING*3.0))
			while back<limit and _rea_feeder_clearance(lanes,a,a-back,step,length)<target:
				back=minf(back+ds,limit)
			if _rea_feeder_clearance(lanes,a,a-back,step,length)>=target:
				var lo:=maxf(lower,back-ds)
				var hi:=back
				for j in 4:
					var mid:float=(lo+hi)*0.5
					if _rea_feeder_clearance(lanes,a,a-mid,step,length)>=target:
						hi=mid
					else:
						lo=mid
				back=hi
			values[i]=back
		# A follower's permissible progress must not retreat when its
		# leader advances. Propagate the future clearance requirement
		# backwards, avoiding abrupt gaps and backward steps at bends.
		for i in range(n-2,-1,-1):
			values[i]=maxf(values[i],values[i+1]-ds)
		lut["rea_physical_pitch"]=values
		lut["rea_min_pitch"]=lower
	var pitches: PackedFloat32Array=lut["rea_physical_pitch"]
	var f := clampf(progress/ds,0.0,float(pitches.size()-1))
	var i:=mini(floori(f),pitches.size()-2)
	return lerpf(pitches[i],pitches[i+1],f-float(i))

func _rea_follow_progress(curve: Curve2D, leader_progress: float) -> float:
	return leader_progress - _rea_feeder_pitch(curve, leader_progress)

func _next_feeder_spawn_progress(rows: Array[PassengerRow], curve: Curve2D) -> float:
	var entry := _feeder_spawn_point(curve)
	if rows.is_empty():
		return entry
	# The preceding row may have crossed the spawn threshold during a
	# fast frame. Consume that residual distance when admitting the next
	# row instead of visibly opening a gap at a color boundary.
	return maxf(entry, _rea_follow_progress(curve, rows.back().progress))


func _feeder_can_spawn(rows: Array[PassengerRow], curve: Curve2D) -> bool:
	var entry := _feeder_entry(curve)
	var stop := float(_visible_feeder_stops.get(curve.get_instance_id(),curve.get_baked_length()))
	# The entrance clearance, not a fixed row-count estimate, limits
	# admission once the real road has been aligned.
	var room := rows.is_empty() or _rea_follow_progress(curve, rows.back().progress) >= _feeder_spawn_point(curve)
	if not _rea_ground_spacing_ready:
		var capacity := maxi(1,floori(maxf(0.0,stop-entry)/ROW_SPACING)+1)
		return rows.size()<capacity and room
	return room


## Requeue only the tail, in original FIFO order. Never clamp many rows
## to one identical start position. No passenger IDs or colors are recreated.
func _fit_feeder_to_visible_entry(rows: Array[PassengerRow], pending: Array[PassengerRow], curve: Curve2D, stop: float) -> void:
	var entry := _visible_feeder_entry(curve, stop)
	_visible_feeder_entries[curve.get_instance_id()] = entry
	_visible_feeder_stops[curve.get_instance_id()] = stop
	while not rows.is_empty() and rows.back().progress < entry:
		var row: PassengerRow = rows.pop_back()
		if row.reserved_slot is Dictionary and row.reserved_slot.get("reserved_row") == row:
			row.reserved_slot["reserved_row"] = null
			row.reserved_slot["reserved_feeder"] = ""
		row.reserved_slot = null
		row.progress = entry
		row.is_waiting = true
		pending.push_front(row)
		for person in row.passengers:
			if person["state"] != "FEEDER":
				continue
			var requeued := controller.requeue_unboarded_feeder_passenger(person["id"])
			assert(requeued, "Only unboarded feeder passengers may be requeued")
			var pv = person.get("view")
			if is_instance_valid(pv):
				pv.visible = false
				pv.queue_free()
			person["view"] = null
			person["state"] = "PENDING"
			_feeder_passengers.erase(person)
			if not _pending_feeder_passengers.has(person):
				_pending_feeder_passengers.append(person)
	# Before exposing the stage, fill any missing tail positions from
	# the real pending rows in FIFO order. A layout refresh never
	# replaces existing passenger IDs or moves existing heads forward.
	while not pending.is_empty() and _feeder_can_spawn(rows,curve):
		var row:PassengerRow=pending.pop_front()
		row.progress=stop if rows.is_empty() else _next_feeder_spawn_progress(rows,curve)
		row.is_feeder=true
		row.is_waiting=true
		for person in row.passengers:
			var pv:=PassengerView.new()
			pv.setup(person["color_id"],person["id"],person["lane"])
			passenger_visuals.add_child(pv)
			person["view"]=pv
			person["state"]="FEEDER"
			controller.set_passenger_state(person["id"],"FEEDER")
			all_passengers[person["id"]]=person
			_feeder_passengers.append(person)
			_pending_feeder_passengers.erase(person)
		rows.append(row)
	# Keep all retained views anchored to the remapped path even while the
	# transition overlay holds the first gameplay frame.
	for row in rows:
		_place_row_from_curve_lut(curve,row.progress,false,row,row.is_waiting,"FEEDER")


func _advance_feeder_queue_batch(
	feeder_rows: Array[PassengerRow],
	curve: Curve2D,
	f_len: float,
	feeder_stop_pos: float,
	merge_prog: float,
	track_len: float,
	loop_sp: float,
	speed: float,
	step_dt: float,
	is_initial_fill: bool = false,
	hold_first_fill: bool = false,
	predict_slot_step: bool = false
) -> void:
	if feeder_rows.is_empty() or curve == null:
		return

	var entry_window: float = maxf(68.0, (f_len - feeder_stop_pos) + 46.0)
	var past_merge_window: float = 24.0
	var previous_move: float = 0.0
	# Same gentle queue response across every track and feeder mode.
	var catchup_cap := 1.8
	var initial_cap := 1.6
	var retreat_cap := 1.5
	for j in range(feeder_rows.size()):
		var f_row: PassengerRow = feeder_rows[j]
		var target_prog: float = feeder_stop_pos

		if f_row.reserved_slot != null:
			var s: Dictionary = f_row.reserved_slot
			var slot_b: float = _loop_distance_unwrapped + float(s["index"]) * loop_sp
			# Triple-feeder transfers are evaluated at the end of this step.
			# Match the same time horizon instead of chasing yesterday's vacancy.
			if predict_slot_step:
				var before_dist := fposmod(merge_prog - slot_b, track_len)
				slot_b += minf(speed * step_dt, before_dist)
			var dist_slot_to_merge: float = fposmod(merge_prog - slot_b, track_len)
			var just_passed_merge: bool = (f_row.progress > feeder_stop_pos + 0.5 and (track_len - dist_slot_to_merge) <= past_merge_window)
			if is_initial_fill and hold_first_fill and j == 0:
				target_prog = f_len
			elif just_passed_merge:
				target_prog = f_len
			elif dist_slot_to_merge <= entry_window:
				# Track the incoming vacancy seamlessly from feeder_stop_pos to f_len
				var approach_progress: float = f_len - maxf(0.0, dist_slot_to_merge)
				target_prog = clampf(approach_progress, feeder_stop_pos, f_len)
			else:
				# Wait cleanly outside the junction curb until reserved vacancy reaches entry_window
				target_prog = feeder_stop_pos
		else:
			if is_initial_fill and hold_first_fill and j == 0:
				target_prog = f_len
			else:
				target_prog = feeder_stop_pos

		# A partial lane reservation approaches the same physical merge.
		if j == 0 and f_row.reserved_slot == null and not _rea_partial.is_empty() and _rea_partial.head == f_row:
			var remaining := maxf(0.0, float(_rea_partial.distance) - speed * step_dt)
			target_prog = clampf(f_len - remaining, feeder_stop_pos, f_len)

		if j > 0:
			# A reservation controls entry into the junction, not spacing
			# in the waiting queue. Follow the preceding row at one pitch,
			# even if this row's reserved vacancy has not arrived yet.
			var follow := _rea_follow_progress(curve, feeder_rows[j - 1].progress)
			target_prog = minf(maxf(target_prog, minf(feeder_stop_pos, follow)), follow)

		# The queue cannot retreat beyond its physical entrance. Admission
		# already ensures a full row pitch before another row is spawned.
		target_prog = maxf(_feeder_entry(curve), target_prog)
		# During a missed merge the head can retreat. The offscreen buffer
		# must not override the minimum pitch to its predecessor.
		if j > 0:
			target_prog = minf(target_prog, _rea_follow_progress(curve, feeder_rows[j - 1].progress))
		var prev_prog: float = f_row.progress
		if f_row.progress < target_prog:
			var gap: float = target_prog - f_row.progress
			var step_mult: float = 1.0
			if (f_row.reserved_slot != null or (not _rea_partial.is_empty() and _rea_partial.head == f_row)) and gap > 0.5:
				# Smoothly close phase lag for both initial stream & post-boarding refills so slots never pass empty
				step_mult = clampf(1.0 + gap * 0.16, 1.0, catchup_cap)
			elif is_initial_fill and gap > 0.5:
				step_mult = clampf(1.0 + gap * 0.12, 1.0, initial_cap)
			var move_dist: float = speed * step_mult * step_dt
			if j > 0:
				# Transfer the leader's actual displacement to its follower
				# and gently close any gap left by a departing or VIP row.
				# Never accelerate a row beyond its allowed merge target.
				var follow_speed := speed * clampf(1.0 + gap * 0.12, 1.0, catchup_cap)
				move_dist = maxf(move_dist, maxf(previous_move, follow_speed * step_dt))
			f_row.progress = minf(f_row.progress + move_dist, target_prog)
		elif f_row.progress > target_prog + 0.25:
			# Pull unlocked/re-held rows cleanly back behind the loop curb so no feeder row ever collides with loop traffic
			f_row.progress = maxf(f_row.progress - maxf(speed * retreat_cap * step_dt, -previous_move), target_prog)

		var moved_px: float = f_row.progress - prev_prog
		previous_move = moved_px
		var min_walk_px: float = maxf(0.02, speed * step_dt * 0.12)
		f_row.is_waiting = (moved_px < min_walk_px) and (f_row.progress < f_len - 10.0)

func _advance_feeder_queue(
	feeder_rows: Array[PassengerRow],
	curve: Curve2D,
	f_len: float,
	feeder_stop_pos: float,
	approaching_slot_dist: float,
	speed: float,
	step_dt: float
) -> void:
	if feeder_rows.is_empty() or curve == null:
		return
	var track_len: float = passenger_track.curve.get_baked_length() if (passenger_track and passenger_track.curve) else 700.0
	var loop_sp: float = track_len / float(total_loop_slots)
	_advance_feeder_queue_batch(feeder_rows, curve, f_len, feeder_stop_pos, _merge_prog_left, track_len, loop_sp, speed, step_dt)


static func _release_feeder_locks(rows_a: Array[PassengerRow], rows_b: Array[PassengerRow]) -> void:
	for r in rows_a:
		if r.reserved_slot != null:
			if r.reserved_slot is Dictionary and r.reserved_slot.get("reserved_row", null) == r:
				r.reserved_slot["reserved_row"] = null
				r.reserved_slot["reserved_feeder"] = ""
			r.reserved_slot = null
	for r in rows_b:
		r.reserved_slot = null


func _tick_level2_dual_feeder_simulation(step_dt: float) -> void:
	if passenger_track == null or passenger_track.curve == null or controller == null or controller.parking == null:
		return

	var track_len: float = _get_curve_len_cached(passenger_track.curve, true)
	var loop_sp: float = track_len / float(maxi(1, total_loop_slots))
	var shape_def_l2 = current_track_shape_def
	var gate_prog: float = shape_def_l2.gate_prog if shape_def_l2 != null else passenger_track.curve.get_closest_offset(Vector2(0, L2_R_CENTER))
	var f_len_l: float = _get_curve_len_cached(feeder_track_left.curve, false) if (feeder_track_left and feeder_track_left.curve) else 0.0
	var f_len_r: float = _get_curve_len_cached(feeder_track_right.curve, false) if (feeder_track_right and feeder_track_right.curve) else 0.0
	var feeder_stop_pos_l: float = shape_def_l2.feeder_stop_positions.get("left", f_len_l - 44.0) if shape_def_l2 != null else (f_len_l - 44.0)
	var feeder_stop_pos_r: float = shape_def_l2.feeder_stop_positions.get("right", f_len_r - 44.0) if shape_def_l2 != null else (f_len_r - 44.0)

	var entrance_spd_effective: float = get_effective_entrance_speed()

	var speed: float = entrance_spd_effective if l2_feeder_state == Level2FeederState.INITIAL_BOTH else passenger_normal_speed

	_clean_stale_reservations()

	# All modes share the same FIFO supply and identity registration.
	_rea_supply_feeder(_feeder_rows_left, _pending_feeder_rows_left, feeder_track_left.curve)
	_rea_supply_feeder(_feeder_rows_right, _pending_feeder_rows_right, feeder_track_right.curve)

	# 2. Strict Priority Feeder State Machine for Levels 2-6:
	#    INITIAL_BOTH -> LEFT_ONLY -> RIGHT_ONLY -> COMPLETE
	var cur_lvl_id: int = 2
	if controller != null and controller.level_data != null:
		cur_lvl_id = controller.level_data.level_id
	elif is_inside_tree() and get_tree() != null:
		var gc_st = get_tree().root.get_node_or_null("GameController")
		if gc_st != null and "current_level_number" in gc_st:
			cur_lvl_id = gc_st.current_level_number

	var total_left_rows: int = _feeder_rows_left.size() + _pending_feeder_rows_left.size()
	var total_right_rows: int = _feeder_rows_right.size() + _pending_feeder_rows_right.size()

	# Advance priority phase transitions strictly (never switch to RIGHT_ONLY while any Left passenger is queued or walking)
	if l2_feeder_state == Level2FeederState.LEFT_ONLY:
		if total_left_rows == 0:
			l2_feeder_state = Level2FeederState.RIGHT_ONLY if total_right_rows > 0 else Level2FeederState.COMPLETE
			if l2_feeder_state == Level2FeederState.RIGHT_ONLY:
				print("[L%d FEEDER] Left exhausted! Switching to RIGHT_ONLY (%d right rows remaining)" % [cur_lvl_id, total_right_rows])
	elif l2_feeder_state == Level2FeederState.RIGHT_ONLY:
		if total_right_rows == 0:
			l2_feeder_state = Level2FeederState.COMPLETE
	elif total_left_rows == 0 and total_right_rows == 0:
		l2_feeder_state = Level2FeederState.COMPLETE
	elif l2_feeder_state == Level2FeederState.INITIAL_BOTH and _l2_rows_entered_initial >= total_loop_slots:
		if total_left_rows > 0:
			l2_feeder_state = Level2FeederState.LEFT_ONLY
		elif total_right_rows > 0:
			l2_feeder_state = Level2FeederState.RIGHT_ONLY
		else:
			l2_feeder_state = Level2FeederState.COMPLETE

	# Clear locks on occupied slots cleanly
	for s in _circulating_slots:
		if s["row"] != null:
			var r_occ = s.get("reserved_row", null)
			if r_occ is PassengerRow and r_occ.reserved_slot == s:
				r_occ.reserved_slot = null
			s["reserved_row"] = null
			s["reserved_feeder"] = ""

	if l2_feeder_state == Level2FeederState.LEFT_ONLY:
		# Right feeder is strictly LOCKED during LEFT_ONLY — release any un-merged Right locks
		_release_feeder_locks(_feeder_rows_right, _pending_feeder_rows_right)
		_schedule_feeder_batch(_feeder_rows_left, _pending_feeder_rows_left, _merge_prog_left, track_len, loop_sp, -1, true, feeder_stop_pos_l, f_len_l)
		for s in _circulating_slots:
			if s["row"] == null and s.get("reserved_row", null) != null:
				s["reserved_feeder"] = "left"
			else:
				s["reserved_feeder"] = ""
	elif l2_feeder_state == Level2FeederState.RIGHT_ONLY:
		_release_feeder_locks(_feeder_rows_left, _pending_feeder_rows_left)
		_schedule_feeder_batch(_feeder_rows_right, _pending_feeder_rows_right, _merge_prog_right, track_len, loop_sp, -1, true, feeder_stop_pos_r, f_len_r)
		for s in _circulating_slots:
			if s["row"] == null and s.get("reserved_row", null) != null:
				s["reserved_feeder"] = "right"
			else:
				s["reserved_feeder"] = ""
	elif l2_feeder_state == Level2FeederState.COMPLETE:
		_release_feeder_locks(_feeder_rows_left, _pending_feeder_rows_left)
		_release_feeder_locks(_feeder_rows_right, _pending_feeder_rows_right)
		for s in _circulating_slots:
			s["reserved_feeder"] = ""
			s["reserved_row"] = null
	else: # Level2FeederState.INITIAL_BOTH
		# Preserve sticky locks on rows already advancing past feeder_stop_pos toward initial fill
		var locked_left_count: int = 0
		var locked_right_count: int = 0
		for r in _feeder_rows_left:
			var rs = r.reserved_slot
			if rs is Dictionary and rs.get("row", null) == null and rs.get("reserved_row", null) == r and r.progress > feeder_stop_pos_l + 0.5:
				locked_left_count += 1
				rs["reserved_feeder"] = "left"
			else:
				if rs is Dictionary and rs.get("reserved_row", null) == r:
					rs["reserved_row"] = null
					rs["reserved_feeder"] = ""
				r.reserved_slot = null
		for r in _feeder_rows_right:
			var rs = r.reserved_slot
			if rs is Dictionary and rs.get("row", null) == null and rs.get("reserved_row", null) == r and r.progress > feeder_stop_pos_r + 0.5:
				locked_right_count += 1
				rs["reserved_feeder"] = "right"
			else:
				if rs is Dictionary and rs.get("reserved_row", null) == r:
					rs["reserved_row"] = null
					rs["reserved_feeder"] = ""
				r.reserved_slot = null
		for r in _pending_feeder_rows_left:
			r.reserved_slot = null
		for r in _pending_feeder_rows_right:
			r.reserved_slot = null

		var empty_left_slots: Array[Dictionary] = []
		var empty_right_slots: Array[Dictionary] = []
		var untagged_empty_slots: Array[Dictionary] = []
		for s in _circulating_slots:
			if _rea_slot_available(s):
				var res_r = s.get("reserved_row", null)
				if res_r != null:
					if not (res_r is PassengerRow) or res_r.reserved_slot != s:
						s["reserved_row"] = null
						s["reserved_feeder"] = ""
						untagged_empty_slots.append(s)
				else:
					s["reserved_feeder"] = ""
					untagged_empty_slots.append(s)

		var unlocked_left: Array[PassengerRow] = []
		for r in _feeder_rows_left:
			if r.reserved_slot == null:
				unlocked_left.append(r)
		for r in _pending_feeder_rows_left:
			unlocked_left.append(r)

		var unlocked_right: Array[PassengerRow] = []
		for r in _feeder_rows_right:
			if r.reserved_slot == null:
				unlocked_right.append(r)
		for r in _pending_feeder_rows_right:
			unlocked_right.append(r)

		var remaining_init_quota: int = maxi(0, total_loop_slots - _l2_rows_entered_initial - locked_left_count - locked_right_count)
		if remaining_init_quota > 0 and not untagged_empty_slots.is_empty():
			untagged_empty_slots.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				var a_b: float = _loop_distance_unwrapped + float(a["index"]) * loop_sp
				var b_b: float = _loop_distance_unwrapped + float(b["index"]) * loop_sp
				var min_a: float = minf(fposmod(_merge_prog_left - a_b, track_len), fposmod(_merge_prog_right - a_b, track_len))
				var min_b: float = minf(fposmod(_merge_prog_left - b_b, track_len), fposmod(_merge_prog_right - b_b, track_len))
				return min_a < min_b
			)

			for s in untagged_empty_slots:
				if (empty_left_slots.size() + empty_right_slots.size()) >= remaining_init_quota:
					break
				var can_left: bool = empty_left_slots.size() < unlocked_left.size()
				var can_right: bool = empty_right_slots.size() < unlocked_right.size()
				if not can_left and not can_right:
					break
				var s_b: float = _loop_distance_unwrapped + float(s["index"]) * loop_sp
				var d_l: float = fposmod(_merge_prog_left - s_b, track_len)
				var d_r: float = fposmod(_merge_prog_right - s_b, track_len)
				var choose_left: bool
				if can_left and not can_right:
					choose_left = true
				elif can_right and not can_left:
					choose_left = false
				else:
					choose_left = (d_l <= d_r)
				if choose_left:
					empty_left_slots.append(s)
				else:
					empty_right_slots.append(s)

			empty_left_slots.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				var da: float = fposmod(_merge_prog_left - (_loop_distance_unwrapped + float(a["index"]) * loop_sp), track_len)
				var db: float = fposmod(_merge_prog_left - (_loop_distance_unwrapped + float(b["index"]) * loop_sp), track_len)
				return da < db
			)
			empty_right_slots.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				var da: float = fposmod(_merge_prog_right - (_loop_distance_unwrapped + float(a["index"]) * loop_sp), track_len)
				var db: float = fposmod(_merge_prog_right - (_loop_distance_unwrapped + float(b["index"]) * loop_sp), track_len)
				return da < db
			)

			for k in range(mini(empty_left_slots.size(), unlocked_left.size())):
				var ls: Dictionary = empty_left_slots[k]
				var lr: PassengerRow = unlocked_left[k]
				ls["reserved_feeder"] = "left"
				ls["reserved_row"] = lr
				lr.reserved_slot = ls
			for k in range(mini(empty_right_slots.size(), unlocked_right.size())):
				var rs: Dictionary = empty_right_slots[k]
				var rr: PassengerRow = unlocked_right[k]
				rs["reserved_feeder"] = "right"
				rs["reserved_row"] = rr
				rr.reserved_slot = rs

	# 3. Advance Feeder Queues Simultaneously (strict stop hold until vacancy arrives at junction post-fill)
	var is_init_fill_l2: bool = (l2_feeder_state == Level2FeederState.INITIAL_BOTH)
	var hold_first_l2: bool = is_init_fill_l2 and _l2_rows_entered_initial == 0 and _circulating_rows.is_empty()
	_advance_feeder_queue_batch(_feeder_rows_left, feeder_track_left.curve, f_len_l, feeder_stop_pos_l, _merge_prog_left, track_len, loop_sp, speed, step_dt, is_init_fill_l2, hold_first_l2)
	_advance_feeder_queue_batch(_feeder_rows_right, feeder_track_right.curve, f_len_r, feeder_stop_pos_r, _merge_prog_right, track_len, loop_sp, speed, step_dt, is_init_fill_l2, hold_first_l2)

	# 4. Main Oval Slot Circulation
	_prev_loop_distance_unwrapped = _loop_distance_unwrapped
	var hold_for_first_merge := false
	if l2_feeder_state == Level2FeederState.INITIAL_BOTH and _l2_rows_entered_initial == 0 and _circulating_rows.is_empty():
		var l_at_gate := (not _feeder_rows_left.is_empty() and _feeder_rows_left[0].progress >= f_len_l - 18.0)
		var r_at_gate := (not _feeder_rows_right.is_empty() and _feeder_rows_right[0].progress >= f_len_r - 18.0)
		if not l_at_gate and not r_at_gate:
			hold_for_first_merge = true
	if not hold_for_first_merge:
		_loop_distance_unwrapped += speed * step_dt

	for s in _circulating_slots:
		var a: float = _prev_loop_distance_unwrapped + float(s["index"]) * loop_sp
		var b: float = _loop_distance_unwrapped + float(s["index"]) * loop_sp
		var slot_prog: float = fposmod(b, track_len)

		# A. Left Merge Point Check
		var at_merge_l: bool = passed_marker(a, b, _merge_prog_left, track_len)
		var dist_past_l: float = fposmod(slot_prog - _merge_prog_left, track_len)
		var catchup_l: bool = (not at_merge_l and s["row"] == null and not _feeder_rows_left.is_empty() and s.get("reserved_row", null) == _feeder_rows_left.front() and dist_past_l <= 24.0 and _feeder_rows_left.front().progress >= f_len_l - 6.0)
		if at_merge_l or catchup_l:
			var merged_l := false
			var left_allowed: bool = (l2_feeder_state == Level2FeederState.INITIAL_BOTH or l2_feeder_state == Level2FeederState.LEFT_ONLY)
			if left_allowed and _rea_slot_available(s) and not _feeder_rows_left.is_empty():
				var lead_l: PassengerRow = _feeder_rows_left.front()
				var s_res = s.get("reserved_row", null)
				var is_target_slot: bool = (s_res == lead_l) or (s_res == null and (l2_feeder_state != Level2FeederState.INITIAL_BOTH or _l2_rows_entered_initial < total_loop_slots))
				if is_target_slot and lead_l.progress >= f_len_l - 6.0:
					_feeder_rows_left.pop_front()
					if lead_l.reserved_slot is Dictionary and lead_l.reserved_slot != s and lead_l.reserved_slot.get("reserved_row", null) == lead_l:
						lead_l.reserved_slot["reserved_row"] = null
						lead_l.reserved_slot["reserved_feeder"] = ""
					var overshoot: float = maxf(0.0, lead_l.progress - f_len_l)
					lead_l.progress = fposmod(slot_prog + overshoot, track_len)
					lead_l.is_feeder = false
					lead_l.is_waiting = false
					lead_l.reserved_slot = null
					s["reserved_row"] = null
					s["reserved_feeder"] = ""
					s["row"] = lead_l
					_circulating_rows.append(lead_l)
					for p in lead_l.passengers:
						_rea_transfer_feeder_passenger(p, 0.32)

					_on_dual_feeder_row_merged(lead_l, cur_lvl_id)
					merged_l = true
			if not merged_l and s.get("reserved_row", null) != null:
				var res_l = s["reserved_row"]
				if _feeder_rows_left.has(res_l):
					var keep_catchup_l: bool = (res_l is PassengerRow and res_l == _feeder_rows_left.front() and res_l.progress > feeder_stop_pos_l + 0.5 and dist_past_l <= 24.0)
					if not keep_catchup_l:
						if res_l is PassengerRow and res_l.reserved_slot == s:
							res_l.reserved_slot = null
						s["reserved_row"] = null
						s["reserved_feeder"] = ""

		# B. Right Merge Point Check
		var at_merge_r: bool = passed_marker(a, b, _merge_prog_right, track_len)
		var dist_past_r: float = fposmod(slot_prog - _merge_prog_right, track_len)
		var catchup_r: bool = (not at_merge_r and s["row"] == null and not _feeder_rows_right.is_empty() and s.get("reserved_row", null) == _feeder_rows_right.front() and dist_past_r <= 24.0 and _feeder_rows_right.front().progress >= f_len_r - 6.0)
		if at_merge_r or catchup_r:
			var merged_r := false
			var right_allowed: bool = (l2_feeder_state == Level2FeederState.INITIAL_BOTH or l2_feeder_state == Level2FeederState.RIGHT_ONLY)
			if right_allowed and _rea_slot_available(s) and not _feeder_rows_right.is_empty():
				var lead_r: PassengerRow = _feeder_rows_right.front()
				var s_res_r = s.get("reserved_row", null)
				var is_target_slot: bool = (s_res_r == lead_r) or (s_res_r == null and (l2_feeder_state != Level2FeederState.INITIAL_BOTH or _l2_rows_entered_initial < total_loop_slots))
				if is_target_slot and lead_r.progress >= f_len_r - 6.0:
					_feeder_rows_right.pop_front()
					if lead_r.reserved_slot is Dictionary and lead_r.reserved_slot != s and lead_r.reserved_slot.get("reserved_row", null) == lead_r:
						lead_r.reserved_slot["reserved_row"] = null
						lead_r.reserved_slot["reserved_feeder"] = ""
					var overshoot: float = maxf(0.0, lead_r.progress - f_len_r)
					lead_r.progress = fposmod(slot_prog + overshoot, track_len)
					lead_r.is_feeder = false
					lead_r.is_waiting = false
					lead_r.reserved_slot = null
					s["reserved_row"] = null
					s["reserved_feeder"] = ""
					s["row"] = lead_r
					_circulating_rows.append(lead_r)
					for p in lead_r.passengers:
						_rea_transfer_feeder_passenger(p, 0.32)

					_on_dual_feeder_row_merged(lead_r, cur_lvl_id)
					merged_r = true
			if not merged_r and s.get("reserved_row", null) != null:
				var res_r = s["reserved_row"]
				if _feeder_rows_right.has(res_r):
					var keep_catchup_r: bool = (res_r is PassengerRow and res_r == _feeder_rows_right.front() and res_r.progress > feeder_stop_pos_r + 0.5 and dist_past_r <= 24.0)
					if not keep_catchup_r:
						if res_r is PassengerRow and res_r.reserved_slot == s:
							res_r.reserved_slot = null
						s["reserved_row"] = null
						s["reserved_feeder"] = ""

		if _feeder_rows_left.is_empty() and _pending_feeder_rows_left.is_empty() and _feeder_rows_right.is_empty() and _pending_feeder_rows_right.is_empty():
			l2_feeder_state = Level2FeederState.COMPLETE
			_entrance_active = false

		# C. Occupied Slot Progress & Boarding Gate
		if s["row"] != null:
			var row: PassengerRow = s["row"]
			row.progress = slot_prog

			var at_gate: bool = passed_marker(a, b, gate_prog, track_len)
			if at_gate:
				_process_boarding_gate_two_rows(s, _circulating_slots, _circulating_rows, gate_prog)

	# Keep compatibility lists synced (visual curve evaluation runs once per frame in _process)
	_feeder_rows = _feeder_rows_left + _feeder_rows_right
	_pending_feeder_rows = _pending_feeder_rows_left + _pending_feeder_rows_right
	if not _tracks.is_empty():
		var t0 = _tracks[0]
		t0.circulating_rows = _circulating_rows
		t0.circulating_slots = _circulating_slots
		t0.feeder_rows = _feeder_rows
		t0.pending_feeder_rows = _pending_feeder_rows
		t0.loop_distance_unwrapped = _loop_distance_unwrapped
		t0.prev_loop_distance_unwrapped = _prev_loop_distance_unwrapped

func _on_dual_feeder_row_merged(row: PassengerRow, cur_lvl_id: int) -> void:
	if _l2_rows_entered_initial < total_loop_slots:
		_l2_rows_entered_initial += 1
		if _l2_rows_entered_initial >= total_loop_slots:
			_entrance_active = false
			var occupied_pass := 0
			for cr in _circulating_rows:
				occupied_pass += cr.passengers.size()
			_oval_freed_capacity = maxi(0, total_loop_slots * NUM_LANES - occupied_pass)
			if not _feeder_rows_left.is_empty() or not _pending_feeder_rows_left.is_empty():
				l2_feeder_state = Level2FeederState.LEFT_ONLY
			elif not _feeder_rows_right.is_empty() or not _pending_feeder_rows_right.is_empty():
				l2_feeder_state = Level2FeederState.RIGHT_ONLY
			else:
				l2_feeder_state = Level2FeederState.COMPLETE
			print("[L%d FEEDER] Initial Fill Complete (%d rows)! Entering %s" % [cur_lvl_id, total_loop_slots, Level2FeederState.keys()[l2_feeder_state]])
	else:
		_oval_freed_capacity = maxi(0, _oval_freed_capacity - row.passengers.size())
		if controller != null:
			controller.check_terminal_states()


func _setup_triple_feeder_queues(shape_def: RefCounted) -> void:
	_triple_feeders.clear()
	for key in ["left","right","center"]:
		var path := feeder_track if key=="left" else Path2D.new()
		if key!="left":
			path.name=key.capitalize()+"FeederTrack"
			path.curve=shape_def.feeder_curves[key]
			passenger_track_root.add_child(path)
		var rows: Array[PassengerRow]=[]
		var pending: Array[PassengerRow]=[]
		_triple_feeders.append({"key":key,"path":path,"rows":rows,"pending":pending,"merge":float(shape_def.merge_progs[key]),"stop":float(shape_def.feeder_stop_positions[key])})
	feeder_track_right=_triple_feeders[1].path
	var queue: Array[PassengerRow]=_feeder_rows+_pending_feeder_rows
	for i in queue.size():
		var row:=queue[i]
		var branch:Dictionary=_triple_feeders[i%3]
		row.feeder_branch=i%3
		if row.passengers.is_empty():
			continue
		if row.passengers[0]["state"]=="PENDING":
			branch.pending.append(row)
		else:
			row.progress=float(branch.stop)-float(branch.rows.size())*ROW_SPACING
			branch.rows.append(row)
			_place_row_from_curve_lut(branch.path.curve,row.progress,false,row,true,"FEEDER")
	var renderer := passenger_track_bg.get_node_or_null("TrackRenderer") as CarJamTrackRenderer
	if renderer!=null:
		renderer.track_feeder_mode="TRIPLE"
		renderer.feeder_curve_left=_triple_feeders[0].path.curve
		renderer.feeder_curve=_triple_feeders[1].path.curve
		renderer.feeder_curve_center=_triple_feeders[2].path.curve
	_sync_triple_feeders()


func _sync_triple_feeders() -> void:
	_feeder_rows=[]
	_pending_feeder_rows=[]
	for branch in _triple_feeders:
		_feeder_rows.append_array(branch.rows)
		_pending_feeder_rows.append_array(branch.pending)
	_feeder_rows.sort_custom(func(a,b):return a.row_id<b.row_id)
	_pending_feeder_rows.sort_custom(func(a,b):return a.row_id<b.row_id)
	if not _tracks.is_empty():
		_tracks[0].feeder_rows=_feeder_rows
		_tracks[0].pending_feeder_rows=_pending_feeder_rows
		_tracks[0].loop_distance_unwrapped=_loop_distance_unwrapped
		_tracks[0].prev_loop_distance_unwrapped=_prev_loop_distance_unwrapped


# One state-transition path for whole rows and individual lane refills.
# Branch-specific junction priority is intentionally owned by the schedulers.
func _rea_transfer_feeder_passenger(person: Dictionary, blend_duration: float = 0.32) -> bool:
	var pid: int = person["id"]
	if person.get("state") != "FEEDER" or not controller.set_passenger_state(pid, "CIRCULATING"):
		push_error("REA feeder transfer rejected for passenger %d" % pid)
		return false
	person["state"] = "CIRCULATING"
	if not circulating_ids.has(pid):
		circulating_ids.append(pid)
	_feeder_passengers.erase(person)
	var pv = person.get("view")
	if is_instance_valid(pv):
		pv.set_in_feeder_queue(false)
		pv.set_waiting(false)
		pv.trigger_merge_blend(blend_duration)
	return true

func _rea_supply_feeder(rows: Array[PassengerRow], pending: Array[PassengerRow], curve: Curve2D, limit: int = -1) -> int:
	if curve == null:
		return 0
	var supplied := 0
	while not pending.is_empty() and (limit < 0 or supplied < limit) and _feeder_can_spawn(rows, curve):
		var row: PassengerRow = pending.front()
		# Validate the whole row before changing authoritative or visual state.
		var valid := true
		for person in row.passengers:
			var record: Dictionary = controller.authoritative_passengers.get(person["id"], {})
			if record.get("state") != "PENDING":
				valid = false
				break
		if not valid:
			push_error("REA feeder supply rejected an inconsistent pending row")
			break
		pending.pop_front()
		row.progress = _next_feeder_spawn_progress(rows, curve)
		row.is_feeder = true
		var info := _get_curve_point_and_normal(curve, row.progress, false)
		for person in row.passengers:
			controller.set_passenger_state(person["id"], "FEEDER")
			var pv := PassengerView.new()
			pv.setup(person["color_id"], person["id"], person["lane"])
			passenger_visuals.add_child(pv)
			person["view"] = pv
			person["state"] = "FEEDER"
			_place_passenger_on_track(pv, info, int(person["lane"]), false)
			pv.set_in_feeder_queue(true)
			all_passengers[person["id"]] = person
			_feeder_passengers.append(person)
			_pending_feeder_passengers.erase(person)
		rows.append(row)
		supplied += 1
	return supplied

func _spawn_triple_feeder_row(branch: Dictionary) -> void:
	_rea_supply_feeder(branch.rows, branch.pending, branch.path.curve, 1)


## Reserve a chronological prefix of the global FIFO across three branches.
## Independent junctions can approach concurrently; transfers remain FIFO.
## Existing slot circulation and boarding gate remain authoritative.
func _rea_reserve_triple_prefix(track_len: float, pitch: float, speed: float, dt: float) -> void:
	var last_distance := -1.0
	var planned := 0
	# The crescent's entrance phases performed better with a single reservation
	# in measured initial-fill QA. Normal circulation still uses the pipeline.
	var conservative_entry: bool = _entrance_active and controller.level_data.level_id == 20
	var limit := mini(1 if conservative_entry else 3, _entrance_spawn_quota) if _entrance_active else 3
	for head in _feeder_rows:
		if planned >= limit:
			break
		if not _pending_feeder_rows.is_empty() and _pending_feeder_rows.front().row_id < head.row_id:
			break
		var branch: Dictionary = _triple_feeders[head.feeder_branch]
		# Only the physical head of each branch may hold a reservation.
		if branch.rows.is_empty() or branch.rows.front() != head:
			break
		var end := _get_curve_len_cached(branch.path.curve, false)
		var min_distance := maxf(0.0, last_distance + 0.01)
		if head.reserved_slot != null:
			var held: Dictionary = head.reserved_slot
			var held_dist := fposmod(float(branch.merge) - (_loop_distance_unwrapped + float(held["index"]) * pitch), track_len)
			if _rea_slot_available(held) and held.get("reserved_row") == head and held_dist >= min_distance:
				last_distance = held_dist
				planned += 1
				continue
			if held.get("reserved_row") == head:
				held["reserved_row"] = null
				held["reserved_feeder"] = ""
			head.reserved_slot = null
		# A reserved head can accelerate to close phase lag. Use a conservative
		# half-speed-distance runway, not a full feeder length for each row.
		if head.progress < float(branch.stop) - (8.0 if conservative_entry else pitch):
			break
		var runway := maxf(min_distance, maxf(speed * dt, (end - head.progress) * (1.0 if conservative_entry else 0.55)))
		var best: Dictionary = {}
		var best_dist := INF
		for slot in _circulating_slots:
			if not _rea_slot_available(slot) or slot.get("reserved_row") != null:
				continue
			var dist := fposmod(float(branch.merge) - (_loop_distance_unwrapped + float(slot["index"]) * pitch), track_len)
			if dist >= runway and dist < best_dist:
				best = slot
				best_dist = dist
		if best.is_empty() or best_dist > runway + maxf((2.0 if conservative_entry else 3.0) * pitch, 2.0 * speed * dt):
			break
		best["reserved_row"] = head
		best["reserved_feeder"] = String(branch.key)
		head.reserved_slot = best
		last_distance = best_dist
		planned += 1
	# Release reservations outside the feasible FIFO prefix.
	for i in range(planned, _feeder_rows.size()):
		var row: PassengerRow = _feeder_rows[i]
		if row.reserved_slot != null:
			if row.reserved_slot.get("reserved_row") == row:
				row.reserved_slot["reserved_row"] = null
				row.reserved_slot["reserved_feeder"] = ""
			row.reserved_slot = null

func _tick_triple_feeders(step_dt: float) -> void:
	var track_len := _get_curve_len_cached(passenger_track.curve,true)
	var loop_sp := track_len/float(maxi(1,total_loop_slots))
	var speed := get_effective_entrance_speed() if _entrance_active else passenger_normal_speed
	for branch in _triple_feeders:
		_rea_supply_feeder(branch.rows, branch.pending, branch.path.curve)
	_sync_triple_feeders()
	_clean_stale_reservations()
	_rea_reserve_triple_prefix(track_len, loop_sp, speed, step_dt)
	for branch in _triple_feeders:
		var path:Path2D=branch.path
		_advance_feeder_queue_batch(branch.rows,path.curve,_get_curve_len_cached(path.curve,false),branch.stop,branch.merge,track_len,loop_sp,speed,step_dt,false,false,true)
	_prev_loop_distance_unwrapped=_loop_distance_unwrapped
	_loop_distance_unwrapped+=speed*step_dt
	_lead_feeder_committed = not _feeder_rows.is_empty() and _feeder_rows.front().reserved_slot != null
	var merged := false
	# Process the scheduled prefix in FIFO order, not in slot-array order.
	for first in _feeder_rows:
		if first.reserved_slot == null:
			break
		var active_branch: Dictionary = _triple_feeders[first.feeder_branch]
		var slot: Dictionary = first.reserved_slot
		var before := _prev_loop_distance_unwrapped + float(slot["index"]) * loop_sp
		var after := _loop_distance_unwrapped + float(slot["index"]) * loop_sp
		if not passed_marker(before, after, float(active_branch.merge), track_len):
			break
		var end := _get_curve_len_cached(active_branch.path.curve, false)
		var ready: bool = _rea_slot_available(slot) and active_branch.rows.front() == first and first.progress >= end - 5.0
		slot["reserved_row"] = null
		slot["reserved_feeder"] = ""
		first.reserved_slot = null
		if not ready:
			break
		active_branch.rows.pop_front()
		first.progress = fposmod(after, track_len)
		first.is_feeder = false
		first.is_waiting = false
		slot["row"] = first
		_circulating_rows.append(first)
		for p in first.passengers:
			_rea_transfer_feeder_passenger(p, 0.32)
		_oval_freed_capacity = maxi(0, _oval_freed_capacity - first.passengers.size())
		if _entrance_active:
			_entrance_spawn_quota -= 1
		merged = true
	for slot in _circulating_slots:
		var before := _prev_loop_distance_unwrapped + float(slot["index"]) * loop_sp
		var after := _loop_distance_unwrapped + float(slot["index"]) * loop_sp
		var progress := fposmod(after, track_len)
		if slot["row"]!=null:
			var row:PassengerRow=slot["row"]
			row.progress=progress
			if passed_marker(before,after,current_track_shape_def.gate_prog,track_len):
				_process_boarding_gate_two_rows(slot,_circulating_slots,_circulating_rows,current_track_shape_def.gate_prog)
	_sync_triple_feeders()
	if _entrance_active and (_entrance_spawn_quota<=0 or (_feeder_rows.is_empty() and _pending_feeder_rows.is_empty())):
		_entrance_active=false
		_entrance_spawn_quota=0
	if merged:
		_lead_feeder_committed=false
		controller.check_terminal_states()


# A partial vacancy is separate from the legacy whole-row reservation.
# Admit only the oldest feeder passenger, into its own empty lane, at a
# physical junction. Never reuse a lane while a boarding rollback is possible.
@export var rea_partial_refill_enabled: bool = true
var _rea_partial: Dictionary = {}

func _rea_feeder_head() -> Dictionary:
	if not _triple_feeders.is_empty():
		_sync_triple_feeders()
		if _feeder_rows.is_empty():
			return {}
		var head: PassengerRow = _feeder_rows.front()
		if not _pending_feeder_rows.is_empty() and _pending_feeder_rows.front().row_id < head.row_id:
			return {}
		return _triple_feeders[head.feeder_branch]
	if is_l2_dual_feeder_mode:
		if l2_feeder_state == Level2FeederState.LEFT_ONLY:
			return {"rows": _feeder_rows_left, "path": feeder_track_left, "merge": _merge_prog_left}
		if l2_feeder_state == Level2FeederState.RIGHT_ONLY:
			return {"rows": _feeder_rows_right, "path": feeder_track_right, "merge": _merge_prog_right}
		return {}
	return {"rows": _feeder_rows, "path": feeder_track, "merge": _merge_prog}

func _rea_lane_free(row: PassengerRow, lane: int) -> bool:
	if row == null or lane < 0 or lane >= NUM_LANES:
		return false
	for person in row.passengers:
		if int(person["lane"]) == lane:
			return false
	return true

# A boarding reservation only protects its actual rollback lane. Unrelated
# boarding passengers must not stall safe independent lane admission.
# Every independent conveyor slot is held until the original passenger's
# boarding transaction commits or cancels. Other slots remain reusable.
func _rea_slot_available(slot: Dictionary) -> bool:
	if slot.get("row") != null:
		return false
	var holds: Dictionary = slot.get("rollback_lanes", {})
	for lane in holds.keys():
		if controller != null and controller.boarding_reservations.has(int(holds[lane])):
			return false
		holds.erase(lane)
	return true

func _rea_hold_rollback_lane(slot: Dictionary, p: Dictionary) -> void:
	if not slot.has("rollback_lanes"):
		slot["rollback_lanes"] = {}
	slot["rollback_lanes"][int(p["lane"])] = int(p["id"])

func _rea_release_rollback_lane(p: Dictionary) -> void:
	var source: Dictionary = p.get("_vip_source", {})
	var slot: Dictionary = source.get("slot", {}) if not source.is_empty() else p.get("_board_slot", {})
	if slot.is_empty():
		return
	var holds: Dictionary = slot.get("rollback_lanes", {})
	var lane := int(p["lane"])
	if int(holds.get(lane, -1)) == int(p["id"]):
		holds.erase(lane)

func _rea_lane_rollback_locked(slot: Dictionary, lane: int) -> bool:
	var holds: Dictionary = slot.get("rollback_lanes", {})
	var pid := int(holds.get(lane, -1))
	if pid >= 0 and controller != null and controller.boarding_reservations.has(pid):
		return true
	if pid >= 0:
		holds.erase(lane)
	# Also recognize direct transaction metadata (legacy/test and VIP recovery).
	if controller != null:
		for rid in controller.boarding_reservations:
			var person: Dictionary = all_passengers.get(rid, {})
			if person.is_empty() or int(person.get("lane", -1)) != lane:
				continue
			var source: Dictionary = person.get("_vip_source", {})
			var home_slot: Dictionary = source.get("slot", {}) if not source.is_empty() else person.get("_board_slot", {})
			if not home_slot.is_empty() and is_same(home_slot, slot):
				return true
	return false

func _rea_find_partial_refill() -> Dictionary:
	if NUM_LANES == 1:
		return {} # each vacancy is already independently refillable
	if not rea_partial_refill_enabled or _entrance_active or is_dual_track_mode or controller == null:
		return {}
	if controller.state != CarJamController.GameState.PLAYING:
		return {}
	if passenger_track == null or passenger_track.curve == null or _circulating_slots.is_empty():
		return {}
	# Prefer normal whole-row refill whenever any whole slot is free.
	for slot in _circulating_slots:
		if _rea_slot_available(slot):
			return {}
	var branch := _rea_feeder_head()
	if branch.is_empty() or branch.rows.is_empty() or not is_instance_valid(branch.path) or branch.path.curve == null:
		return {}
	var head: PassengerRow = branch.rows.front()
	if head.passengers.is_empty() or head.reserved_slot != null:
		return {}
	var person: Dictionary = head.passengers.front()
	if person.get("state") != "FEEDER":
		return {}
	var length := _get_curve_len_cached(passenger_track.curve, true)
	if length <= 0.001:
		return {}
	var pitch := length / float(maxi(1, total_loop_slots))
	var end := _get_curve_len_cached(branch.path.curve, false)
	var best: Dictionary = {}
	var best_dist := INF
	for slot in _circulating_slots:
		var row: PassengerRow = slot.get("row")
		if not _rea_lane_free(row, int(person["lane"])) or _rea_lane_rollback_locked(slot, int(person["lane"])):
			continue
		var dist := fposmod(float(branch.merge) - (_loop_distance_unwrapped + float(slot["index"]) * pitch), length)
		if dist < maxf(0.0, end - head.progress - 5.0) or dist >= best_dist:
			continue
		best_dist = dist
		best = {"branch": branch, "head": head, "slot": slot, "row": row, "person": person, "end": end, "distance": dist, "pitch": pitch, "length": length}
	return best

func _rea_finish_partial_refill() -> void:
	if _rea_partial.is_empty():
		return
	var plan := _rea_partial
	_rea_partial = {}
	var head: PassengerRow = plan.head
	var row: PassengerRow = plan.row
	var slot: Dictionary = plan.slot
	var person: Dictionary = plan.person
	if controller.state != CarJamController.GameState.PLAYING:
		return
	if slot.get("row") != row or head.reserved_slot != null or head.passengers.is_empty() or head.passengers.front() != person:
		return
	if not _rea_lane_free(row, int(person["lane"])) or _rea_lane_rollback_locked(slot, int(person["lane"])) or person.get("state") != "FEEDER":
		return
	var before := _prev_loop_distance_unwrapped + float(slot["index"]) * float(plan.pitch)
	var after := _loop_distance_unwrapped + float(slot["index"]) * float(plan.pitch)
	if not passed_marker(before, after, float(plan.branch.merge), float(plan.length)):
		return
	if head.progress < float(plan.end) - 5.0:
		return
	if not _rea_transfer_feeder_passenger(person):
		return
	head.passengers.pop_front()
	row.passengers.append(person)
	_oval_freed_capacity = maxi(0, _oval_freed_capacity - 1)
	if not _tracks.is_empty():
		_tracks[0].freed_capacity = maxi(0, _tracks[0].freed_capacity - 1)
	if head.passengers.is_empty():
		plan.branch.rows.pop_front()
	if not _triple_feeders.is_empty():
		_sync_triple_feeders()
	elif is_l2_dual_feeder_mode:
		_feeder_rows = _feeder_rows_left + _feeder_rows_right
	controller.check_terminal_states()

func _tick_passenger_simulation(step_dt: float) -> void:
	# Keep the existing authored branch priorities and whole-row fallback.
	_rea_partial = _rea_find_partial_refill()
	_tick_passenger_simulation_core(step_dt)
	_rea_finish_partial_refill()

func _tick_passenger_simulation_core(step_dt: float) -> void:
	if passenger_track == null or passenger_track.curve == null or controller == null or controller.parking == null: return
	if controller.state != CarJamController.GameState.PLAYING: return
	if not _triple_feeders.is_empty():
		track_time+=step_dt
		_tick_triple_feeders(step_dt)
		return

	if is_l2_dual_feeder_mode:
		track_time += step_dt
		_tick_level2_dual_feeder_simulation(step_dt)
		return

	if is_dual_track_mode:
		track_time += step_dt
		for t in _tracks:
			_tick_single_track_simulation(t, step_dt)
		_sync_combined_track_state()
		return

	var track_len: float = _get_curve_len_cached(passenger_track.curve, true)
	var loop_sp: float = track_len / float(maxi(1, total_loop_slots))
	track_time += step_dt

	# ---------------------------------------------
	# 1. CONTINUOUS FEEDER LOGIC (4-across Rows)
	# ---------------------------------------------
	if feeder_track != null and is_instance_valid(feeder_track) and feeder_track.curve != null:
		var f_len: float = _get_curve_len_cached(feeder_track.curve, false)

		# A. Spawn pending row at feeder entrance (s = 0) if entrance is clear
		if _entrance_delay_timer > 0.0:
			_entrance_delay_timer -= step_dt

		if _entrance_delay_timer <= 0.0:
			_rea_supply_feeder(_feeder_rows, _pending_feeder_rows, feeder_track.curve)

		_clean_stale_reservations()

		# B. Capacity & Junction-Arrival Reservation Scheduler
		var shape_def_main = current_track_shape_def
		var feeder_stop_pos: float = shape_def_main.feeder_stop_positions.get("main", f_len - 65.0) if shape_def_main != null else (f_len - 65.0)
		var quota: int = _entrance_spawn_quota if _entrance_active else -1
		_schedule_feeder_batch(_feeder_rows, _pending_feeder_rows, _merge_prog, track_len, loop_sp, quota, not _entrance_active, feeder_stop_pos, f_len)

		# C. Advance Feeder Queue (post-fill waits at feeder_stop_pos until vacancy physically arrives)
		var speed: float = get_effective_entrance_speed() if _entrance_active else passenger_normal_speed
		var hold_first_single: bool = _entrance_active and _circulating_rows.is_empty()
		_advance_feeder_queue_batch(_feeder_rows, feeder_track.curve, f_len, feeder_stop_pos, _merge_prog, track_len, loop_sp, speed, step_dt, _entrance_active, hold_first_single)

		_lead_feeder_committed = (not _feeder_rows.is_empty() and _feeder_rows.front().reserved_slot != null and _feeder_rows.front().progress >= f_len - 45.0)

		# D. Starvation diagnostic timer
		if not _feeder_rows.is_empty() and _feeder_rows.front().reserved_slot != null:
			_feeder_starvation_timer += step_dt
			if _feeder_starvation_timer >= 5.0:
				var lead_r = _feeder_rows.front()
				var wait_reason = "Advancing to merge threshold"
				if lead_r.progress >= f_len - 2.0:
					wait_reason = "Waiting for merge clearance gap in oncoming traffic"
				_last_starvation_diagnostic = {
					"timestamp": track_time,
					"wait_duration": _feeder_starvation_timer,
					"lead_progress": lead_r.progress,
					"dist_to_merge": f_len - lead_r.progress,
					"freed_capacity": _oval_freed_capacity,
					"reason": wait_reason
				}
				_feeder_starvation_timer = 0.0

	# ---------------------------------------------
	# 2. AUTHORITATIVE FIXED-SLOT CIRCULATING LOOP
	# ---------------------------------------------
	var shape_def_main = current_track_shape_def
	var gate_prog: float = shape_def_main.gate_prog if shape_def_main != null else passenger_track.curve.get_closest_offset(Vector2(0, 115))
	var f_len_val: float = _get_curve_len_cached(feeder_track.curve, false) if (feeder_track != null and feeder_track.curve != null) else 0.0
	var feeder_stop_pos: float = shape_def_main.feeder_stop_positions.get("main", f_len_val - 80.0) if shape_def_main != null else (f_len_val - 80.0)

	_prev_loop_distance_unwrapped = _loop_distance_unwrapped
	var loop_spd: float = get_effective_entrance_speed() if _entrance_active else passenger_normal_speed
	_loop_distance_unwrapped += loop_spd * step_dt

	for s in _circulating_slots:
		var a: float = _prev_loop_distance_unwrapped + float(s["index"]) * loop_sp
		var b: float = _loop_distance_unwrapped + float(s["index"]) * loop_sp
		var slot_prog: float = fposmod(b, track_len)

		# A. Feeder Merge Check: vacant slot crossing merge junction
		var at_merge: bool = passed_marker(a, b, _merge_prog, track_len)
		var dist_past_s: float = fposmod(slot_prog - _merge_prog, track_len)
		var catchup_s: bool = (not at_merge and s["row"] == null and not _feeder_rows.is_empty() and s.get("reserved_row", null) == _feeder_rows.front() and dist_past_s <= 24.0 and _feeder_rows.front().progress >= f_len_val - 6.0)
		if at_merge or catchup_s:
			var merged := false
			if _rea_slot_available(s) and not _feeder_rows.is_empty():
				var lead_row: PassengerRow = _feeder_rows.front()
				var needed_cap: int = lead_row.passengers.size()
				var s_res = s.get("reserved_row", null)
				var is_target_slot: bool = (s_res == lead_row or s_res == null)
				var can_merge: bool = is_target_slot or (_entrance_active and _entrance_spawn_quota > 0)
				if can_merge and lead_row.progress >= f_len_val - 6.0:
					_feeder_rows.pop_front()
					if lead_row.reserved_slot is Dictionary and lead_row.reserved_slot != s and lead_row.reserved_slot.get("reserved_row", null) == lead_row:
						lead_row.reserved_slot["reserved_row"] = null
					_lead_feeder_committed = false
					_feeder_starvation_timer = 0.0
					_last_starvation_diagnostic.clear()
					var overshoot: float = maxf(0.0, lead_row.progress - f_len_val)
					lead_row.progress = fposmod(slot_prog + overshoot, track_len)
					lead_row.is_feeder = false
					lead_row.is_waiting = false
					lead_row.reserved_slot = null
					s["reserved_row"] = null
					s["row"] = lead_row
					_circulating_rows.append(lead_row)
					for p in lead_row.passengers:
						_rea_transfer_feeder_passenger(p, 0.32)
					_oval_freed_capacity = maxi(0, _oval_freed_capacity - needed_cap)
					if _entrance_active:
						_entrance_spawn_quota -= 1
						if _entrance_spawn_quota <= 0:
							_entrance_active = false
							_oval_freed_capacity = 0
					controller.check_terminal_states()
					merged = true
			if not merged and s.get("reserved_row", null) != null:
				var res_r = s["reserved_row"]
				var keep_catchup_s: bool = (not _feeder_rows.is_empty() and res_r is PassengerRow and res_r == _feeder_rows.front() and res_r.progress > f_len_val - 42.0 and dist_past_s <= 24.0)
				if not keep_catchup_s:
					if res_r is PassengerRow and res_r.reserved_slot == s:
						res_r.reserved_slot = null
					s["reserved_row"] = null

		# B. Occupied Slot: advance row progress and check Boarding Gate
		if s["row"] != null:
			var row: PassengerRow = s["row"]
			row.progress = slot_prog

			var at_gate: bool = passed_marker(a, b, gate_prog, track_len)
			if at_gate:
				_process_boarding_gate_two_rows(s, _circulating_slots, _circulating_rows, gate_prog)


	# Synchronize external removals (e.g. pop_back() from tests)
	for s in _circulating_slots:
		if s["row"] != null and not _circulating_rows.has(s["row"]):
			s["row"] = null

func _tick_single_track_simulation(t: PassengerTrackState, step_dt: float) -> void:
	if t.passenger_track == null or t.passenger_track.curve == null:
		return

	var track_len: float = t.track_len
	var loop_sp: float = t.loop_spacing

	# 1. CONTINUOUS FEEDER LOGIC
	if t.feeder_track != null and is_instance_valid(t.feeder_track) and t.feeder_track.curve != null:
		var f_len: float = t.feeder_len

		if t.entrance_delay_timer > 0.0:
			t.entrance_delay_timer -= step_dt

		if t.entrance_delay_timer <= 0.0:
			_rea_supply_feeder(t.feeder_rows, t.pending_feeder_rows, t.feeder_track.curve, 1)

		var feeder_stop_pos: float = t.feeder_stop_pos
		var running_cap: int = t.freed_capacity
		var authorized_count: int = 0
		if t.entrance_active:
			authorized_count = mini(t.feeder_rows.size(), t.entrance_spawn_quota)
		else:
			for r in t.feeder_rows:
				var req: int = r.passengers.size()
				if running_cap >= req:
					authorized_count += 1
					running_cap -= req
				else:
					break

		var vacant_dist_to_merge: float = -1.0
		if not t.entrance_active and authorized_count > 0:
			for s in t.circulating_slots:
				if _rea_slot_available(s):
					var s_prog: float = fposmod(t.loop_distance_unwrapped + float(s["index"]) * loop_sp, track_len)
					var d_to_m: float = fposmod(t.merge_prog - s_prog, track_len)
					if vacant_dist_to_merge < 0.0 or d_to_m < vacant_dist_to_merge:
						vacant_dist_to_merge = d_to_m

		var entry_window_t: float = maxf(24.0, (f_len - feeder_stop_pos) + 12.0)
		for j in range(t.feeder_rows.size()):
			var f_row = t.feeder_rows[j]
			var is_authorized: bool = (j < authorized_count)
			var target_prog: float = feeder_stop_pos

			if is_authorized:
				if j == 0:
					if t.entrance_active:
						target_prog = f_len
						t.lead_feeder_committed = (f_row.progress >= f_len - 45.0)
					elif vacant_dist_to_merge >= 0.0 and vacant_dist_to_merge <= entry_window_t:
						var approach_prog_t: float = f_len - maxf(0.0, vacant_dist_to_merge - 10.0)
						target_prog = clampf(approach_prog_t, feeder_stop_pos, f_len)
						t.lead_feeder_committed = (f_row.progress >= f_len - 45.0)
					else:
						target_prog = feeder_stop_pos
						t.lead_feeder_committed = false
				else:
					target_prog = _rea_follow_progress(t.feeder_track.curve, t.feeder_rows[j - 1].progress)
			else:
				var queue_slot: float = feeder_stop_pos - float(j - authorized_count) * ROW_SPACING
				if j == 0:
					target_prog = feeder_stop_pos
				else:
					target_prog = minf(_rea_follow_progress(t.feeder_track.curve, t.feeder_rows[j - 1].progress), queue_slot)

			var dist_ahead: float = maxf(0.0, target_prog - f_row.progress)
			var base_spd: float = get_effective_entrance_speed() if t.entrance_active else passenger_normal_speed
			var dist_moved: float = minf(base_spd * step_dt, dist_ahead)
			f_row.progress += dist_moved
			f_row.is_waiting = (dist_moved < maxf(0.05, base_spd * step_dt * 0.25)) and (f_row.progress < f_len - 10.0)

	# 2. FIXED-SLOT CIRCULATING LOOP
	var gate_prog: float = t.gate_prog
	var f_len_val: float = t.feeder_len

	t.prev_loop_distance_unwrapped = t.loop_distance_unwrapped
	if t.entrance_active:
		var initial_count: int = mini(all_passengers.size() / NUM_LANES, t.total_loop_slots)
		var admitted: int = maxi(0, initial_count - t.entrance_spawn_quota)
		var target_u: float = float(admitted) * loop_sp
		if not t.feeder_rows.is_empty() and f_len_val > 0.0:
			var lead_f = t.feeder_rows.front()
			var lead_approach = clampf(1.0 - (f_len_val - lead_f.progress) / loop_sp, 0.0, 1.0)
			target_u += lead_approach * loop_sp
		var step: float = get_effective_entrance_speed() * step_dt
		t.loop_distance_unwrapped = minf(t.loop_distance_unwrapped + step, target_u)
	else:
		t.loop_distance_unwrapped += passenger_normal_speed * step_dt

	for s in t.circulating_slots:
		var a: float = t.prev_loop_distance_unwrapped + float(s["index"]) * loop_sp
		var b: float = t.loop_distance_unwrapped + float(s["index"]) * loop_sp
		var slot_prog: float = fposmod(b, track_len)

		# Merge Check
		var at_merge: bool = passed_marker(a, b, t.merge_prog, track_len)
		if at_merge and _rea_slot_available(s) and not t.feeder_rows.is_empty():
			var lead_row: PassengerRow = t.feeder_rows.front()
			var needed_cap: int = lead_row.passengers.size()
			var can_merge: bool = (not t.entrance_active) or (t.entrance_active and t.entrance_spawn_quota > 0)
			if can_merge and lead_row.progress >= f_len_val - 14.0:
				t.feeder_rows.pop_front()
				t.lead_feeder_committed = false
				t.feeder_starvation_timer = 0.0
				var overshoot: float = maxf(0.0, lead_row.progress - f_len_val)
				lead_row.progress = fposmod(slot_prog + overshoot, track_len)
				lead_row.is_feeder = false
				lead_row.is_waiting = false
				for p in lead_row.passengers:
					_rea_transfer_feeder_passenger(p, 0.22)
				s["row"] = lead_row
				t.circulating_rows.append(lead_row)
				t.freed_capacity = maxi(0, t.freed_capacity - needed_cap)
				if t.entrance_active:
					t.entrance_spawn_quota -= 1
					if t.entrance_spawn_quota <= 0:
						t.entrance_active = false
						t.freed_capacity = 0
				controller.check_terminal_states()

		# Occupied Slot Check
		if s["row"] != null:
			var row: PassengerRow = s["row"]
			row.progress = slot_prog

			var at_gate: bool = passed_marker(a, b, gate_prog, track_len)
			if at_gate:
				_process_boarding_gate_two_rows(s, t.circulating_slots, t.circulating_rows, gate_prog, t.passenger_track.curve)

	for s in t.circulating_slots:
		if s["row"] != null and not t.circulating_rows.has(s["row"]):
			s["row"] = null

var _paused_stage_settled: bool = false

func _process(delta: float) -> void:
	var is_playing_state: bool = (controller != null and controller.state == CarJamController.GameState.PLAYING)
	var has_stage := (stage_3d != null and is_inside_tree())
	if not is_playing_state or passenger_track == null or passenger_track.curve == null or controller == null or controller.parking == null:
		_track_sprint_pointer = -1
		if has_stage and (not _paused_stage_settled or not _active_dispatches.is_empty() or _departing_vehicle_id != -1):
			stage_3d.sync_vehicles(delta, vehicle_views, get_viewport(), _active_dispatches, _departing_vehicle_id)
			stage_3d.sync_passengers(0.0, all_passengers, passenger_track_root, get_viewport(), false, _active_visual_passengers if not _active_visual_passengers.is_empty() else null)
			if _active_dispatches.is_empty() and _departing_vehicle_id == -1:
				_paused_stage_settled = true
		return

	# If transition curtain is still active/revealing, hold entrance parade so player sees it from start
	if _entrance_active and is_inside_tree() and get_tree() != null:
		var tm = get_tree().root.get_node_or_null("TransitionManager")
		if tm != null and tm.has_method("is_transition_active") and tm.is_transition_active():
			if has_stage and not _paused_stage_settled:
				stage_3d.sync_vehicles(delta, vehicle_views, get_viewport(), _active_dispatches, _departing_vehicle_id)
				stage_3d.sync_passengers(0.0, all_passengers, passenger_track_root, get_viewport(), false)
				_paused_stage_settled = true
			return

	_paused_stage_settled = false

	var track_len: float = _get_curve_len_cached(passenger_track.curve, true)
	passenger_normal_speed = get_effective_normal_speed()

	if not _speed_logged and circulating_ids.size() > 0:
		_speed_logged = true
		print("[QA] Loop length: ", track_len, " px")
		print("[QA] Normal lap: ", track_len / passenger_normal_speed, " s")
		print("[QA] Sprint lap: ", track_len / (passenger_normal_speed * 2.0), " s")

	# Step 2D/simulation state FIRST so 3D render matches this exact frame (0-frame lag)
	var transit_dt := clampf(delta, 0.0, 0.25)
	var transit_steps := maxi(1, ceili(transit_dt * 60.0))
	for _step in transit_steps:
		_tick_bus_transit_simulation(transit_dt / transit_steps)
	var passenger_time_scale: float = 2.0 if _track_sprint_pointer != -1 else 1.0
	var sim_delta: float = clampf(delta, 0.0, 0.25) * passenger_time_scale
	if _just_resumed:
		sim_delta = passenger_time_scale / 60.0
		_just_resumed = false

	# More accurate crossing and short 30 ms boarding intervals.
	const MAX_SUBSTEP_DT: float = 1.0 / 60.0
	var num_substeps: int = maxi(1, int(ceil(sim_delta / MAX_SUBSTEP_DT)))
	var step_dt: float = sim_delta / float(num_substeps)
	var was_entering := _entrance_active
	for step_i in range(num_substeps):
		_tick_boarding_animations(step_dt)
		_tick_passenger_simulation(step_dt)
	if was_entering and not _entrance_active:
		controller.check_terminal_states()

	# Visual update ONCE per render frame via precomputed Curve LUTs (zero sample_baked/Dict allocs)
	var has_waiting_queue_passengers := false
	if is_dual_track_mode:
		for t in _tracks:
			if not t.feeder_rows.is_empty() or not t.pending_feeder_rows.is_empty():
				has_waiting_queue_passengers = true
				break
	elif is_l2_dual_feeder_mode:
		has_waiting_queue_passengers = not _feeder_rows_left.is_empty() or not _pending_feeder_rows_left.is_empty() or not _feeder_rows_right.is_empty() or not _pending_feeder_rows_right.is_empty()
	else:
		has_waiting_queue_passengers = not _feeder_rows.is_empty() or not _pending_feeder_rows.is_empty()
	PassengerView.set_queue_has_waiting_passengers(has_waiting_queue_passengers)

	var need_2d_ysort: bool = not (has_stage and stage_3d.has_background_glb())
	_active_visual_passengers.clear()
	if is_dual_track_mode:
		for t in _tracks:
			for f_row in t.feeder_rows:
				_place_row_from_curve_lut(t.feeder_track.curve, f_row.progress, false, f_row, f_row.is_waiting, "FEEDER")
				if f_row.progress >= -2.0:
					for p in f_row.passengers:
						if p["state"] == "FEEDER":
							_active_visual_passengers.append(p)
			for s in t.circulating_slots:
				if s["row"] != null:
					var row: PassengerRow = s["row"]
					_place_row_from_curve_lut(t.passenger_track.curve, row.progress, true, row, false, "CIRCULATING")
					for p in row.passengers:
						if p["state"] == "CIRCULATING":
							_active_visual_passengers.append(p)
			if need_2d_ysort:
				t.circulating_rows.sort_custom(_sort_row_progress_desc)
		_sync_combined_track_state()
	elif not _triple_feeders.is_empty():
		for branch in _triple_feeders:
			for row in branch.rows:
				var visible_row:bool=row.progress>=-2.0
				if visible_row:
					_place_row_from_curve_lut(branch.path.curve,row.progress,false,row,row.is_waiting,"FEEDER")
				for p in row.passengers:
					if p["state"]=="FEEDER":
						var pv=p.get("view")
						if is_instance_valid(pv):
							pv.visible=visible_row
						if visible_row:
							_active_visual_passengers.append(p)
	elif is_l2_dual_feeder_mode:
		if feeder_track_left != null and is_instance_valid(feeder_track_left) and feeder_track_left.curve != null:
			for f_row in _feeder_rows_left:
				var row_vis_l: bool = (f_row.progress >= -2.0)
				if f_row.progress >= -2.0:
					_place_row_from_curve_lut(feeder_track_left.curve, f_row.progress, false, f_row, f_row.is_waiting, "FEEDER")
				for p in f_row.passengers:
					if p["state"] == "FEEDER":
						var pv = p.get("view")
						if pv != null and is_instance_valid(pv):
							pv.visible = row_vis_l
						if row_vis_l:
							_active_visual_passengers.append(p)

		if feeder_track_right != null and is_instance_valid(feeder_track_right) and feeder_track_right.curve != null:
			for f_row in _feeder_rows_right:
				var row_vis_r: bool = (f_row.progress >= -2.0)
				if f_row.progress >= -2.0:
					_place_row_from_curve_lut(feeder_track_right.curve, f_row.progress, false, f_row, f_row.is_waiting, "FEEDER")
				for p in f_row.passengers:
					if p["state"] == "FEEDER":
						var pv = p.get("view")
						if pv != null and is_instance_valid(pv):
							pv.visible = row_vis_r
						if row_vis_r:
							_active_visual_passengers.append(p)
	elif feeder_track != null and is_instance_valid(feeder_track) and feeder_track.curve != null:
		for f_row in _feeder_rows:
			var row_vis: bool = (f_row.progress >= -2.0)
			if f_row.progress >= -2.0:
				_place_row_from_curve_lut(feeder_track.curve, f_row.progress, false, f_row, f_row.is_waiting, "FEEDER")
			for p in f_row.passengers:
				if p["state"] == "FEEDER":
					var pv = p.get("view")
					if pv != null and is_instance_valid(pv):
						pv.visible = row_vis
					if row_vis:
						_active_visual_passengers.append(p)

	if not is_dual_track_mode:
		for s in _circulating_slots:
			if s["row"] != null:
				var row: PassengerRow = s["row"]
				_place_row_from_curve_lut(passenger_track.curve, row.progress, true, row, false, "CIRCULATING")
				for p in row.passengers:
					if p["state"] == "CIRCULATING":
						_active_visual_passengers.append(p)

		if need_2d_ysort:
			_circulating_rows.sort_custom(_sort_row_progress_desc)

	for anim in _active_boarding_anims:
		_active_visual_passengers.append(anim["p_dict"])

	if has_stage:
		stage_3d.sync_vehicles(delta, vehicle_views, get_viewport(), _active_dispatches, _departing_vehicle_id)
		stage_3d.sync_passengers(delta, all_passengers, passenger_track_root, get_viewport(), true, _active_visual_passengers)

	# Developer Diagnostic Overlay update
	if show_passenger_debug_overlay:
		if _debug_overlay_layer == null:
			_init_debug_overlay()
		if _debug_overlay_layer != null:
			_debug_overlay_layer.visible = true
			_update_debug_overlay(track_len)
	else:
		if _debug_overlay_layer != null:
			_debug_overlay_layer.visible = false

func _init_debug_overlay() -> void:
	if _debug_overlay_layer != null:
		return
	_debug_overlay_layer = CanvasLayer.new()
	_debug_overlay_layer.layer = 125
	_debug_overlay_layer.name = "PassengerDebugOverlay"
	
	var panel := PanelContainer.new()
	panel.name = "DebugPanel"
	panel.position = Vector2(16, 75)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.10, 0.14, 0.88)
	sb.border_width_left = 2
	sb.border_width_right = 2
	sb.border_width_top = 2
	sb.border_width_bottom = 2
	sb.border_color = Color(0.24, 0.55, 0.88, 0.9)
	sb.corner_radius_top_left = 6
	sb.corner_radius_top_right = 6
	sb.corner_radius_bottom_left = 6
	sb.corner_radius_bottom_right = 6
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 8.0
	sb.content_margin_bottom = 8.0
	panel.add_theme_stylebox_override("panel", sb)
	
	_debug_overlay_label = Label.new()
	_debug_overlay_label.name = "DebugLabel"
	_debug_overlay_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_debug_overlay_label.add_theme_font_size_override("font_size", 12)
	_debug_overlay_label.add_theme_color_override("font_color", Color(0.92, 0.95, 0.98, 1.0))
	panel.add_child(_debug_overlay_label)
	
	_debug_overlay_layer.add_child(panel)
	add_child(_debug_overlay_layer)

func _update_debug_overlay(track_len: float) -> void:
	if _debug_overlay_label == null:
		return
	var occ_count := 0
	var empty_count := 0
	for s in _circulating_slots:
		if s["row"] != null:
			occ_count += 1
		else:
			empty_count += 1
	var cur_lap: float = track_len / maxf(1.0, passenger_normal_speed)
	_debug_overlay_label.text = "PASSENGER LOOP DIAGNOSTICS\n" + \
		"Track Length: %.1f px\n" % track_len + \
		"Calibration Lap: %.2f s | Actual Lap: %.2f s\n" % [normal_lap_seconds, cur_lap] + \
		"Effective Speed: %.1f px/s\n" % passenger_normal_speed + \
		"Occupied Slots: %d / %d\n" % [occ_count, TOTAL_LOOP_SLOTS] + \
		"Empty Slots: %d / %d\n" % [empty_count, TOTAL_LOOP_SLOTS] + \
		"Feeder Queue: %d rows (%d pending)\n" % [_feeder_rows.size(), _pending_feeder_rows.size()] + \
		"Total Boarded: %d\n" % _total_boarded_count + \
		"Gate Crossings: %d" % _total_gate_crossings

func _is_main_track_press(canvas_pos: Vector2) -> bool:
	if controller == null or controller.state != CarJamController.GameState.PLAYING or _is_level_ending:
		return false
	if passenger_track == null or passenger_track.curve == null or passenger_track_root == null:
		return false
	var local := passenger_track_root.get_global_transform_with_canvas().affine_inverse() * canvas_pos
	var closest := passenger_track.curve.get_closest_point(local)
	var lane_spacing: float = current_track_shape_def.lane_spacing if current_track_shape_def != null else LANE_SPACING
	return local.distance_to(closest) <= maxf(16.0, lane_spacing * 2.4)

func _input(event: InputEvent) -> void:
	# Pick the visible board before GUI/physics filtering. Modal controls
	# still have first refusal through the explicit state/overlay guard.
	if _route_board_pointer(event):
		get_viewport().set_input_as_handled()
		return
	# Release is handled even if the finger moved onto another UI control.
	if event is InputEventScreenTouch and (not event.pressed or event.canceled) and event.index == _track_sprint_pointer:
		_track_sprint_pointer = -1
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed and _track_sprint_pointer == -2:
		_track_sprint_pointer = -1

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		_track_sprint_pointer = -1

# A single board input owner resolves the displayed mesh in logical
# viewport coordinates; no physics picking or mouse emulation dependency.
var _last_board_pointer_ms: int = -1000
var _last_board_pointer_pos := Vector2.INF
var _last_board_pointer_touch := false

func _board_pointer_enabled() -> bool:
	if controller == null or controller.state != CarJamController.GameState.PLAYING or _is_level_ending or _result_outcome != "":
		return false
	if get_tree().paused or controller._arrange_animating:
		return false
	for overlay in [pause_overlay, result_overlay, restart_confirm_overlay, powerup_overlay]:
		if is_instance_valid(overlay) and overlay.is_visible_in_tree():
			return false
	var tm := get_node_or_null("/root/TransitionManager")
	if tm != null and tm.is_transition_active():
		return false
	for child in get_children():
		if child is UnlockSlotDialog or (child is CanvasLayer and child.has_signal("slot_unlocked")):
			return false
	return true

# Project the actual stationary bus mesh's bounding box through the same
# camera as the displayed 3D stage. Roof, windshield and body all respond.
func _get_live_vehicle_view(vehicle_id: int) -> VehicleView:
	var raw = vehicle_views.get(vehicle_id)
	if not is_instance_valid(raw):
		return null
	if not raw is VehicleView or raw.is_queued_for_deletion():
		return null
	return raw as VehicleView

func _board_projected_hull(vv: VehicleView) -> PackedVector2Array:
	if not is_instance_valid(vv) or not is_instance_valid(stage_3d):
		return PackedVector2Array()
	var visual := stage_3d.get_bus_3d(vv.vehicle_id)
	if not is_instance_valid(visual) or not visual.visible or not is_instance_valid(visual._body_mesh) or visual._body_mesh.mesh == null:
		return PackedVector2Array()
	var mesh := visual._body_mesh
	var bounds := mesh.get_aabb()
	var points := PackedVector2Array()
	for i in 8:
		points.append(stage_3d._unproject_to_canvas(mesh.global_transform * bounds.get_endpoint(i)))
	return Geometry2D.convex_hull(points)

func _board_vehicle_at(canvas_pos: Vector2) -> int:
	var best_id := -1
	var best_score := INF
	var fallback_id := -1
	var fallback_score := INF
	for vid in vehicle_views:
		var vv: VehicleView = _get_live_vehicle_view(vid)
		var model: VehicleModel = controller.vehicles.get(vid)
		if not is_instance_valid(vv) or model == null or model.state != VehicleModel.VehicleState.ON_BOARD:
			continue
		if vv.is_dispatched or vv.is_in_parking or not vv.is_visible_in_tree():
			continue
		var area := vv._touch_area
		if not is_instance_valid(area) or not area.input_pickable or area.get_child_count()==0:
			continue
		var shape := area.get_child(0) as CollisionShape2D
		if shape == null or shape.disabled or not shape.shape is RectangleShape2D:
			continue
		var hull := _board_projected_hull(vv)
		if hull.size()>=3:
			var center := Vector2.ZERO
			for q in hull:
				center+=q
			center/=float(hull.size())
			if Geometry2D.is_point_in_polygon(canvas_pos,hull):
				var score := canvas_pos.distance_squared_to(center)
				if score<best_score:
					best_score=score
					best_id=int(vid)
		# Conservative fallback for startup/fallback visuals. Use the
		# existing transformed logical rectangle, with 3 logical px slop.
		var xf := shape.get_global_transform_with_canvas()
		var local := xf.affine_inverse()*canvas_pos
		var half: Vector2 = (shape.shape as RectangleShape2D).size*0.5
		var pad := 3.0/maxf(0.001,xf.get_scale().x)
		if absf(local.x)<=half.x+pad and absf(local.y)<=half.y+pad:
			var score := pow(local.x/maxf(0.001,half.x),2.0)+pow(local.y/maxf(0.001,half.y),2.0)
			if score<fallback_score:
				fallback_score=score
				fallback_id=int(vid)
	return best_id if best_id>=0 else fallback_id

func _route_board_pointer(event: InputEvent) -> bool:
	var is_touch := event is InputEventScreenTouch
	var pos := Vector2.ZERO
	if is_touch:
		var touch := event as InputEventScreenTouch
		if not touch.pressed or touch.canceled:
			return false
		pos=touch.position
	elif event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if not mouse.pressed or mouse.button_index!=MOUSE_BUTTON_LEFT or mouse.canceled:
			return false
		pos=mouse.position
	else:
		return false
	# Touch/mouse emulation can deliver the same physical press twice.
	var now := Time.get_ticks_msec()
	if is_touch!=_last_board_pointer_touch and now-_last_board_pointer_ms<100 and pos.distance_to(_last_board_pointer_pos)<8.0:
		return true
	if not _board_pointer_enabled():
		return false
	# Do not steal a HUD button press even if a small display overlaps it
	# with the board. Noninteractive labels and full-screen art are ignored.
	if is_instance_valid(hud):
		for node in hud.find_children("*","BaseButton",true,false):
			var btn := node as BaseButton
			if btn.is_visible_in_tree() and not btn.disabled and btn.mouse_filter!=Control.MOUSE_FILTER_IGNORE and btn.get_global_rect().has_point(pos):
				return false
	var vid := _board_vehicle_at(pos)
	if vid<0:
		return false
	_last_board_pointer_ms=now
	_last_board_pointer_pos=pos
	_last_board_pointer_touch=is_touch
	# Use the same signal and controller validation as the previous path.
	# Consume the event before physics picking can dispatch it a second time.
	var selected := _get_live_vehicle_view(vid)
	if selected == null:
		return false
	var before := controller.move_count
	selected.tapped.emit(vid)
	# Route computation can be longer than an input frame on mobile.
	_last_board_pointer_ms=Time.get_ticks_msec()
	if OS.is_debug_build() and OS.get_name()=="iOS":
		_record_board_touch(pos,vid,before)
	return true

func _record_board_touch(pos: Vector2, vid: int, before: int) -> void:
	var path := "user://board_touch_debug.txt"
	var f := FileAccess.open(path,FileAccess.READ_WRITE) if FileAccess.file_exists(path) else FileAccess.open(path,FileAccess.WRITE)
	if f == null:
		return
	if f.get_length()>32768:
		f.close()
		f=FileAccess.open(path,FileAccess.WRITE)
		if f==null:
			return
	f.seek_end()
	f.store_line("L%d pos=%s id=%d moves=%d->%d model=%d" % [controller.level_data.level_id,pos,vid,before,controller.move_count,controller.vehicles[vid].state])
	f.close()

func _unhandled_input(event: InputEvent) -> void:
	if _track_sprint_pointer == -1:
		if event is InputEventScreenTouch and event.pressed and _is_main_track_press(event.position):
			_track_sprint_pointer = event.index
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed and _is_main_track_press(event.position):
			_track_sprint_pointer = -2
	if OS.is_debug_build() and event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F3:
			show_passenger_debug_overlay = not show_passenger_debug_overlay
			if not show_passenger_debug_overlay and _debug_overlay_layer != null:
				_debug_overlay_layer.visible = false


var _is_initialized: bool = false

func _ready() -> void:
	if _is_initialized:
		return
	_is_initialized = true
	_build_scene_hierarchy()
	_setup_controller()
	_load_current_level()
	_setup_vip_overlay()

	var vp := get_viewport()
	if vp != null:
		vp.size_changed.connect(_update_layout)
	_update_layout()
	if is_instance_valid(stage_3d) and stage_3d.has_background_glb():
		passenger_visuals.y_sort_enabled=false
	# Build lane spacing maps and feeder pitch maps while the transition
	# still covers the new level. Never lazily bake on the first runner.
	if passenger_track!=null and passenger_track.curve!=null:
		_rea_loop_sample_offset(passenger_track.curve,0.0,0)
	for path in [feeder_track,feeder_track_left,feeder_track_right]:
		if is_instance_valid(path) and path.curve!=null:
			_rea_feeder_pitch(path.curve,0.0)




func _build_scene_hierarchy() -> void:
	# 1. WorldRoot
	world_root = Node2D.new()
	world_root.name = "WorldRoot"
	world_root.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(world_root)

	# World Background
	var bg_layer := CanvasLayer.new()
	bg_layer.layer = -1
	garden_bg = GardenBackgroundView.new()
	garden_bg.name = "GardenBackground"
	bg_layer.add_child(garden_bg)
	add_child(bg_layer)
	_bg_layer = bg_layer


	# 1.1 BoardRoot (clean straight orthogonal grid across all levels including Level 1)
	board_root = Node2D.new()
	board_root.name = "BoardRoot"
	board_root.rotation = 0.0
	board_root.scale = Vector2.ONE
	
	board_root.position = Vector2(0, BOARD_Y)
	world_root.add_child(board_root)
	
	boarding_paths_root = Node2D.new()
	boarding_paths_root.name = "BoardingPaths"
	# Ensure it renders below the parking and passengers
	world_root.add_child(boarding_paths_root)
	world_root.move_child(boarding_paths_root, 0)


	platform_bg = load("res://scripts/gameplay/platform_view.gd").new()
	platform_bg.name = "PlatformBackground"
	platform_bg.z_index = -3
	world_root.add_child(platform_bg)

	board_bg = BoardView.new()
	board_bg.name = "BoardBackground"
	board_root.add_child(board_bg)

	vehicle_layer = Node2D.new()
	vehicle_layer.name = "VehicleLayer"
	
	board_root.add_child(vehicle_layer)

	board_effects = Node2D.new()
	board_effects.name = "BoardEffects"
	board_root.add_child(board_effects)

	# 1.2 ParkingRoot
	parking_root = Node2D.new()
	parking_root.name = "ParkingRoot"
	parking_root.position = Vector2(0, PARKING_Y)
	world_root.add_child(parking_root)

	parking_slots_node = Node2D.new()
	parking_slots_node.name = "ParkingSlots"
	parking_slots_node.z_index = -1
	parking_root.add_child(parking_slots_node)

	parked_vehicles_node = Node2D.new()
	parked_vehicles_node.name = "ParkedVehicles"
	parking_root.add_child(parked_vehicles_node)

	# 1.3 PassengerTrack
	passenger_track_root = Node2D.new()
	passenger_track_root.name = "PassengerTrack"
	passenger_track_root.position = Vector2(0, PASSENGER_TRACK_Y)
	world_root.add_child(passenger_track_root)

	passenger_track_bg = Node2D.new()
	passenger_track_bg.name = "PassengerTrackBg"
	passenger_track_bg.z_index = -2
	passenger_track_root.add_child(passenger_track_bg)

	passenger_visuals = Node2D.new()
	passenger_visuals.name = "PassengerVisuals"
	passenger_visuals.y_sort_enabled = true
	passenger_visuals.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	passenger_track_root.add_child(passenger_visuals)

	boarding_effects = Node2D.new()
	boarding_effects.name = "BoardingEffects"
	world_root.add_child(boarding_effects)

	# 1.4 TransitLayer
	transit_layer = Node2D.new()
	transit_layer.name = "TransitLayer"
	world_root.add_child(transit_layer)

	# 1.5 Synchronized 3D Bus Presentation Stage
	stage_3d = CarJamStage3DClass.new()
	stage_3d.name = "Stage3D"
	add_child(stage_3d)
	stage_3d.setup(self)
	if stage_3d.has_background_glb():
		PassengerView.default_render_2d = false
		if _bg_layer != null:
			_bg_layer.visible = false
		if garden_bg != null:
			garden_bg.visible = false
		if platform_bg != null:
			platform_bg.visible = false
		if passenger_track_bg != null:
			passenger_track_bg.visible = false
		if passenger_visuals != null:
			passenger_visuals.child_entered_tree.connect(func(node: Node) -> void:
				if node is PassengerView and not node.has_meta("bg3d_scaled"):
					node.set_meta("bg3d_scaled", true)
					node.scale = Vector2(0.75, 0.75)
					if node.has_method("set_render_2d"):
						node.set_render_2d(false)
			)

	# 2. Camera2D
	camera_2d = Camera2D.new()
	camera_2d.name = "Camera2D"
	camera_2d.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(camera_2d)
	camera_2d.force_update_scroll()

	# 3. HUD
	_build_hud()

func _setup_controller() -> void:
	controller = CarJamController.new()
	controller.name = "CarJamController"
	controller.track_snapshot_provider = Callable(self, "get_runtime_track_snapshot")
	controller.route_prepare_provider = Callable(self, "_prepare_vehicle_route")
	add_child(controller)

	controller.vehicle_dispatch_started.connect(_on_vehicle_dispatch_started)
	controller.vehicle_parked.connect(_on_vehicle_parked)
	controller.vehicle_blocked.connect(_on_vehicle_blocked)
	controller.boarding_started.connect(_on_boarding_started)
	controller.vehicle_filled.connect(_on_vehicle_filled)
	controller.vehicle_departed.connect(_on_vehicle_departed)
	controller.parking_updated.connect(_on_parking_updated)
	controller.parking_full_warning.connect(_show_parking_full_toast)
	controller.queue_updated.connect(_on_queue_updated)
	controller.level_completed.connect(_on_level_completed)
	controller.puzzle_failed.connect(_on_puzzle_failed)
	controller.mystery_revealed.connect(_on_mystery_revealed)
	controller.vip_available_changed.connect(_on_vip_available_changed)
	controller.vip_flight_started.connect(_capture_vip_visible_selection)
	controller.vehicles_jumbled.connect(_on_vehicles_jumbled)
	controller.level_scored.connect(_on_level_scored)

# Feature C: build the VIP booster overlay (Button + Container) and parent it to a
# canvas layer so it floats above the gameplay. Hidden by default — only surfaced
# when the controller's vip_available_changed(true) signal fires.
func _setup_vip_overlay() -> void:
	if vip_overlay != null and is_instance_valid(vip_overlay):
		vip_overlay.queue_free()
	var vip_layer := CanvasLayer.new()
	vip_layer.name = "VIPLayer"
	vip_layer.layer = 25  # Above the gameplay layer; below the pause/result overlays.
	add_child(vip_layer)

	vip_overlay = Control.new()
	vip_overlay.name = "VIPOverlay"
	vip_overlay.set_anchors_preset(Control.PRESET_TOP_WIDE)
	vip_overlay.custom_minimum_size = Vector2(0, 96)
	vip_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vip_layer.add_child(vip_overlay)

	# The VIP button itself is created in _setup_powerup_overlay() in the bottom booster bar.
	# The top-level overlay stays as an invisible state receiver so external signals work cleanly.
	vip_overlay.visible = false

func _is_vip_locked() -> bool:
	# Every level now includes a complimentary VIP use.
	return false

func _shake_vip_lock() -> void:
	if _vip_lock_overlay == null or not is_instance_valid(_vip_lock_overlay):
		return
	var tw := create_tween()
	tw.tween_property(_vip_lock_overlay, "position:x", -4.0, 0.04)
	tw.tween_property(_vip_lock_overlay, "position:x", 4.0, 0.04)
	tw.tween_property(_vip_lock_overlay, "position:x", -2.0, 0.04)
	tw.tween_property(_vip_lock_overlay, "position:x", 2.0, 0.04)
	tw.tween_property(_vip_lock_overlay, "position:x", 0.0, 0.04)

## Free charges belong to the current attempt, purchased charges stay in SaveManager.
func _has_free_booster(key: String) -> bool:
	if controller == null:
		return true
	match key:
		"extra_bay": return controller.is_vip_available()
		"undo": return controller.is_arrange_available()
		"hint": return controller.is_jumble_available()
		_: return false

func _get_available_booster_count(key: String) -> int:
	var sm = get_node_or_null("/root/SaveManager") if is_inside_tree() else null
	var purchased: int = maxi(0, int(sm.get_booster_count(key))) if sm != null else 0
	return purchased + (1 if _has_free_booster(key) else 0)

# Authorization runs after the controller has validated the proposed
# operation, but before any irreversible gameplay state change or signal.
func _authorize_booster(key: String, used_free: bool) -> bool:
	if used_free:
		return true
	var sm = get_node_or_null("/root/SaveManager") if is_inside_tree() else null
	if sm != null and sm.use_booster(key):
		return true
	_show_toast_message("COULD NOT SAVE BOOSTER. TRY AGAIN.")
	return false

func _on_save_boosters_changed(_booster: String, _new_count: int) -> void:
	_refresh_booster_count_badges()

func _refresh_booster_count_badges() -> void:
	if booster_bar == null or not is_instance_valid(booster_bar):
		return
	# Keep inventory internal; show depletion through the existing button art.
	for pair in [[vip_button, "extra_bay"], [arrange_button, "undo"], [jumble_button, "hint"]]:
		var btn: BaseButton = pair[0]
		if is_instance_valid(btn) and (btn != vip_button or not _vip_pending):
			btn.modulate = Color.WHITE if _get_available_booster_count(pair[1]) > 0 else Color(0.55, 0.55, 0.55, 0.75)

const BOOSTER_3D_TILT_SHADER_CODE := """
shader_type canvas_item;
varying vec4 v_mod;
void vertex() {
	v_mod = COLOR;
}
void fragment() {
	float taper = mix(0.89, 1.00, UV.y);
	vec2 w_uv = vec2((UV.x - 0.5) / taper + 0.5, (UV.y - 0.025) / 0.95);
	if (w_uv.x < 0.002 || w_uv.x > 0.998 || w_uv.y < 0.002 || w_uv.y > 0.998) {
		COLOR = vec4(0.0);
	} else {
		vec4 c = texture(TEXTURE, w_uv);
		float top_sheen = smoothstep(0.32, 0.02, w_uv.y) * 0.085;
		float lip_shade = 1.0 - smoothstep(0.86, 1.00, w_uv.y) * 0.11;
		COLOR = vec4((c.rgb + vec3(top_sheen)) * lip_shade * v_mod.rgb, c.a * v_mod.a);
	}
}
"""

var _shared_booster_tilt_mat: ShaderMaterial = null

func _get_booster_tilt_material() -> ShaderMaterial:
	if _shared_booster_tilt_mat == null:
		var sh := Shader.new()
		sh.code = BOOSTER_3D_TILT_SHADER_CODE
		_shared_booster_tilt_mat = ShaderMaterial.new()
		_shared_booster_tilt_mat.shader = sh
	return _shared_booster_tilt_mat

func _update_vip_lock_visual() -> void:
	var locked := _is_vip_locked()
	if _vip_lock_overlay != null and is_instance_valid(_vip_lock_overlay):
		_vip_lock_overlay.visible = locked
		_vip_lock_overlay.position = Vector2.ZERO
	if vip_button != null and is_instance_valid(vip_button):
		var art := vip_button.find_child("ButtonArt", true, false) as TextureRect
		if art != null:
			var target_path: String = PremiumPopup.TEX_BTN_BOOSTER_BASE if locked else PremiumPopup.TEX_BTN_BOOSTER_VIP
			if ResourceLoader.exists(target_path):
				art.texture = load(target_path) as Texture2D
		if booster_bar != null and is_instance_valid(booster_bar):
			var vip_inner_lbl := vip_button.find_child("FeatureLabel", true, false) as Label
			if vip_inner_lbl != null:
				vip_inner_lbl.text = "Level 2" if locked else "VIP"
				vip_inner_lbl.visible = locked # Supplied unlocked artwork already includes its label.
		if locked:
			if _vip_button_tween != null and _vip_button_tween.is_valid():
				_vip_button_tween.kill()
				_vip_button_tween = null
			vip_button.scale = Vector2.ONE
			vip_button.modulate = Color.WHITE
		else:
			if _get_available_booster_count("extra_bay") <= 0:
				vip_button.modulate = Color(0.55, 0.55, 0.55, 0.75)
			else:
				vip_button.modulate = Color.WHITE

func _build_vip_lock_overlay(parent_btn: BaseButton) -> void:
	if _vip_lock_overlay != null and is_instance_valid(_vip_lock_overlay):
		_vip_lock_overlay.queue_free()

	_vip_lock_overlay = Control.new()
	_vip_lock_overlay.name = "VIPLockOverlay"
	_vip_lock_overlay.z_index = 3
	_vip_lock_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vip_lock_overlay.clip_contents = false
	_vip_lock_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lock_host: Node = parent_btn.get_node_or_null("VisualWrap")
	if lock_host == null:
		lock_host = parent_btn
	if lock_host is Control:
		(lock_host as Control).clip_contents = false
	lock_host.add_child(_vip_lock_overlay)

	# Rich darkened 3D metallic padlock protruding ~20% above top edge cleanly above inner "Level 2" label
	var lock_icon := TextureRect.new()
	lock_icon.name = "LockIconSprite"
	lock_icon.texture = load("res://assets/ui/premium_3d/gameplay/vip_lock_icon.png")
	lock_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	lock_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	lock_icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	lock_icon.anchor_left = 0.15
	lock_icon.anchor_right = 0.85
	lock_icon.anchor_top = -0.30
	lock_icon.anchor_bottom = 0.58
	lock_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vip_lock_overlay.add_child(lock_icon)

	_update_vip_lock_visual()

## Handler: controller tells us the VIP booster is available or used. Toggle the overlay.
func _on_vip_available_changed(_available: bool) -> void:
	# Controller signals refer to the free charge; paid stock may remain.
	_vip_pending = false
	_set_vip_button_active_visual(false)
	_refresh_booster_count_badges()


## Set visual pulsing/glow state for the VIP button during bus selection mode.
func _set_vip_button_active_visual(active: bool) -> void:
	if vip_button == null or not is_instance_valid(vip_button):
		return
	if _is_vip_locked():
		if _vip_button_tween != null and _vip_button_tween.is_valid():
			_vip_button_tween.kill()
			_vip_button_tween = null
		vip_button.scale = Vector2.ONE
		vip_button.modulate = Color.WHITE
		return
	if _vip_button_tween != null and _vip_button_tween.is_valid():
		_vip_button_tween.kill()
		_vip_button_tween = null
	if active:
		vip_button.pivot_offset = vip_button.size / 2.0
		_vip_button_tween = create_tween().set_loops()
		_vip_button_tween.tween_property(vip_button, "scale", Vector2(1.14, 1.14), 0.35).set_trans(Tween.TRANS_SINE)
		_vip_button_tween.tween_property(vip_button, "scale", Vector2(1.0, 1.0), 0.35).set_trans(Tween.TRANS_SINE)
		vip_button.modulate = Color(1.3, 1.25, 0.6)
	else:
		vip_button.scale = Vector2.ONE
		if _get_available_booster_count("extra_bay") <= 0:
			vip_button.modulate = Color(0.55, 0.55, 0.55, 0.75)
		else:
			vip_button.modulate = Color.WHITE

func _play_sfx(key: String) -> void:
	if not is_inside_tree() or get_tree() == null or get_tree().root == null:
		return
	var sm = get_tree().root.get_node_or_null("SettingsManager")
	if sm != null and sm.has_method("play_sfx"):
		sm.play_sfx(key)


func _play_haptic(kind: String = "light") -> void:
	if DisplayServer.get_name() == "headless" or not is_inside_tree() or get_tree() == null or get_tree().root == null:
		return
	var gc = get_tree().root.get_node_or_null("GameController")
	if gc == null:
		return
	var method_name := "haptic_%s" % kind
	if gc.has_method(method_name):
		gc.call(method_name)
	elif gc.has_method("haptic_light"):
		gc.haptic_light()


## Handler: player tapped the VIP button.
## Toggles VIP flight selection mode. Player can select ANY bus on the board
## (even physically trapped ones) to fly and place directly in VIP Slot 0.
func _on_vip_button_pressed() -> void:
	if _is_vip_locked():
		_play_sfx("bus_blocked")
		_play_haptic("blocked")
		_show_toast_message("Unlocks at Level 2!")
		_shake_vip_lock()
		return
	if controller == null or controller.state != CarJamController.GameState.PLAYING:
		return
	if _get_available_booster_count("extra_bay") <= 0:
		_play_sfx("bus_blocked")
		_play_haptic("blocked")
		_show_toast_message("OUT OF VIP PASSES!")
		return
	var vip_slot = controller.parking.get_slot(0)
	if vip_slot != null and vip_slot.state != CarJamParkingManager.SlotState.FREE:
		_play_sfx("bus_blocked")
		_play_haptic("blocked")
		_show_toast_message("VIP SLOT OCCUPIED!")
		return

	# Toggle VIP selection mode (click sound already fired cleanly by button press)
	_play_haptic("light")
	_vip_pending = not _vip_pending
	if _vip_pending:
		_set_vip_button_active_visual(true)
		_show_toast_message("TAP ANY BUS TO FLY TO VIP!")
	else:
		_set_vip_button_active_visual(false)

func _handle_vip_bus_pick(vehicle_id: int) -> void:
	if _is_vip_locked():
		_vip_pending = false
		_set_vip_button_active_visual(false)
		return
	var v: VehicleModel = controller.vehicles.get(vehicle_id, null)
	if v == null or v.state != VehicleModel.VehicleState.ON_BOARD:
		var vv: VehicleView = _get_live_vehicle_view(vehicle_id)
		if vv != null and not vv._is_shaking:
			vv.play_blocked_shake()
		return

	# Valid bus selected! Clear selection mode and launch flight!
	_vip_pending = false
	_set_vip_button_active_visual(false)
	_fly_bus_to_vip_slot(vehicle_id)

func _fly_bus_to_vip_slot(vehicle_id: int) -> void:
	if _is_bus_departing or not _active_dispatches.is_empty():
		_on_vehicle_blocked(vehicle_id,-1)
		return
	var vv: VehicleView = _get_live_vehicle_view(vehicle_id)
	if vv == null:
		return

	if _get_available_booster_count("extra_bay") <= 0:
		return
	var used_free := _has_free_booster("extra_bay")
	var ok: bool = controller.try_dispatch_vip(vehicle_id, not used_free, _authorize_booster.bind("extra_bay", used_free))
	if not ok:
		_play_haptic("blocked")
		vv.play_blocked_shake()
		return
	_play_sfx("booster_magic")
	_play_haptic("medium")
	_refresh_booster_count_badges()

	vv.cancel_board_shake()
	vv.is_dispatched = true
	vv.set_arrow_visible(false)
	if vv._touch_area != null:
		vv._touch_area.input_pickable = false

	# Reparent to TransitLayer preserving global position and rotation
	var global_start := vv.global_position
	var global_rot := vv.global_rotation
	var orig_scale := vv.scale
	if vv.get_parent() != null:
		vv.get_parent().remove_child(vv)
	transit_layer.add_child(vv)
	vv.global_position = global_start
	vv.global_rotation = global_rot
	vv.scale = orig_scale
	if vv.get("_base_sprite") != null and vv._base_sprite != null:
		vv._base_sprite.scale = Vector2.ONE
		vv._base_sprite.position = Vector2.ZERO
	vv.z_index = 400

	var target_slot_pos := _get_slot_world_pos(0)
	var slot_rot: float = slot_views[0].rotation if slot_views.size() > 0 else deg_to_rad(-22.0)

	var parked_size: Vector2 = vv.get_unscaled_parked_size()
	var p_scale_mult: float = parking_root.scale.x if parking_root != null else 1.0
	var final_scale: float = _get_parking_bus_scale(vv) * p_scale_mult
	var final_scale_vec := Vector2(final_scale, final_scale)

	var on_land = func():
		_spawn_vip_landing_effects(target_slot_pos)

	var rig = VIPFlyingRigClass.new()
	rig.name = "VIPFlyingRig_%d" % vehicle_id
	if is_instance_valid(stage_3d):
		rig.visual_vehicle = stage_3d.get_bus_3d(vehicle_id)
	transit_layer.add_child(rig)
	rig.start_flight(
		vv,
		vv.position,
		target_slot_pos,
		final_scale_vec,
		slot_rot,
		controller.session_token,
		controller,
		vehicle_id,
		on_land
	)

func _spawn_vip_landing_effects(pos: Vector2) -> void:
	if transit_layer == null:
		return
	var fx := Node2D.new()
	fx.position = pos
	fx.z_index = 380
	transit_layer.add_child(fx)
	var ring_r: float = 10.0
	var ring_alpha: float = 1.0
	var draw_call := func():
		if not is_instance_valid(fx): return
		fx.draw_arc(Vector2.ZERO, ring_r, 0.0, TAU, 32, Color(1.0, 0.84, 0.0, ring_alpha), 3.5, true)
	fx.draw.connect(draw_call)
	var tw := fx.create_tween()
	tw.set_parallel(true)
	tw.tween_method(func(r: float):
		ring_r = r
		if is_instance_valid(fx): fx.queue_redraw()
	, 10.0, 52.0, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(a: float):
		ring_alpha = a
		if is_instance_valid(fx): fx.queue_redraw()
	, 1.0, 0.0, 0.35).set_trans(Tween.TRANS_SINE)
	tw.chain().tween_callback(fx.queue_free)

## Arrange button handler: one-tap intelligent booster. Automatically finds and
## commits the best bus arrangement. Animates moved buses from old to new position.
func _on_arrange_button_pressed() -> void:
	if controller == null or controller.state != CarJamController.GameState.PLAYING:
		return
	if _is_bus_departing or _traffic_has_vip_flight() or not _active_dispatches.is_empty():
		_show_toast_message("WAIT UNTIL TRAFFIC CLEARS")
		return
	if controller._arrange_animating:
		return
	var used_free := _has_free_booster("undo")
	if _get_available_booster_count("undo") <= 0:
		_play_sfx("bus_blocked")
		_play_haptic("blocked")
		_show_toast_message("OUT OF ARRANGE USES!")
		return
	var result: Dictionary = controller.try_arrange_intelligent(true, _authorize_booster.bind("undo", used_free))
	if not result.get("ok", false):
		_play_sfx("bus_blocked")
		_play_haptic("blocked")
		_show_toast_message("NO BETTER ARRANGEMENT FOUND")
		return
	_play_sfx("booster_magic")
	_play_haptic("medium")
	_refresh_booster_count_badges()
	_show_toast_message("BUSES REARRANGED!")
	var moves: Array = result.get("moves", [])
	var lvl: CarJamLevelData = controller.level_data
	var b_size: Vector2i = lvl.board_size if lvl != null else Vector2i(7, 7)
	var pending: Array[int] = []
	var token: int = controller.session_token
	for m in moves:
		if is_instance_valid(vehicle_views.get(m["vehicle_id"])) and controller.vehicles.has(m["vehicle_id"]):
			pending.append(m["vehicle_id"])
	controller._arrange_animating = not pending.is_empty()
	for m in moves:
		var vid: int = m["vehicle_id"]
		if not pending.has(vid):
			continue
		var vm: VehicleModel = controller.vehicles[vid]
		var vv: VehicleView = _get_live_vehicle_view(vid)
		if vv == null:
			pending.erase(vid)
			continue
		vv.cancel_board_shake()
		var center_offset: Vector2 = _calc_footprint_center_offset(vm.footprint)
		var new_pos: Vector2 = _cell_to_board_local(m["new_anchor"], b_size) + center_offset
		vv.play_arrange_move(new_pos, func():
			if not is_instance_valid(controller) or controller.session_token != token:
				return
			pending.erase(vid)
			if pending.is_empty():
				controller._arrange_animating = false
				_sort_vehicle_layer()
				if _traffic_layout_pending:
					_update_layout(_traffic_layout_size)
				controller.check_terminal_states()
		)
	if pending.is_empty():
		_sort_vehicle_layer()
		controller.check_terminal_states()


## Shuffle button handler: changes all ON_BOARD bus colors to alternative colors without adding new colors.
func _on_jumble_button_pressed() -> void:
	if controller == null or controller.state != CarJamController.GameState.PLAYING:
		return
	if controller._arrange_animating or _is_bus_departing or _traffic_has_vip_flight() or not _active_dispatches.is_empty():
		_show_toast_message("WAIT UNTIL TRAFFIC CLEARS")
		return
	var used_free := _has_free_booster("hint")
	if _get_available_booster_count("hint") <= 0:
		_play_sfx("bus_blocked")
		_play_haptic("blocked")
		_show_toast_message("OUT OF SHUFFLE USES!")
		return
	if controller.try_jumble_buses(true, _authorize_booster.bind("hint", used_free)):
		_refresh_booster_count_badges()
		_play_sfx("booster_magic")
		_play_haptic("medium")
		_show_toast_message("BUS COLORS SHUFFLED!")
	else:
		_play_sfx("bus_blocked")
		_play_haptic("blocked")
		# No ON_BOARD buses to permute (e.g. all parked already); surface a toast.
		_show_toast_message("NO DIFFERENT COLORS TO SHUFFLE")

## Handler: controller jumbled bus colors. Updates views and plays bounce pop animation.
func _on_vehicles_jumbled() -> void:
	for vid in controller.vehicles:
		var v = controller.vehicles[vid]
		if v != null and v.state == VehicleModel.VehicleState.ON_BOARD:
			var vv: VehicleView = _get_live_vehicle_view(vid)
			if vv != null:
				vv.set_color(v.color_id)
				vv.play_jumble_pop()

## Pick any PARKED vehicle whose color matches the queue head color (the "stuck"
## bus the VIP booster is designed to free). Falls back to the first PARKED bus
## if no color match exists — useful in degenerate cases.
func _find_stuck_parked_bus() -> int:
	if controller == null or controller.queue == null:
		return -1
	var head_color: String = controller.queue.get_head_color()
	var first_parked: int = -1
	for vid in controller.vehicles:
		var v = controller.vehicles[vid]
		if v == null:
			continue
		if v.state != VehicleModel.VehicleState.PARKED:
			continue
		if first_parked == -1:
			first_parked = int(vid)
		if head_color != "" and v.color_id == head_color:
			return int(vid)
	return first_parked

## Bottom power-up bar: three buttons in a row mirroring the user's gameplay video.
## Arrange: enters "pick a pair" mode (next two bus taps are swapped). Jumble: random-
func _load_current_level() -> void:
	var lvl_num = 1
	var gc = null
	if is_inside_tree() and get_tree() != null and get_tree().root != null:
		gc = get_tree().root.get_node_or_null("GameController")
	if gc:
		lvl_num = gc.current_level_number
	else:
		var sm = get_tree().root.get_node_or_null("SaveManager") if (is_inside_tree() and get_tree() != null and get_tree().root != null) else null
		if sm != null and sm.has_method("get_current_level"):
			lvl_num = sm.get_current_level()

	var lvl: CarJamLevelData = null
	var path = "res://levels/level_%03d.tres" % lvl_num
	if ResourceLoader.exists(path):
		var loaded = ResourceLoader.load(path) as CarJamLevelData
		if loaded != null:
			lvl = loaded.clone()

	if lvl == null:
		push_error("Level resource not found: " + path)
		if ResourceLoader.exists("res://levels/level_001.tres"):
			var loaded_fallback = ResourceLoader.load("res://levels/level_001.tres") as CarJamLevelData
			if loaded_fallback != null:
				lvl = loaded_fallback.clone()
		if lvl == null:
			lvl = CarJamLevelFactory.create_level_1()

	if randomize_bus_positions and not lvl.rea_reconstructed:
		CarJamLevelFactory.randomize_bus_positions(lvl)

	# Generate a unique run ID for this gameplay attempt
	_session_run_id = "%d_%d_%d" % [lvl_num, Time.get_ticks_msec(), randi()]
	_reward_claimed_for_session = false
	_next_pressed = false
	PassengerView.reset_emoji_cadence()
	_track_sprint_pointer = -1

	# Reset result overlay state for this fresh level run.
	_result_outcome = ""
	_is_level_ending = false
	_last_board_pointer_ms = -1000
	_last_board_pointer_pos = Vector2.INF
	_stop_failure_animations()
	_stop_celebration_effects()
	if _victory_popup != null:
		_victory_popup.visible = false
	if _failure_center != null:
		_failure_center.visible = false
	if result_overlay != null:
		result_overlay.visible = false
	_bg_apron_walkway_world = Vector2.ZERO
	if result_btn != null:
		result_btn.visible = false
	if result_retry_btn != null:
		result_retry_btn.visible = false
	if result_home_btn != null:
		result_home_btn.visible = false
	if reward_badge != null:
		reward_badge.visible = false
	if coin_counter_wrapper != null:
		coin_counter_wrapper.visible = false
	if result_subtitle_label != null:
		result_subtitle_label.visible = false
		result_subtitle_label.text = ""
	if _out_of_space_popup != null:
		_out_of_space_popup.stop_effects()
		_out_of_space_popup.visible = false
	if is_instance_valid(top_bar):
		top_bar.visible = true
	if is_inside_tree() and get_tree() != null:
		get_tree().paused = false

	controller.load_level(lvl)
	_setup_visuals(lvl)

func _setup_visuals(lvl: CarJamLevelData) -> void:
	_rea_ground_spacing_ready=false
	if level_title_label != null:
		level_title_label.text = "LEVEL %d" % lvl.level_id
	# Clear previous visuals
	if stage_3d != null:
		stage_3d.clear_buses()
		stage_3d.clear_passengers()
		stage_3d.warm_passenger_colors(lvl.get_total_demand_by_color().keys())
	for v in vehicle_views.values():
		if is_instance_valid(v): v.queue_free()
	vehicle_views.clear()
	if vehicle_layer != null:
		for c in vehicle_layer.get_children():
			if is_instance_valid(c): c.queue_free()

	# Independent compact boards use real transformed escape paths.
	# The whole grid rotates as a unit, not just individual vehicle art.
	if board_root != null:
		board_root.rotation = 0.0 if lvl.level_id == 20 else deg_to_rad(float([0, 0, 14, -14, -18, 0, 12, -12][(lvl.level_id - 1) % 8]))
		board_root.scale = Vector2.ONE
	for c in boarding_effects.get_children():
		c.queue_free()
	for c in transit_layer.get_children():
		c.queue_free()
	_active_dispatches.clear()
	_prepared_routes.clear()
	_traffic_pose_hulls.clear()
	_failed_departure_signature.clear()
	_pending_traffic_taps.clear()
	_traffic_tap_retry_time=0.0
	_retrying_traffic_tap=-1
	_reserved_departure.clear()
	_traffic_layout_pending = false
	_departure_retry_time = 0.0

	for s in slot_views:
		if is_instance_valid(s): s.queue_free()
	slot_views.clear()

	for pid in all_passengers:
		var p = all_passengers[pid]
		if is_instance_valid(p.get("view", null)): p["view"].queue_free()
		var pf = p.get("follower", null)
		if is_instance_valid(pf): pf.queue_free()
	all_passengers.clear()
	circulating_ids.clear()
	_feeder_passengers.clear()
	_pending_feeder_passengers.clear()
	_circulating_rows.clear()
	_circulating_slots.clear()
	_active_visual_passengers.clear()
	_active_boarding_anims.clear()
	_curve_luts.clear()
	_visible_feeder_entries.clear()
	_visible_feeder_stops.clear()
	_feeder_spawn_points.clear()
	_loop_distance_unwrapped = 0.0
	_prev_loop_distance_unwrapped = 0.0
	_feeder_rows.clear()
	_pending_feeder_rows.clear()
	for branch in _triple_feeders:
		var path = branch.get("path")
		if is_instance_valid(path) and path != feeder_track:
			path.queue_free()
	_triple_feeders.clear()
	_feeder_rows_left.clear()
	_feeder_rows_right.clear()
	_pending_feeder_rows_left.clear()
	_pending_feeder_rows_right.clear()
	_lead_feeder_committed = false
	_total_gate_crossings = 0
	_total_boarded_count = 0
	_just_resumed = false
	_departure_queue.clear()
	_is_bus_departing = false
	for t in _tracks:
		if is_instance_valid(t.passenger_track):
			t.passenger_track.queue_free()
		if is_instance_valid(t.feeder_track):
			t.feeder_track.queue_free()
	_tracks.clear()
	if is_instance_valid(passenger_track):
		passenger_track.queue_free()
		passenger_track = null
	if is_instance_valid(feeder_track):
		feeder_track.queue_free()
		feeder_track = null
	if is_instance_valid(feeder_track_left):
		feeder_track_left.queue_free()
		feeder_track_left = null
	if is_instance_valid(feeder_track_right):
		feeder_track_right.queue_free()
		feeder_track_right = null
	
	if is_instance_valid(passenger_track_bg):
		for c in passenger_track_bg.get_children():
			c.queue_free()

	if is_instance_valid(passenger_visuals):
		for c in passenger_visuals.get_children():
			c.queue_free()

	# 1. Board Background
	board_bg.setup(lvl.board_size)

	# 2. Parking Slots
	var slot_spacing := SLOT_SPACING
	var total_span: float = float(lvl.parking_slots_count - 1) * slot_spacing
	var use_3d_bays: bool = (stage_3d != null and stage_3d.has_background_glb())

	for i in lvl.parking_slots_count:
		var slot_view := ParkingSlotView.new()
		slot_view.use_3d_background_bays = use_3d_bays
		var is_unl: bool = controller.parking.is_slot_unlocked(i) if controller and controller.parking else (i >= 1)
		var is_plus: bool = ("plus_slot_ids" in lvl and lvl.plus_slot_ids.has(i))
		var kind: int = CarJamParkingManager.BayKind.PLUS if is_plus else (CarJamParkingManager.BayKind.VIP if i == 0 else CarJamParkingManager.BayKind.REGULAR)
		slot_view.setup(i, is_unl, 0.0, 0.0, kind)
		slot_view.rotation_degrees = -22.0
		slot_view.position = Vector2(-total_span / 2.0 + float(i) * slot_spacing, 0)
		slot_view.plus_tapped.connect(_on_plus_slot_tapped)
		parking_slots_node.add_child(slot_view)
		slot_views.append(slot_view)

	# 3. Vehicles
	var lvl_cell_size: float = _get_current_cell_size()
	for vd in lvl.vehicles:
		var board_bus_scale: float = _get_board_bus_scale() * (0.90 if vd.footprint.size() > 1 else 1.0)
		var vv := VehicleView.new()
		vv.setup(vd.id, vd.code, vd.color_id, vd.direction, vd.capacity, vd.footprint, vd.is_mystery)
		var center_offset = _calc_footprint_center_offset(vd.footprint, lvl_cell_size)
		vv.position = _cell_to_board_local(vd.anchor, lvl.board_size, lvl_cell_size) + center_offset
		vv.scale = Vector2(board_bus_scale, board_bus_scale)
		vv.board_hitbox_cell_size = lvl_cell_size
		vv.board_hitbox_visual_scale = board_bus_scale
		vv.tapped.connect(_on_vehicle_tapped)
		vehicle_layer.add_child(vv)
		if is_instance_valid(vv._touch_area) and vv._touch_area.input_event.is_connected(vv._on_touch_input):
			vv._touch_area.input_event.disconnect(vv._on_touch_input)
		vehicle_views[vd.id] = vv
		if stage_3d != null:
			stage_3d.register_vehicle(vv, lvl.level_id)

	_sort_vehicle_layer()
	# 4. Passenger Queue
	_init_passenger_track()
	_update_layout()
	_update_vip_lock_visual()
	_refresh_booster_count_badges()
	if stage_3d != null and controller != null:
		stage_3d.sync_parking_slots(slot_views, controller.parking)

func _sort_vehicle_layer() -> void:
	if vehicle_layer == null:
		return
	var views: Array[VehicleView] = []
	for i in vehicle_layer.get_child_count():
		var c = vehicle_layer.get_child(i)
		if c is VehicleView:
			views.append(c)
	views.sort_custom(_sort_vehicle_view_y)
	for i in range(views.size()):
		if views[i].get_index() != i:
			vehicle_layer.move_child(views[i], i)

func _get_current_cell_size() -> float:
	var lvl_id: int = 1
	var b_size: Vector2i = Vector2i(5, 5)
	if controller != null and controller.level_data != null:
		lvl_id = controller.level_data.level_id
		b_size = controller.level_data.board_size
	else:
		var gc = get_tree().root.get_node_or_null("GameController") if (is_inside_tree() and get_tree() != null) else null
		if gc != null and "current_level_number" in gc:
			lvl_id = gc.current_level_number
	# Keep authored grid indices and vehicle scale unchanged. A cell pitch
	# smaller than the physical mirrors prevents two adjacent parallel
	# coaches from ever passing. Calibrate only the visual grid spacing.
	var base := 46.0 if lvl_id == 1 else 41.0 # Preserve L1 cell positions when shrinking the models.
	var width := BusVisual3D.parking_model_size(false).x
	var board_scale := _get_board_bus_scale() * 0.90
	if lvl_id >= 3:
		width = maxf(width,BusVisual3D.parking_model_size(true).x)
		if controller != null and controller.level_data != null:
			for vehicle in controller.level_data.vehicles:
				if vehicle.footprint.size() <= 1:
					board_scale = _get_board_bus_scale()
					break
	var physical_width := width*BusVisual3D.BUS_WIDTH_SCALE*CarJamStage3D.CANONICAL_2D_BUS_LENGTH*board_scale/BusVisual3D.GLB_LENGTH
	return maxf(base,ceilf(physical_width+0.6))


func _get_current_cluster_offset() -> Vector2:
	# Cell coordinates already center the authored board rectangle.
	# Do not add the legacy rightward Level 1 offset.
	return Vector2.ZERO

func _get_board_bus_scale() -> float:
	# One canonical size for cars and buses. Capacity-specific dimensions
	# are applied by BusVisual3D; responsive board fit remains independent.
	return 0.9614

func _get_parking_bus_scale(view: VehicleView = null) -> float:
	if stage_3d != null and stage_3d.has_background_glb():
		var use_car := false
		if is_instance_valid(view):
			var visual := stage_3d.get_bus_3d(view.vehicle_id)
			use_car = is_instance_valid(visual) and visual.variant_name == "car"
		var sc := world_root.get_global_transform_with_canvas().get_scale().x if world_root != null else 1.0
		# Car and coach share the same bay fit - no extra shrink for the coach.
		return stage_3d.get_parking_fit_scale(use_car, sc)
	return VehicleView.BUS_VISUAL_SCALE * 0.90 * (0.90 if is_instance_valid(view) and view.vehicle_footprint.size() > 1 else 1.0)

func _calc_footprint_center_offset(footprint: Array[Vector2i], cell_sz: float = -1.0) -> Vector2:
	if footprint.size() <= 1: return Vector2.ZERO
	var c_sz: float = cell_sz if cell_sz > 0.0 else _get_current_cell_size()
	var sum := Vector2.ZERO
	for p in footprint:
		sum += Vector2(p)
	var avg = sum / float(footprint.size())
	return avg * c_sz

func _cell_to_board_local(c: Vector2i, b_size: Vector2i, cell_sz: float = -1.0) -> Vector2:
	var c_sz: float = cell_sz if cell_sz > 0.0 else _get_current_cell_size()
	var lx = float(c.x) - float(b_size.x - 1) / 2.0
	var ly = float(c.y) - float(b_size.y - 1) / 2.0
	var cl_off: Vector2 = _get_current_cluster_offset()
	return Vector2(lx * c_sz, ly * c_sz) + cl_off

func _get_slot_world_pos(slot_id: int) -> Vector2:
	if slot_id >= 0 and slot_id < slot_views.size():
		var p_scale: float = parking_root.scale.x if parking_root != null else 1.0
		return parking_root.position + slot_views[slot_id].position * p_scale
	return parking_root.position if parking_root != null else Vector2(0, PARKING_Y)

## Build the flat per-passenger color sequence from the universal
## PassengerSequence. Returns [] if the universal layer cannot produce a
## valid plan for this level (caller falls back to the legacy RNG
## generator). Output shape mirrors the legacy mixed generator so the
## downstream 4-lane row / feeder logic is unchanged.
##
## The universal layer (scripts/universal/) is the authoritative source
## of color, identity, quantity, sequence, and boarding eligibility.
## This function is the only adapter between that logic and the visual
## track / feeder layout.
func _build_universal_passenger_queue() -> Array[Dictionary]:
	if controller == null or controller.level_data == null:
		return []
	if controller.level_data.rea_reconstructed:
		var authored: Array[Dictionary] = []
		for gid in controller.queue.get_all_groups().size():
			var g := controller.queue.get_all_groups()[gid]
			for i in g.initial_count:
				authored.append({"id": authored.size(), "color_id": g.color_id, "group_id": gid})
		return authored
	var UniversalIntegration = load("res://scripts/universal/level_integration.gd")
	var UniversalSequence = load("res://scripts/universal/passenger_sequence.gd")
	if UniversalIntegration == null or UniversalSequence == null:
		return []
	var lvl = controller.level_data
	var slot_count = controller.parking.get_unlocked_slot_count() if controller.parking != null else 3
	var initial_loop_cap: int = total_loop_slots * NUM_LANES
	var runtime = UniversalIntegration.build_runtime(lvl, initial_loop_cap, slot_count)
	var validation = runtime.get("validation", null)
	if validation == null or not validation.solvable:
		return []
	var seq = runtime["sequence"]
	if seq == null:
		return []
	var out: Array[Dictionary] = []
	for p in seq.all():
		out.append({"id": int(p.id), "color_id": String(p.color), "group_id": int(p.group_id)})
	return out

func _generate_mixed_passenger_sequence(groups: Array[PassengerGroupData]) -> Array[Dictionary]:
	var vehicle_caps: Dictionary = {}
	var total_vehicle_capacity := 0
	if controller != null and controller.level_data != null and controller.level_data.vehicles != null:
		for v in controller.level_data.vehicles:
			vehicle_caps[v.color_id] = vehicle_caps.get(v.color_id, 0) + v.capacity
			total_vehicle_capacity += v.capacity

	var total_counts := {}
	var total_passengers := 0
	var group_rem: Array[int] = []
	for g in groups:
		total_counts[g.color_id] = total_counts.get(g.color_id, 0) + g.initial_count
		total_passengers += g.initial_count
		group_rem.append(g.initial_count)

	# Strictly enforce that total spawned passenger colors match total vehicle capacities
	if total_vehicle_capacity > 0:
		total_counts = vehicle_caps.duplicate()
		total_passengers = total_vehicle_capacity

	var colors: Array[String] = []
	for c in total_counts:
		colors.append(c)

	var rng := RandomNumberGenerator.new()
	var lvl_id: int = 1
	if controller != null and controller.level_data != null:
		lvl_id = controller.level_data.level_id
	rng.seed = 202610 + lvl_id * 100

	var remaining := total_counts.duplicate()
	var result: Array[Dictionary] = []
	var last_color := ""
	var pid := 0

	while pid < total_passengers:
		var candidates: Array[String] = []
		for c in colors:
			if remaining[c] > 0 and c != last_color:
				candidates.append(c)
		if candidates.is_empty():
			for c in colors:
				if remaining[c] > 0:
					candidates.append(c)
		if candidates.is_empty():
			break

		var pick_idx := rng.randi() % candidates.size()
		var chosen := candidates[pick_idx]
		
		# Coherent wave length in rows (2 to 4 rows = 8 to 16 passengers, capped by remaining capacity)
		var max_rows = mini(4, int(ceil(float(remaining[chosen]) / float(NUM_LANES))))
		var chosen_rows = 1
		if max_rows >= 2:
			chosen_rows = 2 + (rng.randi() % (max_rows - 1))
		var wave_count = mini(chosen_rows * NUM_LANES, remaining[chosen])

		for _w in wave_count:
			# Map to the earliest matching group with remaining capacity
			var chosen_gid := 0
			for g_i in groups.size():
				if groups[g_i].color_id == chosen and group_rem[g_i] > 0:
					chosen_gid = g_i
					group_rem[g_i] -= 1
					break

			result.append({"id": pid, "color_id": chosen, "group_id": chosen_gid})
			remaining[chosen] -= 1
			pid += 1

		last_color = chosen

	return result

func _sync_combined_track_state() -> void:
	if is_l2_dual_feeder_mode:
		return
	_circulating_rows.clear()
	_circulating_slots.clear()
	_feeder_rows.clear()
	_pending_feeder_rows.clear()
	var total_freed := 0
	for t in _tracks:
		_circulating_rows.append_array(t.circulating_rows)
		_circulating_slots.append_array(t.circulating_slots)
		_feeder_rows.append_array(t.feeder_rows)
		_pending_feeder_rows.append_array(t.pending_feeder_rows)
		total_freed += t.freed_capacity
	_oval_freed_capacity = total_freed
	if not _tracks.is_empty():
		_loop_distance_unwrapped = _tracks[0].loop_distance_unwrapped
		_prev_loop_distance_unwrapped = _tracks[0].prev_loop_distance_unwrapped
		_lead_feeder_committed = _tracks[0].lead_feeder_committed

func _setup_track_initial_passengers(t: PassengerTrackState, rows: Array[PassengerRow], initial_rows_count: int) -> void:
	var init_count = mini(rows.size(), initial_rows_count)
	var gate_slot_idx: int = int(round(t.gate_prog / t.loop_spacing)) % t.total_loop_slots
	t.loop_distance_unwrapped = (t.gate_prog - float(gate_slot_idx) * t.loop_spacing) - 0.01
	t.prev_loop_distance_unwrapped = t.loop_distance_unwrapped

	for r in range(init_count):
		var row = rows[r]
		row.is_feeder = false
		var s_idx = (gate_slot_idx - r + t.total_loop_slots) % t.total_loop_slots
		var slot_u = t.loop_distance_unwrapped + float(s_idx) * t.loop_spacing
		row.progress = fposmod(slot_u, t.track_len)
		t.circulating_slots[s_idx]["row"] = row

		var pt_info = _get_curve_point_and_normal(t.passenger_track.curve, row.progress, true)
		for p in row.passengers:
			var pv := PassengerView.new()
			pv.setup(p["color_id"], p["id"], p["lane"])
			pv.set_waiting(false)
			pv.set_movement_direction(pt_info["tangent"])
			passenger_visuals.add_child(pv)
			p["view"] = pv
			p["state"] = "CIRCULATING"
			controller.set_passenger_state(p["id"], "CIRCULATING")
			var lpos = _calc_lane_pos(pt_info["pos"], pt_info["normal"], p["lane"])
			pv.position = lpos
			circulating_ids.append(p["id"])
		t.circulating_rows.append(row)
	t.circulating_rows.sort_custom(func(a, b): return a.progress > b.progress)

	# Feeder ramp rows
	for r in range(init_count, rows.size()):
		var row = rows[r]
		var feeder_idx = r - init_count
		var target_f_prog = t.feeder_stop_pos - float(feeder_idx) * ROW_SPACING
		if target_f_prog >= 0.0:
			row.is_feeder = true
			row.progress = target_f_prog
			var f_pt_info = _get_curve_point_and_normal(t.feeder_track.curve, row.progress, false)
			for p in row.passengers:
				var pv := PassengerView.new()
				pv.setup(p["color_id"], p["id"], p["lane"])
				pv.set_waiting(true)
				pv.set_movement_direction(f_pt_info["tangent"])
				passenger_visuals.add_child(pv)
				p["view"] = pv
				p["state"] = "FEEDER"
				controller.set_passenger_state(p["id"], "FEEDER")
				var lpos = _calc_lane_pos(f_pt_info["pos"], f_pt_info["normal"], p["lane"])
				pv.position = lpos
				_feeder_passengers.append(p)
			t.feeder_rows.append(row)
		else:
			row.is_feeder = true
			row.progress = 0.0
			t.pending_feeder_rows.append(row)
			for p in row.passengers:
				p["state"] = "PENDING"
				controller.set_passenger_state(p["id"], "PENDING")
				_pending_feeder_passengers.append(p)

func _init_level2_dual_curved_feeders() -> void:
	_tracks.clear()
	is_l2_dual_feeder_mode = true
	is_dual_track_mode = false
	l2_feeder_state = Level2FeederState.INITIAL_BOTH
	_l2_rows_entered_initial = 0

	current_track_shape_def = TrackShapeDefinitionClass.create_for_level(2)
	var shape_def: RefCounted = current_track_shape_def
	var l2_straight_x: float = L2_STRAIGHT_X
	var l2_r_center: float = shape_def.gateway_center_y
	var oval_curve: Curve2D = shape_def.main_curve

	passenger_track = Path2D.new()
	passenger_track.curve = oval_curve
	passenger_normal_speed = get_effective_normal_speed()

	_platform_start_prog = oval_curve.get_closest_offset(Vector2(l2_straight_x, l2_r_center))
	_platform_end_prog = oval_curve.get_closest_offset(Vector2(-l2_straight_x, l2_r_center))

	_merge_prog_left = shape_def.merge_progs.get("left", 0.0)
	_merge_prog_right = shape_def.merge_progs.get("right", 0.0)
	_merge_prog = _merge_prog_right

	var curve_l: Curve2D = shape_def.feeder_curves.get("left")
	feeder_track_left = Path2D.new()
	feeder_track_left.name = "LeftFeederTrack"
	feeder_track_left.curve = curve_l

	var curve_r: Curve2D = shape_def.feeder_curves.get("right")
	feeder_track_right = Path2D.new()
	feeder_track_right.name = "RightFeederTrack"
	feeder_track_right.curve = curve_r
	feeder_track = feeder_track_right # Backward compatibility

	# Dedicated background track renderer (z_index = -2) so it NEVER occludes passengers.
	# Open/transparent center reveals the continuous beach and ocean background.
	var track_renderer = preload("res://scripts/gameplay/track_renderer.gd").new()
	track_renderer.name = "TrackRenderer"
	track_renderer.track_feeder_mode = "DUAL_CURVED_TOP"
	track_renderer.curve = oval_curve
	track_renderer.track_shape_def = shape_def
	track_renderer.feeder_curve = curve_r
	track_renderer.feeder_curve_left = curve_l
	track_renderer.is_dual_track = false
	track_renderer.straight_x = l2_straight_x
	track_renderer.r_center = l2_r_center
	track_renderer.road_half_width = shape_def.road_half_width
	track_renderer.gateway_half_width = shape_def.gateway_half_width
	track_renderer.z_index = -2
	passenger_track_bg.add_child(track_renderer)

	_waiting_label = Label.new()
	_waiting_label.add_theme_font_size_override("font_size", 20)
	_waiting_label.add_theme_color_override("font_color", Color("94a3b8"))
	_waiting_label.add_theme_color_override("font_outline_color", Color.WHITE)
	_waiting_label.add_theme_constant_override("outline_size", 4)
	_waiting_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_waiting_label.visible = false
	passenger_visuals.add_child(_waiting_label)

	passenger_track_root.add_child(feeder_track_left)
	passenger_track_root.add_child(feeder_track_right)
	passenger_track_root.add_child(passenger_track)

	# Precalculate boarding crossing points for all parking slots
	slot_boarding_points.clear()
	var slot_spacing := SLOT_SPACING
	for i in controller.level_data.parking_slots_count:
		var slot_x: float = slot_views[i].position.x if i < slot_views.size() else (float(i) * slot_spacing)
		var trig_x: float = clampf(slot_x * 0.35, -45.0, 45.0)
		var closest: float = passenger_track.curve.get_closest_offset(Vector2(trig_x, l2_r_center))
		slot_boarding_points[i] = closest

	_last_board_landing_time = 0.0
	_oval_freed_capacity = 0
	_vehicle_incoming_runners.clear()
	_runner_spawn_timer = 0.0
	all_passengers.clear()
	circulating_ids.clear()
	_feeder_passengers.clear()
	_pending_feeder_passengers.clear()
	_circulating_rows.clear()
	_circulating_slots.clear()
	_active_visual_passengers.clear()
	_active_boarding_anims.clear()
	_curve_luts.clear()
	_loop_distance_unwrapped = 0.0
	_prev_loop_distance_unwrapped = 0.0
	_feeder_rows.clear()
	_pending_feeder_rows.clear()
	_feeder_rows_left.clear()
	_feeder_rows_right.clear()
	_pending_feeder_rows_left.clear()
	_pending_feeder_rows_right.clear()
	_total_gate_crossings = 0
	_total_boarded_count = 0
	_just_resumed = false
	_departure_queue.clear()
	_is_bus_departing = false

	# Passenger queue sequence (480 passengers)
	var all_queue_p: Array[Dictionary] = _build_universal_passenger_queue()
	if all_queue_p.is_empty():
		all_queue_p = _generate_mixed_passenger_sequence(controller.queue.get_all_groups())

	var total_rows = int(ceil(float(all_queue_p.size()) / float(NUM_LANES)))
	var all_rows: Array[PassengerRow] = []
	for r in total_rows:
		var row = PassengerRow.new()
		row.row_id = r
		for k in NUM_LANES:
			var idx = r * NUM_LANES + k
			if idx < all_queue_p.size():
				var p_info = all_queue_p[idx]
				var p_obj = {
					"id": p_info["id"],
					"color_id": p_info["color_id"],
					"group_id": p_info.get("group_id", 0),
					"lane": k,
					"view": null,
					"state": "PENDING"
				}
				row.passengers.append(p_obj)
				all_passengers[p_obj["id"]] = p_obj
		all_rows.append(row)

	controller.register_passengers(all_queue_p)

	var track_len = passenger_track.curve.get_baked_length()
	total_loop_slots = current_track_shape_def.total_loop_slots if current_track_shape_def != null else 12
	total_loop_slots = CarJamStage3D.reference_row_budget(current_track_shape_def, all_rows.size())
	current_track_shape_def.total_loop_slots = total_loop_slots
	var loop_spacing: float = track_len / float(total_loop_slots)
	var gate_prog: float = passenger_track.curve.get_closest_offset(Vector2(0, l2_r_center))

	_circulating_slots.clear()
	for s_i in range(total_loop_slots):
		_circulating_slots.append({"index": s_i, "row": null})

	var is_headless := (DisplayServer.get_name() == "headless")
	var use_entrance := (enable_entrance_parade and not is_headless) or force_entrance_parade

	if not use_entrance:
		# Immediate uniform population for headless tests / fast start
		var gate_slot_idx: int = int(round(gate_prog / loop_spacing)) % total_loop_slots
		_loop_distance_unwrapped = (gate_prog - float(gate_slot_idx) * loop_spacing) - 0.01
		_prev_loop_distance_unwrapped = _loop_distance_unwrapped
		for r in range(mini(total_loop_slots, all_rows.size())):
			var row = all_rows[r]
			row.is_feeder = false
			var s_idx = (gate_slot_idx - r + total_loop_slots) % total_loop_slots
			var slot_u = _loop_distance_unwrapped + float(s_idx) * loop_spacing
			row.progress = fposmod(slot_u, track_len)
			_circulating_slots[s_idx]["row"] = row
			_circulating_rows.append(row)

			var pt_info = _get_curve_point_and_normal(passenger_track.curve, row.progress, true)
			for p in row.passengers:
				var pv := PassengerView.new()
				pv.setup(p["color_id"], p["id"], p["lane"])
				passenger_visuals.add_child(pv)
				p["view"] = pv
				p["state"] = "CIRCULATING"
				controller.set_passenger_state(p["id"], "CIRCULATING")
				var lpos = _calc_lane_pos(pt_info["pos"], pt_info["normal"], p["lane"])
				pv.position = lpos
				pv.set_movement_direction(pt_info["tangent"])
				pv.set_waiting(false)
				all_passengers[p["id"]] = p
				circulating_ids.append(p["id"])

		# Remaining rows: distribute alternately between Left and Right feeder queues
		for r in range(total_loop_slots, all_rows.size()):
			var row = all_rows[r]
			row.is_feeder = true
			row.progress = 0.0
			for p in row.passengers:
				p["state"] = "PENDING"
				controller.set_passenger_state(p["id"], "PENDING")
				_pending_feeder_passengers.append(p)
			if (r - total_loop_slots) % 2 == 0:
				_pending_feeder_rows_left.append(row)
			else:
				_pending_feeder_rows_right.append(row)

		if not _pending_feeder_rows_left.is_empty():
			l2_feeder_state = Level2FeederState.LEFT_ONLY
		elif not _pending_feeder_rows_right.is_empty():
			l2_feeder_state = Level2FeederState.RIGHT_ONLY
		else:
			l2_feeder_state = Level2FeederState.COMPLETE
		_l2_rows_entered_initial = total_loop_slots
		_entrance_active = false
		_oval_freed_capacity = 0
	else:
		# VISUAL ENTRANCE PARADE (Streaming from Feeder Start):
		# Circular track starts completely empty (0 circulating rows).
		# Left and Right feeder ramps are populated with queues rushing into the loop.
		var f_len_l = curve_l.get_baked_length()
		var f_len_r = curve_r.get_baked_length()
		var stop_l = current_track_shape_def.feeder_stop_positions.get("left", f_len_l - 44.0) if current_track_shape_def != null else (f_len_l - 44.0)
		var stop_r = current_track_shape_def.feeder_stop_positions.get("right", f_len_r - 44.0) if current_track_shape_def != null else (f_len_r - 44.0)
		for r in range(all_rows.size()):
			var row = all_rows[r]
			row.is_feeder = true
			var is_left: bool = (r % 2 == 0)
			var feeder_idx = int(r / 2)
			var curve: Curve2D = curve_l if is_left else curve_r
			var stop_pos: float = stop_l if is_left else stop_r
			var target_prog = stop_pos - float(feeder_idx) * ROW_SPACING
			if target_prog >= 0.0:
				row.progress = target_prog
				var f_pt_info = _get_curve_point_and_normal(curve, row.progress, false)
				for p in row.passengers:
					var pv := PassengerView.new()
					pv.setup(p["color_id"], p["id"], p["lane"])
					pv.set_waiting(false)
					pv.set_movement_direction(f_pt_info["tangent"])
					passenger_visuals.add_child(pv)
					p["view"] = pv
					p["state"] = "FEEDER"
					controller.set_passenger_state(p["id"], "FEEDER")
					var lpos = _calc_lane_pos(f_pt_info["pos"], f_pt_info["normal"], p["lane"])
					pv.position = lpos
					all_passengers[p["id"]] = p
					_feeder_passengers.append(p)
				if is_left:
					_feeder_rows_left.append(row)
				else:
					_feeder_rows_right.append(row)
			else:
				row.progress = 0.0
				for p in row.passengers:
					p["state"] = "PENDING"
					controller.set_passenger_state(p["id"], "PENDING")
					all_passengers[p["id"]] = p
					_pending_feeder_passengers.append(p)
				if is_left:
					_pending_feeder_rows_left.append(row)
				else:
					_pending_feeder_rows_right.append(row)

		_entrance_active = true
		_entrance_delay_timer = 0.0
		_entrance_spawn_quota = total_loop_slots
		l2_feeder_state = Level2FeederState.INITIAL_BOTH
		_l2_rows_entered_initial = 0
		_loop_distance_unwrapped = -0.01
		_prev_loop_distance_unwrapped = -0.01

	var t0 := PassengerTrackState.new()
	t0.track_id = 0
	t0.name = "MainTrack"
	t0.passenger_track = passenger_track
	t0.feeder_track = feeder_track_right
	t0.track_len = track_len
	t0.feeder_len = curve_r.get_baked_length()
	t0.total_loop_slots = total_loop_slots
	t0.loop_spacing = loop_spacing
	t0.gate_prog = gate_prog
	t0.merge_prog = _merge_prog_right
	t0.feeder_stop_pos = shape_def.feeder_stop_positions.get("right", t0.feeder_len - 44.0) if shape_def != null else (t0.feeder_len - 44.0)
	t0.circulating_slots = _circulating_slots
	t0.circulating_rows = _circulating_rows
	t0.feeder_rows = _feeder_rows
	t0.pending_feeder_rows = _pending_feeder_rows
	t0.loop_distance_unwrapped = _loop_distance_unwrapped
	t0.prev_loop_distance_unwrapped = _prev_loop_distance_unwrapped
	t0.slot_boarding_points = slot_boarding_points
	_tracks = [t0]

func _create_standard_oval_curve(sx: float, rc: float, h: float) -> Curve2D:
	var oval_curve := Curve2D.new()
	oval_curve.bake_interval = 1.0
	oval_curve.add_point(Vector2(sx + rc, 0), Vector2(0, -h), Vector2(0, h))
	oval_curve.add_point(Vector2(sx, rc), Vector2(h, 0), Vector2.ZERO)
	oval_curve.add_point(Vector2(-sx, rc), Vector2.ZERO, Vector2(-h, 0))
	oval_curve.add_point(Vector2(-(sx + rc), 0), Vector2(0, h), Vector2(0, -h))
	oval_curve.add_point(Vector2(-sx, -rc), Vector2(-h, 0), Vector2.ZERO)
	oval_curve.add_point(Vector2(sx, -rc), Vector2.ZERO, Vector2(h, 0))
	oval_curve.add_point(Vector2(sx + rc, 0), Vector2(0, -h), Vector2(0, h))
	return oval_curve

func _init_passenger_track() -> void:
	var lvl_id: int = 1
	if controller != null and controller.level_data != null:
		lvl_id = controller.level_data.level_id
	else:
		var gc = get_tree().root.get_node_or_null("GameController") if (is_inside_tree() and get_tree() != null) else null
		if gc != null and "current_level_number" in gc:
			lvl_id = gc.current_level_number
	match lvl_id:
		1:
			_init_level1_single_right_feeder()
		2:
			_init_level2_dual_curved_feeders()
		3:
			_init_level3_single_left_feeder()
		4:
			_init_level4_dual_horizontal_feeders()
		_:
			if lvl_id >= 7 and TrackShapeDefinitionClass.feeder_count_for_level(lvl_id) != 2:
				_init_level3_single_left_feeder(lvl_id)
			else:
				_init_level5_dual_feeders()
	_rebuild_curve_luts()
	if stage_3d != null and stage_3d.has_background_glb() and current_track_shape_def != null:
		stage_3d.set_track_shape_for_level(current_track_shape_def)

func _init_level1_single_right_feeder() -> void:
	is_dual_track_mode = false
	is_l2_dual_feeder_mode = false

	current_track_shape_def = TrackShapeDefinitionClass.create_for_level(1)
	var shape_def: RefCounted = current_track_shape_def

	passenger_track = Path2D.new()
	passenger_track.curve = shape_def.main_curve
	passenger_normal_speed = get_effective_normal_speed()

	var curve_main: Curve2D = shape_def.feeder_curves.get("main")
	feeder_track = Path2D.new()
	feeder_track.name = "FeederTrack"
	feeder_track.curve = curve_main

	_platform_start_prog = shape_def.main_curve.get_closest_offset(Vector2(45.0, shape_def.gateway_center_y))
	_platform_end_prog = shape_def.main_curve.get_closest_offset(Vector2(-45.0, shape_def.gateway_center_y))
	_merge_prog = shape_def.merge_progs.get("main", 0.0)

	var track_renderer = preload("res://scripts/gameplay/track_renderer.gd").new()
	track_renderer.name = "TrackRenderer"
	track_renderer.track_feeder_mode = "SINGLE_RIGHT"
	track_renderer.curve = shape_def.main_curve
	track_renderer.track_shape_def = shape_def
	track_renderer.feeder_curve = curve_main
	track_renderer.is_dual_track = false
	track_renderer.straight_x = 0.0
	track_renderer.r_center = shape_def.gateway_center_y
	track_renderer.road_half_width = shape_def.road_half_width
	track_renderer.gateway_half_width = shape_def.gateway_half_width
	track_renderer.plat_top_local = shape_def.plat_top_local
	track_renderer.z_index = -2
	passenger_track_bg.add_child(track_renderer)

	_waiting_label = Label.new()
	_waiting_label.add_theme_font_size_override("font_size", 20)
	_waiting_label.add_theme_color_override("font_color", Color("94a3b8"))
	_waiting_label.add_theme_color_override("font_outline_color", Color.WHITE)
	_waiting_label.add_theme_constant_override("outline_size", 4)
	_waiting_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_waiting_label.visible = false
	passenger_visuals.add_child(_waiting_label)

	passenger_track_root.add_child(feeder_track)
	passenger_track_root.add_child(passenger_track)

	# Precalculate boarding crossing points for all parking slots
	slot_boarding_points.clear()
	var slot_spacing := SLOT_SPACING
	var total_span: float = float(controller.level_data.parking_slots_count - 1) * slot_spacing
	for i in controller.level_data.parking_slots_count:
		var slot_x: float = slot_views[i].position.x if i < slot_views.size() else (-total_span / 2.0 + float(i) * slot_spacing)
		var trig_x: float = clampf(slot_x * 0.35, -45.0, 45.0)
		var closest: float = passenger_track.curve.get_closest_offset(Vector2(trig_x, shape_def.gateway_center_y))
		slot_boarding_points[i] = closest

	_last_board_landing_time = 0.0
	_oval_freed_capacity = 0
	_vehicle_incoming_runners.clear()
	_runner_spawn_timer = 0.0
	all_passengers.clear()
	circulating_ids.clear()
	_feeder_passengers.clear()
	_pending_feeder_passengers.clear()
	_circulating_rows.clear()
	_circulating_slots.clear()
	_active_visual_passengers.clear()
	_active_boarding_anims.clear()
	_curve_luts.clear()
	_loop_distance_unwrapped = 0.0
	_prev_loop_distance_unwrapped = 0.0
	_feeder_rows.clear()
	_pending_feeder_rows.clear()
	_lead_feeder_committed = false
	_total_gate_crossings = 0
	_total_boarded_count = 0
	_just_resumed = false
	_departure_queue.clear()
	_is_bus_departing = false

	# Passenger queue sequence
	var all_queue_p: Array[Dictionary] = []
	if controller != null and controller.level_data != null and controller.level_data.level_id == 1 and not controller.level_data.rea_reconstructed:
		# Preserve the original entrance colour order, but use authored group
		# counts and append any new groups so runtime demand never goes stale.
		var groups: Array[PassengerGroupData] = controller.queue.get_all_groups()
		var order: Array[int] = [2, 1, 0, 3, 4, 5]
		for gid in groups.size():
			if not order.has(gid):
				order.append(gid)
		var pid := 0
		for gid in order:
			if gid >= groups.size():
				continue
			var group := groups[gid]
			for _k in group.initial_count:
				all_queue_p.append({"id": pid, "color_id": group.color_id, "group_id": gid})
				pid += 1
	else:
		all_queue_p = _build_universal_passenger_queue()
		if all_queue_p.is_empty():
			all_queue_p = _generate_mixed_passenger_sequence(controller.queue.get_all_groups())

	var total_rows = int(ceil(float(all_queue_p.size()) / float(NUM_LANES)))
	var all_rows: Array[PassengerRow] = []
	for r in total_rows:
		var row = PassengerRow.new()
		row.row_id = r
		for k in NUM_LANES:
			var idx = r * NUM_LANES + k
			if idx < all_queue_p.size():
				var p_info = all_queue_p[idx]
				var p_obj = {
					"id": p_info["id"],
					"color_id": p_info["color_id"],
					"group_id": p_info.get("group_id", 0),
					"lane": k,
					"view": null,
					"state": "PENDING"
				}
				row.passengers.append(p_obj)
				all_passengers[p_obj["id"]] = p_obj
		all_rows.append(row)

	controller.register_passengers(all_queue_p)

	# Main circular track starts packed with 16 rows evenly spaced
	shape_def = current_track_shape_def
	total_loop_slots = shape_def.total_loop_slots if shape_def != null else 16
	total_loop_slots = CarJamStage3D.reference_row_budget(current_track_shape_def, all_rows.size())
	current_track_shape_def.total_loop_slots = total_loop_slots
	var track_len = passenger_track.curve.get_baked_length()
	var initial_rows_count = mini(all_rows.size(), total_loop_slots)
	var gate_prog: float = shape_def.gate_prog if shape_def != null else passenger_track.curve.get_closest_offset(Vector2(0, 54.0))

	_circulating_slots.clear()
	for s_i in range(total_loop_slots):
		_circulating_slots.append({"index": s_i, "row": null})

	var is_headless := (DisplayServer.get_name() == "headless")
	var use_entrance := (enable_entrance_parade and not is_headless) or force_entrance_parade

	if not use_entrance:
		# Immediate population for headless test suite
		# Equal uniform spacing for all rows on loop so no uneven gap exists anywhere
		var loop_spacing: float = track_len / float(total_loop_slots)
		var gate_slot_idx: int = int(round(gate_prog / loop_spacing)) % total_loop_slots
		_loop_distance_unwrapped = (gate_prog - float(gate_slot_idx) * loop_spacing) - 0.01
		_prev_loop_distance_unwrapped = _loop_distance_unwrapped
		for r in range(initial_rows_count):
			var row = all_rows[r]
			row.is_feeder = false
			var s_idx = (gate_slot_idx - r + total_loop_slots) % total_loop_slots
			var slot_u = _loop_distance_unwrapped + float(s_idx) * loop_spacing
			row.progress = fposmod(slot_u, track_len)
			_circulating_slots[s_idx]["row"] = row
			
			var pt_info = _get_curve_point_and_normal(passenger_track.curve, row.progress, true)
			for p in row.passengers:
				var pv := PassengerView.new()
				pv.setup(p["color_id"], p["id"], p["lane"])
				pv.set_waiting(false)
				pv.set_movement_direction(pt_info["tangent"])
				passenger_visuals.add_child(pv)
				p["view"] = pv
				p["state"] = "CIRCULATING"
				controller.set_passenger_state(p["id"], "CIRCULATING")
				var lpos = _calc_lane_pos(pt_info["pos"], pt_info["normal"], p["lane"])
				pv.position = lpos
				circulating_ids.append(p["id"])
			_circulating_rows.append(row)
		_circulating_rows.sort_custom(func(a, b): return a.progress > b.progress)

		# Remaining rows form a separate dense waiting queue on feeder ramp
		var f_len = feeder_track.curve.get_baked_length()
		var feeder_stop_pos: float = shape_def.feeder_stop_positions.get("main", f_len - 72.0) if shape_def != null else (f_len - 72.0)
		for r in range(initial_rows_count, all_rows.size()):
			var row = all_rows[r]
			var feeder_idx = r - initial_rows_count
			var target_f_prog = feeder_stop_pos - float(feeder_idx) * ROW_SPACING
			if target_f_prog >= 0.0:
				row.is_feeder = true
				row.progress = target_f_prog
				var f_pt_info = _get_curve_point_and_normal(feeder_track.curve, row.progress, false)
				for p in row.passengers:
					var pv := PassengerView.new()
					pv.setup(p["color_id"], p["id"], p["lane"])
					pv.set_waiting(true)
					pv.set_movement_direction(f_pt_info["tangent"])
					passenger_visuals.add_child(pv)
					p["view"] = pv
					p["state"] = "FEEDER"
					controller.set_passenger_state(p["id"], "FEEDER")
					var lpos = _calc_lane_pos(f_pt_info["pos"], f_pt_info["normal"], p["lane"])
					pv.position = lpos
					_feeder_passengers.append(p)
				_feeder_rows.append(row)
			else:
				row.is_feeder = true
				row.progress = 0.0
				_pending_feeder_rows.append(row)
				for p in row.passengers:
					p["state"] = "PENDING"
					controller.set_passenger_state(p["id"], "PENDING")
					_pending_feeder_passengers.append(p)
	else:
		# VISUAL ENTRANCE PARADE (Streaming from Feeder Start):
		# Circular track starts completely empty (0 circulating rows).
		# Feeder ramp is populated with rows rushing into the loop from start.
		_entrance_active = true
		_entrance_delay_timer = 0.0
		_entrance_spawn_quota = initial_rows_count
		_oval_freed_capacity = initial_rows_count * NUM_LANES
		_loop_distance_unwrapped = -0.01
		_prev_loop_distance_unwrapped = -0.01
		var f_len = feeder_track.curve.get_baked_length()
		var feeder_stop_pos: float = shape_def.feeder_stop_positions.get("main", f_len - 65.0) if shape_def != null else (f_len - 65.0)
		for r in range(all_rows.size()):
			var row = all_rows[r]
			var target_f_prog = feeder_stop_pos - float(r) * ROW_SPACING
			if target_f_prog >= 0.0:
				row.is_feeder = true
				row.progress = target_f_prog
				var f_pt_info = _get_curve_point_and_normal(feeder_track.curve, row.progress, false)
				for p in row.passengers:
					var pv := PassengerView.new()
					pv.setup(p["color_id"], p["id"], p["lane"])
					pv.set_waiting(false)
					pv.set_movement_direction(f_pt_info["tangent"])
					passenger_visuals.add_child(pv)
					p["view"] = pv
					p["state"] = "FEEDER"
					controller.set_passenger_state(p["id"], "FEEDER")
					var lpos = _calc_lane_pos(f_pt_info["pos"], f_pt_info["normal"], p["lane"])
					pv.position = lpos
					all_passengers[p["id"]] = p
					_feeder_passengers.append(p)
				_feeder_rows.append(row)
			else:
				row.is_feeder = true
				row.progress = 0.0
				_pending_feeder_rows.append(row)
				for p in row.passengers:
					p["state"] = "PENDING"
					controller.set_passenger_state(p["id"], "PENDING")
					all_passengers[p["id"]] = p
					_pending_feeder_passengers.append(p)

	var t0 := PassengerTrackState.new()
	t0.track_id = 0
	t0.name = "MainTrack"
	t0.passenger_track = passenger_track
	t0.feeder_track = feeder_track
	t0.track_len = track_len
	t0.feeder_len = feeder_track.curve.get_baked_length()
	t0.total_loop_slots = total_loop_slots
	t0.loop_spacing = track_len / float(total_loop_slots)
	t0.gate_prog = gate_prog
	t0.merge_prog = _merge_prog
	t0.feeder_stop_pos = shape_def.feeder_stop_positions.get("main", t0.feeder_len - 72.0) if shape_def != null else (t0.feeder_len - 72.0)
	t0.circulating_slots = _circulating_slots
	t0.circulating_rows = _circulating_rows
	t0.feeder_rows = _feeder_rows
	t0.pending_feeder_rows = _pending_feeder_rows
	t0.loop_distance_unwrapped = _loop_distance_unwrapped
	t0.prev_loop_distance_unwrapped = _prev_loop_distance_unwrapped
	t0.slot_boarding_points = slot_boarding_points
	_tracks = [t0]

func _init_level3_single_left_feeder(lvl_id: int = 3) -> void:
	_tracks.clear()
	is_l2_dual_feeder_mode = false
	is_dual_track_mode = false

	current_track_shape_def = TrackShapeDefinitionClass.create_for_level(lvl_id)
	var shape_def: RefCounted = current_track_shape_def
	passenger_track = Path2D.new()
	passenger_track.curve = shape_def.main_curve
	passenger_normal_speed = get_effective_normal_speed()

	_platform_start_prog = shape_def.main_curve.get_closest_offset(Vector2(68.0, 52.0))
	_platform_end_prog = shape_def.main_curve.get_closest_offset(Vector2(-68.0, 52.0))
	_merge_prog = shape_def.merge_progs.get("left", 0.0)
	_merge_prog_left = _merge_prog
	_merge_prog_right = _merge_prog

	var curve_l: Curve2D = shape_def.feeder_curves.get("left")
	if lvl_id >= 7:
		shape_def.feeder_stop_positions["main"] = shape_def.feeder_stop_positions["left"]

	feeder_track = Path2D.new()
	feeder_track.name = "FeederTrack"
	feeder_track.curve = curve_l
	feeder_track_left = feeder_track
	feeder_track_right = null

	var track_renderer = preload("res://scripts/gameplay/track_renderer.gd").new()
	track_renderer.name = "TrackRenderer"
	track_renderer.track_feeder_mode = "SINGLE_LEFT"
	track_renderer.curve = shape_def.main_curve
	track_renderer.track_shape_def = shape_def
	track_renderer.feeder_curve = null
	track_renderer.feeder_curve_left = curve_l
	track_renderer.is_dual_track = false
	track_renderer.straight_x = L2_STRAIGHT_X
	track_renderer.r_center = shape_def.gateway_center_y
	track_renderer.road_half_width = shape_def.road_half_width
	track_renderer.gateway_half_width = shape_def.gateway_half_width
	track_renderer.z_index = -2
	passenger_track_bg.add_child(track_renderer)

	_waiting_label = Label.new()
	_waiting_label.add_theme_font_size_override("font_size", 20)
	_waiting_label.add_theme_color_override("font_color", Color("94a3b8"))
	_waiting_label.add_theme_color_override("font_outline_color", Color.WHITE)
	_waiting_label.add_theme_constant_override("outline_size", 4)
	_waiting_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_waiting_label.visible = false
	passenger_visuals.add_child(_waiting_label)

	passenger_track_root.add_child(feeder_track)
	passenger_track_root.add_child(passenger_track)

	slot_boarding_points.clear()
	var slot_spacing := SLOT_SPACING
	for i in controller.level_data.parking_slots_count:
		var slot_x: float = slot_views[i].position.x if i < slot_views.size() else (float(i) * slot_spacing)
		var trig_x: float = clampf(slot_x * 0.35, -45.0, 45.0)
		var closest: float = passenger_track.curve.get_closest_offset(Vector2(trig_x, shape_def.gateway_center_y))
		slot_boarding_points[i] = closest

	_last_board_landing_time = 0.0
	_oval_freed_capacity = 0
	_vehicle_incoming_runners.clear()
	_runner_spawn_timer = 0.0
	all_passengers.clear()
	circulating_ids.clear()
	_feeder_passengers.clear()
	_pending_feeder_passengers.clear()
	_circulating_rows.clear()
	_circulating_slots.clear()
	_active_visual_passengers.clear()
	_active_boarding_anims.clear()
	_curve_luts.clear()
	_loop_distance_unwrapped = 0.0
	_prev_loop_distance_unwrapped = 0.0
	_feeder_rows.clear()
	_pending_feeder_rows.clear()
	_feeder_rows_left.clear()
	_feeder_rows_right.clear()
	_pending_feeder_rows_left.clear()
	_pending_feeder_rows_right.clear()
	_total_gate_crossings = 0
	_total_boarded_count = 0
	_just_resumed = false
	_departure_queue.clear()
	_is_bus_departing = false

	var all_queue_p: Array[Dictionary] = _build_universal_passenger_queue()
	if all_queue_p.is_empty():
		all_queue_p = _generate_mixed_passenger_sequence(controller.queue.get_all_groups())

	var total_rows = int(ceil(float(all_queue_p.size()) / float(NUM_LANES)))
	var all_rows: Array[PassengerRow] = []
	for r in total_rows:
		var row = PassengerRow.new()
		row.row_id = r
		for k in NUM_LANES:
			var idx = r * NUM_LANES + k
			if idx < all_queue_p.size():
				var p_info = all_queue_p[idx]
				var p_obj = {
					"id": p_info["id"],
					"color_id": p_info["color_id"],
					"group_id": p_info.get("group_id", 0),
					"lane": k,
					"view": null,
					"state": "PENDING"
				}
				row.passengers.append(p_obj)
				all_passengers[p_obj["id"]] = p_obj
		all_rows.append(row)

	controller.register_passengers(all_queue_p)

	total_loop_slots = shape_def.total_loop_slots
	total_loop_slots = CarJamStage3D.reference_row_budget(current_track_shape_def, all_rows.size())
	current_track_shape_def.total_loop_slots = total_loop_slots
	if lvl_id >= 7 and not controller.level_data.rea_reconstructed:
		var reordered: Array[PassengerRow] = []
		var head_count := mini(total_loop_slots, all_rows.size())
		for i in head_count:
			reordered.append(all_rows[i])
		for parity in 2:
			for i in range(head_count + parity,all_rows.size(),2):
				reordered.append(all_rows[i])
		all_rows = reordered
		for i in all_rows.size():
			all_rows[i].row_id=i
	var track_len = passenger_track.curve.get_baked_length()
	var initial_rows_count = mini(all_rows.size(), total_loop_slots)
	var loop_spacing: float = track_len / float(total_loop_slots)
	var gate_prog: float = shape_def.gate_prog

	_circulating_slots.clear()
	for s_i in range(total_loop_slots):
		_circulating_slots.append({"index": s_i, "row": null})

	var is_headless := (DisplayServer.get_name() == "headless")
	var use_entrance := (enable_entrance_parade and not is_headless) or force_entrance_parade

	if not use_entrance:
		var gate_slot_idx: int = int(round(gate_prog / loop_spacing)) % total_loop_slots
		_loop_distance_unwrapped = (gate_prog - float(gate_slot_idx) * loop_spacing) - 0.01
		_prev_loop_distance_unwrapped = _loop_distance_unwrapped
		for r in range(initial_rows_count):
			var row = all_rows[r]
			row.is_feeder = false
			var s_idx = (gate_slot_idx - r + total_loop_slots) % total_loop_slots
			var slot_u = _loop_distance_unwrapped + float(s_idx) * loop_spacing
			row.progress = fposmod(slot_u, track_len)
			_circulating_slots[s_idx]["row"] = row

			var pt_info = _get_curve_point_and_normal(passenger_track.curve, row.progress, true)
			for p in row.passengers:
				var pv := PassengerView.new()
				pv.setup(p["color_id"], p["id"], p["lane"])
				pv.set_waiting(false)
				pv.set_movement_direction(pt_info["tangent"])
				passenger_visuals.add_child(pv)
				p["view"] = pv
				p["state"] = "CIRCULATING"
				controller.set_passenger_state(p["id"], "CIRCULATING")
				var lpos = _calc_lane_pos(pt_info["pos"], pt_info["normal"], p["lane"])
				pv.position = lpos
				circulating_ids.append(p["id"])
			_circulating_rows.append(row)
		_circulating_rows.sort_custom(func(a, b): return a.progress > b.progress)

		var f_len = feeder_track.curve.get_baked_length()
		var feeder_stop_pos: float = shape_def.feeder_stop_positions.get("main", f_len - 65.0) if shape_def != null else (f_len - 65.0)
		for r in range(initial_rows_count, all_rows.size()):
			var row = all_rows[r]
			var feeder_idx = r - initial_rows_count
			var target_f_prog = feeder_stop_pos - float(feeder_idx) * ROW_SPACING
			if target_f_prog >= 0.0:
				row.is_feeder = true
				row.progress = target_f_prog
				var f_pt_info = _get_curve_point_and_normal(feeder_track.curve, row.progress, false)
				for p in row.passengers:
					var pv := PassengerView.new()
					pv.setup(p["color_id"], p["id"], p["lane"])
					pv.set_waiting(true)
					pv.set_movement_direction(f_pt_info["tangent"])
					passenger_visuals.add_child(pv)
					p["view"] = pv
					p["state"] = "FEEDER"
					controller.set_passenger_state(p["id"], "FEEDER")
					var lpos = _calc_lane_pos(f_pt_info["pos"], f_pt_info["normal"], p["lane"])
					pv.position = lpos
					_feeder_passengers.append(p)
				_feeder_rows.append(row)
			else:
				row.is_feeder = true
				row.progress = 0.0
				_pending_feeder_rows.append(row)
				for p in row.passengers:
					p["state"] = "PENDING"
					controller.set_passenger_state(p["id"], "PENDING")
					_pending_feeder_passengers.append(p)
	else:
		# VISUAL ENTRANCE PARADE (Streaming from Feeder Start):
		# Circular track starts completely empty (0 circulating rows).
		# Feeder ramp is populated with rows rushing into the loop from start.
		_entrance_active = true
		_entrance_delay_timer = 0.0
		_entrance_spawn_quota = initial_rows_count
		_oval_freed_capacity = initial_rows_count * NUM_LANES
		_loop_distance_unwrapped = -0.01
		_prev_loop_distance_unwrapped = -0.01
		var f_len = feeder_track.curve.get_baked_length()
		var feeder_stop_pos: float = shape_def.feeder_stop_positions.get("main", f_len - 65.0) if shape_def != null else (f_len - 65.0)
		for r in range(all_rows.size()):
			var row = all_rows[r]
			var target_f_prog = feeder_stop_pos - float(r) * ROW_SPACING
			if target_f_prog >= 0.0:
				row.is_feeder = true
				row.progress = target_f_prog
				var f_pt_info = _get_curve_point_and_normal(feeder_track.curve, row.progress, false)
				for p in row.passengers:
					var pv := PassengerView.new()
					pv.setup(p["color_id"], p["id"], p["lane"])
					pv.set_waiting(false)
					pv.set_movement_direction(f_pt_info["tangent"])
					passenger_visuals.add_child(pv)
					p["view"] = pv
					p["state"] = "FEEDER"
					controller.set_passenger_state(p["id"], "FEEDER")
					var lpos = _calc_lane_pos(f_pt_info["pos"], f_pt_info["normal"], p["lane"])
					pv.position = lpos
					all_passengers[p["id"]] = p
					_feeder_passengers.append(p)
				_feeder_rows.append(row)
			else:
				row.is_feeder = true
				row.progress = 0.0
				_pending_feeder_rows.append(row)
				for p in row.passengers:
					p["state"] = "PENDING"
					controller.set_passenger_state(p["id"], "PENDING")
					all_passengers[p["id"]] = p
					_pending_feeder_passengers.append(p)

	var t0 := PassengerTrackState.new()
	t0.track_id = 0
	t0.name = "MainTrack"
	t0.passenger_track = passenger_track
	t0.feeder_track = feeder_track
	t0.track_len = track_len
	t0.feeder_len = feeder_track.curve.get_baked_length()
	t0.total_loop_slots = total_loop_slots
	t0.loop_spacing = loop_spacing
	t0.gate_prog = gate_prog
	t0.merge_prog = _merge_prog
	t0.feeder_stop_pos = shape_def.feeder_stop_positions.get("main", t0.feeder_len - 72.0) if shape_def != null else (t0.feeder_len - 72.0)
	t0.circulating_slots = _circulating_slots
	t0.circulating_rows = _circulating_rows
	t0.feeder_rows = _feeder_rows
	t0.pending_feeder_rows = _pending_feeder_rows
	t0.loop_distance_unwrapped = _loop_distance_unwrapped
	t0.prev_loop_distance_unwrapped = _prev_loop_distance_unwrapped
	t0.slot_boarding_points = slot_boarding_points
	_tracks = [t0]
	if shape_def.feeder_mode == "TRIPLE":
		_setup_triple_feeder_queues(shape_def)

func _init_level4_dual_horizontal_feeders() -> void:
	_tracks.clear()
	is_l2_dual_feeder_mode = true
	is_dual_track_mode = false
	l2_feeder_state = Level2FeederState.INITIAL_BOTH
	_l2_rows_entered_initial = 0

	current_track_shape_def = TrackShapeDefinitionClass.create_for_level(4)
	var shape_def: RefCounted = current_track_shape_def
	passenger_track = Path2D.new()
	passenger_track.curve = shape_def.main_curve
	passenger_normal_speed = get_effective_normal_speed()

	_platform_start_prog = shape_def.main_curve.get_closest_offset(Vector2(65.0, 54.0))
	_platform_end_prog = shape_def.main_curve.get_closest_offset(Vector2(-65.0, 54.0))

	_merge_prog_left = shape_def.merge_progs.get("left", 0.0)
	var curve_l: Curve2D = shape_def.feeder_curves.get("left")

	feeder_track_left = Path2D.new()
	feeder_track_left.name = "LeftFeederTrack"
	feeder_track_left.curve = curve_l

	_merge_prog_right = shape_def.merge_progs.get("right", 0.0)
	_merge_prog = _merge_prog_right
	var curve_r: Curve2D = shape_def.feeder_curves.get("right")

	feeder_track_right = Path2D.new()
	feeder_track_right.name = "RightFeederTrack"
	feeder_track_right.curve = curve_r
	feeder_track = feeder_track_right

	var track_renderer = preload("res://scripts/gameplay/track_renderer.gd").new()
	track_renderer.name = "TrackRenderer"
	track_renderer.track_feeder_mode = "DUAL_HORIZONTAL"
	track_renderer.curve = shape_def.main_curve
	track_renderer.track_shape_def = shape_def
	track_renderer.feeder_curve = curve_r
	track_renderer.feeder_curve_left = curve_l
	track_renderer.is_dual_track = false
	track_renderer.straight_x = L2_STRAIGHT_X
	track_renderer.r_center = shape_def.gateway_center_y
	track_renderer.road_half_width = shape_def.road_half_width
	track_renderer.gateway_half_width = shape_def.gateway_half_width
	track_renderer.z_index = -2
	passenger_track_bg.add_child(track_renderer)

	_waiting_label = Label.new()
	_waiting_label.add_theme_font_size_override("font_size", 20)
	_waiting_label.add_theme_color_override("font_color", Color("94a3b8"))
	_waiting_label.add_theme_color_override("font_outline_color", Color.WHITE)
	_waiting_label.add_theme_constant_override("outline_size", 4)
	_waiting_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_waiting_label.visible = false
	passenger_visuals.add_child(_waiting_label)

	passenger_track_root.add_child(feeder_track_left)
	passenger_track_root.add_child(feeder_track_right)
	passenger_track_root.add_child(passenger_track)

	slot_boarding_points.clear()
	var slot_spacing := SLOT_SPACING
	for i in controller.level_data.parking_slots_count:
		var slot_x: float = slot_views[i].position.x if i < slot_views.size() else (float(i) * slot_spacing)
		var trig_x: float = clampf(slot_x * 0.35, -45.0, 45.0)
		var closest: float = passenger_track.curve.get_closest_offset(Vector2(trig_x, shape_def.gateway_center_y))
		slot_boarding_points[i] = closest

	_last_board_landing_time = 0.0
	_oval_freed_capacity = 0
	_vehicle_incoming_runners.clear()
	_runner_spawn_timer = 0.0
	all_passengers.clear()
	circulating_ids.clear()
	_feeder_passengers.clear()
	_pending_feeder_passengers.clear()
	_circulating_rows.clear()
	_circulating_slots.clear()
	_active_visual_passengers.clear()
	_active_boarding_anims.clear()
	_curve_luts.clear()
	_loop_distance_unwrapped = 0.0
	_prev_loop_distance_unwrapped = 0.0
	_feeder_rows.clear()
	_pending_feeder_rows.clear()
	_feeder_rows_left.clear()
	_feeder_rows_right.clear()
	_pending_feeder_rows_left.clear()
	_pending_feeder_rows_right.clear()
	_total_gate_crossings = 0
	_total_boarded_count = 0
	_just_resumed = false
	_departure_queue.clear()
	_is_bus_departing = false

	var all_queue_p: Array[Dictionary] = _build_universal_passenger_queue()
	if all_queue_p.is_empty():
		all_queue_p = _generate_mixed_passenger_sequence(controller.queue.get_all_groups())

	var total_rows = int(ceil(float(all_queue_p.size()) / float(NUM_LANES)))
	var all_rows: Array[PassengerRow] = []
	for r in total_rows:
		var row = PassengerRow.new()
		row.row_id = r
		for k in NUM_LANES:
			var idx = r * NUM_LANES + k
			if idx < all_queue_p.size():
				var p_info = all_queue_p[idx]
				var p_obj = {
					"id": p_info["id"],
					"color_id": p_info["color_id"],
					"group_id": p_info.get("group_id", 0),
					"lane": k,
					"view": null,
					"state": "PENDING"
				}
				row.passengers.append(p_obj)
				all_passengers[p_obj["id"]] = p_obj
		all_rows.append(row)

	controller.register_passengers(all_queue_p)

	var track_len = passenger_track.curve.get_baked_length()
	total_loop_slots = shape_def.total_loop_slots
	total_loop_slots = CarJamStage3D.reference_row_budget(current_track_shape_def, all_rows.size())
	current_track_shape_def.total_loop_slots = total_loop_slots
	var loop_spacing: float = track_len / float(total_loop_slots)
	var gate_prog: float = shape_def.gate_prog

	_circulating_slots.clear()
	for s_i in range(total_loop_slots):
		_circulating_slots.append({"index": s_i, "row": null})

	var is_headless := (DisplayServer.get_name() == "headless")
	var use_entrance := (enable_entrance_parade and not is_headless) or force_entrance_parade

	if not use_entrance:
		var gate_slot_idx: int = int(round(gate_prog / loop_spacing)) % total_loop_slots
		_loop_distance_unwrapped = (gate_prog - float(gate_slot_idx) * loop_spacing) - 0.01
		_prev_loop_distance_unwrapped = _loop_distance_unwrapped
		for r in range(mini(total_loop_slots, all_rows.size())):
			var row = all_rows[r]
			row.is_feeder = false
			var s_idx = (gate_slot_idx - r + total_loop_slots) % total_loop_slots
			var slot_u = _loop_distance_unwrapped + float(s_idx) * loop_spacing
			row.progress = fposmod(slot_u, track_len)
			_circulating_slots[s_idx]["row"] = row
			_circulating_rows.append(row)

			var pt_info = _get_curve_point_and_normal(passenger_track.curve, row.progress, true)
			for p in row.passengers:
				var pv := PassengerView.new()
				pv.setup(p["color_id"], p["id"], p["lane"])
				passenger_visuals.add_child(pv)
				p["view"] = pv
				p["state"] = "CIRCULATING"
				controller.set_passenger_state(p["id"], "CIRCULATING")
				var lpos = _calc_lane_pos(pt_info["pos"], pt_info["normal"], p["lane"])
				pv.position = lpos
				pv.set_movement_direction(pt_info["tangent"])
				pv.set_waiting(false)
				all_passengers[p["id"]] = p
				circulating_ids.append(p["id"])

		for r in range(total_loop_slots, all_rows.size()):
			var row = all_rows[r]
			row.is_feeder = true
			row.progress = 0.0
			for p in row.passengers:
				p["state"] = "PENDING"
				controller.set_passenger_state(p["id"], "PENDING")
				_pending_feeder_passengers.append(p)
			if (r - total_loop_slots) % 2 == 0:
				_pending_feeder_rows_left.append(row)
			else:
				_pending_feeder_rows_right.append(row)

		if not _pending_feeder_rows_left.is_empty():
			l2_feeder_state = Level2FeederState.LEFT_ONLY
		elif not _pending_feeder_rows_right.is_empty():
			l2_feeder_state = Level2FeederState.RIGHT_ONLY
		else:
			l2_feeder_state = Level2FeederState.COMPLETE
		_l2_rows_entered_initial = total_loop_slots
		_entrance_active = false
		_oval_freed_capacity = 0
	else:
		# VISUAL ENTRANCE PARADE (Streaming from Feeder Start):
		# Circular track starts completely empty (0 circulating rows).
		# Left and Right feeder ramps are populated with queues rushing into the loop.
		var f_len_l = curve_l.get_baked_length()
		var f_len_r = curve_r.get_baked_length()
		var stop_l = current_track_shape_def.feeder_stop_positions.get("left", f_len_l - 44.0) if current_track_shape_def != null else (f_len_l - 44.0)
		var stop_r = current_track_shape_def.feeder_stop_positions.get("right", f_len_r - 44.0) if current_track_shape_def != null else (f_len_r - 44.0)
		for r in range(all_rows.size()):
			var row = all_rows[r]
			row.is_feeder = true
			var is_left: bool = (r % 2 == 0)
			var feeder_idx = int(r / 2)
			var curve: Curve2D = curve_l if is_left else curve_r
			var stop_pos: float = stop_l if is_left else stop_r
			var target_prog = stop_pos - float(feeder_idx) * ROW_SPACING
			if target_prog >= 0.0:
				row.progress = target_prog
				var f_pt_info = _get_curve_point_and_normal(curve, row.progress, false)
				for p in row.passengers:
					var pv := PassengerView.new()
					pv.setup(p["color_id"], p["id"], p["lane"])
					pv.set_waiting(false)
					pv.set_movement_direction(f_pt_info["tangent"])
					passenger_visuals.add_child(pv)
					p["view"] = pv
					p["state"] = "FEEDER"
					controller.set_passenger_state(p["id"], "FEEDER")
					var lpos = _calc_lane_pos(f_pt_info["pos"], f_pt_info["normal"], p["lane"])
					pv.position = lpos
					all_passengers[p["id"]] = p
					_feeder_passengers.append(p)
				if is_left:
					_feeder_rows_left.append(row)
				else:
					_feeder_rows_right.append(row)
			else:
				row.progress = 0.0
				for p in row.passengers:
					p["state"] = "PENDING"
					controller.set_passenger_state(p["id"], "PENDING")
					all_passengers[p["id"]] = p
					_pending_feeder_passengers.append(p)
				if is_left:
					_pending_feeder_rows_left.append(row)
				else:
					_pending_feeder_rows_right.append(row)

		_entrance_active = true
		_entrance_delay_timer = 0.0
		_entrance_spawn_quota = total_loop_slots
		l2_feeder_state = Level2FeederState.INITIAL_BOTH
		_l2_rows_entered_initial = 0
		_loop_distance_unwrapped = -0.01
		_prev_loop_distance_unwrapped = -0.01

	var t0 := PassengerTrackState.new()
	t0.track_id = 0
	t0.name = "MainTrack"
	t0.passenger_track = passenger_track
	t0.feeder_track = feeder_track_right
	t0.track_len = track_len
	t0.feeder_len = curve_r.get_baked_length()
	t0.total_loop_slots = total_loop_slots
	t0.loop_spacing = loop_spacing
	t0.gate_prog = gate_prog
	t0.merge_prog = _merge_prog_right
	t0.feeder_stop_pos = shape_def.feeder_stop_positions.get("right", t0.feeder_len - 44.0) if shape_def != null else (t0.feeder_len - 44.0)
	t0.circulating_slots = _circulating_slots
	t0.circulating_rows = _circulating_rows
	t0.feeder_rows = _feeder_rows
	t0.pending_feeder_rows = _pending_feeder_rows
	t0.loop_distance_unwrapped = _loop_distance_unwrapped
	t0.prev_loop_distance_unwrapped = _prev_loop_distance_unwrapped
	t0.slot_boarding_points = slot_boarding_points
	_tracks = [t0]

func _init_level5_dual_feeders() -> void:
	var lvl_id: int = 5
	if controller != null and controller.level_data != null:
		lvl_id = controller.level_data.level_id
	else:
		var gc = get_tree().root.get_node_or_null("GameController") if (is_inside_tree() and get_tree() != null) else null
		if gc != null and "current_level_number" in gc:
			lvl_id = gc.current_level_number

	_tracks.clear()
	is_l2_dual_feeder_mode = true
	is_dual_track_mode = false
	l2_feeder_state = Level2FeederState.INITIAL_BOTH
	_l2_rows_entered_initial = 0

	current_track_shape_def = TrackShapeDefinitionClass.create_for_level(lvl_id)
	var shape_def: RefCounted = current_track_shape_def
	passenger_track = Path2D.new()
	passenger_track.curve = shape_def.main_curve
	passenger_normal_speed = get_effective_normal_speed()

	_platform_start_prog = shape_def.main_curve.get_closest_offset(Vector2(52.0, 54.0))
	_platform_end_prog = shape_def.main_curve.get_closest_offset(Vector2(-52.0, 54.0))

	_merge_prog_left = shape_def.merge_progs.get("left", 0.0)
	_merge_prog_right = shape_def.merge_progs.get("right", 0.0)
	_merge_prog = _merge_prog_right

	var curve_l: Curve2D = shape_def.feeder_curves.get("left")
	feeder_track_left = Path2D.new()
	feeder_track_left.name = "LeftFeederTrack"
	feeder_track_left.curve = curve_l

	var curve_r: Curve2D = shape_def.feeder_curves.get("right")
	feeder_track_right = Path2D.new()
	feeder_track_right.name = "RightFeederTrack"
	feeder_track_right.curve = curve_r
	feeder_track = feeder_track_right

	var track_renderer = preload("res://scripts/gameplay/track_renderer.gd").new()
	track_renderer.name = "TrackRenderer"
	track_renderer.track_feeder_mode = "DUAL_CURVED"
	track_renderer.curve = shape_def.main_curve
	track_renderer.track_shape_def = shape_def
	track_renderer.feeder_curve = curve_r
	track_renderer.feeder_curve_left = curve_l
	track_renderer.feeder_curve_center = null
	track_renderer.is_dual_track = false
	track_renderer.straight_x = L2_STRAIGHT_X
	track_renderer.r_center = shape_def.gateway_center_y
	track_renderer.road_half_width = shape_def.road_half_width
	track_renderer.gateway_half_width = shape_def.gateway_half_width
	track_renderer.z_index = -2
	passenger_track_bg.add_child(track_renderer)

	_waiting_label = Label.new()
	_waiting_label.add_theme_font_size_override("font_size", 20)
	_waiting_label.add_theme_color_override("font_color", Color("94a3b8"))
	_waiting_label.add_theme_color_override("font_outline_color", Color.WHITE)
	_waiting_label.add_theme_constant_override("outline_size", 4)
	_waiting_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_waiting_label.visible = false
	passenger_visuals.add_child(_waiting_label)

	passenger_track_root.add_child(feeder_track_left)
	passenger_track_root.add_child(feeder_track_right)
	passenger_track_root.add_child(passenger_track)

	slot_boarding_points.clear()
	var slot_spacing := SLOT_SPACING
	for i in controller.level_data.parking_slots_count:
		var slot_x: float = slot_views[i].position.x if i < slot_views.size() else (float(i) * slot_spacing)
		var trig_x: float = clampf(slot_x * 0.35, -45.0, 45.0)
		var closest: float = passenger_track.curve.get_closest_offset(Vector2(trig_x, shape_def.gateway_center_y))
		slot_boarding_points[i] = closest

	_last_board_landing_time = 0.0
	_oval_freed_capacity = 0
	_vehicle_incoming_runners.clear()
	_runner_spawn_timer = 0.0
	all_passengers.clear()
	circulating_ids.clear()
	_feeder_passengers.clear()
	_pending_feeder_passengers.clear()
	_circulating_rows.clear()
	_circulating_slots.clear()
	_active_visual_passengers.clear()
	_active_boarding_anims.clear()
	_curve_luts.clear()
	_loop_distance_unwrapped = 0.0
	_prev_loop_distance_unwrapped = 0.0
	_feeder_rows.clear()
	_pending_feeder_rows.clear()
	_feeder_rows_left.clear()
	_feeder_rows_right.clear()
	_pending_feeder_rows_left.clear()
	_pending_feeder_rows_right.clear()
	_total_gate_crossings = 0
	_total_boarded_count = 0
	_just_resumed = false
	_departure_queue.clear()
	_is_bus_departing = false

	var all_queue_p: Array[Dictionary] = _build_universal_passenger_queue()
	if all_queue_p.is_empty():
		all_queue_p = _generate_mixed_passenger_sequence(controller.queue.get_all_groups())

	var total_rows = int(ceil(float(all_queue_p.size()) / float(NUM_LANES)))
	var all_rows: Array[PassengerRow] = []
	for r in total_rows:
		var row = PassengerRow.new()
		row.row_id = r
		for k in NUM_LANES:
			var idx = r * NUM_LANES + k
			if idx < all_queue_p.size():
				var p_info = all_queue_p[idx]
				var p_obj = {
					"id": p_info["id"],
					"color_id": p_info["color_id"],
					"group_id": p_info.get("group_id", 0),
					"lane": k,
					"view": null,
					"state": "PENDING"
				}
				row.passengers.append(p_obj)
				all_passengers[p_obj["id"]] = p_obj
		all_rows.append(row)

	controller.register_passengers(all_queue_p)

	var track_len = passenger_track.curve.get_baked_length()
	total_loop_slots = shape_def.total_loop_slots
	total_loop_slots = CarJamStage3D.reference_row_budget(current_track_shape_def, all_rows.size())
	current_track_shape_def.total_loop_slots = total_loop_slots
	var loop_spacing: float = track_len / float(total_loop_slots)
	var gate_prog: float = shape_def.gate_prog

	_circulating_slots.clear()
	for s_i in range(total_loop_slots):
		_circulating_slots.append({"index": s_i, "row": null})

	var is_headless := (DisplayServer.get_name() == "headless")
	var use_entrance := (enable_entrance_parade and not is_headless) or force_entrance_parade

	if not use_entrance:
		var gate_slot_idx: int = int(round(gate_prog / loop_spacing)) % total_loop_slots
		_loop_distance_unwrapped = (gate_prog - float(gate_slot_idx) * loop_spacing) - 0.01
		_prev_loop_distance_unwrapped = _loop_distance_unwrapped
		for r in range(mini(total_loop_slots, all_rows.size())):
			var row = all_rows[r]
			row.is_feeder = false
			var s_idx = (gate_slot_idx - r + total_loop_slots) % total_loop_slots
			var slot_u = _loop_distance_unwrapped + float(s_idx) * loop_spacing
			row.progress = fposmod(slot_u, track_len)
			_circulating_slots[s_idx]["row"] = row
			_circulating_rows.append(row)

			var pt_info = _get_curve_point_and_normal(passenger_track.curve, row.progress, true)
			for p in row.passengers:
				var pv := PassengerView.new()
				pv.setup(p["color_id"], p["id"], p["lane"])
				passenger_visuals.add_child(pv)
				p["view"] = pv
				p["state"] = "CIRCULATING"
				controller.set_passenger_state(p["id"], "CIRCULATING")
				var lpos = _calc_lane_pos(pt_info["pos"], pt_info["normal"], p["lane"])
				pv.position = lpos
				pv.set_movement_direction(pt_info["tangent"])
				pv.set_waiting(false)
				all_passengers[p["id"]] = p
				circulating_ids.append(p["id"])

		for r in range(total_loop_slots, all_rows.size()):
			var row = all_rows[r]
			row.is_feeder = true
			row.progress = 0.0
			for p in row.passengers:
				p["state"] = "PENDING"
				controller.set_passenger_state(p["id"], "PENDING")
				_pending_feeder_passengers.append(p)
			if (r - total_loop_slots) % 2 == 0:
				_pending_feeder_rows_left.append(row)
			else:
				_pending_feeder_rows_right.append(row)

		if not _pending_feeder_rows_left.is_empty():
			l2_feeder_state = Level2FeederState.LEFT_ONLY
		elif not _pending_feeder_rows_right.is_empty():
			l2_feeder_state = Level2FeederState.RIGHT_ONLY
		else:
			l2_feeder_state = Level2FeederState.COMPLETE
		_l2_rows_entered_initial = total_loop_slots
		_entrance_active = false
		_oval_freed_capacity = 0
	else:
		# VISUAL ENTRANCE PARADE (Streaming from Feeder Start):
		# Circular track starts completely empty (0 circulating rows).
		# Left and Right feeder ramps are populated with queues rushing into the loop.
		var f_len_l = curve_l.get_baked_length()
		var f_len_r = curve_r.get_baked_length()
		var stop_l = current_track_shape_def.feeder_stop_positions.get("left", f_len_l - 44.0) if current_track_shape_def != null else (f_len_l - 44.0)
		var stop_r = current_track_shape_def.feeder_stop_positions.get("right", f_len_r - 44.0) if current_track_shape_def != null else (f_len_r - 44.0)
		for r in range(all_rows.size()):
			var row = all_rows[r]
			row.is_feeder = true
			var is_left: bool = (r % 2 == 0)
			var feeder_idx = int(r / 2)
			var curve: Curve2D = curve_l if is_left else curve_r
			var stop_pos: float = stop_l if is_left else stop_r
			var target_prog = stop_pos - float(feeder_idx) * ROW_SPACING
			if target_prog >= 0.0:
				row.progress = target_prog
				var f_pt_info = _get_curve_point_and_normal(curve, row.progress, false)
				for p in row.passengers:
					var pv := PassengerView.new()
					pv.setup(p["color_id"], p["id"], p["lane"])
					pv.set_waiting(false)
					pv.set_movement_direction(f_pt_info["tangent"])
					passenger_visuals.add_child(pv)
					p["view"] = pv
					p["state"] = "FEEDER"
					controller.set_passenger_state(p["id"], "FEEDER")
					var lpos = _calc_lane_pos(f_pt_info["pos"], f_pt_info["normal"], p["lane"])
					pv.position = lpos
					all_passengers[p["id"]] = p
					_feeder_passengers.append(p)
				if is_left:
					_feeder_rows_left.append(row)
				else:
					_feeder_rows_right.append(row)
			else:
				row.progress = 0.0
				for p in row.passengers:
					p["state"] = "PENDING"
					controller.set_passenger_state(p["id"], "PENDING")
					all_passengers[p["id"]] = p
					_pending_feeder_passengers.append(p)
				if is_left:
					_pending_feeder_rows_left.append(row)
				else:
					_pending_feeder_rows_right.append(row)

		_entrance_active = true
		_entrance_delay_timer = 0.0
		_entrance_spawn_quota = total_loop_slots
		l2_feeder_state = Level2FeederState.INITIAL_BOTH
		_l2_rows_entered_initial = 0
		_loop_distance_unwrapped = -0.01
		_prev_loop_distance_unwrapped = -0.01

	var t0 := PassengerTrackState.new()
	t0.track_id = 0
	t0.name = "MainTrack"
	t0.passenger_track = passenger_track
	t0.feeder_track = feeder_track_right
	t0.track_len = track_len
	t0.feeder_len = curve_r.get_baked_length()
	t0.total_loop_slots = total_loop_slots
	t0.loop_spacing = loop_spacing
	t0.gate_prog = gate_prog
	t0.merge_prog = _merge_prog_right
	t0.feeder_stop_pos = shape_def.feeder_stop_positions.get("right", t0.feeder_len - 44.0) if shape_def != null else (t0.feeder_len - 44.0)
	t0.circulating_slots = _circulating_slots
	t0.circulating_rows = _circulating_rows
	t0.feeder_rows = _feeder_rows
	t0.pending_feeder_rows = _pending_feeder_rows
	t0.loop_distance_unwrapped = _loop_distance_unwrapped
	t0.prev_loop_distance_unwrapped = _prev_loop_distance_unwrapped
	t0.slot_boarding_points = slot_boarding_points
	_tracks = [t0]


func get_runtime_track_snapshot() -> Dictionary:
	var circ_rows: Array = []
	for row in _circulating_rows:
		if row.passengers.is_empty():
			continue
		var r_pass: Array = []
		for p in row.passengers:
			r_pass.append({
				"id": p["id"],
				"color_id": p["color_id"],
				"state": p.get("state", "CIRCULATING")
			})
		if not r_pass.is_empty():
			circ_rows.append({
				"progress": row.progress,
				"passengers": r_pass
			})

	var feeder_src: Array[PassengerRow] = _feeder_rows
	var pending_src: Array[PassengerRow] = _pending_feeder_rows
	var effective_freed_capacity: int = _oval_freed_capacity

	if not _triple_feeders.is_empty():
		_sync_triple_feeders()
		feeder_src=_feeder_rows+_pending_feeder_rows
		feeder_src.sort_custom(func(a,b):return a.row_id<b.row_id)
		pending_src=[]
		if _entrance_active:
			effective_freed_capacity += maxi(0,_entrance_spawn_quota)*NUM_LANES
	elif is_l2_dual_feeder_mode:
		var left_all: Array[PassengerRow] = []
		left_all.append_array(_feeder_rows_left)
		left_all.append_array(_pending_feeder_rows_left)
		var right_all: Array[PassengerRow] = []
		right_all.append_array(_feeder_rows_right)
		right_all.append_array(_pending_feeder_rows_right)
		feeder_src = []
		pending_src = []
		if l2_feeder_state == Level2FeederState.INITIAL_BOTH:
			var max_len := maxi(left_all.size(), right_all.size())
			for idx in range(max_len):
				if idx < left_all.size():
					feeder_src.append(left_all[idx])
				if idx < right_all.size():
					feeder_src.append(right_all[idx])
			if _l2_rows_entered_initial < total_loop_slots:
				effective_freed_capacity += (total_loop_slots - _l2_rows_entered_initial) * NUM_LANES
		elif l2_feeder_state == Level2FeederState.LEFT_ONLY:
			feeder_src = left_all
			pending_src = right_all
		else:
			feeder_src = right_all
	elif _entrance_active and _entrance_spawn_quota > 0:
		effective_freed_capacity += _entrance_spawn_quota * NUM_LANES

	var f_rows: Array = []
	for row in feeder_src:
		if row.passengers.is_empty():
			continue
		var r_pass: Array = []
		for p in row.passengers:
			r_pass.append({
				"id": p["id"],
				"color_id": p["color_id"],
				"state": p.get("state", "FEEDER")
			})
		f_rows.append({
			"progress": row.progress,
			"passengers": r_pass
		})

	var p_rows: Array = []
	for row in pending_src:
		if row.passengers.is_empty():
			continue
		var r_pass: Array = []
		for p in row.passengers:
			r_pass.append({
				"id": p["id"],
				"color_id": p["color_id"],
				"state": p.get("state", "PENDING")
			})
		p_rows.append({
			"progress": row.progress,
			"passengers": r_pass
		})

	var has_boarding_in_flight := false
	for pid in all_passengers:
		var p = all_passengers[pid]
		var st: String = p.get("state", "")
		if st == "RESERVED" or st == "BOARDING":
			has_boarding_in_flight = true
			break

	var is_any_vehicle_in_transit := false
	if transit_layer != null:
		for c in transit_layer.get_children():
			if is_instance_valid(c) and not c.is_queued_for_deletion() and c.visible:
				is_any_vehicle_in_transit = true
				break

	var vacant_rows := 0
	for slot in _circulating_slots:
		if _rea_slot_available(slot):
			vacant_rows += 1
	return {
		"vacant_loop_slots": vacant_rows,
		"partial_refill_possible": not _rea_find_partial_refill().is_empty(),
		"circulating_rows": circ_rows,
		"entrance_active": _entrance_active,
		"feeder_rows": f_rows,
		"pending_rows": p_rows,
		"oval_freed_capacity": effective_freed_capacity,
		"lead_feeder_committed": _lead_feeder_committed,
		"loop_distance_unwrapped": _loop_distance_unwrapped,
		"starvation_diagnostic": _last_starvation_diagnostic.duplicate(),
		"has_boarding_in_flight": has_boarding_in_flight,
		"is_any_vehicle_in_transit": is_any_vehicle_in_transit
	}

func _board_matching_from_slot(slot_dict: Dictionary, circ_rows_arr: Array, trigger_prog: float, wave_row_idx: int, gate_curve: Curve2D = null) -> bool:
	var row: PassengerRow = slot_dict.get("row", null)
	if row == null:
		return true
	if not row.passengers.is_empty():
		var to_board: Array[Dictionary] = []
		for p in row.passengers:
			if p["state"] == "CIRCULATING":
				var slot_idx: int = _find_leftmost_matching_slot(p["color_id"])
				if slot_idx != -1:
					var slot = controller.parking.get_slot(slot_idx)
					var v = controller.vehicles.get(slot.vehicle_id, null)
					if controller.try_reserve_boarding(p["id"], v.id, p["color_id"], p.get("group_id", -1)):
						_vehicle_incoming_runners[v.id] = _vehicle_incoming_runners.get(v.id, 0) + 1
						# Remember where this passenger came from so a failed commit can
						# put it back on the exact row and slot it left, instead of
						# dropping it onto an arbitrary row.
						p["vehicle_id"] = v.id
						p["_board_row"] = row
						p["_board_slot"] = slot_dict
						_rea_hold_rollback_lane(slot_dict, p)
						if gate_curve != null and is_instance_valid(p.get("view")):
							_place_boarding_passenger_at_gate(p, gate_curve, trigger_prog)
						_board_circulating_passenger(p, v.id, slot_idx, trigger_prog, wave_row_idx)
						to_board.append(p)
		for bp in to_board:
			row.passengers.erase(bp)
	if row.passengers.is_empty():
		circ_rows_arr.erase(row)
		slot_dict["row"] = null
		return true
	return false


## Transfer a selected passenger precisely at the connector's loop entrance,
## preserving the real 3D lane instead of jumping to a different 2D lane.
func _place_boarding_passenger_at_gate(p: Dictionary, curve: Curve2D, gate_prog: float) -> void:
	var pv: PassengerView = p["view"]
	var info := _get_curve_point_and_normal(curve, gate_prog, true, int(p["lane"]))
	_place_passenger_on_track(pv, info, int(p["lane"]), false)
	if stage_3d != null and stage_3d.has_background_glb():
		var xf := passenger_track_root.get_global_transform_with_canvas()
		var canvas_pos := stage_3d.get_passenger_lane_canvas(xf * Vector2(info["pos"]), xf.basis_xform(info["tangent"]), int(p["lane"]))
		var parent_xf := (pv.get_parent() as Node2D).get_global_transform_with_canvas()
		pv.position = parent_xf.affine_inverse() * canvas_pos

func _process_boarding_gate_two_rows(gate_slot: Dictionary, _slots_arr: Array, circ_rows_arr: Array, gate_prog: float, gate_curve: Curve2D = null) -> void:
	_total_gate_crossings += 1
	var row: PassengerRow = gate_slot.get("row", null)
	if row == null:
		return
	var curve := gate_curve if gate_curve != null else passenger_track.curve
	# Only reserve the row which actually crosses the opening. Unselected
	# passengers stay on their normal loop progress.
	_board_matching_from_slot(gate_slot, circ_rows_arr, gate_prog, 0, curve)


func _board_circulating_passenger(p: Dictionary, vehicle_id: int, slot_idx: int, trigger_prog: float, wave_row_idx: int = 0) -> void:
	p["state"] = "RESERVED"
	_animate_individual_boarding(p, vehicle_id, slot_idx, trigger_prog, wave_row_idx)
	circulating_ids.erase(p["id"])

func _try_board_passenger(p: Dictionary, slot_idx: int) -> bool:
	if p.get("state", "") != "CIRCULATING":
		return false
	var slot = controller.parking.get_slot(slot_idx)
	if slot == null or slot.state != CarJamParkingManager.SlotState.OCCUPIED or slot.vehicle_id == -1:
		return false
	var v = controller.vehicles.get(slot.vehicle_id, null)
	if v == null or v.color_id != p["color_id"]:
		return false
		
	if controller.try_reserve_boarding(p["id"], slot.vehicle_id, p["color_id"], p.get("group_id", -1)):
		var trigger_prog = slot_boarding_points.get(slot_idx, p.get("progress", 0.0))
		_board_circulating_passenger(p, slot.vehicle_id, slot_idx, trigger_prog)
		return true
	return false

func _fill_passenger_track() -> void:
	pass # Managed continuously by feeder logic

func _lock_gameplay_inputs() -> void:
	for vid in vehicle_views.keys():
		if is_instance_valid(vehicle_views[vid]):
			var vv = vehicle_views[vid]
			if vv._touch_area != null:
				vv._touch_area.input_pickable = false

func _on_plus_slot_tapped(slot_id: int) -> void:
	if _result_outcome != "" or _is_level_ending or controller == null or controller.parking == null:
		return
	if not controller.parking.is_plus_locked(slot_id):
		return
	for c in get_children():
		if c is UnlockSlotDialog or (c is CanvasLayer and c.has_signal("slot_unlocked")):
			return
	_play_sfx("ui_click")
	_play_haptic("light")
	var lvl_id: int = controller.level_data.level_id if controller.level_data != null else 1
	var dlg = load("res://scripts/ui/unlock_slot_dialog.gd").new(slot_id, lvl_id, 100)
	dlg.slot_unlocked.connect(func(unlocked_id: int):
		if controller and controller.parking:
			controller.parking.unlock_plus_bay(unlocked_id)
			controller.parking_updated.emit()
		if unlocked_id >= 0 and unlocked_id < slot_views.size():
			slot_views[unlocked_id].play_unlock_animation()
	)
	add_child(dlg)

func _on_vehicle_tapped(vehicle_id: int) -> void:
	if _result_outcome != "" or _is_level_ending or controller.state != CarJamController.GameState.PLAYING:
		return
	if controller != null and controller._arrange_animating:
		return
	var v_model: VehicleModel = controller.vehicles.get(vehicle_id, null) if controller != null else null
	if v_model == null or v_model.state != VehicleModel.VehicleState.ON_BOARD:
		return
	# VIP booster intercept: when VIP selection is pending, tapping any bus flies it into VIP Slot 0!
	if _vip_pending:
		if _is_vip_locked():
			_vip_pending = false
			_set_vip_button_active_visual(false)
			return
		_handle_vip_bus_pick(vehicle_id)
		return
	controller.tap_vehicle(vehicle_id)


func _on_vehicle_dispatch_started(vehicle_id: int, slot_id: int, _corridor: Array[Vector2i]) -> void:
	_pending_traffic_taps.erase(vehicle_id)
	var vv: VehicleView = _get_live_vehicle_view(vehicle_id)
	if not is_instance_valid(vv):
		controller.cancel_vehicle_dispatch(vehicle_id,controller.session_token)
		return
	var motion_plan := _take_prepared_route(vehicle_id, slot_id)
	if motion_plan == null:
		controller.cancel_vehicle_dispatch(vehicle_id,controller.session_token)
		return
	_play_haptic("light")
	vv.cancel_board_shake()
	vv.is_dispatched = true
	vv.set_arrow_visible(false)
	if vv._touch_area != null:
		vv._touch_area.input_pickable = false

	# Reparent to TransitLayer preserving global position
	vv.reparent(transit_layer)
	vv.position = motion_plan.start_pos
	vv.rotation = motion_plan.start_rot
	vv.scale = motion_plan.start_scale
	if vv.get("_base_sprite") != null and vv._base_sprite != null:
		vv._base_sprite.scale = Vector2.ONE
		vv._base_sprite.position = Vector2.ZERO


	vv.z_index = 100 + slot_id
	var dispatch_item := {
		"vehicle_id": vehicle_id,
		"view": vv,
		"plan": motion_plan,
		"slot_id": slot_id,
		"token": controller.session_token if controller != null else 0,
		"progress": 0.0,
		"speed_factor": 1.0,
		"duration": motion_plan.duration,
		"board_cleared_ref": [false],
		"start_scale": vv.scale,
		"target_scale": motion_plan.final_scale,
		"target_slot_pos": motion_plan.final_slot_pos,
		"slot_rot": motion_plan.final_slot_rot,
		"final_rot_target": motion_plan.final_rot_target,
		"front_native": motion_plan.front_native,
		"clear_t": motion_plan.clear_t,
		"t_start": Time.get_ticks_msec() / 1000.0,
		"wait_time": 0.0,
		"elapsed_time": 0.0,
		"completed": false,
		"reversing": false,
		"hulls": controller.route_reservations.get_reservation(vehicle_id).hulls
	}
	_active_dispatches.append(dispatch_item)

	# Smoothly transition _base_sprite from board anchor offset & board scale to centered parking (only when 2D sprite visible)
	if vv.get("_base_sprite") != null and vv._base_sprite != null:
		var spr: Sprite2D = vv._base_sprite
		if spr.visible:
			var tw_spr := vv.create_tween()
			tw_spr.set_parallel(true)
			tw_spr.tween_property(spr, "position", Vector2.ZERO, motion_plan.duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw_spr.tween_property(spr, "scale", Vector2.ONE, motion_plan.duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		else:
			spr.position = Vector2.ZERO
			spr.scale = Vector2.ONE

	if vv.has_method("set_exhaust_smoke_active"):
		vv.set_exhaust_smoke_active(true, 1.0)

## Builds the complete escape-and-park trajectory for a vehicle.
##
## `start_pos` / `start_rot` / `start_scale` describe where the vehicle starts, so
## the caller decides which coordinate space the route lives in: the pre-departure
## check uses the transit-layer space, and the dispatch itself uses the same space
## after the vehicle has been reparented.
func _build_motion_plan(
		vehicle_id: int,
		slot_id: int,
		corridor: Array[Vector2i],
		start_pos: Vector2,
		start_rot: float,
		start_scale: Vector2,
		perimeter_mode: int = 0,
		use_incoming_lane: bool = true
	) -> BusMotionPlan:
	var vv: VehicleView = _get_live_vehicle_view(vehicle_id)
	if vv == null or slot_id < 0:
		return null
	var target_slot_pos := _get_slot_world_pos(slot_id)
	var slot_rot: float = slot_views[slot_id].rotation if slot_id < slot_views.size() else deg_to_rad(-22.0)

	# Authoritative parking slot dimensions from ParkingSlotView (SLOT_WIDTH = 53.0, SLOT_HEIGHT = 94.0)
	# All normalized short buses have canonical canvas 62x110 and body 48x102 (V) / 46x102 (H).
	# Visual scale is uniform 0.85 everywhere (board, transit, parking) with zero size popping or distortion.
	var parked_size: Vector2 = vv.get_unscaled_parked_size()
	var p_scale_mult: float = parking_root.scale.x if parking_root != null else 1.0
	var final_scale: float = _get_parking_bus_scale(vv) * p_scale_mult
	var final_scale_vec := Vector2(final_scale, final_scale)

	# Compute viewport safe area in transit_layer local coordinates
	var vp = get_viewport()
	var safe_bounds := Rect2(-200.0, -600.0, 400.0, 1200.0)
	if vp != null and transit_layer != null and transit_layer.is_inside_tree():
		var v_rect := vp.get_visible_rect()
		var xf := transit_layer.get_global_transform_with_canvas()
		var top_left_local: Vector2 = xf.affine_inverse() * (v_rect.position + Vector2(3.0, 40.0))
		var btm_right_local: Vector2 = xf.affine_inverse() * (v_rect.end - Vector2(3.0, 40.0))
		var min_x = minf(top_left_local.x, btm_right_local.x)
		var max_x = maxf(top_left_local.x, btm_right_local.x)
		var min_y = minf(top_left_local.y, btm_right_local.y)
		var max_y = maxf(top_left_local.y, btm_right_local.y)
		safe_bounds = Rect2(min_x, min_y, max_x - min_x, max_y - min_y)

	var vm: VehicleModel = controller.vehicles.get(vehicle_id, null) if controller != null else null
	var v_anchor: Vector2i = vm.anchor if vm != null else (vv.vehicle_footprint[0] if not vv.vehicle_footprint.is_empty() else Vector2i.ZERO)
	var b_size: Vector2i = controller.level_data.board_size if controller != null and controller.level_data != null else Vector2i(8, 8)
	var cur_cell_sz: float = _get_current_cell_size()
	var b_xf: Transform2D = board_root.transform if board_root != null else Transform2D.IDENTITY

	# Gather world-space bounds of remaining ON_BOARD vehicles so the route never crosses over top of them
	var board_obstacles: Array[Rect2] = []
	if controller != null:
		for ov_id in controller.vehicles.keys():
			if int(ov_id) == vehicle_id:
				continue
			var ovm: VehicleModel = controller.vehicles[ov_id]
			if ovm == null or ovm.state != VehicleModel.VehicleState.ON_BOARD:
				continue
			var o_cells: Array[Vector2i] = ovm.get_occupied_cells()
			if o_cells.is_empty():
				continue
			var c_min_x: float = 1e9
			var c_max_x: float = -1e9
			var c_min_y: float = 1e9
			var c_max_y: float = -1e9
			for oc in o_cells:
				var local_c := (Vector2(oc) - Vector2(b_size - Vector2i.ONE) * 0.5) * cur_cell_sz
				var wp := b_xf * local_c
				c_min_x = minf(c_min_x, wp.x - cur_cell_sz * 0.42)
				c_max_x = maxf(c_max_x, wp.x + cur_cell_sz * 0.42)
				c_min_y = minf(c_min_y, wp.y - cur_cell_sz * 0.42)
				c_max_y = maxf(c_max_y, wp.y + cur_cell_sz * 0.42)
			board_obstacles.append(Rect2(c_min_x, c_min_y, c_max_x - c_min_x, c_max_y - c_min_y))

	var perimeter_half_width := 0.0
	if perimeter_mode!=0:
		var actual := _traffic_local_hull(vv)
		var visual := stage_3d.get_bus_3d(vv.vehicle_id)
		var axis_x := visual.rea_reference_axis_scale.x if is_instance_valid(visual) else 1.0
		for pt in actual:
			perimeter_half_width=maxf(perimeter_half_width,absf(pt.x)*axis_x*CarJamStage3D.CANONICAL_2D_BUS_LENGTH*start_scale.x/BusVisual3D.GLB_LENGTH)
		perimeter_half_width+=0.5
	return BusMotionPlan.compute_motion_plan(
		vehicle_id,
		controller.session_token if controller != null else 0,
		slot_id,
		start_pos,
		start_rot,
		start_scale,
		vv.vehicle_dir,
		v_anchor,
		vv.vehicle_footprint,
		b_size,
		cur_cell_sz,
		b_xf,
		corridor,
		target_slot_pos,
		slot_rot,
		final_scale_vec,
		safe_bounds,
		0.22, # compact clearance margin
		bus_movement_duration_multiplier,
		board_obstacles,
		perimeter_mode,
		perimeter_half_width,
		_incoming_traffic_lane_y() if use_incoming_lane else INF
	)


## ------------------------------------------------------------------
## ROUTE PREPARATION (pre-departure clearance)
## ------------------------------------------------------------------

## The actual imported mesh silhouette in its local ground plane.
## Mesh hulls are shared by every colour and computed once per model.
static var _traffic_mesh_hulls: Dictionary = {}
var _traffic_pose_hulls: Dictionary = {}
var _failed_departure_signature: Dictionary = {}

func _traffic_local_hull(vv: VehicleView) -> PackedVector2Array:
	var visual := stage_3d.get_bus_3d(vv.vehicle_id) if stage_3d != null else null
	if not is_instance_valid(visual) or visual._body_mesh == null:
		return PackedVector2Array()
	var mesh: Mesh = visual._body_mesh.mesh
	var key := mesh.get_instance_id()
	if not _traffic_mesh_hulls.has(key):
		var points := PackedVector2Array()
		for surface in mesh.get_surface_count():
			var vertices: PackedVector3Array = mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
			for v in vertices:
				# VisualRoot rotates the GLB by PI: nose is now -Z.
				points.append(Vector2(-v.x * BusVisual3D.BUS_WIDTH_SCALE, -v.z * BusVisual3D.BUS_LENGTH_SCALE))
		_traffic_mesh_hulls[key] = Geometry2D.convex_hull(points)
	return _traffic_mesh_hulls[key]


func _traffic_hull(vv: VehicleView, pos: Vector2, rot: float, sc: Vector2, parked: bool = false, on_board: bool = false) -> VehicleRouteReservation.SweptHull:
	var outline := _traffic_local_hull(vv)
	if outline.is_empty():
		return null
	var xf := transit_layer.get_global_transform_with_canvas()
	var canvas_pos := xf * pos
	var plane := CarJamStage3D.BG_PUZZLE_FLOOR_Y if on_board else CarJamStage3D.BG_APRON_Y
	var ground := stage_3d._screen_to_ground_fast(canvas_pos, plane)
	var native := Vector2(CarJamVehicleData.dir_to_vector(vv.vehicle_dir))
	var heading := xf.basis_xform(native.rotated(rot)).normalized()
	var ahead := stage_3d._screen_to_ground_fast(canvas_pos + heading * 12.0, plane)
	var direction := (ahead-ground).normalized()
	var yaw := atan2(-direction.x,-direction.z)
	if parked:
		yaw = -deg_to_rad(CarJamStage3D.BG_BAY_ANGLE_DEG)
	var px_per_unit := get_viewport().get_visible_rect().size.y / maxf(0.1,stage_3d.camera_3d.size)
	var factor := CarJamStage3D.CANONICAL_2D_BUS_LENGTH * sc.x * xf.get_scale().x / (px_per_unit * BusVisual3D.GLB_LENGTH)
	var points := PackedVector2Array()
	var visual := stage_3d.get_bus_3d(vv.vehicle_id)
	var axis := Vector2.ONE
	if is_instance_valid(visual):
		axis=Vector2(visual.rea_reference_axis_scale.x,visual.rea_reference_axis_scale.z)
	for local in outline:
		points.append(Vector2(ground.x,ground.z) + (local * axis * factor).rotated(-yaw))
	return VehicleRouteReservation.SweptHull.new(points,0.002)


func _to_transit_space(global_pos: Vector2) -> Vector2:
	return transit_layer.to_local(global_pos)


func _traffic_view_pose(vv: VehicleView) -> Dictionary:
	var gx := vv.global_transform
	if vv._is_shaking and vv.get_parent() is Node2D:
		gx.origin = vv.get_parent().to_global(vv._orig_board_pos)
	var local := transit_layer.global_transform.affine_inverse() * gx
	return {"pos": local.origin, "rot": local.get_rotation(), "scale": local.get_scale()}


func _traffic_static_hulls(vehicle_id: int, include_reserved: bool = false) -> Dictionary:
	var obstacles := {}
	for id in controller.vehicles:
		if id == vehicle_id or (not include_reserved and controller.route_reservations.has(id)):
			continue
		var model: VehicleModel = controller.vehicles[id]
		if model.state == VehicleModel.VehicleState.COMPLETED:
			continue
		var vv: VehicleView = _get_live_vehicle_view(id)
		if not is_instance_valid(vv):
			continue
		var pose := _traffic_view_pose(vv)
		var on_board:bool=model.state==VehicleModel.VehicleState.ON_BOARD
		var key: Array=[pose.pos,pose.rot,pose.scale,vv.is_in_parking,on_board,vv.get_instance_id()]
		var previous:Dictionary=_traffic_pose_hulls.get(id,{})
		var hull:VehicleRouteReservation.SweptHull
		if previous.get("key",[])==key:
			hull=previous.hull
		else:
			hull=_traffic_hull(vv,pose.pos,pose.rot,pose.scale,vv.is_in_parking,on_board)
			_traffic_pose_hulls[id]={"key":key,"hull":hull}
		if hull!=null:obstacles[id]=hull
	return obstacles


func _traffic_pose_at(plan: BusMotionPlan, vv: VehicleView, off: float) -> VehicleRouteReservation.SweptHull:
	var fraction := clampf(off / plan.total_curve_length,0.0,1.0)
	var rot := VehicleMovement.dispatch_path_rotation(plan.curve,off,plan.front_native,true,true,plan.final_rot_target,plan.start_rot)
	return _traffic_hull(vv,plan.curve.sample_baked(off),rot,VehicleMovement.dispatch_path_scale(fraction,plan.start_scale,plan.final_scale))


## Swept convex envelopes of the complete body, not point or time samples.
## Subdivide turns as well as translation; the small expansion covers the
## chord error between the sampled rotations. Include the exact parked pose.
func _sample_route_hulls(plan: BusMotionPlan, vv: VehicleView) -> Array:
	var hulls: Array = []
	if plan == null or plan.curve == null or plan.total_curve_length <= 0.01:
		return hulls
	var previous := _traffic_hull(vv,plan.start_pos,plan.start_rot,plan.start_scale,false,true)
	if previous == null:
		return hulls
	var off := 0.0
	while off < plan.total_curve_length - 0.00001:
		var next := minf(plan.total_curve_length,off+1.5)
		var a := VehicleMovement.dispatch_path_direction(plan.curve,off)
		var b := VehicleMovement.dispatch_path_direction(plan.curve,next)
		var middle := VehicleMovement.dispatch_path_direction(plan.curve,(off+next)*0.5)
		while maxf(absf(a.angle_to(middle)),absf(middle.angle_to(b))) > 0.035 and next-off > 0.04:
			next = (off+next)*0.5
			b = VehicleMovement.dispatch_path_direction(plan.curve,next)
			middle = VehicleMovement.dispatch_path_direction(plan.curve,(off+next)*0.5)
		var current := _traffic_pose_at(plan,vv,next)
		var mid := _traffic_pose_at(plan,vv,(off+next)*0.5)
		var points := previous.polygon.duplicate()
		points.append_array(mid.polygon)
		points.append_array(current.polygon)
		var hull := VehicleRouteReservation.SweptHull.new(Geometry2D.convex_hull(points),0.003)
		hull.arc_start=off
		hull.arc_end=next
		hulls.append(hull)
		previous = current
		off = next
	var parked := _traffic_hull(vv,plan.final_slot_pos,plan.final_rot_target,plan.final_scale,true)
	var final_points := previous.polygon.duplicate()
	final_points.append_array(parked.polygon)
	var dock := VehicleRouteReservation.SweptHull.new(Geometry2D.convex_hull(final_points),0.003)
	dock.arc_start=plan.total_curve_length
	dock.arc_end=plan.total_curve_length
	hulls.append(dock)
	return hulls


func _traffic_static_conflict(hulls: Array, obstacles: Dictionary) -> int:
	for hull in hulls:
		for id in obstacles:
			if hull.intersects(obstacles[id]):
				return int(id)
	return -1


# Distinct arrival and departure corridors in the same transit coordinates.
# The gap is defined in canvas pixels, so responsive boards retain clearance.
func _incoming_traffic_lane_y() -> float:
	var canvas_scale:=maxf(0.01,transit_layer.get_global_transform_with_canvas().get_scale().y)
	return departure_road_y+32.0/canvas_scale

func _route_reservation_blocker(plan:BusMotionPlan,hulls:Array,vehicle_id:int)->int:
	return int(controller.route_reservations.find_conflict(hulls,plan.total_curve_length,plan.duration,vehicle_id).blocker_id)

func _prepare_vehicle_route(vehicle_id: int, target_slot_id: int, corridor: Array[Vector2i]) -> Dictionary:
	_refresh_traffic_projection()
	_prepared_routes.erase(vehicle_id)
	var vv: VehicleView = _get_live_vehicle_view(vehicle_id)
	if not is_instance_valid(vv) or target_slot_id < 0 or stage_3d == null:
		return {"ok": false}
	# Ground arrivals and departures may coexist. Exclusive VIP and layout
	# transactions still require the roadway to settle.
	if _traffic_layout_pending:
		return {"ok": false, "blocker_id": -1}
	if _traffic_has_vip_flight():
		return {"ok": false, "blocker_id": -1}
	for active in _active_dispatches:
		if active.reversing:return {"ok":false,"blocker_id":active.vehicle_id}
	vv.cancel_board_shake()
	var pose := _traffic_view_pose(vv)
	stage_3d._refresh_cam_proj_cache(get_viewport().get_visible_rect().size)
	var plan := _build_motion_plan(vehicle_id,target_slot_id,corridor,pose.pos,pose.rot,pose.scale)
	var hulls := _sample_route_hulls(plan,vv)
	if hulls.is_empty():
		return {"ok": false}
	var obstacles := _traffic_static_hulls(vehicle_id)
	# An earlier arrival will become a permanent obstacle in its bay.
	# Validate against that exact dock pose now, not after it gets there.
	for active in _active_dispatches:
		if not is_instance_valid(active.view) or active.completed:continue
		var ap:BusMotionPlan=active.plan
		obstacles[active.vehicle_id]=_traffic_hull(active.view,ap.final_slot_pos,ap.final_rot_target,ap.final_scale,true)
	var start_hull:=_traffic_hull(vv,pose.pos,pose.rot,pose.scale,false,true)
	var start_blocker:=controller.route_reservations.start_blocker(start_hull,vehicle_id)
	if start_blocker>=0:return {"ok":false,"blocker_id":start_blocker}
	var blocker := _traffic_static_conflict(hulls,obstacles)
	if blocker!=-1:
		var best: BusMotionPlan = null
		var best_hulls: Array = []
		var alternatives: Array[Vector2i]=[]
		if vv.vehicle_dir==CarJamVehicleData.Direction.DOWN:
			for side in [-1,1,-2,2]:alternatives.append(Vector2i(side,1))
		# Only use the legacy approach as a geometry-safe fallback, not
		# as a way to bypass active traffic reservations.
		alternatives.append(Vector2i(0,0))
		if vv.vehicle_dir==CarJamVehicleData.Direction.DOWN:
			for side in [-1,1,-2,2]:alternatives.append(Vector2i(side,0))
		for spec in alternatives:
			var alternative := _build_motion_plan(vehicle_id,target_slot_id,corridor,pose.pos,pose.rot,pose.scale,spec.x,spec.y==1)
			var samples := _sample_route_hulls(alternative,vv)
			if samples.is_empty() or _traffic_static_conflict(samples,obstacles)!=-1:
				continue
			var fits := true
			var screen := get_viewport().get_visible_rect()
			for h in samples:
				for point in h.polygon:
					var projected := stage_3d._unproject_to_canvas(Vector3(point.x,CarJamStage3D.BG_APRON_Y,point.y))
					if projected.x<screen.position.x-0.5 or projected.x>screen.end.x+0.5:
						fits=false
						break
				if not fits:
					break
			if fits and (best==null or alternative.total_curve_length<best.total_curve_length):
				best=alternative
				best_hulls=samples
		if best!=null:
			plan=best
			hulls=best_hulls
			blocker=-1
	if blocker != -1:
		return {"ok": false,"blocker_id": blocker}
	_prepared_routes[vehicle_id] = {"plan":plan,"slot_id":target_slot_id}
	return {"ok":true,"plan":plan,"hulls":hulls,"route_length":plan.total_curve_length,"duration":plan.duration,"ordered_arrival":true}


func _take_prepared_route(vehicle_id: int, slot_id: int) -> BusMotionPlan:
	var entry = _prepared_routes.get(vehicle_id,null)
	_prepared_routes.erase(vehicle_id)
	if entry == null or int(entry.get("slot_id",-1)) != slot_id:
		return null
	return entry.get("plan")


func _traffic_has_vip_flight() -> bool:
	if not is_instance_valid(controller):
		return false
	for id in controller.vehicles:
		var vm: VehicleModel = controller.vehicles[id]
		if vm.state == VehicleModel.VehicleState.EXITING and not controller.route_reservations.has(id):
			return true
	return false


## Check EVERY swept interval crossed by this simulation step, against
## current bodies as an additional defense against unexpected interruption.
## A complete reservation normally guarantees these checks always pass.
func _traffic_step_blocker(hulls: Array, start: float, end: float, vehicle_id: int) -> int:
	var lo := minf(start,end)
	var hi := maxf(start,end)
	var obstacles := _traffic_static_hulls(vehicle_id,true)
	for hull in hulls:
		if hull.arc_end < lo-0.0001:
			continue
		if hull.arc_start > hi+0.0001:
			break
		for id in obstacles:
			if hull.intersects(obstacles[id]):
				return int(id)
	return -1


## Explicit cancellation is always a reverse journey along the reserved
## original path; the board and bay remain owned until rollback finishes.
func cancel_active_dispatch(vehicle_id: int) -> bool:
	if controller.route_reservations.size()>1:return false
	for d in _active_dispatches:
		if d.vehicle_id==vehicle_id and not d.completed and not d.board_cleared_ref[0]:
			d.reversing=true
			return true
	return false


# A changed viewport projection invalidates world-plane envelopes even when
# the board layout is held fixed. Reproject the same owned trajectories.
func _refresh_traffic_projection() -> void:
	if not is_instance_valid(stage_3d) or not is_instance_valid(transit_layer):
		return
	var vp_size := get_viewport().get_visible_rect().size
	var key := [vp_size, transit_layer.get_global_transform_with_canvas(), stage_3d.camera_3d.global_transform, stage_3d.camera_3d.size]
	if key == _traffic_projection_key:
		return
	_traffic_projection_key = key
	_traffic_pose_hulls.clear()
	_failed_departure_signature.clear()
	stage_3d._refresh_cam_proj_cache(vp_size)
	for d in _active_dispatches:
		if is_instance_valid(d.view):
			d.hulls = _sample_route_hulls(d.plan,d.view)
			var reservation = controller.route_reservations.get_reservation(d.vehicle_id)
			if reservation != null:
				controller.route_reservations.replace_hulls(d.vehicle_id,d.hulls)
	if not _reserved_departure.is_empty() and is_instance_valid(_reserved_departure.view):
		_reserved_departure.hulls = _sample_departure_hulls(_reserved_departure)
		var reservation = controller.route_reservations.get_reservation(_reserved_departure.vehicle_id)
		if reservation != null:
			controller.route_reservations.replace_hulls(_reserved_departure.vehicle_id,_reserved_departure.hulls)


func _traffic_recovery_prompt(d: Dictionary, delta: float) -> void:
	d["wait_time"] = float(d.get("wait_time",0.0))+delta
	if d["wait_time"] > 1.0 and not d.get("recovery_prompted",false):
		d["recovery_prompted"]=true
		_show_toast_message("TRAFFIC BLOCKED - RETRY LEVEL IF NEEDED")
		# Ask before resetting the level; never teleport a trapped vehicle.
		_on_restart_pressed.call_deferred()


## Playback follows only committed reservations. An obstruction never
## grants an overlap exception: return along the owned corridor instead.
func _retry_pending_traffic_taps(delta:float)->void:
	if _pending_traffic_taps.is_empty() or controller.state!=CarJamController.GameState.PLAYING:
		return
	if controller._arrange_animating or _vip_pending or _traffic_has_vip_flight() or _traffic_layout_pending:
		return
	_traffic_tap_retry_time-=delta
	if _traffic_tap_retry_time>0.0:return
	_traffic_tap_retry_time=0.08
	var vid:int=_pending_traffic_taps.front()
	var model:VehicleModel=controller.vehicles.get(vid)
	if model==null or model.state!=VehicleModel.VehicleState.ON_BOARD:
		_pending_traffic_taps.pop_front()
		return
	if controller.parking.find_available_slot()<0:return
	_retrying_traffic_tap=vid
	_traffic_tap_still_waiting=false
	var accepted:=controller.tap_vehicle(vid)
	_retrying_traffic_tap=-1
	if accepted or not _traffic_tap_still_waiting:
		_pending_traffic_taps.erase(vid)

func _tick_bus_transit_simulation(delta: float) -> void:
	if not _active_dispatches.is_empty() or not _reserved_departure.is_empty():
		_refresh_traffic_projection()
	if _traffic_layout_pending and _active_dispatches.is_empty() and not _is_bus_departing and not _traffic_has_vip_flight() and not controller._arrange_animating:
		_update_layout(_traffic_layout_size)
	if not _reserved_departure.is_empty():
		_tick_reserved_departure(delta)
	var done: Array = []
	for d in _active_dispatches:
		var vv = d.view
		if d.completed or d.token != controller.session_token:
			done.append(d)
			continue
		if not is_instance_valid(vv):
			if _restore_cancelled_vehicle(d):
				done.append(d)
			continue
		var duration: float = maxf(0.001,d.duration)
		var old_frac := VehicleMovement.dispatch_path_progress(d.progress,d.plan.curve)
		var step := delta/duration
		var next := clampf(float(d.progress)+(-step if d.reversing else step),0.0,1.0)
		var frac := VehicleMovement.dispatch_path_progress(next,d.plan.curve)
		var old_offset:float=old_frac*d.plan.total_curve_length
		var new_offset:float=frac*d.plan.total_curve_length
		var blocker:int=controller.route_reservations.priority_blocker(d.vehicle_id,d.hulls,old_offset,new_offset) if not d.reversing else -1
		if blocker==-1:
			blocker=_traffic_step_blocker(d.hulls,old_offset,new_offset,d.vehicle_id)
		if blocker != -1:
			# Yield, rather than reversing into later accepted traffic.
			vv.set_exhaust_smoke_active(false)
			if controller.route_reservations.has(blocker):
				continue
			if controller.route_reservations.size()==1 and not d.board_cleared_ref[0]:
				d.reversing=true
			_traffic_recovery_prompt(d,delta)
			continue
		d.wait_time=0.0
		d.progress=next
		d.elapsed_time += delta
		vv.set_exhaust_smoke_active(true,1.0)
		controller.route_reservations.set_offset(d.vehicle_id,frac*d.plan.total_curve_length)
		VehicleMovement.update_dispatch_transform(frac,d.plan.curve,vv,d.target_scale,d.start_scale,true,d.front_native,true,d.final_rot_target,d.clear_t,controller,d.vehicle_id,d.token,d.board_cleared_ref,delta)
		if d.reversing and next <= 0.0:
			if _restore_cancelled_vehicle(d):
				d.completed=true
				done.append(d)
		elif not d.reversing and next >= 1.0:
			d.completed=true
			done.append(d)
			_finish_dispatch_arrival(d)
	for d in done:
		_active_dispatches.erase(d)
	if not done.is_empty():
		_check_next_departure()
	elif not _is_bus_departing and not _departure_queue.is_empty():
		_departure_retry_time-=delta
		if _departure_retry_time<=0.0:
			_check_next_departure()
	_retry_pending_traffic_taps(delta)


func _restore_cancelled_vehicle(d: Dictionary) -> bool:
	var vm: VehicleModel = controller.vehicles.get(d.vehicle_id)
	if vm==null or not controller.cancel_vehicle_dispatch(d.vehicle_id,d.token):
		return false
	var vv = d.view
	if is_instance_valid(vv):
		vv.reparent(vehicle_layer)
		vv.is_dispatched=false
		vv.set_parking_mode(false)
		vv.set_arrow_visible(true)
		vv.set_exhaust_smoke_active(false)
		vv.z_index=0
		if vv._touch_area!=null:
			vv._touch_area.input_pickable=true
	else:
		vv=VehicleView.new()
		vv.setup(vm.id,vm.code,vm.color_id,vm.direction,vm.capacity,vm.footprint,vm.is_mystery)
		vv.scale=d.start_scale
		vv.board_hitbox_cell_size=_get_current_cell_size()
		vv.board_hitbox_visual_scale=vv.scale.x
		vv.tapped.connect(_on_vehicle_tapped)
		vehicle_layer.add_child(vv)
		vehicle_views[vm.id]=vv
		var old_visual = stage_3d.get_bus_3d(vm.id)
		if is_instance_valid(old_visual):
			old_visual.hide()
		stage_3d.remove_vehicle(vm.id)
		stage_3d.register_vehicle(vv,controller.level_data.level_id)
	vv.position=_cell_to_board_local(vm.anchor,controller.level_data.board_size)+_calc_footprint_center_offset(vm.footprint)
	vv.rotation=d.plan.start_rot - board_root.rotation
	vv.scale=d.start_scale
	vv.board_hitbox_cell_size=_get_current_cell_size()
	vv.board_hitbox_visual_scale=vv.scale.x
	_sort_vehicle_layer()
	return true


static func _sat_obb_intersects(
	c_a: Vector2, af_a: Vector2, hl_a: float, hw_a: float,
	c_b: Vector2, af_b: Vector2, hl_b: float, hw_b: float
) -> bool:
	var dx: float = c_b.x - c_a.x
	var dy: float = c_b.y - c_a.y
	var al_ax: float = -af_a.y
	var al_ay: float = af_a.x
	var al_bx: float = -af_b.y
	var al_by: float = af_b.x
	var f_dot: float = absf(af_a.x * af_b.x + af_a.y * af_b.y)
	var fl_dot: float = absf(af_a.x * al_bx + af_a.y * al_by)
	var lf_dot: float = absf(al_ax * af_b.x + al_ay * af_b.y)
	var ll_dot: float = absf(al_ax * al_bx + al_ay * al_by)
	if absf(dx * af_a.x + dy * af_a.y) > (hl_a + hl_b * f_dot + hw_b * fl_dot):
		return false
	if absf(dx * al_ax + dy * al_ay) > (hw_a + hl_b * lf_dot + hw_b * ll_dot):
		return false
	if absf(dx * af_b.x + dy * af_b.y) > (hl_a * f_dot + hw_a * lf_dot + hl_b):
		return false
	if absf(dx * al_bx + dy * al_by) > (hl_a * fl_dot + hw_a * ll_dot + hw_b):
		return false
	return true

## Collision hull length for a vehicle, in board pixels.
## Every vehicle used to get the 2-cell coach's 88 px hull, so the 1-cell car
## variant held bus-sized space, yielded like a bus and stalled traffic that it
## could have cleared.
static func _hull_length_for(v: VehicleView) -> float:
	if v == null or not is_instance_valid(v):
		return 88.0
	var fp = v.vehicle_footprint
	if fp == null or fp.size() <= 1:
		return 64.0
	return 88.0

func _finish_dispatch_arrival(d: Dictionary) -> void:
	var vv: VehicleView = d.view
	if not is_instance_valid(vv):
		return

	if vv.has_method("set_exhaust_smoke_active"):
		vv.set_exhaust_smoke_active(false)

	vv.z_index = 10
	# The path already reaches the exact bay heading before arrival. Commit the
	# same pose, without a second rotation tween competing with reparenting.
	vv.rotation = d.final_rot_target
	vv.position = d.target_slot_pos
	vv.scale = d.target_scale
	if vv.get("_base_sprite") != null and vv._base_sprite != null:
		vv._base_sprite.position = Vector2.ZERO
		vv._base_sprite.scale = Vector2.ONE
	if vv.has_method("set_parking_mode"):
		vv.set_parking_mode(true)

	if not d.board_cleared_ref[0]:
		d.board_cleared_ref[0] = true
		if controller != null and controller.has_method("on_vehicle_cleared_board"):
			controller.on_vehicle_cleared_board(d.vehicle_id, d.token)

	if controller != null:
		controller.on_vehicle_arrived_at_slot(d.vehicle_id, d.slot_id, d.token)
	_check_next_departure()

func _on_vehicle_parked(vehicle_id: int, slot_id: int) -> void:
	var vv: VehicleView = _get_live_vehicle_view(vehicle_id)
	if vv != null and slot_id < slot_views.size():
		vv.set_arrow_visible(false)
		# Reparent to ParkedVehicles and align squarely with slot
		if vv.get_parent() != null:
			vv.get_parent().remove_child(vv)
		parked_vehicles_node.add_child(vv)
		
		# ParkingSlotView and ParkedVehicles are both direct children of parking_root.
		# Setting slot-local position and authoritative uniform scale guarantees
		# zero matrix shear or non-uniform distortion across all board orientations.
		var slot_v: ParkingSlotView = slot_views[slot_id]
		vv.position = slot_v.position
		var target_rot: float = slot_v.rotation
		match vv.vehicle_dir:
			CarJamVehicleData.Direction.UP: target_rot += 0.0
			CarJamVehicleData.Direction.DOWN: target_rot += PI
			CarJamVehicleData.Direction.LEFT: target_rot += PI / 2.0
			CarJamVehicleData.Direction.RIGHT: target_rot += -PI / 2.0
		vv.rotation = target_rot
		var park_scale: float = _get_parking_bus_scale(vv)
		vv.scale = Vector2(park_scale, park_scale)
		if vv.get("_base_sprite") != null and vv._base_sprite != null:
			vv._base_sprite.position = Vector2.ZERO
			vv._base_sprite.scale = Vector2.ONE
			vv._base_sprite.rotation = 0.0

		if vv.has_method("set_parking_mode"):
			vv.set_parking_mode(true)
		if vv.has_method("_update_badge_transform"):
			vv._update_badge_transform()
		if stage_3d != null and is_inside_tree():
			stage_3d.sync_vehicles(0.0, vehicle_views, get_viewport(), _active_dispatches, _departing_vehicle_id)

		slot_views[slot_id].set_state(CarJamParkingManager.SlotState.OCCUPIED)

	_recover_boarding_for_slot(slot_id)
	if slot_id == 0:
		_fill_vip_vehicle(vehicle_id)
		_check_next_departure()

## Shared visibility rule for the selection frame and the landing frame.
func _get_vip_visible_origin(p: Dictionary, screen_rect: Rect2) -> Vector2:
	if p.get("state", "") not in ["CIRCULATING", "FEEDER"]:
		return Vector2.INF
	var pv: PassengerView = p.get("view")
	if not is_instance_valid(pv) or not pv.is_visible_in_tree() or pv.modulate.a <= 0.02 or pv._is_boarding:
		return Vector2.INF
	if stage_3d != null and stage_3d.has_background_glb():
		return stage_3d.get_visible_vip_passenger_origin(pv, screen_rect)
	var origin := pv.get_global_transform_with_canvas().origin
	return origin if screen_rect.grow(-8.0).has_point(origin) else Vector2.INF


func _capture_vip_visible_selection(vehicle_id: int, _slot_id: int) -> void:
	_vip_visible_selection.clear()
	var vehicle: VehicleModel = controller.vehicles.get(vehicle_id, null)
	if vehicle == null:
		return
	var ids: Dictionary = {}
	var screen := get_viewport().get_visible_rect()
	for p in _active_visual_passengers:
		if p.get("color_id", "") == vehicle.color_id and _get_vip_visible_origin(p, screen).is_finite():
			ids[p["id"]] = true
	_vip_visible_selection = {"vehicle_id": vehicle_id, "token": controller.session_token, "ids": ids}


## VIP collects only passengers visible when the vehicle was selected AND
## still visible on landing. Newly arriving people are not direct-collected.
## Remaining seats fill normally through the regular boarding gate.
func _fill_vip_vehicle(vehicle_id: int) -> void:
	if controller == null or controller.state != CarJamController.GameState.PLAYING:
		return
	var vehicle: VehicleModel = controller.vehicles.get(vehicle_id, null)
	if vehicle == null or controller.parking.get_slot_for_vehicle(vehicle_id) != 0:
		return
	if _vip_visible_selection.get("vehicle_id", -1) != vehicle_id or _vip_visible_selection.get("token", -1) != controller.session_token:
		return
	var selected_ids: Dictionary = _vip_visible_selection["ids"]
	_vip_visible_selection.clear()
	var rendered_ids: Dictionary = {}
	for p in _active_visual_passengers:
		if selected_ids.has(p["id"]):
			rendered_ids[p["id"]] = true
	var screen_rect := get_viewport().get_visible_rect()
	var sources: Array = []
	for slot in _circulating_slots:
		var row: PassengerRow = slot.get("row", null)
		if row != null:
			sources.append({"row": row, "rows": _circulating_rows, "slot": slot, "state": "CIRCULATING"})
	var branches: Array = [_feeder_rows_left, _feeder_rows_right] if is_l2_dual_feeder_mode else [_feeder_rows]
	if not _triple_feeders.is_empty():
		branches=[]
		for branch in _triple_feeders:
			branches.append(branch.rows)
	for branch in branches:
		for row in branch:
			sources.append({"row": row, "rows": branch, "slot": {}, "state": "FEEDER"})
	var selected := 0
	for source in sources:
		var row: PassengerRow = source["row"]
		var source_state: String = source["state"]
		for p in row.passengers.duplicate():
			if p["state"] != source_state or p["color_id"] != vehicle.color_id or not rendered_ids.has(p["id"]):
				continue
			if source_state == "FEEDER" and row.progress < -2.0:
				continue
			var origin := _get_vip_visible_origin(p, screen_rect)
			if not origin.is_finite() or not screen_rect.has_point(origin):
				continue
			var pv: PassengerView = p["view"]
			if not controller.try_reserve_boarding(p["id"], vehicle_id, p["color_id"], p.get("group_id", -1)):
				continue
			p["_vip_source"] = source.duplicate()
			p["_vip_source"]["row_index"] = source["rows"].find(row)
			if not source["slot"].is_empty():
				_rea_hold_rollback_lane(source["slot"], p)
			p["vehicle_id"] = vehicle_id
			_vehicle_incoming_runners[vehicle_id] = _vehicle_incoming_runners.get(vehicle_id, 0) + 1
			# Start from the rendered position, without snapping to the row center.
			var parent_xf := (pv.get_parent() as Node2D).get_global_transform_with_canvas()
			pv.position = parent_xf.affine_inverse() * origin
			pv._3d_blend_offset = Vector3.ZERO
			pv._merge_blend_timer = 0.0
			row.passengers.erase(p)
			_feeder_passengers.erase(p)
			_board_circulating_passenger(p, vehicle_id, 0, row.progress, selected / NUM_LANES)
			selected += 1
			if vehicle.passenger_occupancy + controller.get_active_reservations_for_vehicle(vehicle_id) >= vehicle.capacity:
				break
		if row.passengers.is_empty():
			source["rows"].erase(row)
			var slot: Dictionary = source["slot"]
			if not slot.is_empty() and slot.get("row", null) == row:
				slot["row"] = null
			if row.reserved_slot is Dictionary and row.reserved_slot.get("reserved_row", null) == row:
				row.reserved_slot["reserved_row"] = null
			row.reserved_slot = null
		if vehicle.passenger_occupancy + controller.get_active_reservations_for_vehicle(vehicle_id) >= vehicle.capacity:
			break
	if not _triple_feeders.is_empty():
		_sync_triple_feeders()
	elif is_l2_dual_feeder_mode:
		_feeder_rows = _feeder_rows_left + _feeder_rows_right
	if _entrance_active and not is_l2_dual_feeder_mode:
		_entrance_spawn_quota = mini(_entrance_spawn_quota, _feeder_rows.size() + _pending_feeder_rows.size())
		if _entrance_spawn_quota <= 0:
			_entrance_active = false
	_clean_stale_reservations()

func _recover_boarding_for_slot(_slot_id: int) -> void:
	# Handled uniformly in strict FIFO order at exit gate in _process
	pass

func _on_vehicle_blocked(vehicle_id: int, blocker_id: int) -> void:
	if blocker_id>=0 and controller.route_reservations.has(blocker_id):
		if _retrying_traffic_tap==vehicle_id:
			_traffic_tap_still_waiting=true
		elif not _pending_traffic_taps.has(vehicle_id):
			_pending_traffic_taps.append(vehicle_id)
			_traffic_tap_retry_time=0.08
			var waiting_view:=_get_live_vehicle_view(vehicle_id)
			if is_instance_valid(waiting_view):waiting_view.play_yield_pulse()
		return
	# A static puzzle obstruction is still a real blocked move.
	_pending_traffic_taps.erase(vehicle_id)
	_play_haptic("blocked")
	if blocker_id>=0:
		_show_toast_message("PATH BLOCKED")
	var vv: VehicleView = _get_live_vehicle_view(vehicle_id)
	if vv != null:
		vv.play_blocker_highlight()
		var b3d = stage_3d.get_bus_3d(vehicle_id) if stage_3d != null else null
		if is_instance_valid(b3d) and not vv.is_dispatched and not vv.is_in_parking:
			b3d.play_blocked_reaction()
	if blocker_id != -1:
		var blocker_vv: VehicleView = _get_live_vehicle_view(blocker_id)
		if blocker_vv != null:
			blocker_vv.play_blocker_highlight()

# Feature B handler: mystery reveal animation. The controller has already flipped
# is_mystery=false on the model; we drive the visual "?" fade-out on the matching view.
func _on_mystery_revealed(vehicle_id: int) -> void:
	var vv: VehicleView = _get_live_vehicle_view(vehicle_id)
	if vv != null and is_instance_valid(vv):
		vv.reveal_mystery()

# Scoring handler: render the 3-tier star row above the title when a level completes.
# Stored locally so the result panel can re-read it if dismissed + recalled.
var _last_level_stars: int = 0
var _last_level_moves: int = 0
var _last_level_ideal_moves: int = 0

func _on_level_scored(stars: int, move_count: int, ideal_moves: int) -> void:
	_last_level_stars = stars
	_last_level_moves = move_count
	_last_level_ideal_moves = ideal_moves
	# The actual rendering happens inside _show_result_panel once the result overlay is up.
	# Keeping the storage here ensures scores are preserved across the panel reveal/pop.

func _on_boarding_started(vehicle_id: int, _color_id: String, _count: int, _slot_id: int) -> void:
	var vv: VehicleView = _get_live_vehicle_view(vehicle_id)
	if vv != null:
		var v_model: VehicleModel = controller.vehicles.get(vehicle_id, null)
		if v_model != null:
			vv.set_occupancy(v_model.passenger_occupancy)
		vv.play_boarding_pop()

func _on_vehicle_filled(vehicle_id: int, slot_id: int) -> void:
	var vehicle: VehicleModel = controller.vehicles.get(vehicle_id)
	var slot := controller.parking.get_slot(slot_id)
	if vehicle == null or not vehicle.is_full() or slot == null or slot.vehicle_id != vehicle_id:
		return
	if vehicle.state not in [VehicleModel.VehicleState.FULL, VehicleModel.VehicleState.DEPARTING]:
		return
	_play_sfx("bus_depart")
	for queued in _departure_queue:
		if queued.vehicle_id==vehicle_id:
			return
	if _departing_vehicle_id==vehicle_id:
		return
	_departure_queue.append({"vehicle_id":vehicle_id,"slot_id":slot_id})
	_check_next_departure()


## Use the same existing reversing curve and forward-road motion; vary
## only the turn's clearance if the full swept body would hit a neighbor.
func _departure_pose_at(d: Dictionary, offset: float) -> VehicleRouteReservation.SweptHull:
	var vv: VehicleView=d.view
	var rev_len: float=d.reverse_length
	var pos: Vector2
	var rot: float
	if offset<=rev_len:
		pos=d.curve.sample_baked(offset)
		rot=VehicleMovement.dispatch_path_rotation(d.curve,offset,d.native,false,true,d.exit_rot,d.start_rot)
	else:
		pos=d.end_pos.lerp(d.exit_pos,clampf((offset-rev_len)/maxf(0.001,d.drive_length),0.0,1.0))
		rot=d.exit_rot
	return _traffic_hull(vv,pos,rot,d.scale)


func _sample_departure_hulls(d: Dictionary) -> Array:
	var hulls: Array=[]
	var prev:=_traffic_hull(d.view,d.start_pos,d.start_rot,d.scale,true)
	var off:=0.0
	var length: float=d.reverse_length+d.drive_length
	while off<length-0.00001:
		var next:=minf(length,off+1.0)
		var mid:=_departure_pose_at(d,(off+next)*0.5)
		var current:=_departure_pose_at(d,next)
		var points:=prev.polygon.duplicate()
		points.append_array(mid.polygon)
		points.append_array(current.polygon)
		var hull:=VehicleRouteReservation.SweptHull.new(Geometry2D.convex_hull(points),0.005)
		hull.arc_start=off
		hull.arc_end=next
		hulls.append(hull)
		prev=current
		off=next
	return hulls


func _start_vehicle_departure(vehicle_id: int, slot_id: int) -> bool:
	var vehicle: VehicleModel = controller.vehicles.get(vehicle_id)
	if vehicle == null or not vehicle.is_full():
		return false
	var slot:=controller.parking.get_slot(slot_id)
	if slot==null or slot.vehicle_id!=vehicle_id or slot.state not in [CarJamParkingManager.SlotState.OCCUPIED,CarJamParkingManager.SlotState.DEPARTING]:
		return false
	var vv: VehicleView=_get_live_vehicle_view(vehicle_id)
	if not is_instance_valid(vv):
		# A full vehicle whose view was removed has no remaining physical
		# obstruction. Complete its already-earned departure exactly once.
		controller.on_vehicle_departed_from_slot(vehicle_id,slot_id,controller.session_token)
		return true
	var pose:=_traffic_view_pose(vv)
	var slot_rot: float=slot_views[slot_id].rotation
	var road_y:=departure_road_y
	if road_y<=pose.pos.y:
		road_y=pose.pos.y+110.0
	var obstacles:=_traffic_static_hulls(vehicle_id)
	# While all existing routes and static poses are unchanged, retrying a
	# rejected full departure curve cannot succeed. Skip its expensive
	# tessellation until a route finishes or an obstacle actually changes.
	var signature:Array=[slot_id,pose.pos,pose.rot,pose.scale,road_y,controller.route_reservations.get_vehicle_ids()]
	for oid in obstacles:
		signature.append([oid,obstacles[oid].get_instance_id()])
	if _failed_departure_signature.get(vehicle_id,[])==signature:return false

	var native:=Vector2(CarJamVehicleData.dir_to_vector(vv.vehicle_dir))
	var exit_rot:=Vector2.RIGHT.angle()-native.angle()
	# Try original first, then a later turn and modest extra clearance.
	var variants: Array[Vector2]=[Vector2(0.60,0),Vector2(0.75,0),Vector2(0.88,0),Vector2(0.75,8),Vector2(0.85,12),Vector2(0.90,20),Vector2(0.90,28)]
	for spec in variants:
		var curve:=VehicleMovement.build_departure_reverse_curve(pose.pos,slot_rot,road_y+spec.y,spec.x)
		var reverse_len:=curve.get_baked_length()
		var end_pos:=curve.sample_baked(reverse_len)
		var vp_rect:=get_viewport().get_visible_rect()
		var exit_x:=maxf(_to_transit_space(Vector2(vp_rect.size.x+400.0,0.0)).x,end_pos.x+350.0)
		var exit_pos:=Vector2(exit_x,end_pos.y)
		var drive_len:=end_pos.distance_to(exit_pos)
		var d:Dictionary={"vehicle_id":vehicle_id,"slot_id":slot_id,"token":controller.session_token,"view":vv,"curve":curve,"reverse_length":reverse_len,"drive_length":drive_len,"start_pos":pose.pos,"start_rot":pose.rot,"scale":pose.scale,"native":native,"exit_rot":exit_rot,"end_pos":end_pos,"exit_pos":exit_pos,"elapsed":0.0,"offset":0.0,"cleared":false,"duration":VehicleMovement.BUS_DEPARTURE_DURATION*bus_movement_duration_multiplier}
		var hulls:=_sample_departure_hulls(d)
		if hulls.is_empty() or _traffic_static_conflict(hulls,obstacles)!=-1:
			continue
		if not controller.route_reservations.reserve(vehicle_id,slot_id,hulls,reverse_len+drive_len,d.duration):
			continue
		d["hulls"]=hulls
		d["parking_parent"]=vv.get_parent()
		d["parking_z"]=vv.z_index
		_failed_departure_signature.erase(vehicle_id)
		_reserved_departure=d
		_is_bus_departing=true
		_departing_vehicle_id=vehicle_id
		vv.reparent(transit_layer)
		vv.set_parking_mode(false)
		vv.set_exhaust_smoke_active(true,1.0)
		vv.z_index=200
		return true
	_failed_departure_signature[vehicle_id]=signature
	return false


func _tick_reserved_departure(delta: float) -> void:
	var d:=_reserved_departure
	if d.token!=controller.session_token:
		_reserved_departure={}
		_is_bus_departing=false
		_departing_vehicle_id=-1
		return
	var vv=d.view
	if not is_instance_valid(vv):
		_reserved_departure={}
		controller.on_vehicle_departed_from_slot(d.vehicle_id,d.slot_id,d.token)
		return
	var reversing: bool = d.get("reversing",false)
	var next:=clampf(float(d.elapsed)+(-delta if reversing else delta),0.0,float(d.duration))
	var reverse_time: float=d.duration*0.60
	var offset: float
	if next<=reverse_time:
		var turn_t := clampf(next / maxf(0.001, reverse_time), 0.0, 1.0)
		offset = d.reverse_length * turn_t * turn_t * (3.0 - 2.0 * turn_t)
	else:
		var t:=clampf((next-reverse_time)/maxf(0.001,d.duration-reverse_time),0.0,1.0)
		offset=d.reverse_length+d.drive_length*t*t
	if _traffic_step_blocker(d.hulls,d.offset,offset,d.vehicle_id)!=-1:
		d["reversing"] = true
		vv.set_exhaust_smoke_active(false)
		_traffic_recovery_prompt(d,delta)
		return
	d.elapsed=next
	d.offset=offset
	d["wait_time"]=0.0
	vv.set_exhaust_smoke_active(true,1.0)
	controller.route_reservations.set_offset(d.vehicle_id,offset)
	if offset<=d.reverse_length:
		vv.position=d.curve.sample_baked(offset)
		vv.rotation=VehicleMovement.dispatch_path_rotation(d.curve,offset,d.native,false,true,d.exit_rot,d.start_rot)
	else:
		vv.position=d.end_pos.lerp(d.exit_pos,clampf((offset-d.reverse_length)/maxf(0.001,d.drive_length),0.0,1.0))
		vv.rotation=d.exit_rot
	if reversing and next<=0.0:
		# Retraced the entire reserved route. Keep this full bus's bay owned
		# and retry departure only after traffic clearance.
		vv.reparent(d.parking_parent)
		vv.z_index=d.parking_z
		vv.global_position=transit_layer.to_global(d.start_pos)
		vv.global_rotation=transit_layer.global_rotation+d.start_rot
		vv.set_parking_mode(true)
		vv.set_exhaust_smoke_active(false)
		var vm: VehicleModel=controller.vehicles[d.vehicle_id]
		vm.state=VehicleModel.VehicleState.FULL
		controller.route_reservations.release(d.vehicle_id)
		_departure_queue.append({"vehicle_id":d.vehicle_id,"slot_id":d.slot_id})
		_reserved_departure={}
		_is_bus_departing=false
		_departing_vehicle_id=-1
		_departure_retry_time=0.25
		return
	if not reversing and not d.cleared and next>=reverse_time:
		d.cleared=true
		controller.on_vehicle_cleared_slot(d.vehicle_id,d.slot_id,d.token)
	if next>=d.duration:
		vv.set_exhaust_smoke_active(false)
		vv.hide()
		_reserved_departure={}
		controller.on_vehicle_departed_from_slot(d.vehicle_id,d.slot_id,d.token)


func _check_next_departure() -> void:
	if _checking_departure_queue or _is_bus_departing or _traffic_has_vip_flight() or controller._arrange_animating:
		return
	for active in _active_dispatches:
		if active.reversing:return
	if _traffic_layout_pending:
		if not _active_dispatches.is_empty():return
		_update_layout(_traffic_layout_size)
	_departure_retry_time=0.25
	_checking_departure_queue=true
	for item in _departure_queue.duplicate():
		if _start_vehicle_departure(item.vehicle_id,item.slot_id):
			_departure_queue.erase(item)
			break
	_checking_departure_queue=false


func _on_vehicle_departed(vehicle_id: int, slot_id: int) -> void:
	if slot_id < slot_views.size():
		slot_views[slot_id].set_state(CarJamParkingManager.SlotState.EMPTY)
	if stage_3d != null:
		stage_3d.remove_vehicle(vehicle_id)
	# Remove the registry entry BEFORE freeing the visual, so no input,
	# layout or delayed boarding callback can retrieve a departed view.
	var vv := _get_live_vehicle_view(vehicle_id)
	vehicle_views.erase(vehicle_id)
	if is_instance_valid(vv):
		if vv.get_parent() != null:
			vv.get_parent().remove_child(vv)
		vv.queue_free()
	if vehicle_id == _departing_vehicle_id:
		_is_bus_departing = false
		_departing_vehicle_id = -1
		_reserved_departure.clear()
	for item in _departure_queue.duplicate():
		if item.vehicle_id == vehicle_id:
			_departure_queue.erase(item)
	_check_next_departure()
	_re_evaluate_waiting_queues()

func _re_evaluate_waiting_queues() -> void:
	# Re-evaluate all currently docked buses to claim newly accessible circulating passengers
	for i in range(slot_views.size()):
		var slot = controller.parking.get_slot(i)
		if slot != null and slot.state == CarJamParkingManager.SlotState.OCCUPIED and slot.vehicle_id != -1:
			_recover_boarding_for_slot(i)

func _on_parking_updated() -> void:
	for i in slot_views.size():
		var slot := controller.parking.get_slot(i)
		if slot != null:
			slot_views[i].set_unlocked(slot.is_unlocked)
			slot_views[i].set_state(slot.state)
	if stage_3d != null and controller != null:
		stage_3d.sync_parking_slots(slot_views, controller.parking)

func _on_queue_updated() -> void:
	_fill_passenger_track()

func _on_level_completed() -> void:
	# Guard: the win flow must only run once per session, AND must never override
	# a failure outcome (a stray late signal can't resurrect victory UI).
	if _result_outcome == "victory":
		return
	if _result_outcome == "failure":
		# Failure is terminal for this attempt; do not flip to victory.
		return
	_result_outcome = "victory"
	_is_level_ending = true
	_play_sfx("level_win")
	_play_haptic("success")
	_lock_gameplay_inputs()
	_stop_failure_animations()
	_vip_pending = false
	_set_vip_button_active_visual(false)
	if _toast_panel != null:
		if _toast_tween != null and _toast_tween.is_valid():
			_toast_tween.kill()
		_toast_panel.visible = false
	level_completed.emit()

	if _result_scrim != null:
		_result_scrim.color = Color(0.05, 0.12, 0.22, 0.78)
		_result_scrim.modulate.a = 0.0
		var stw := create_tween()
		stw.tween_property(_result_scrim, "modulate:a", 1.0, 0.20).set_trans(Tween.TRANS_QUAD)
		_celebration_tweens.append(stw)

	var gc = get_tree().root.get_node_or_null("GameController")
	var current_num: int = 1
	if gc != null:
		current_num = int(gc.current_level_number)
	elif controller != null and controller.level_data != null:
		current_num = int(controller.level_data.level_id)
	var next_num: int = current_num + 1

	if _session_run_id.is_empty():
		_session_run_id = "%d_%d_%d" % [current_num, Time.get_ticks_msec(), randi()]

	# 1. Authoritative Currency Award (+50 Coins for completed levels)
	var award_amount: int = 50
	var old_coins: int = 0
	var new_coins: int = award_amount
	var save_mgr = get_tree().root.get_node_or_null("SaveManager")
	if save_mgr != null:
		old_coins = save_mgr.get_coins()
		if not _reward_claimed_for_session:
			_reward_claimed_for_session=save_mgr.commit_level_completion(current_num,_session_run_id,award_amount)
		new_coins=save_mgr.get_coins()
		if not _reward_claimed_for_session:
			award_amount=0

	# Ensure score and moves are available cleanly
	if _last_level_moves == 0 and controller != null:
		_last_level_moves = controller.move_count
		var ideal: int = controller.level_data.ideal_moves if controller.level_data != null else 0
		_last_level_ideal_moves = ideal
		var _st: int = 1
		if ideal > 0:
			if _last_level_moves <= ideal:
				_st = 3
			elif _last_level_moves <= int(ceil(float(ideal) * 1.5)):
				_st = 2
		_last_level_stars = _st

	if _star_row_label != null and is_instance_valid(_star_row_label):
		_star_row_label.queue_free()
		_star_row_label = null
	if _star_subtitle_label != null and is_instance_valid(_star_subtitle_label):
		_star_subtitle_label.queue_free()
		_star_subtitle_label = null

	var has_next: bool = (gc != null and gc.has_level(next_num))
	if _failure_center != null:
		_failure_center.visible = false
	if result_retry_btn != null:
		result_retry_btn.visible = false
	if result_home_btn != null:
		result_home_btn.visible = false

	if is_instance_valid(top_bar):
		top_bar.visible = false
	result_overlay.visible = true
	if _victory_popup != null and is_instance_valid(_victory_popup):
		result_title_label = _victory_popup.title_label
		result_subtitle_label = _victory_popup.subtitle_label
		reward_badge = _victory_popup.reward_card
		reward_badge_label = _victory_popup.reward_amount_label
		result_btn = _victory_popup.action_button
		result_btn_label = _victory_popup.action_button_label
		_victory_popup.configure_and_show(current_num, has_next, award_amount, _firework_nodes, _celebration_tweens, new_coins > old_coins)
		if save_mgr != null and not _reward_claimed_for_session:
			_victory_popup.subtitle_label.text="Save failed. Tap to retry."

	# Launch flying coin counter celebration synced with RewardCard
	_start_victory_celebration(old_coins, new_coins)

## Star features removed per user request ("remove star features from this game")
func _render_star_row() -> void:
	if _star_row_label != null and is_instance_valid(_star_row_label):
		_star_row_label.queue_free()
		_star_row_label = null
	if _star_subtitle_label != null and is_instance_valid(_star_subtitle_label):
		_star_subtitle_label.queue_free()
		_star_subtitle_label = null

func _on_puzzle_failed() -> void:
	# Guard: failure flow runs once per session.
	if _result_outcome == "failure":
		return
	if _result_outcome == "victory":
		return
	_result_outcome = "failure"
	_is_level_ending = true
	_play_sfx("level_fail")
	_play_haptic("failure")
	_lock_gameplay_inputs()
	_stop_celebration_effects()
	_stop_failure_animations()
	_vip_pending = false
	_set_vip_button_active_visual(false)
	level_failed.emit()

	# Dismiss any active toast immediately so it doesn't overlap failure popup
	if _toast_panel != null:
		if _toast_tween != null and _toast_tween.is_valid():
			_toast_tween.kill()
		_toast_panel.visible = false

	if _victory_popup != null:
		_victory_popup.visible = false
	if _out_of_space_popup != null:
		_failure_center = _out_of_space_popup
	if _failure_center != null:
		_failure_center.visible = true
	if _fail_title_label != null:
		result_title_label = _fail_title_label
	if _fail_subtitle_label != null:
		result_subtitle_label = _fail_subtitle_label
	if _fail_reward_badge != null:
		reward_badge = _fail_reward_badge
	if _fail_reward_badge_label != null:
		reward_badge_label = _fail_reward_badge_label
	if _fail_btn != null:
		result_btn = _fail_btn
	if _fail_btn_label != null:
		result_btn_label = _fail_btn_label

	if result_title_label != null:
		result_title_label.text = "No Space"
	if result_subtitle_label != null:
		result_subtitle_label.text = "No parking spaces left!"
		result_subtitle_label.visible = false

	# Hide victory-only progression action and reward elements cleanly
	if result_btn != null:
		result_btn.visible = false
	if reward_badge != null:
		reward_badge.visible = false
	if coin_counter_wrapper != null:
		coin_counter_wrapper.visible = false

	if result_retry_btn != null:
		result_retry_btn.visible = true
	if result_home_btn != null:
		result_home_btn.visible = true

	result_overlay.visible = true
	_start_failure_animations()

func _start_failure_animations() -> void:
	if _result_scrim != null:
		_result_scrim.color = Color(0.05, 0.09, 0.16, 0.68)
		_result_scrim.modulate.a = 0.0
		var tw_scrim := create_tween()
		tw_scrim.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		tw_scrim.tween_property(_result_scrim, "modulate:a", 1.0, 0.18).set_trans(Tween.TRANS_QUAD)
		_failure_tweens.append(tw_scrim)

	if _out_of_space_popup != null:
		_out_of_space_popup.show_warning(_failure_tweens)

func _spawn_slot_block_overlays() -> void:
	pass

func _stop_failure_animations() -> void:
	for tw in _failure_tweens:
		if is_instance_valid(tw) and tw.is_valid():
			tw.kill()
	_failure_tweens.clear()

	for n in _failure_temp_nodes:
		if is_instance_valid(n):
			n.queue_free()
	_failure_temp_nodes.clear()

	if _out_of_space_popup != null:
		_out_of_space_popup.stop_effects()
	if _result_scrim != null:
		_result_scrim.color = Color(0.05, 0.10, 0.18, 0.72)

func _on_result_next_pressed() -> void:
	# Defensive: if the user somehow taps this button outside a victory state,
	# do nothing rather than silently advancing levels.
	if _result_outcome != "victory":
		return
	if _next_pressed:
		return
	# A failed disk write must not lose the legitimate completed attempt.
	var sm=get_node_or_null("/root/SaveManager")
	if sm!=null and not _reward_claimed_for_session:
		var level_id:int=controller.level_data.level_id
		if not sm.commit_level_completion(level_id,_session_run_id,50):
			if is_instance_valid(_victory_popup):
				_victory_popup.subtitle_label.text="Save failed. Tap to retry."
				_victory_popup.allow_retry()
			return
		_reward_claimed_for_session=true
	_next_pressed = true
	_cleanup_level_tweens()
	get_tree().paused = false
	var gc = get_tree().root.get_node_or_null("GameController")
	if gc != null:
		var next_num: int = gc.current_level_number + 1
		if gc.has_level(next_num):
			gc.start_level(next_num)
		else:
			# Final authored level: return gracefully to Main Menu
			gc.goto_scene("res://scenes/main.tscn")

func _on_result_retry_pressed() -> void:
	if _result_outcome != "failure":
		return
	_cleanup_level_tweens()
	get_tree().paused = false
	var gc = get_tree().root.get_node_or_null("GameController")
	if gc != null:
		gc.start_level(gc.current_level_number)
	else:
		get_tree().reload_current_scene()

func _exit_tree() -> void:
	PassengerView.default_render_2d = true
	_cleanup_level_tweens()

func _cleanup_level_tweens() -> void:
	_stop_celebration_effects()
	_stop_failure_animations()
	_active_dispatches.clear()
	_prepared_routes.clear()
	_traffic_pose_hulls.clear()
	_failed_departure_signature.clear()
	_pending_traffic_taps.clear()
	_traffic_tap_retry_time=0.0
	_retrying_traffic_tap=-1
	_reserved_departure.clear()
	_traffic_layout_pending = false
	if is_instance_valid(controller):
		controller.route_reservations.clear()
	if transit_layer != null and is_instance_valid(transit_layer):
		for child in transit_layer.get_children():
			if child is VIPFlyingRigClass or child is VIPAirLiftClass:
				if child.has_method("cancel_flight"):
					child.cancel_flight()
				elif child.has_method("cancel_rescue"):
					child.cancel_rescue()
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
		_toast_tween = null
	for vid in vehicle_views.keys():
		if is_instance_valid(vehicle_views[vid]):
			var vv = vehicle_views[vid]
			if vv._shake_tween != null and vv._shake_tween.is_valid():
				vv._shake_tween.kill()
			if vv._badge_tween != null and vv._badge_tween.is_valid():
				vv._badge_tween.kill()
			if vv._pop_tween != null and vv._pop_tween.is_valid():
				vv._pop_tween.kill()

func _stop_celebration_effects() -> void:
	for tw in _celebration_tweens:
		if is_instance_valid(tw) and tw.is_valid():
			tw.kill()
	_celebration_tweens.clear()

	if _victory_popup != null and is_instance_valid(_victory_popup):
		_victory_popup.stop_effects()

	for n in _firework_nodes:
		if is_instance_valid(n):
			n.queue_free()
	_firework_nodes.clear()

func _format_number(n: int) -> String:
	var s := str(abs(n))
	var res := ""
	var count := 0
	for i in range(s.length() - 1, -1, -1):
		res = s[i] + res
		count += 1
		if count % 3 == 0 and i > 0:
			res = "," + res
	if n < 0:
		res = "-" + res
	return res

func _start_victory_celebration(old_coins: int, new_coins: int) -> void:
	# Note: Do not wipe confetti/entrance tweens spawned right before this call by _victory_popup
	if victory_coin_counter != null:
		victory_coin_counter.visible = true
		victory_coin_counter.pivot_offset = victory_coin_counter.size * 0.5
		victory_coin_counter.set_displayed_balance(old_coins)
		victory_coin_counter.scale = Vector2(0.8, 0.8)
		var ctw = create_tween()
		ctw.tween_property(victory_coin_counter, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_celebration_tweens.append(ctw)
	elif coin_counter_wrapper != null:
		coin_counter_wrapper.visible = true
		coin_counter_wrapper.pivot_offset = coin_counter_wrapper.size * 0.5
		coin_counter_wrapper.scale = Vector2(0.8, 0.8)
		var ctw = create_tween()
		ctw.tween_property(coin_counter_wrapper, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_celebration_tweens.append(ctw)
	if coin_balance_label != null:
		coin_balance_label.text = _format_number(old_coins)

	if new_coins <= old_coins:
		if is_instance_valid(_victory_popup):
			_victory_popup.finish_collection()
		if victory_coin_counter != null:
			victory_coin_counter.set_displayed_balance(new_coins)
		elif coin_balance_label != null:
			coin_balance_label.text = _format_number(new_coins)
		return

	var ltw = create_tween()
	ltw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	ltw.tween_interval(0.68)
	ltw.tween_callback(func():
		if _result_outcome == "victory" and result_overlay != null and result_overlay.visible:
			_launch_coin_flight_animation(old_coins, new_coins)
	)
	_celebration_tweens.append(ltw)

func _spawn_firework_burst(pos_ratio: Vector2, burst_color: Color) -> void:
	if result_overlay == null or not is_inside_tree():
		return
	var vp_rect := get_viewport().get_visible_rect()
	var spawn_pos := Vector2(vp_rect.size.x * pos_ratio.x, vp_rect.size.y * pos_ratio.y)

	var emitter := CPUParticles2D.new()
	emitter.position = spawn_pos
	emitter.emitting = true
	emitter.one_shot = true
	emitter.explosiveness = 0.95
	emitter.lifetime = 0.9
	emitter.amount = 28
	emitter.direction = Vector2.UP
	emitter.spread = 180.0
	emitter.gravity = Vector2(0, 180.0)
	emitter.initial_velocity_min = 100.0
	emitter.initial_velocity_max = 240.0
	emitter.scale_amount_min = 3.5
	emitter.scale_amount_max = 6.5
	emitter.color = burst_color

	# Add behind the center dialog so fireworks explode around it
	if _result_scrim != null:
		var scrim_idx = _result_scrim.get_index()
		result_overlay.add_child(emitter)
		result_overlay.move_child(emitter, scrim_idx + 1)
	else:
		result_overlay.add_child(emitter)
		result_overlay.move_child(emitter, 0)

	_firework_nodes.append(emitter)

	var cleanup_tw = create_tween()
	cleanup_tw.tween_interval(1.1)
	cleanup_tw.tween_callback(func():
		if is_instance_valid(emitter):
			_firework_nodes.erase(emitter)
			emitter.queue_free()
	)
	_celebration_tweens.append(cleanup_tw)

func _launch_coin_flight_animation(old_coins: int, new_coins: int) -> void:
	if result_overlay == null or not is_inside_tree():
		return
	var start_pos := _victory_popup.reward_coin_icon.get_global_rect().get_center() if is_instance_valid(_victory_popup) and is_instance_valid(_victory_popup.reward_coin_icon) else reward_badge.get_global_rect().get_center()
	var target_pos: Vector2 = victory_coin_counter.get_coin_target_global_pos() if is_instance_valid(victory_coin_counter) else Vector2(44, 48)
	var target_getter := func() -> Vector2:
		return victory_coin_counter.get_coin_target_global_pos() if is_instance_valid(victory_coin_counter) else target_pos
	var on_arrival := func(arrived: int, total: int):
		if _result_outcome != "victory":
			return
		var roll := int(round(lerpf(old_coins, new_coins, float(arrived) / total)))
		if is_instance_valid(victory_coin_counter):
			victory_coin_counter.pulse_coin_icon()
			victory_coin_counter.set_displayed_balance(roll)
		elif is_instance_valid(coin_balance_label):
			coin_balance_label.text = _format_number(roll)
	var on_finished := func():
		if _result_outcome != "victory":
			return
		var sm = get_tree().root.get_node_or_null("SaveManager")
		var balance: int = sm.get_coins() if is_instance_valid(sm) else new_coins
		if is_instance_valid(victory_coin_counter):
			victory_coin_counter.set_displayed_balance(balance)
		elif is_instance_valid(coin_balance_label):
			coin_balance_label.text = _format_number(balance)
		if is_instance_valid(_victory_popup):
			_victory_popup.finish_collection()
	var fx := PremiumPopup.play_coin_collection(result_overlay, start_pos, target_pos, new_coins - old_coins, target_getter, on_arrival, on_finished)
	_firework_nodes.append(fx)

# -----------------------------------------------------------------
# RESPONSIVE HUD & SAFE AREA
# -----------------------------------------------------------------

func _get_gameplay_safe_top(target_w: float = 0.0, target_h: float = 0.0) -> float:
	var vp := get_viewport()
	var vp_h: float = target_h if target_h > 0.0 else (vp.get_visible_rect().size.y if vp else 844.0)
	var vp_w: float = target_w if target_w > 0.0 else (vp.get_visible_rect().size.x if vp else 390.0)
	var win_size: Vector2i = DisplayServer.window_get_size()
	var safe_top: float = 0.0
	if win_size.y > 0 and DisplayServer.has_method("get_display_safe_area"):
		var safe_rect: Rect2i = DisplayServer.get_display_safe_area()
		if safe_rect.position.y > 0:
			safe_top = float(safe_rect.position.y) / float(win_size.y) * vp_h
	if win_size.y > 0 and DisplayServer.has_method("get_display_cutouts"):
		var cutouts = DisplayServer.get_display_cutouts()
		for c in cutouts:
			if c is Rect2:
				var cb: float = (c.position.y + c.size.y) / float(win_size.y) * vp_h
				if cb > safe_top:
					safe_top = cb
	var is_tall: bool = (vp_h / maxf(1.0, vp_w)) > 1.8
	var min_safe: float = 24.0 if is_tall else 12.0
	return maxf(safe_top + 2.0, min_safe)


func _build_hud() -> void:
	hud = CanvasLayer.new()
	hud.name = "HUD"
	add_child(hud)

	safe_area_root = Control.new()
	safe_area_root.name = "SafeAreaRoot"
	safe_area_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	safe_area_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(safe_area_root)

	var s_top: float = _get_gameplay_safe_top()
	var top_y_pos: float = maxf(12.0, s_top - 10.0)

	# TopBar: Level X, Restart, Pause (Splash/Loading frosted porcelain + azure dome controls)
	top_bar = Control.new()
	top_bar.name = "TopBar"
	top_bar.anchor_left = 0.0
	top_bar.anchor_right = 1.0
	top_bar.anchor_top = 0.0
	top_bar.anchor_bottom = 0.0
	top_bar.offset_left = 16.0
	top_bar.offset_right = -16.0
	top_bar.offset_top = top_y_pos
	top_bar.offset_bottom = top_y_pos + 52.0
	safe_area_root.add_child(top_bar)

	var btn_restart := PremiumPopup.create_texture_button(
		PremiumPopup.TEX_BTN_RESTART,
		Vector2(48, 48),
		_on_restart_pressed,
		"BtnRestart",
		{"press_scale": 0.94, "press_dur": 0.05, "release_dur": 0.07}
	)
	btn_restart.process_mode = Node.PROCESS_MODE_ALWAYS
	btn_restart.anchor_left = 0.0
	btn_restart.anchor_top = 0.0
	btn_restart.offset_left = 0.0
	btn_restart.offset_top = 0.0
	top_bar.add_child(btn_restart)

	var top_gc = get_tree().root.get_node_or_null("GameController") if is_inside_tree() and get_tree() and get_tree().root else null
	var curr_lvl: int = top_gc.current_level_number if (top_gc and "current_level_number" in top_gc) else 1

	var header_container := CenterContainer.new()
	header_container.name = "HeaderCenter"
	header_container.anchor_left = 0.22
	header_container.anchor_right = 0.78
	header_container.anchor_top = 0.0
	header_container.anchor_bottom = 1.0
	header_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_child(header_container)

	level_title_label = Label.new()
	level_title_label.name = "HeaderLabel"
	level_title_label.text = "LEVEL %d" % curr_lvl
	level_title_label.custom_minimum_size = Vector2(156, 44)
	level_title_label.size = Vector2(156, 44)
	level_title_label.pivot_offset = Vector2(78, 22)
	level_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	level_title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	level_title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ClayStyle.apply_label_style(level_title_label, 26, Color.WHITE, Color("0F2856"), 6, Color(0.02, 0.10, 0.25, 0.45), Vector2(0, 2), true)
	header_container.add_child(level_title_label)

	var level_hit := Button.new()
	level_hit.name = "LevelHeaderHit"
	level_hit.set_anchors_preset(Control.PRESET_FULL_RECT)
	level_hit.flat = true
	level_hit.focus_mode = Control.FOCUS_NONE
	level_hit.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	var empty_lv := StyleBoxEmpty.new()
	for st_n in ["normal", "hover", "pressed", "focus", "disabled"]:
		level_hit.add_theme_stylebox_override(st_n, empty_lv)
	ClayStyle.apply_clay_squish(level_hit, 0.0, 0.94, level_title_label)
	level_hit.pressed.connect(func():
		_play_sfx("ui_click")
		_on_switch_level_pressed()
	)
	level_title_label.add_child(level_hit)

	var btn_pause := PremiumPopup.create_texture_button(
		PremiumPopup.TEX_BTN_PAUSE,
		Vector2(48, 48),
		_on_pause_pressed,
		"BtnPause",
		{"press_scale": 0.94, "press_dur": 0.05, "release_dur": 0.07}
	)
	btn_pause.process_mode = Node.PROCESS_MODE_ALWAYS
	btn_pause.anchor_left = 1.0
	btn_pause.anchor_right = 1.0
	btn_pause.offset_left = -48.0
	btn_pause.offset_right = 0.0
	btn_pause.offset_top = 0.0
	btn_pause.offset_bottom = 48.0
	top_bar.add_child(btn_pause)

	# Calculate bottom safe area
	var win_sz: Vector2i = DisplayServer.window_get_size()
	var vp_ref := get_viewport()
	var vp_h_ref: float = vp_ref.get_visible_rect().size.y if vp_ref else 844.0
	var bottom_inset: float = 0.0
	if win_sz.y > 0:
		var safe_r: Rect2i = DisplayServer.get_display_safe_area()
		var b_px: float = float(win_sz.y - (safe_r.position.y + safe_r.size.y))
		if b_px > 0:
			bottom_inset = b_px / float(win_sz.y) * vp_h_ref
	var safe_bottom: float = maxf(bottom_inset + 14.0, 18.0)

	# BoosterBar (VIP, Arrange, Shuffle) — clean standalone floating 3D feature buttons
	booster_bar = Control.new()
	booster_bar.name = "BoosterBar"
	booster_bar.clip_contents = false
	booster_bar.anchor_left = 0.0
	booster_bar.anchor_right = 1.0
	booster_bar.anchor_top = 1.0
	booster_bar.anchor_bottom = 1.0
	booster_bar.offset_left = 14.0
	booster_bar.offset_right = -14.0
	booster_bar.offset_top = -safe_bottom - 100.0
	booster_bar.offset_bottom = -safe_bottom
	safe_area_root.add_child(booster_bar)

	var b_hbox := HBoxContainer.new()
	b_hbox.name = "BoosterHBox"
	b_hbox.clip_contents = false
	b_hbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	b_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	b_hbox.add_theme_constant_override("separation", 22)
	booster_bar.add_child(b_hbox)

	var save_mgr = get_tree().root.get_node_or_null("SaveManager") if is_inside_tree() and get_tree() and get_tree().root else null
	if save_mgr != null and save_mgr.has_signal("boosters_changed") and not save_mgr.boosters_changed.is_connected(_on_save_boosters_changed):
		save_mgr.boosters_changed.connect(_on_save_boosters_changed)

	# Keep exact key alignment with ShopPopup: VIP="extra_bay", Arrange="undo", Shuffle="hint"
	var boosters = [
		{"name": "VIP", "tex": PremiumPopup.TEX_BTN_BOOSTER_VIP, "save_key": "extra_bay"},
		{"name": "Arrange", "tex": PremiumPopup.TEX_BTN_BOOSTER_ARRANGE, "save_key": "undo"},
		{"name": "Shuffle", "tex": PremiumPopup.TEX_BTN_BOOSTER_SHUFFLE, "save_key": "hint"}
	]

	for b_info in boosters:
		var vbox := VBoxContainer.new()
		vbox.name = "%sColumn" % b_info["name"]
		vbox.clip_contents = false
		vbox.alignment = BoxContainer.ALIGNMENT_CENTER
		vbox.add_theme_constant_override("separation", 5)

		var cb := Callable()
		match b_info["name"]:
			"VIP":
				cb = _on_vip_button_pressed
			"Arrange":
				cb = _on_arrange_button_pressed
			"Shuffle":
				cb = _on_jumble_button_pressed

		var btn := PremiumPopup.create_texture_button(
			b_info["tex"],
			Vector2(76, 74),
			cb,
			"%sButton" % b_info["name"],
			{"press_scale": 0.94, "press_dur": 0.05, "release_dur": 0.07}
		)
		btn.clip_contents = false
		# Original supplied PNG already contains its white base, depth and shadow.
		# Do not distort the authored proportions or overlay another shadow.
		var btn_art := btn.find_child("ButtonArt", true, false) as TextureRect
		if btn_art != null:
			btn_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			btn_art.material = null

		match b_info["name"]:
			"VIP":
				vip_button = btn
				_build_vip_lock_overlay(btn)
			"Arrange":
				arrange_button = btn
			"Shuffle":
				jumble_button = btn

		# Bold white feature label raised slightly up on the glossy blue container face
		var label_host: Node = btn.get_node_or_null("VisualWrap")
		if label_host == null:
			label_host = btn
		var f_lbl := Label.new()
		f_lbl.name = "FeatureLabel"
		f_lbl.text = "Level 2" if (b_info["name"] == "VIP" and _is_vip_locked()) else ("Jumble" if b_info["name"] == "Shuffle" else b_info["name"])
		f_lbl.visible = b_info["name"] == "VIP" and _is_vip_locked()
		f_lbl.z_index = 4
		f_lbl.anchor_left = 0.04
		f_lbl.anchor_right = 0.96
		f_lbl.anchor_top = 0.56
		f_lbl.anchor_bottom = 0.87
		f_lbl.offset_left = 0.0
		f_lbl.offset_right = 0.0
		f_lbl.offset_top = 0.0
		f_lbl.offset_bottom = 0.0
		f_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		f_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		f_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ClayStyle.apply_label_style(f_lbl, 13, Color.WHITE, Color("07265A"), 4, Color(0.02, 0.08, 0.24, 0.45), Vector2(0, 1.5), true)
		label_host.add_child(f_lbl)

		vbox.add_child(btn)
		if b_info["name"] == "VIP":
			_update_vip_lock_visual()

		b_hbox.add_child(vbox)

	# In-game settings: the pause action still freezes gameplay, while the
	# popup uses the same persistent toggles as the home settings.
	pause_overlay = Control.new()
	pause_overlay.name = "PauseOverlay"
	pause_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause_overlay.visible = false
	pause_overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	hud.add_child(pause_overlay)

	var p_handles := PremiumPopup.build_popup(
		"PausePopupLayer",
		"Paused",
		_on_resume_pressed,
		{"panel_aspect": 1.02, "z_index": 20}
	)
	pause_overlay.set_meta("popup_handles", p_handles)
	pause_overlay.add_child(p_handles["root"])

	var p_content := p_handles["content"] as Control
	var p_sz := p_handles["content_size"] as Vector2
	var p_vbox := VBoxContainer.new()
	p_vbox.name = "BodyVBox"
	p_vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	p_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	p_vbox.add_theme_constant_override("separation", 9)
	p_content.add_child(p_vbox)

	var row_w := minf(p_sz.x * 0.96, 296.0)
	var row_h := clampf(row_w * (216.0 / 1250.0), 46.0, 54.0)
	PremiumPopup.add_settings_rows(p_vbox, get_tree().root.get_node_or_null("SettingsManager"), Vector2(row_w, row_h))
	var action_gap := Control.new()
	action_gap.custom_minimum_size.y = 3.0
	action_gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p_vbox.add_child(action_gap)

	var p_btn_sz := PremiumPopup.compute_pair_button_size(p_sz.x, 10.0, 128.0 / 322.0)
	var p_btn_w := p_btn_sz.x
	var p_btn_h := p_btn_sz.y
	var p_btns := HBoxContainer.new()
	p_btns.name = "ActionsHBox"
	p_btns.alignment = BoxContainer.ALIGNMENT_CENTER
	p_btns.add_theme_constant_override("separation", 10)
	p_vbox.add_child(p_btns)

	var resume_slot := PremiumPopup.create_slotted_button(
		PremiumPopup.TEX_BTN_RESUME,
		Vector2(p_btn_w, p_btn_h),
		_on_resume_pressed,
		"ResumeButton"
	)
	p_btns.add_child(resume_slot["slot"])

	var home_slot_ref := {}
	var home_slot := PremiumPopup.create_slotted_button(
		PremiumPopup.TEX_BTN_HOME,
		Vector2(p_btn_w, p_btn_h),
		func():
			var hb := home_slot_ref.get("btn") as TextureButton
			if hb != null:
				if hb.disabled:
					return
				PremiumPopup.set_button_disabled(hb, true)
			get_tree().paused = false
			var p_gc = get_tree().root.get_node_or_null("GameController") if get_tree() and get_tree().root else null
			if p_gc:
				p_gc.goto_scene("res://scenes/main.tscn"),
		"HomeButton"
	)
	home_slot_ref["btn"] = home_slot["button"]
	p_btns.add_child(home_slot["slot"])

	# ResultOverlay
	result_overlay = Control.new()
	result_overlay.name = "ResultOverlay"
	result_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	result_overlay.visible = false
	result_overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	hud.add_child(result_overlay)

	var res_bg := ColorRect.new()
	res_bg.color = Color(0.03, 0.11, 0.24, 0.72)
	res_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	res_bg.mouse_filter = Control.MOUSE_FILTER_STOP
	result_overlay.add_child(res_bg)
	_result_scrim = res_bg

	# Top-left Coin Balance Pill (Using reusable CoinCounterHUD)
	victory_coin_counter = CoinCounterHUDClass.new()
	victory_coin_counter.name = "ResultCoinCounter"
	victory_coin_counter.z_index = 45
	victory_coin_counter.custom_minimum_size = Vector2(160, 40)
	victory_coin_counter.size = Vector2(160, 40)
	victory_coin_counter.pivot_offset = Vector2(80, 20)
	victory_coin_counter.offset_left = 20.0
	victory_coin_counter.offset_top = maxf(14.0, s_top - 2.0)
	victory_coin_counter.visible = false
	result_overlay.add_child(victory_coin_counter)

	# Compatibility bindings
	coin_counter_wrapper = victory_coin_counter
	coin_counter_icon = victory_coin_counter.coin_target_node
	coin_balance_label = victory_coin_counter.balance_label

	_out_of_space_popup = OutOfSpacePopupClass.new()
	_out_of_space_popup.retry_pressed.connect(_on_result_retry_pressed)
	_out_of_space_popup.home_pressed.connect(func():
		_stop_failure_animations()
		get_tree().paused = false
		var gc = get_tree().root.get_node_or_null("GameController")
		if gc:
			gc.goto_scene("res://scenes/main.tscn")
	)
	result_overlay.add_child(_out_of_space_popup)
	_out_of_space_popup.ensure_built()
	_failure_center = _out_of_space_popup

	_victory_popup = LevelCompletePopupClass.new()
	_victory_popup.next_pressed.connect(_on_result_next_pressed)
	result_overlay.add_child(_victory_popup)

	result_retry_btn = _out_of_space_popup.retry_button
	result_home_btn = _out_of_space_popup.home_button

	result_overlay.move_child(victory_coin_counter, -1)
	_fail_title_label = _out_of_space_popup.title_label
	_fail_subtitle_label = _out_of_space_popup.subtitle_label
	_fail_reward_badge = _out_of_space_popup.reward_stub
	_fail_reward_badge_label = _out_of_space_popup.reward_stub.get_child(0) as Label
	_fail_btn = _out_of_space_popup.result_btn_stub
	_fail_btn_label = _out_of_space_popup.result_btn_stub.get_node("ButtonLabel") as Label

	# --- Premium 3D Independent Restart Confirmation Popup ---
	restart_confirm_overlay = Control.new()
	restart_confirm_overlay.name = "RestartConfirmOverlay"
	restart_confirm_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	restart_confirm_overlay.visible = false
	restart_confirm_overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	hud.add_child(restart_confirm_overlay)

	var rc_handles := PremiumPopup.build_popup(
		"RestartPopupLayer",
		"Restart?",
		_confirm_restart_no,
		{"panel_aspect": 0.82, "z_index": 20}
	)
	restart_confirm_overlay.set_meta("popup_handles", rc_handles)
	restart_confirm_overlay.add_child(rc_handles["root"])

	var rc_content := rc_handles["content"] as Control
	var rc_sz := rc_handles["content_size"] as Vector2
	var rc_vbox := VBoxContainer.new()
	rc_vbox.name = "BodyVBox"
	rc_vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rc_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	rc_vbox.add_theme_constant_override("separation", 8)
	rc_content.add_child(rc_vbox)

	var rc_icon_center := CenterContainer.new()
	rc_icon_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rc_vbox.add_child(rc_icon_center)
	var rc_icon_art := PremiumPopup.make_tex_rect(
		PremiumPopup.TEX_RESTART_ILLUSTRATION,
		Vector2(92.0, 92.0),
		"RestartIllustration"
	)
	rc_icon_center.add_child(rc_icon_art)

	var rc_lbl := Label.new()
	rc_lbl.name = "PromptLabel"
	rc_lbl.text = "Restart this level?"
	rc_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ClayStyle.apply_label_style(rc_lbl, 20, PremiumPopup.COL_NAVY_TEXT, Color.TRANSPARENT, 0, Color(1, 1, 1, 0.35), Vector2(0, 1), true)
	rc_vbox.add_child(rc_lbl)

	var rc_btn_sz := PremiumPopup.compute_pair_button_size(rc_sz.x, 10.0, 132.0 / 319.0)
	var rc_btn_w := rc_btn_sz.x
	var rc_btn_h := rc_btn_sz.y
	var rc_btns := HBoxContainer.new()
	rc_btns.name = "ActionsHBox"
	rc_btns.alignment = BoxContainer.ALIGNMENT_CENTER
	rc_btns.add_theme_constant_override("separation", 10)
	rc_vbox.add_child(rc_btns)

	var no_slot := PremiumPopup.create_slotted_button(
		PremiumPopup.TEX_BTN_NO,
		Vector2(rc_btn_w, rc_btn_h),
		_confirm_restart_no,
		"NoButton"
	)
	rc_btns.add_child(no_slot["slot"])

	var yes_slot := PremiumPopup.create_slotted_button(
		PremiumPopup.TEX_BTN_YES,
		Vector2(rc_btn_w, rc_btn_h),
		_confirm_restart_yes,
		"YesButton"
	)
	rc_btns.add_child(yes_slot["slot"])

	# 8. Parking Full Toast Popup
	_setup_toast_ui()


func _calc_highest_bus_visual_y() -> float:
	var highest_y := 999999.0
	if board_root == null or vehicle_views == null:
		return highest_y
	for vid in vehicle_views:
		var vv: VehicleView = _get_live_vehicle_view(vid)
		if not is_instance_valid(vv) or not vv.visible:
			continue
		if vv.is_in_parking:
			continue
		
		var tw := 62.0
		var th := 110.0
		for c in vv.get_children():
			if c is Sprite2D and c.texture != null:
				tw = c.texture.get_size().x
				th = c.texture.get_size().y
				break
		
		var hw := tw / 2.0
		var hh := th / 2.0
		var corners = [
			Vector2(-hw, -hh), Vector2(hw, -hh),
			Vector2(hw, hh), Vector2(-hw, hh)
		]
		for corner in corners:
			var world_pt: Vector2 = board_root.transform * (vv.transform * corner)
			highest_y = minf(highest_y, world_pt.y)
			
	return highest_y


func _update_layout(override_vp_size: Vector2 = Vector2.ZERO) -> void:
	if is_instance_valid(controller) and (_is_bus_departing or not _active_dispatches.is_empty() or _traffic_has_vip_flight() or controller._arrange_animating):
		_traffic_layout_pending = true
		_traffic_layout_size = override_vp_size
		return
	_traffic_layout_pending = false
	_paused_stage_settled = false
	if world_root == null:
		return
	var vp := get_viewport()
	var vp_size: Vector2 = override_vp_size if override_vp_size != Vector2.ZERO else (vp.get_visible_rect().size if vp != null else Vector2.ZERO)
	if vp_size.x <= 0.0 or vp_size.y <= 0.0:
		vp_size = Vector2(720, 1280)

	# --------------------------------------------------------------------------
	# Responsive Frame Calculation:
	# In landscape mode: do NOT change game portrait to landscape. Keep a centered portrait frame.
	# In portrait mode: support all device aspect ratios (9:21, 9:20, 9:19.5, 9:16, 3:4).
	# --------------------------------------------------------------------------
	var frame_w: float = vp_size.x
	var frame_h: float = vp_size.y
	var frame_x: float = 0.0

	if vp_size.x > vp_size.y:
		# Landscape mode: constrain active content to portrait aspect ratio (9:16 ~ 0.5625)
		frame_w = vp_size.y * (9.0 / 16.0)
		frame_x = (vp_size.x - frame_w) * 0.5
	else:
		if (vp_size.x / vp_size.y) > 0.62:
			frame_w = vp_size.y * 0.60
			frame_x = (vp_size.x - frame_w) * 0.5
		else:
			frame_w = vp_size.x
			frame_x = 0.0

	# Query display safe insets in viewport coordinates
	var safe_top: float = _get_gameplay_safe_top(frame_w, frame_h)
	var safe_bottom: float = 12.0
	var win_sz = DisplayServer.window_get_size()
	if win_sz.y > 0 and DisplayServer.has_method("get_display_safe_area"):
		var safe_rect = DisplayServer.get_display_safe_area()
		if safe_rect.size.y > 0:
			var btm_inset = win_sz.y - (safe_rect.position.y + safe_rect.size.y)
			if btm_inset > 0:
				safe_bottom = maxf(12.0, float(btm_inset) / float(win_sz.y) * frame_h + 4.0)

	# Responsive HUD proportions across phones, notched screens, and tablets
	var hud_s: float = clampf(frame_w / 390.0, 0.90, 1.32)
	var hud_side_pad: float = clampf(frame_w * 0.042, 14.0, 28.0)
	var top_btn_sz: float = roundf(48.0 * hud_s)
	var booster_btn_sz: float = roundf(74.0 * hud_s)
	var booster_sep_y: float = 0.0
	var booster_bar_h: float = booster_btn_sz + 2.0

	# Adjust HUD SafeAreaRoot
	if safe_area_root != null and is_instance_valid(safe_area_root):
		safe_area_root.set_anchors_preset(Control.PRESET_TOP_LEFT)
		safe_area_root.position = Vector2(frame_x, 0.0)
		safe_area_root.size = Vector2(frame_w, frame_h)

	if top_bar != null and is_instance_valid(top_bar):
		top_bar.set_anchors_preset(Control.PRESET_TOP_LEFT)
		top_bar.position = Vector2(hud_side_pad, maxf(12.0, safe_top - 8.0))
		top_bar.size = Vector2(maxf(120.0, frame_w - hud_side_pad * 2.0), top_btn_sz)
		var b_res := top_bar.get_node_or_null("BtnRestart") as TextureButton
		if b_res != null:
			b_res.custom_minimum_size = Vector2(top_btn_sz, top_btn_sz)
			b_res.size = Vector2(top_btn_sz, top_btn_sz)
			b_res.pivot_offset = Vector2(top_btn_sz * 0.5, top_btn_sz * 0.5)
			b_res.set_meta("_base_y", 0.0)
		var b_pau := top_bar.get_node_or_null("BtnPause") as TextureButton
		if b_pau != null:
			b_pau.custom_minimum_size = Vector2(top_btn_sz, top_btn_sz)
			b_pau.size = Vector2(top_btn_sz, top_btn_sz)
			b_pau.offset_left = -top_btn_sz
			b_pau.offset_right = 0.0
			b_pau.offset_top = 0.0
			b_pau.offset_bottom = top_btn_sz
			b_pau.pivot_offset = Vector2(top_btn_sz * 0.5, top_btn_sz * 0.5)
			b_pau.set_meta("_base_y", 0.0)
		if level_title_label != null and is_instance_valid(level_title_label):
			var lvl_w := roundf(156.0 * hud_s)
			var lvl_h := roundf(44.0 * hud_s)
			level_title_label.custom_minimum_size = Vector2(lvl_w, lvl_h)
			level_title_label.size = Vector2(lvl_w, lvl_h)
			level_title_label.pivot_offset = Vector2(lvl_w * 0.5, lvl_h * 0.5)
			level_title_label.add_theme_font_size_override("font_size", int(round(26.0 * hud_s)))
			level_title_label.add_theme_constant_override("outline_size", maxi(4, int(round(6.0 * hud_s))))

	if booster_bar != null and is_instance_valid(booster_bar):
		booster_bar.clip_contents = false
		booster_bar.set_anchors_preset(Control.PRESET_TOP_LEFT)
		booster_bar.position = Vector2(hud_side_pad, frame_h - maxf(safe_bottom, frame_h * 0.060) - booster_bar_h)
		var b_bar_w := maxf(120.0, frame_w - hud_side_pad * 2.0)
		booster_bar.size = Vector2(b_bar_w, booster_bar_h)
		var b_sep := int(round(clampf(frame_w * 0.070, 20.0, 42.0)))
		var b_hbox := booster_bar.get_node_or_null("BoosterHBox") as HBoxContainer
		if b_hbox != null:
			b_hbox.clip_contents = false
			b_hbox.offset_top = 0.0
			b_hbox.offset_bottom = 0.0
			b_hbox.add_theme_constant_override("separation", b_sep)
			for col_node in b_hbox.get_children():
				if col_node is VBoxContainer:
					(col_node as VBoxContainer).clip_contents = false
					(col_node as VBoxContainer).add_theme_constant_override("separation", int(round(booster_sep_y)))
				for ch in col_node.get_children():
					if ch is TextureButton:
						ch.custom_minimum_size = Vector2(booster_btn_sz, booster_btn_sz)
						ch.size = Vector2(booster_btn_sz, booster_btn_sz)
						ch.pivot_offset = Vector2(booster_btn_sz * 0.5, booster_btn_sz * 0.5)
						if ch.has_meta("_base_y"):
							ch.remove_meta("_base_y")
						var inner_lbl := ch.find_child("FeatureLabel", true, false) as Label
						if inner_lbl != null:
							inner_lbl.add_theme_font_size_override("font_size", int(round(12.0 * hud_s)))
							inner_lbl.add_theme_constant_override("outline_size", maxi(3, int(round(4.0 * hud_s))))
		_update_vip_lock_visual()

	# 1. Determine local bounding sizes
	var track_scale_val: float = 1.0
	var track_min_local_y: float = -130.0
	var track_gateway_y: float = 54.0
	if current_track_shape_def != null:
		track_gateway_y = current_track_shape_def.gateway_center_y
		if current_track_shape_def.main_curve != null:
			var pts: PackedVector2Array = current_track_shape_def.main_curve.get_baked_points()
			if not pts.is_empty():
				track_min_local_y = pts[0].y
				for p in pts:
					if p.y < track_min_local_y:
						track_min_local_y = p.y
	elif is_l2_dual_feeder_mode:
		track_min_local_y = -L2_R_CENTER
		track_gateway_y = L2_R_CENTER
	else:
		track_min_local_y = -L1_R_CENTER * 2.0
		track_gateway_y = L1_R_CENTER

	# Outermost passenger lane offset (-1.5 * 17.5 = -26.25) + 2x figure head & bounce height (~29.0)
	var track_pass_top_local_y: float = track_min_local_y - 55.0
	var track_total_upper_span: float = track_gateway_y - track_pass_top_local_y
	var parking_h = ParkingSlotView.SLOT_HEIGHT # 61.5 Authoritative ParkingSlotView height (75% scale)
	var parking_eff_h: float = 70.5 # Effective rotated slot height (94.0 * 0.75)
	var board_cells_w = float(controller.level_data.board_size.x) if controller != null and controller.level_data != null else 7.0
	var board_cells_h = float(controller.level_data.board_size.y) if controller != null and controller.level_data != null else 7.0
	var current_cell_sz: float = _get_current_cell_size()
	var board_local_size = max(board_cells_w, board_cells_h) * current_cell_sz
	# Straight vs 45 deg isometric bounds
	var is_straight_board: bool = (board_root != null and is_zero_approx(board_root.rotation))
	var board_angle: float = board_root.rotation if board_root != null else 0.0
	var board_pixel_w: float = current_cell_sz * (board_cells_w * absf(cos(board_angle)) + board_cells_h * absf(sin(board_angle)))
	var board_pixel_h: float = current_cell_sz * (board_cells_w * absf(sin(board_angle)) + board_cells_h * absf(cos(board_angle)))
	
	# 2. RESPONSIVE GEOMETRY & SPACE ALLOCATION
	var lvl_id: int = 1
	if controller != null and controller.level_data != null:
		lvl_id = controller.level_data.level_id

	# Level badge bottom in screen coordinates + guaranteed breathing gap to track
	var top_bar_bot_screen_y: float = (top_bar.position.y + top_bar.size.y) if (top_bar != null and is_instance_valid(top_bar)) else (safe_top + top_btn_sz)
	var booster_bar_top_screen_y: float = (booster_bar.position.y) if (booster_bar != null and is_instance_valid(booster_bar)) else (frame_h - safe_bottom - booster_bar_h)

	# Base Inter-track connector gap (track gateway to parking platform wall)
	# Clean snug proportion matching Level 1 reference across all levels (no oversized gap)
	var base_track_to_plat_gap: float = 46.0
	var min_band_h: float = 38.0 # Grey platform apron below parking slots
	var base_upper_world_h: float = track_total_upper_span + base_track_to_plat_gap + (16.0 + parking_eff_h + 14.0 + min_band_h)

	var min_sep_to_board: float = 34.0
	var min_btm_pad: float = 20.0
	var base_lower_world_h: float = min_sep_to_board + board_pixel_h + min_btm_pad

	const MIN_TOP_CLEARANCE_SCREEN: float = 8.0
	var min_avail_screen_h: float = booster_bar_top_screen_y - (top_bar_bot_screen_y + MIN_TOP_CLEARANCE_SCREEN)
	var base_total_world_h: float = base_upper_world_h + base_lower_world_h

	var screen_safe_w: float = frame_w * 0.94
	var slot_spacing: float = SLOT_SPACING
	var slots_count: int = controller.level_data.parking_slots_count if controller != null and controller.level_data != null else 4
	var parking_w: float = float(max(1, slots_count - 1)) * slot_spacing + 26.0
	var board_padded_w: float = board_pixel_w + 60.0
	var track_system_w: float = 350.0 if is_l2_dual_feeder_mode else 340.0
	var required_w: float = maxf(maxf(parking_w, board_padded_w), track_system_w)

	var scale_w: float = screen_safe_w / required_w
	var scale_h: float = min_avail_screen_h / base_total_world_h
	var scale_factor: float = clampf(minf(scale_w, scale_h), 0.38, 2.20)

	# Authoritative Level 1 reference scale normalization for parking slots and elements:
	# Guarantees parking bay and board dimensions match Level 1 identically on all levels.
	var target_parking_global_scale: float = scale_factor
	var l1_board_cells: float = 6.0
	var l1_board_px: float = l1_board_cells * 58.0 * sqrt(2.0)
	var l1_upper_h: float = 134.0 + 46.0 + (16.0 + 69.9 + 14.0 + 38.0)
	var l1_lower_h: float = 34.0 + l1_board_px + 20.0
	var l1_total_h: float = l1_upper_h + l1_lower_h
	var l1_req_w: float = l1_board_px + 60.0
	var l1_scale_w: float = screen_safe_w / l1_req_w
	var l1_scale_h: float = min_avail_screen_h / l1_total_h
	var l1_ref_scale: float = clampf(minf(l1_scale_w, l1_scale_h), 0.38, 2.20)
	target_parking_global_scale = l1_ref_scale

	# Standardize Level 2 and straight puzzle boards to match Level 1 compact scale
	scale_factor = minf(scale_factor, l1_ref_scale)

	# Apply scale to world root
	world_root.scale = Vector2(scale_factor, scale_factor)
	world_root.position = Vector2.ZERO

	if stage_3d != null and stage_3d.has_background_glb():
		var bg_anchors: Dictionary = _prepare_3d_background_anchors(vp_size)
		if not bg_anchors.is_empty():
			var bg_px_per_unit: float = float(bg_anchors.get("px_per_unit", 25.0))
			var pz_top_y: float = float(bg_anchors.get("puzzle_top_y", top_bar_bot_screen_y + 180.0))
			# Fit the real board rectangle to the reference-style playfield.
			# The previous square + oversized reference cell padding shrank
			# every level regardless of its actual occupied geometry.
			var board_w_actual: float = board_cells_w * current_cell_sz if is_straight_board else board_pixel_w
			var board_h_actual: float = board_cells_h * current_cell_sz if is_straight_board else board_pixel_h
			# A straight board with downward-facing vehicles on its outer
			# columns needs room to turn around into the perimeter roadway.
			# Reserve that corridor during responsive layout, not by allowing
			# the bus to clip through another bus or outside the viewport.
			var width_fraction := 0.88
			if is_straight_board and controller!=null and controller.level_data!=null:
				for v in controller.level_data.vehicles:
					if v.direction!=CarJamVehicleData.Direction.DOWN:
						continue
					for cell in v.footprint:
						var col: int = v.anchor.x+cell.x
						if col==0 or col==board_cells_w-1:
							width_fraction=0.80
							break
					if width_fraction<0.88:
						break
			var avail_bw: float = minf(frame_w * width_fraction, 13.6 * bg_px_per_unit)
			var avail_bh: float = maxf(140.0, (booster_bar_top_screen_y - 12.0) - (pz_top_y + 12.0))
			var padded_bw: float = board_w_actual + current_cell_sz * 0.50
			var padded_bh: float = board_h_actual + current_cell_sz * 0.50
			scale_factor = clampf(minf(avail_bw / maxf(100.0, padded_bw), avail_bh / maxf(100.0, padded_bh)), 0.42, 1.32)
			world_root.scale = Vector2(scale_factor, scale_factor)
			_apply_3d_background_layout(vp_size, scale_factor, board_h_actual, booster_bar_top_screen_y, bg_anchors)
			if victory_coin_counter != null and is_instance_valid(victory_coin_counter):
				var v_h: float = clampf(frame_w * 0.10, 38.0, 42.0)
				var v_w: float = clampf(v_h * 4.2, 156.0, 178.0)
				victory_coin_counter.custom_minimum_size = Vector2(v_w, v_h)
				victory_coin_counter.size = Vector2(v_w, v_h)
				victory_coin_counter.pivot_offset = Vector2(v_w * 0.5, v_h * 0.5)
				victory_coin_counter.position = Vector2(frame_x + 20.0, maxf(14.0, safe_top - 2.0))
			elif coin_counter_wrapper != null:
				coin_counter_wrapper.offset_top = safe_top
				coin_counter_wrapper.offset_left = frame_x + 20.0
			if stage_3d != null and is_inside_tree():
				stage_3d.sync_vehicles(0.0, vehicle_views, get_viewport(), _active_dispatches, _departing_vehicle_id)
			return

	var half_h: float = (frame_h / 2.0) / scale_factor

	var parking_scale_mult: float = target_parking_global_scale / scale_factor
	if parking_root != null:
		parking_root.scale = Vector2(parking_scale_mult, parking_scale_mult)

	var eff_parking_h: float = parking_eff_h * parking_scale_mult
	var eff_parking_w: float = parking_w * parking_scale_mult

	# Distribute vertical surplus intelligently across tall devices (19.5:9, 21:9)
	var total_needed_screen_h: float = base_total_world_h * scale_factor
	var surplus_screen_h: float = maxf(0.0, min_avail_screen_h - total_needed_screen_h)

	# Clean top clearance below Level badge: shifted slightly higher to lift upper section
	var top_clearance_screen: float = MIN_TOP_CLEARANCE_SCREEN + minf(8.0, surplus_screen_h * 0.04)
	var extra_gap_world: float = (surplus_screen_h * 0.04) / scale_factor
	var track_to_parking_gap: float = base_track_to_plat_gap + extra_gap_world

	# Track positioning anchored directly from top clearance
	var track_top_screen_y: float = top_bar_bot_screen_y + top_clearance_screen
	var track_top_world_y: float = (track_top_screen_y - (frame_h / 2.0)) / scale_factor
	var track_y: float = track_top_world_y - track_pass_top_local_y
	var track_bottom: float = track_y + track_gateway_y

	# Parking platform positioning with generous clear spacing (bottom red circle)
	var plat_top: float = track_bottom + (track_to_parking_gap - 16.0)
	var parking_y: float = plat_top + 16.0 + (eff_parking_h / 2.0)
	var parking_bottom: float = parking_y + (eff_parking_h / 2.0)
	var partition_y: float = parking_bottom + 14.0
	var divider_y: float = partition_y + min_band_h

	# Lower playfield: puzzle board balanced between divider_y and booster bar
	var btm_safe_y: float = ((booster_bar_top_screen_y - 12.0) - (frame_h / 2.0)) / scale_factor
	var lower_space: float = btm_safe_y - divider_y
	var board_surplus: float = maxf(0.0, lower_space - (board_pixel_h + min_sep_to_board + min_btm_pad))
	var board_top_gap: float = min_sep_to_board + (board_surplus * 0.45)
	var board_y: float = divider_y + board_top_gap + (board_pixel_h / 2.0)

	var separator_y: float = divider_y
	var p_scale_layout: float = _get_parking_bus_scale() * parking_scale_mult
	var app_d_layout: float = (102.0 * p_scale_layout * 0.5) + (ParkingSlotView.SLOT_HEIGHT * parking_scale_mult * 0.5) + 18.0
	var slot_r_layout: float = deg_to_rad(-22.0)
	departure_road_y = parking_y + (Vector2(0.0, app_d_layout).rotated(slot_r_layout)).y

	# Passenger track streamlined to compact 3D proportions
	if passenger_track_root != null:
		passenger_track_root.scale = Vector2(track_scale_val, track_scale_val)
		passenger_track_root.position = Vector2(0, track_y)

	# Parking strip positioned lower with clear visual separation
	if parking_root != null:
		parking_root.position = Vector2(0, parking_y)

	# Puzzle board in the lower middle area
	if board_root != null:
		board_root.position = Vector2(0, board_y)

	if platform_bg != null:
		platform_bg.position = Vector2.ZERO # drawn relative to world_root
		
		# Full screen bounds in local space
		var local_bottom = (frame_h / scale_factor) + 1000.0 # extend way down
		
		# Deck plateau width (comfortably frames parking slots matching user red guides)
		var deck_w = maxf(620.0, eff_parking_w + 120.0)
		
		# Width needs to cover entire screen width
		var visible_w = vp_size.x / scale_factor
		var full_w = visible_w + 200.0
		
		var track_bottom_y = track_bottom
		platform_bg.setup_full(plat_top, local_bottom, full_w, partition_y, separator_y, deck_w, visible_w, track_bottom_y, parking_y, eff_parking_h)
		if current_track_shape_def != null:
			platform_bg.gateway_hw = current_track_shape_def.gateway_half_width


	# Responsive Feeder Track Extension:
	# Calculate the top-right offscreen coordinate in passenger_track_root's local space
	var top_local_y: float = -half_h - track_y
	var feeder_top_y: float = minf(top_local_y - 120.0, -950.0)
	if is_dual_track_mode:
		for t in _tracks:
			var fx: float = -265.0 if t.track_id == 0 else 265.0
			_update_single_track_feeder_curve(t, Vector2(fx, feeder_top_y))
		if passenger_track_bg != null:
			var track_rend = passenger_track_bg.get_node_or_null("TrackRenderer") as CarJamTrackRenderer
			if track_rend != null:
				track_rend.plat_top_local = plat_top - track_y
				track_rend.queue_redraw()
	else:
		var right_offscreen_x: float = maxf(950.0, (vp_size.x / scale_factor) / 2.0 + 350.0)
		_update_feeder_curve(Vector2(right_offscreen_x, minf(feeder_top_y, -650.0)))

		if passenger_track_bg != null:
			var track_rend = passenger_track_bg.get_node_or_null("TrackRenderer") as CarJamTrackRenderer
			if track_rend != null:
				track_rend.plat_top_local = plat_top - track_y
				track_rend.queue_redraw()

	if garden_bg != null:
		var divider_screen_y: float = (vp_size.y / 2.0) + (divider_y * scale_factor)
		var track_screen_y: float = (vp_size.y / 2.0) + (track_y * scale_factor)
		garden_bg.update_layout(vp_size, track_screen_y, scale_factor, divider_screen_y)

	if victory_coin_counter != null and is_instance_valid(victory_coin_counter):
		var v_h: float = clampf(frame_w * 0.10, 38.0, 42.0)
		var v_w: float = clampf(v_h * 4.2, 156.0, 178.0)
		victory_coin_counter.custom_minimum_size = Vector2(v_w, v_h)
		victory_coin_counter.size = Vector2(v_w, v_h)
		victory_coin_counter.pivot_offset = Vector2(v_w * 0.5, v_h * 0.5)
		victory_coin_counter.position = Vector2(frame_x + 20.0, maxf(14.0, safe_top - 2.0))
	elif coin_counter_wrapper != null:
		coin_counter_wrapper.offset_top = safe_top
		coin_counter_wrapper.offset_left = frame_x + 20.0

	if stage_3d != null and is_inside_tree():
		stage_3d.sync_vehicles(0.0, vehicle_views, get_viewport(), _active_dispatches, _departing_vehicle_id)

func _canvas_to_world(canvas_pt: Vector2, vp_size: Vector2, scale_factor: float) -> Vector2:
	return (canvas_pt - vp_size * 0.5) / maxf(0.01, scale_factor)

func _prepare_3d_background_anchors(vp_size: Vector2) -> Dictionary:
	if stage_3d == null or not stage_3d.has_background_glb():
		return {}
	if current_track_shape_def != null:
		stage_3d.set_track_shape_for_level(current_track_shape_def)
	stage_3d.update_viewport_size(vp_size)
	return stage_3d.get_layout_anchors(null)

static func _build_smooth_curve_from_pts(pts: PackedVector2Array, is_closed: bool) -> Curve2D:
	var curve := Curve2D.new()
	curve.bake_interval = 1.0
	var n := pts.size()
	if n < 2:
		return curve
	for i in n:
		var p_prev: Vector2 = pts[(i - 1 + n) % n] if is_closed else pts[maxi(0, i - 1)]
		var p_next: Vector2 = pts[(i + 1) % n] if is_closed else pts[mini(n - 1, i + 1)]
		var tang: Vector2 = (p_next - p_prev) * 0.16
		var h_in: Vector2 = -tang if (is_closed or i > 0) else Vector2.ZERO
		var h_out: Vector2 = tang if (is_closed or i < n - 1) else Vector2.ZERO
		curve.add_point(pts[i], h_in, h_out)
	if is_closed:
		var t0: Vector2 = (pts[1] - pts[n - 1]) * 0.16
		curve.add_point(pts[0], -t0, t0)
	return curve

func _apply_3d_background_layout(vp_size: Vector2, scale_factor: float, board_pixel_h: float, booster_bar_top_screen_y: float, anchors: Dictionary) -> void:
	var slot_count := slot_views.size()
	var vip_c: Vector2 = anchors.get("vip_pos", Vector2.ZERO)
	var bay_arr: Array = anchors.get("bay_positions", [])
	var bay_angle: float = float(anchors.get("bay_angle_rad", deg_to_rad(-20.22)))
	var bay_spacing_px: float = float(anchors.get("bay_spacing_px", 45.0))
	# Keep parking_root unscaled (1.0) so buses maintain identical size from board -> transit -> parking
	var parking_scale_mult: float = 1.0

	var sum_c := Vector2.ZERO
	var slot_canvas_pts: Array[Vector2] = []
	for i in slot_count:
		var c_pt: Vector2 = vip_c if i == 0 else (bay_arr[i - 1] if (i - 1) < bay_arr.size() else vip_c + Vector2(float(i) * bay_spacing_px, 0.0))
		slot_canvas_pts.append(c_pt)
		sum_c += c_pt
	var avg_c: Vector2 = sum_c / float(maxi(1, slot_count))

	if parking_root != null:
		parking_root.scale = Vector2(parking_scale_mult, parking_scale_mult)
		parking_root.position = _canvas_to_world(avg_c, vp_size, scale_factor)
	# Tap area follows the painted bay, not the newly enlarged space between bays.
	var bay_hit_w: float = (bay_spacing_px / maxf(0.01, scale_factor)) * (CarJamStage3D.BAY_WIDTH_3D * 1.02 / CarJamStage3D.BAY_SPACING_3D)
	var bay_hit_h: float = bay_hit_w * (CarJamStage3D.BAY_LENGTH_3D / CarJamStage3D.BAY_WIDTH_3D) + 8.0
	for i in slot_count:
		var w_pt := _canvas_to_world(slot_canvas_pts[i], vp_size, scale_factor)
		slot_views[i].position = w_pt - parking_root.position
		slot_views[i].rotation = bay_angle
		var touch_area := slot_views[i].get_node_or_null("SlotTouchArea") as Area2D
		if touch_area != null:
			var col_sh := touch_area.get_child(0) as CollisionShape2D
			if col_sh != null and col_sh.shape is RectangleShape2D:
				(col_sh.shape as RectangleShape2D).size = Vector2(bay_hit_w, bay_hit_h)

	if controller != null and controller.parking != null:
		for i in slot_count:
			var slot_obj = controller.parking.get_slot(i)
			if slot_obj != null and slot_obj.state == CarJamParkingManager.SlotState.OCCUPIED and slot_obj.vehicle_id != -1:
				var p_vv: VehicleView = _get_live_vehicle_view(slot_obj.vehicle_id)
				if p_vv != null and is_instance_valid(p_vv) and p_vv.get_parent() == parked_vehicles_node:
					p_vv.position = slot_views[i].position
					var rot := bay_angle
					match p_vv.vehicle_dir:
						CarJamVehicleData.Direction.DOWN: rot += PI
						CarJamVehicleData.Direction.LEFT: rot += PI * 0.5
						CarJamVehicleData.Direction.RIGHT: rot += -PI * 0.5
					p_vv.rotation = rot
					var fit_scale := _get_parking_bus_scale(p_vv)
					p_vv.scale = Vector2.ONE * fit_scale

	var dep_c_y: float = float(anchors.get("departure_road_y", avg_c.y + 40.0))
	departure_road_y = _canvas_to_world(Vector2(vp_size.x * 0.5, dep_c_y), vp_size, scale_factor).y

	var pz_center_c: Vector2 = anchors.get("puzzle_center_pos", vp_size * Vector2(0.5, 0.68))
	var pz_top_c_y: float = float(anchors.get("puzzle_top_y", pz_center_c.y - 120.0))
	var half_b_screen: float = board_pixel_h * 0.5 * scale_factor
	var min_cy: float = pz_top_c_y + 12.0 + half_b_screen
	var max_cy: float = (booster_bar_top_screen_y - 14.0) - half_b_screen
	var mid_cy: float = lerpf(min_cy, maxf(min_cy, max_cy), 0.46)
	var final_pz_cy: float = clampf(mid_cy, min_cy, maxf(min_cy, max_cy))
	if board_root != null:
		board_root.position = _canvas_to_world(Vector2(pz_center_c.x, final_pz_cy), vp_size, scale_factor)

	# Align passenger loop & active feeders to 3D track geometry
	var oval_canvas: PackedVector2Array = anchors.get("oval_points", PackedVector2Array())
	var feeder_main_canvas: PackedVector2Array = anchors.get("feeder_points", PackedVector2Array())
	var feeder_left_canvas: PackedVector2Array = anchors.get("feeder_left_points", PackedVector2Array())
	var feeder_right_canvas: PackedVector2Array = anchors.get("feeder_right_points", PackedVector2Array())
	if passenger_track_root != null:
		passenger_track_root.scale = Vector2.ONE
		passenger_track_root.position = Vector2.ZERO
	if oval_canvas.size() >= 8 and passenger_track != null:
		var px_per_unit: float = float(anchors.get("px_per_unit", 25.0))
		var oval_w_pts := PackedVector2Array()
		for c_pt in oval_canvas:
			oval_w_pts.append(_canvas_to_world(c_pt, vp_size, scale_factor))
		var old_track_len: float = passenger_track.curve.get_baked_length() if passenger_track.curve != null else 0.0
		var oval_curve := _build_smooth_curve_from_pts(oval_w_pts, true)
		passenger_track.curve = oval_curve
		_rea_ground_spacing_ready=true

		var queue_exit_w := _canvas_to_world(anchors.get("queue_exit_pos", oval_canvas[0]), vp_size, scale_factor)
		_bg_queue_exit_world = queue_exit_w
		var walkway_w := _canvas_to_world(anchors.get("apron_walkway_pos", anchors.get("queue_exit_pos", oval_canvas[0])), vp_size, scale_factor)
		_bg_apron_walkway_world = walkway_w
		var new_track_len: float = oval_curve.get_baked_length()
		# Pick up approaching rows at the right-hand lip of the opening,
		# not at the middle of the loop. The loop travels right to left here.
		var entrance_offset := CarJamStage3D.PASSENGER_LANE_SPACING_3D * 3.0 * px_per_unit / maxf(0.1, scale_factor)
		var gate_prog_new: float = oval_curve.get_closest_offset(queue_exit_w + Vector2(entrance_offset, 0.0))
		var gate_half_w: float = 38.0 / maxf(0.4, scale_factor)
		_platform_start_prog = oval_curve.get_closest_offset(queue_exit_w + Vector2(gate_half_w, 0.0))
		_platform_end_prog = oval_curve.get_closest_offset(queue_exit_w - Vector2(gate_half_w, 0.0))

		if current_track_shape_def != null:
			current_track_shape_def.main_curve = oval_curve
			current_track_shape_def.gate_prog = gate_prog_new
			current_track_shape_def.lane_spacing = clampf(CarJamStage3D.PASSENGER_LANE_SPACING_3D * px_per_unit / maxf(0.1, scale_factor), 4.2, 8.0)

		_visible_feeder_entries.clear()
		_visible_feeder_stops.clear()
		_feeder_spawn_points.clear()
		var is_l1_stop: bool = (current_track_shape_def != null and current_track_shape_def.level_id == 1)
		# Keep the held feeder row close to the circulating crowd. Shorten
		# the former large staging setback, not the curve or merge marker.
		# The row still waits for its reserved slot before entering the loop.
		var stop_margin: float = (33.5 if is_l1_stop else 33.0) / maxf(0.4, scale_factor)
		if not _triple_feeders.is_empty():
			var center_canvas:PackedVector2Array=anchors.get("feeder_center_points",PackedVector2Array())
			var paths:=[feeder_left_canvas,feeder_right_canvas,center_canvas]
			for i in _triple_feeders.size():
				var branch:Dictionary=_triple_feeders[i]
				var path:Path2D=branch.path
				var canvas:PackedVector2Array=paths[i]
				if canvas.size()<2:continue
				var points:=PackedVector2Array()
				for point in canvas:
					points.append(_canvas_to_world(point,vp_size,scale_factor))
				var old_len:=path.curve.get_baked_length()
				var old_stop:float=branch.stop
				var curve:=_build_smooth_curve_from_pts(points,false)
				branch.merge=oval_curve.get_closest_offset(curve.sample_baked(curve.get_baked_length()))
				curve.set_point_position(curve.point_count-1,oval_curve.sample_baked(branch.merge))
				path.curve=curve
				var new_len:=curve.get_baked_length()
				branch.stop=maxf(10.0,new_len-stop_margin)
				current_track_shape_def.feeder_curves[branch.key]=curve
				current_track_shape_def.merge_progs[branch.key]=branch.merge
				current_track_shape_def.feeder_stop_positions[branch.key]=branch.stop
				_remap_feeder_rows_after_resize(branch.rows,curve,old_len,old_stop,new_len,branch.stop,branch.pending)
			_merge_prog=float(_triple_feeders[0].merge)
			_merge_prog_left=_merge_prog
			_merge_prog_right=float(_triple_feeders[1].merge)
			current_track_shape_def.feeder_curves["main"]=feeder_track.curve
			current_track_shape_def.merge_progs["main"]=_merge_prog
			current_track_shape_def.feeder_stop_positions["main"]=_triple_feeders[0].stop
			_sync_triple_feeders()
		elif is_l2_dual_feeder_mode:
			if feeder_left_canvas.size() >= 2 and feeder_track_left != null:
				var fl_w := PackedVector2Array()
				for c_pt in feeder_left_canvas: fl_w.append(_canvas_to_world(c_pt, vp_size, scale_factor))
				var old_l_len: float = feeder_track_left.curve.get_baked_length() if feeder_track_left.curve != null else 0.0
				var old_l_stop: float = current_track_shape_def.feeder_stop_positions.get("left", maxf(0.0, old_l_len - 44.0)) if current_track_shape_def != null else maxf(0.0, old_l_len - 44.0)
				var curve_l := _build_smooth_curve_from_pts(fl_w, false)
				feeder_track_left.curve = curve_l
				var new_l_len := curve_l.get_baked_length()
				_merge_prog_left = oval_curve.get_closest_offset(curve_l.sample_baked(new_l_len))
				var new_l_stop := maxf(10.0, new_l_len - stop_margin)
				if current_track_shape_def != null:
					current_track_shape_def.feeder_curves["left"] = curve_l
					current_track_shape_def.merge_progs["left"] = _merge_prog_left
					current_track_shape_def.feeder_stop_positions["left"] = new_l_stop
				_remap_feeder_rows_after_resize(_feeder_rows_left, curve_l, old_l_len, old_l_stop, new_l_len, new_l_stop, _pending_feeder_rows_left)

			if feeder_right_canvas.size() >= 2 and feeder_track_right != null:
				var fr_w := PackedVector2Array()
				for c_pt in feeder_right_canvas: fr_w.append(_canvas_to_world(c_pt, vp_size, scale_factor))
				var old_r_len: float = feeder_track_right.curve.get_baked_length() if feeder_track_right.curve != null else 0.0
				var old_r_stop: float = current_track_shape_def.feeder_stop_positions.get("right", maxf(0.0, old_r_len - 80.0)) if current_track_shape_def != null else maxf(0.0, old_r_len - 80.0)
				var curve_r := _build_smooth_curve_from_pts(fr_w, false)
				feeder_track_right.curve = curve_r
				if feeder_track != null:
					feeder_track.curve = curve_r
				var new_r_len := curve_r.get_baked_length()
				_merge_prog_right = oval_curve.get_closest_offset(curve_r.sample_baked(new_r_len))
				_merge_prog = _merge_prog_right
				var new_r_stop := maxf(10.0, new_r_len - stop_margin)
				if current_track_shape_def != null:
					current_track_shape_def.feeder_curves["right"] = curve_r
					current_track_shape_def.feeder_curves["main"] = curve_r
					current_track_shape_def.merge_progs["right"] = _merge_prog_right
					current_track_shape_def.merge_progs["main"] = _merge_prog_right
					current_track_shape_def.feeder_stop_positions["right"] = new_r_stop
					current_track_shape_def.feeder_stop_positions["main"] = new_r_stop
				if not _tracks.is_empty():
					_tracks[0].feeder_len = new_r_len
					_tracks[0].feeder_stop_pos = new_r_stop
				_remap_feeder_rows_after_resize(_feeder_rows_right, curve_r, old_r_len, old_r_stop, new_r_len, new_r_stop, _pending_feeder_rows_right)
		else:
			var single_canvas: PackedVector2Array = feeder_left_canvas if (current_track_shape_def != null and current_track_shape_def.feeder_mode == "SINGLE_LEFT" and feeder_left_canvas.size() >= 2) else feeder_main_canvas
			if single_canvas.size() >= 2 and feeder_track != null:
				var fm_w := PackedVector2Array()
				for c_pt in single_canvas: fm_w.append(_canvas_to_world(c_pt, vp_size, scale_factor))
				var old_f_len: float = feeder_track.curve.get_baked_length() if feeder_track.curve != null else 0.0
				var old_f_stop: float = _tracks[0].feeder_stop_pos if not _tracks.is_empty() else maxf(0.0, old_f_len - 80.0)
				var feeder_curve := _build_smooth_curve_from_pts(fm_w, false)
				feeder_track.curve = feeder_curve
				var new_f_len: float = feeder_curve.get_baked_length()
				_merge_prog = oval_curve.get_closest_offset(feeder_curve.sample_baked(new_f_len))
				# Use the baked loop itself as the shared junction, not a nearby
				# source polygon edge which differs after spline smoothing.
				feeder_curve.set_point_position(feeder_curve.point_count - 1, oval_curve.sample_baked(_merge_prog))
				if is_l1_stop:
					# Match the outgoing loop tangent at the rightmost junction.
					# A zero end handle makes the last feeder row pivot abruptly.
					var end_idx := feeder_curve.point_count - 1
					var tangent := (oval_curve.sample_baked(fposmod(_merge_prog + 2.0, new_track_len)) - oval_curve.sample_baked(fposmod(_merge_prog - 2.0, new_track_len))).normalized()
					var handle_len := feeder_curve.get_point_position(end_idx).distance_to(feeder_curve.get_point_position(end_idx - 1)) / 3.0
					feeder_curve.set_point_in(end_idx, -tangent * handle_len)
				new_f_len = feeder_curve.get_baked_length()
				_merge_prog_left = _merge_prog
				_merge_prog_right = _merge_prog
				var new_stop_pos: float = maxf(10.0, new_f_len - stop_margin)
				if current_track_shape_def != null:
					current_track_shape_def.feeder_curves["main"] = feeder_curve
					current_track_shape_def.feeder_curves["left"] = feeder_curve
					current_track_shape_def.merge_progs["main"] = _merge_prog
					current_track_shape_def.merge_progs["left"] = _merge_prog
					current_track_shape_def.feeder_stop_positions["main"] = new_stop_pos
					current_track_shape_def.feeder_stop_positions["left"] = new_stop_pos
				if not _tracks.is_empty():
					_tracks[0].feeder_len = new_f_len
					_tracks[0].feeder_stop_pos = new_stop_pos
				_remap_feeder_rows_after_resize(_feeder_rows, feeder_curve, old_f_len, old_f_stop, new_f_len, new_stop_pos, _pending_feeder_rows)

		if is_l2_dual_feeder_mode:
			_feeder_rows = _feeder_rows_left + _feeder_rows_right
			_pending_feeder_rows = _pending_feeder_rows_left + _pending_feeder_rows_right
			if not _tracks.is_empty():
				_tracks[0].feeder_rows = _feeder_rows
				_tracks[0].pending_feeder_rows = _pending_feeder_rows

		for i in slot_count:
			var slot_world_x: float = parking_root.position.x + slot_views[i].position.x * parking_scale_mult
			var trig_x: float = queue_exit_w.x + clampf((slot_world_x - queue_exit_w.x) * 0.35, -gate_half_w, gate_half_w)
			slot_boarding_points[i] = oval_curve.get_closest_offset(Vector2(trig_x, queue_exit_w.y))

		if not _tracks.is_empty():
			_tracks[0].track_len = new_track_len
			_tracks[0].loop_spacing = new_track_len / float(maxi(1, total_loop_slots))
			_tracks[0].gate_prog = gate_prog_new
			_tracks[0].merge_prog = _merge_prog
			_tracks[0].slot_boarding_points = slot_boarding_points

		_rebuild_curve_luts()

		if old_track_len > 0.1 and absf(new_track_len - old_track_len) > 0.5:
			var loop_sp_new: float = new_track_len / float(maxi(1, total_loop_slots))
			var gate_slot_idx: int = int(round(gate_prog_new / loop_sp_new)) % maxi(1, total_loop_slots)
			_loop_distance_unwrapped = (gate_prog_new - float(gate_slot_idx) * loop_sp_new) - 0.01
			_prev_loop_distance_unwrapped = _loop_distance_unwrapped
			if not _tracks.is_empty():
				_tracks[0].loop_distance_unwrapped = _loop_distance_unwrapped
				_tracks[0].prev_loop_distance_unwrapped = _prev_loop_distance_unwrapped
			for s in _circulating_slots:
				if s["row"] != null:
					var s_idx: int = int(s["index"])
					var row: PassengerRow = s["row"]
					row.progress = fposmod(_loop_distance_unwrapped + float(s_idx) * loop_sp_new, new_track_len)
					for p in row.passengers:
						var pv = p.get("view")
						if is_instance_valid(pv):
							pv.scale = Vector2(0.75,0.75)
					_place_row_from_curve_lut(oval_curve,row.progress,true,row,false,"CIRCULATING")

		passenger_normal_speed = get_effective_normal_speed()

func _remap_feeder_rows_after_resize(rows: Array[PassengerRow], f_curve: Curve2D, old_len: float, old_stop: float, new_len: float, new_stop: float, pending_rows: Array[PassengerRow] = []) -> void:
	if f_curve == null:
		return
	if old_len > 0.1 and absf(new_len - old_len) > 0.5:
		for row in rows:
			var dist_from_stop: float = old_stop - row.progress
			row.progress = minf(new_len, new_stop - dist_from_stop)
	_fit_feeder_to_visible_entry(rows,pending_rows,f_curve,new_stop)

func _update_feeder_curve(p0: Vector2) -> void:
	if stage_3d != null and stage_3d.has_background_glb():
		return
	if passenger_track == null or passenger_track.curve == null:
		return

	var lvl_id: int = 1
	if controller != null and controller.level_data != null:
		lvl_id = controller.level_data.level_id
	else:
		var gc = get_tree().root.get_node_or_null("GameController") if (is_inside_tree() and get_tree() != null) else null
		if gc != null and "current_level_number" in gc:
			lvl_id = gc.current_level_number

	if lvl_id >= 7 and TrackShapeDefinitionClass.feeder_count_for_level(lvl_id)!=2:
		return
	match lvl_id:
		1:
			_update_level1_feeder_curve(p0)
		2:
			_update_level2_dual_feeder_curve()
		3:
			_update_level3_feeder_curve()
		4:
			_update_level4_feeder_curve()
		_:
			_update_level5_feeder_curve()

func _update_level2_dual_feeder_curve() -> void:
	if current_track_shape_def == null:
		current_track_shape_def = TrackShapeDefinitionClass.create_for_level(2)
	var shape_def: RefCounted = current_track_shape_def
	var curve_l: Curve2D = shape_def.feeder_curves.get("left")
	var curve_r: Curve2D = shape_def.feeder_curves.get("right")
	var old_len_l: float = feeder_track_left.curve.get_baked_length() if feeder_track_left != null and feeder_track_left.curve != null else 0.0
	var old_len_r: float = feeder_track_right.curve.get_baked_length() if feeder_track_right != null and feeder_track_right.curve != null else 0.0

	if feeder_track_left != null:
		feeder_track_left.curve = curve_l
	if feeder_track_right != null:
		feeder_track_right.curve = curve_r
	if feeder_track != null:
		feeder_track.curve = curve_r

	var new_len_l: float = curve_l.get_baked_length() if curve_l != null else 0.0
	var new_len_r: float = curve_r.get_baked_length() if curve_r != null else 0.0
	if old_len_l > 0.0 and absf(new_len_l - old_len_l) > 0.1 and not _feeder_rows_left.is_empty():
		var delta_l := new_len_l - old_len_l
		for row in _feeder_rows_left:
			row.progress = maxf(0.0, row.progress + delta_l)
	if old_len_r > 0.0 and absf(new_len_r - old_len_r) > 0.1 and not _feeder_rows_right.is_empty():
		var delta_r := new_len_r - old_len_r
		for row in _feeder_rows_right:
			row.progress = maxf(0.0, row.progress + delta_r)

	if passenger_track_bg != null:
		var track_rend = passenger_track_bg.get_node_or_null("TrackRenderer") as CarJamTrackRenderer
		if track_rend != null:
			track_rend.track_feeder_mode = "DUAL_CURVED_TOP"
			track_rend.track_shape_def = shape_def
			track_rend.curve = shape_def.main_curve
			track_rend.straight_x = L2_STRAIGHT_X
			track_rend.r_center = shape_def.gateway_center_y
			track_rend.road_half_width = shape_def.road_half_width
			track_rend.gateway_half_width = shape_def.gateway_half_width
			track_rend.feeder_curve = curve_r
			track_rend.feeder_curve_left = curve_l
			track_rend.feeder_curve_center = null
			track_rend.queue_redraw()

func _update_level3_feeder_curve() -> void:
	if current_track_shape_def == null:
		current_track_shape_def = TrackShapeDefinitionClass.create_for_level(3)
	var shape_def: RefCounted = current_track_shape_def
	var curve_l: Curve2D = shape_def.feeder_curves.get("left")
	var old_len: float = feeder_track.curve.get_baked_length() if feeder_track != null and feeder_track.curve != null else 0.0

	if feeder_track_left != null:
		feeder_track_left.curve = curve_l
	if feeder_track != null:
		feeder_track.curve = curve_l
	feeder_track_right = null

	var new_len: float = curve_l.get_baked_length() if curve_l != null else 0.0
	if not _tracks.is_empty():
		_tracks[0].feeder_len = new_len
		_tracks[0].feeder_stop_pos = shape_def.feeder_stop_positions.get("left", new_len - 80.0)
	if old_len > 0.0 and absf(new_len - old_len) > 0.1 and not _feeder_rows.is_empty():
		var delta := new_len - old_len
		for row in _feeder_rows:
			row.progress = maxf(0.0, row.progress + delta)
			var f_pt_info = _get_curve_point_and_normal(feeder_track.curve, row.progress, false)
			for p in row.passengers:
				var pv = p.get("view")
				if pv != null and is_instance_valid(pv):
					pv.position = _calc_lane_pos(f_pt_info["pos"], f_pt_info["normal"], p["lane"])
					pv.set_movement_direction(f_pt_info["tangent"])

	if passenger_track_bg != null:
		var track_rend = passenger_track_bg.get_node_or_null("TrackRenderer") as CarJamTrackRenderer
		if track_rend != null:
			track_rend.track_feeder_mode = "SINGLE_LEFT"
			track_rend.track_shape_def = shape_def
			track_rend.curve = shape_def.main_curve
			track_rend.straight_x = L2_STRAIGHT_X
			track_rend.r_center = shape_def.gateway_center_y
			track_rend.road_half_width = shape_def.road_half_width
			track_rend.gateway_half_width = shape_def.gateway_half_width
			track_rend.feeder_curve = null
			track_rend.feeder_curve_left = curve_l
			track_rend.feeder_curve_center = null
			track_rend.queue_redraw()

func _update_level4_feeder_curve() -> void:
	if current_track_shape_def == null:
		current_track_shape_def = TrackShapeDefinitionClass.create_for_level(4)
	var shape_def: RefCounted = current_track_shape_def
	var curve_l: Curve2D = shape_def.feeder_curves.get("left")
	var curve_r: Curve2D = shape_def.feeder_curves.get("right")
	var old_len_l: float = feeder_track_left.curve.get_baked_length() if feeder_track_left != null and feeder_track_left.curve != null else 0.0
	var old_len_r: float = feeder_track_right.curve.get_baked_length() if feeder_track_right != null and feeder_track_right.curve != null else 0.0

	if feeder_track_left != null:
		feeder_track_left.curve = curve_l
	if feeder_track_right != null:
		feeder_track_right.curve = curve_r
	if feeder_track != null:
		feeder_track.curve = curve_r

	var new_len_l: float = curve_l.get_baked_length() if curve_l != null else 0.0
	var new_len_r: float = curve_r.get_baked_length() if curve_r != null else 0.0
	if old_len_l > 0.0 and absf(new_len_l - old_len_l) > 0.1 and not _feeder_rows_left.is_empty():
		var delta_l := new_len_l - old_len_l
		for row in _feeder_rows_left:
			row.progress = maxf(0.0, row.progress + delta_l)
	if old_len_r > 0.0 and absf(new_len_r - old_len_r) > 0.1 and not _feeder_rows_right.is_empty():
		var delta_r := new_len_r - old_len_r
		for row in _feeder_rows_right:
			row.progress = maxf(0.0, row.progress + delta_r)

	if passenger_track_bg != null:
		var track_rend = passenger_track_bg.get_node_or_null("TrackRenderer") as CarJamTrackRenderer
		if track_rend != null:
			track_rend.track_feeder_mode = "DUAL_HORIZONTAL"
			track_rend.track_shape_def = shape_def
			track_rend.curve = shape_def.main_curve
			track_rend.straight_x = L2_STRAIGHT_X
			track_rend.r_center = shape_def.gateway_center_y
			track_rend.road_half_width = shape_def.road_half_width
			track_rend.gateway_half_width = shape_def.gateway_half_width
			track_rend.feeder_curve = curve_r
			track_rend.feeder_curve_left = curve_l
			track_rend.feeder_curve_center = null
			track_rend.queue_redraw()

func _update_level5_feeder_curve() -> void:
	var lvl_id: int = controller.level_data.level_id if (controller != null and controller.level_data != null) else 5
	if current_track_shape_def == null:
		current_track_shape_def = TrackShapeDefinitionClass.create_for_level(lvl_id)
	var shape_def: RefCounted = current_track_shape_def
	var curve_l: Curve2D = shape_def.feeder_curves.get("left")
	var curve_r: Curve2D = shape_def.feeder_curves.get("right")
	var curve_c: Curve2D = shape_def.feeder_curves.get("center")
	var old_len_l: float = feeder_track_left.curve.get_baked_length() if feeder_track_left != null and feeder_track_left.curve != null else 0.0
	var old_len_r: float = feeder_track_right.curve.get_baked_length() if feeder_track_right != null and feeder_track_right.curve != null else 0.0

	if feeder_track_left != null:
		feeder_track_left.curve = curve_l
	if feeder_track_right != null:
		feeder_track_right.curve = curve_r
	if feeder_track != null:
		feeder_track.curve = curve_r

	var new_len_l: float = curve_l.get_baked_length() if curve_l != null else 0.0
	var new_len_r: float = curve_r.get_baked_length() if curve_r != null else 0.0
	if old_len_l > 0.0 and absf(new_len_l - old_len_l) > 0.1 and not _feeder_rows_left.is_empty():
		var delta_l := new_len_l - old_len_l
		for row in _feeder_rows_left:
			row.progress = maxf(0.0, row.progress + delta_l)
	if old_len_r > 0.0 and absf(new_len_r - old_len_r) > 0.1 and not _feeder_rows_right.is_empty():
		var delta_r := new_len_r - old_len_r
		for row in _feeder_rows_right:
			row.progress = maxf(0.0, row.progress + delta_r)

	if passenger_track_bg != null:
		var track_rend = passenger_track_bg.get_node_or_null("TrackRenderer") as CarJamTrackRenderer
		if track_rend != null:
			track_rend.track_feeder_mode = "DUAL_CURVED"
			track_rend.track_shape_def = shape_def
			track_rend.curve = shape_def.main_curve
			track_rend.straight_x = L2_STRAIGHT_X
			track_rend.r_center = shape_def.gateway_center_y
			track_rend.road_half_width = shape_def.road_half_width
			track_rend.gateway_half_width = shape_def.gateway_half_width
			track_rend.feeder_curve = curve_r
			track_rend.feeder_curve_left = curve_l
			track_rend.feeder_curve_center = null
			track_rend.queue_redraw()

func _update_level1_feeder_curve(p0: Vector2) -> void:
	if feeder_track == null:
		return
	if current_track_shape_def == null:
		current_track_shape_def = TrackShapeDefinitionClass.create_for_level(1)
	var shape_def: RefCounted = current_track_shape_def

	var old_len: float = feeder_track.curve.get_baked_length() if feeder_track.curve != null else 0.0

	var Rx := 126.0
	var Ry := 80.0
	var Y_c := -26.0
	var merge_ang_deg := -38.0
	var merge_rad := deg_to_rad(merge_ang_deg)
	var merge_pt := Vector2(Rx * cos(merge_rad), Y_c + Ry * sin(merge_rad))
	var merge_t := Vector2(-Rx * sin(merge_rad), Ry * cos(merge_rad)).normalized()

	var f_curve := Curve2D.new()
	f_curve.bake_interval = 1.0
	var p_start := Vector2(maxf(p0.x, 950.0), minf(p0.y, -650.0))
	var h_out := Vector2(-280.0, 185.0)
	var h_in := -merge_t * 50.0
	f_curve.add_point(p_start, Vector2.ZERO, h_out)
	f_curve.add_point(merge_pt, h_in, Vector2.ZERO)

	feeder_track.curve = f_curve
	shape_def.feeder_curves["main"] = f_curve
	if passenger_track != null and passenger_track.curve != null:
		_merge_prog = passenger_track.curve.get_closest_offset(merge_pt)
		shape_def.merge_progs["main"] = _merge_prog

	var new_len: float = f_curve.get_baked_length()
	shape_def.feeder_stop_positions["main"] = new_len - 80.0
	if not _tracks.is_empty():
		_tracks[0].feeder_len = new_len
		_tracks[0].feeder_stop_pos = shape_def.feeder_stop_positions["main"]

	# If feeder rows already exist, shift them by the change in track length so they maintain their exact distance to the merge junction
	if old_len > 0.0 and absf(new_len - old_len) > 0.1 and not _feeder_rows.is_empty():
		var delta := new_len - old_len
		for row in _feeder_rows:
			row.progress = maxf(0.0, row.progress + delta)
			var f_pt_info = _get_curve_point_and_normal(feeder_track.curve, row.progress, false)
			for p in row.passengers:
				var pv = p.get("view")
				if pv != null and is_instance_valid(pv):
					pv.position = _calc_lane_pos(f_pt_info["pos"], f_pt_info["normal"], p["lane"])
					pv.set_movement_direction(f_pt_info["tangent"])

	if passenger_track_bg != null:
		var track_rend = passenger_track_bg.get_node_or_null("TrackRenderer") as CarJamTrackRenderer
		if track_rend != null:
			track_rend.track_shape_def = shape_def
			track_rend.track_feeder_mode = "SINGLE_RIGHT"
			track_rend.straight_x = 0.0
			track_rend.r_center = shape_def.gateway_center_y
			track_rend.road_half_width = shape_def.road_half_width
			track_rend.gateway_half_width = shape_def.gateway_half_width
			track_rend.feeder_curve = f_curve
			track_rend.feeder_curve_left = null
			track_rend.feeder_curve_center = null
			track_rend.queue_redraw()

func _update_single_track_feeder_curve(t: PassengerTrackState, top_pt: Vector2) -> void:
	if t.feeder_track == null or t.passenger_track == null or t.passenger_track.curve == null:
		return
	var old_len: float = t.feeder_track.curve.get_baked_length() if t.feeder_track.curve != null else 0.0
	var merge_pt: Vector2 = t.passenger_track.curve.sample_baked(t.merge_prog)
	var new_curve := Curve2D.new()
	new_curve.bake_interval = 1.0
	new_curve.add_point(top_pt, Vector2.ZERO, Vector2.ZERO)
	new_curve.add_point(merge_pt, Vector2.ZERO, Vector2.ZERO)
	t.feeder_track.curve = new_curve
	var new_len: float = new_curve.get_baked_length()
	t.feeder_len = new_len
	t.feeder_stop_pos = new_len - 35.0

	if old_len > 0.0 and absf(new_len - old_len) > 0.1 and not t.feeder_rows.is_empty():
		var delta := new_len - old_len
		for row in t.feeder_rows:
			row.progress = maxf(0.0, row.progress + delta)
			var f_pt_info = _get_curve_point_and_normal(t.feeder_track.curve, row.progress, false)
			for p in row.passengers:
				var pv = p.get("view")
				if pv != null and is_instance_valid(pv):
					pv.position = _calc_lane_pos(f_pt_info["pos"], f_pt_info["normal"], p["lane"])
					pv.set_movement_direction(f_pt_info["tangent"])

func restart_level() -> void:
	_load_current_level()

func _on_switch_level_pressed() -> void:
	_cleanup_level_tweens()
	get_tree().paused = false
	var gc = get_tree().root.get_node_or_null("GameController") if is_inside_tree() and get_tree() and get_tree().root else null
	var curr_lvl: int = gc.current_level_number if (gc and "current_level_number" in gc) else 1
	var max_lvl: int = gc.available_level_count() if (gc and gc.has_method("available_level_count")) else 5
	if max_lvl < 1:
		max_lvl = 5
	var target_lvl: int = (curr_lvl % max_lvl) + 1
	var sm = get_tree().root.get_node_or_null("SaveManager") if (is_inside_tree() and get_tree() and get_tree().root) else null
	if sm != null and sm.has_method("set_current_level"):
		sm.set_current_level(target_lvl)
	if gc != null:
		gc.start_level(target_lvl)
	else:
		get_tree().reload_current_scene()

func _direct_restart() -> void:
	_stop_failure_animations()
	if pause_overlay and pause_overlay.visible:
		pause_overlay.visible = false
		var p_wrap = pause_overlay.find_child("PopupContainer", true, false)
		if p_wrap != null and is_instance_valid(p_wrap):
			p_wrap.scale = Vector2.ONE
			p_wrap.modulate.a = 1.0
	get_tree().paused = false
	var gc = get_tree().root.get_node_or_null("GameController")
	if gc:
		if gc.current_level_number > 0:
			gc.start_level(gc.current_level_number)
		else:
			gc.goto_scene("res://scenes/main.tscn")

func _on_restart_pressed() -> void:
	if restart_confirm_overlay == null or not is_instance_valid(restart_confirm_overlay):
		return
	if restart_confirm_overlay.visible or _result_outcome != "":
		return
	_was_paused_before_confirm = get_tree().paused
	_restart_opened_ms = Time.get_ticks_msec()
	get_tree().paused = true
	restart_confirm_overlay.set_meta("_acted", false)
	var yb := restart_confirm_overlay.find_child("YesButton", true, false) as TextureButton
	if yb != null:
		PremiumPopup.set_button_disabled(yb, false)
	var nb := restart_confirm_overlay.find_child("NoButton", true, false) as TextureButton
	if nb != null:
		PremiumPopup.set_button_disabled(nb, false)
	restart_confirm_overlay.visible = true
	if restart_confirm_overlay.has_meta("popup_handles"):
		PremiumPopup.animate_open(restart_confirm_overlay.get_meta("popup_handles"))

func _confirm_restart_yes() -> void:
	if not restart_confirm_overlay.visible:
		return
	if bool(restart_confirm_overlay.get_meta("_acted", false)):
		return
	restart_confirm_overlay.set_meta("_acted", true)
	var yb := restart_confirm_overlay.find_child("YesButton", true, false) as TextureButton
	if yb != null:
		PremiumPopup.set_button_disabled(yb, true)
	restart_confirm_overlay.visible = false
	get_tree().paused = false
	var gc = get_tree().root.get_node_or_null("GameController")
	if gc:
		gc.start_level(gc.current_level_number)
	else:
		get_tree().reload_current_scene()

func _confirm_restart_no() -> void:
	if not restart_confirm_overlay.visible:
		return
	restart_confirm_overlay.visible = false
	get_tree().paused = _was_paused_before_confirm

func _create_procedural_glossy_button(btn_text: String, bg_color: Color, border_color: Color, on_click: Callable, min_size: Vector2 = Vector2(104, 44)) -> Control:
	return ClayStyle.create_clay_button(btn_text, bg_color, border_color, on_click, min_size, 16, 20, 4, border_color, 2)

func _setup_toast_ui() -> void:
	if _toast_container != null:
		return
	_toast_container = CenterContainer.new()
	_toast_container.name = "ToastContainer"
	_toast_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	_toast_container.offset_left = 0.0
	_toast_container.offset_top = 0.0
	_toast_container.offset_right = 0.0
	_toast_container.offset_bottom = 0.0
	_toast_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_container.z_index = 10
	if hud != null:
		hud.add_child(_toast_container)
	elif safe_area_root != null:
		safe_area_root.add_child(_toast_container)
	else:
		add_child(_toast_container)

	_toast_panel = PanelContainer.new()
	_toast_panel.name = "ToastPanel"
	_toast_panel.visible = false
	var sb := StyleBoxFlat.new()
	sb.bg_color = UiControls.ROYAL_BLUE
	sb.set_corner_radius_all(999)
	sb.corner_detail = 14
	sb.border_width_left = 3
	sb.border_width_right = 3
	sb.border_width_top = 3
	sb.border_width_bottom = 5
	sb.border_color = UiControls.CYAN_RIM
	sb.shadow_color = UiControls.UI_SHADOW
	sb.shadow_size = 10
	sb.shadow_offset = Vector2(0, 4)
	_toast_panel.add_theme_stylebox_override("panel", sb)
	
	var m = MarginContainer.new()
	m.add_theme_constant_override("margin_left", 18)
	m.add_theme_constant_override("margin_right", 18)
	m.add_theme_constant_override("margin_top", 6)
	m.add_theme_constant_override("margin_bottom", 6)
	_toast_panel.add_child(m)
	
	var hb = HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	m.add_child(hb)
	
	var alert_badge := Control.new()
	alert_badge.custom_minimum_size = Vector2(18, 18)
	alert_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	alert_badge.draw.connect(func():
		alert_badge.draw_circle(Vector2(9, 9), 8.5, Color("E53935"))
		alert_badge.draw_line(Vector2(9, 4.5), Vector2(9, 10.2), Color.WHITE, 2.4, true)
		alert_badge.draw_circle(Vector2(9, 13.4), 1.4, Color.WHITE)
	)
	hb.add_child(alert_badge)
	
	var lbl = Label.new()
	lbl.text = "PARKING FULL"
	ClayStyle.apply_label_style(lbl, 13, Color.WHITE, UiControls.NAVY_OUTLINE, 3, Color.TRANSPARENT, Vector2.ZERO, true)
	hb.add_child(lbl)
	_toast_label = lbl
	
	_toast_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	
	_toast_panel.resized.connect(func():
		if is_instance_valid(_toast_panel):
			_toast_panel.pivot_offset = _toast_panel.size / 2.0
	)
	
	_toast_container.add_child(_toast_panel)

func _show_toast_message(msg: String) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if (_toast_panel != null and _toast_panel.visible) or (now - _last_toast_time < 0.6):
		return
	_last_toast_time = now

	if _toast_container == null:
		_setup_toast_ui()

	if _toast_label != null:
		_toast_label.text = msg

	if _toast_tween:
		_toast_tween.kill()

	_toast_panel.visible = true
	_toast_panel.modulate.a = 0.0
	_toast_panel.reset_size()
	_toast_panel.pivot_offset = _toast_panel.size / 2.0
	_toast_panel.scale = Vector2(0.92, 0.92)

	_toast_tween = create_tween()
	_toast_tween.set_parallel(true)
	_toast_tween.tween_property(_toast_panel, "modulate:a", 1.0, 0.10).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_toast_tween.tween_property(_toast_panel, "scale", Vector2.ONE, 0.10).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	var tw_seq = create_tween()
	tw_seq.tween_interval(1.10)
	tw_seq.tween_property(_toast_panel, "modulate:a", 0.0, 0.20).set_trans(Tween.TRANS_SINE)
	tw_seq.tween_callback(func(): _toast_panel.visible = false)

func _show_parking_full_toast() -> void:
	if _toast_label != null:
		_toast_label.text = "PARKING FULL"
	var now := Time.get_ticks_msec() / 1000.0
	# Strict debounce: if toast is already active or triggered within 1.4s, don't re-trigger or spam
	if (_toast_panel != null and _toast_panel.visible) or (now - _last_toast_time < 1.4):
		return
	_last_toast_time = now

	if _toast_container == null:
		_setup_toast_ui()
		
	if _toast_tween:
		_toast_tween.kill()
		
	_toast_panel.visible = true
	_toast_panel.modulate.a = 0.0
	_toast_panel.reset_size()
	_toast_panel.pivot_offset = _toast_panel.size / 2.0
	_toast_panel.scale = Vector2(0.92, 0.92)
	
	_toast_tween = create_tween()
	_toast_tween.set_parallel(true)
	_toast_tween.tween_property(_toast_panel, "modulate:a", 1.0, 0.10).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_toast_tween.tween_property(_toast_panel, "scale", Vector2.ONE, 0.10).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	
	var tw_seq = create_tween()
	tw_seq.tween_interval(0.70)
	tw_seq.tween_property(_toast_panel, "modulate:a", 0.0, 0.20).set_trans(Tween.TRANS_SINE)
	tw_seq.tween_callback(func(): _toast_panel.visible = false)

func _on_home_pressed() -> void:
	get_tree().paused = false
	var gc = get_tree().root.get_node_or_null("GameController")
	if gc:
		gc.goto_scene("res://scenes/main.tscn")

func _on_pause_pressed() -> void:
	if pause_overlay == null or not is_instance_valid(pause_overlay):
		return

	# If already paused and visible, pressing pause button toggles: resumes gameplay
	if get_tree().paused and pause_overlay.visible:
		_on_resume_pressed()
		return

	PremiumPopup.sync_settings_rows(pause_overlay.find_child("BodyVBox", true, false), get_tree().root.get_node_or_null("SettingsManager"))
	_pause_opened_ms = Time.get_ticks_msec()
	get_tree().paused = true
	pause_overlay.visible = true
	if pause_overlay.has_meta("popup_handles"):
		PremiumPopup.animate_open(pause_overlay.get_meta("popup_handles"))

func _on_resume_pressed() -> void:
	get_tree().paused = false
	_just_resumed = true
	if pause_overlay != null and is_instance_valid(pause_overlay):
		pause_overlay.visible = false
		var p_wrap = pause_overlay.find_child("PopupContainer", true, false)
		if p_wrap != null and is_instance_valid(p_wrap):
			# Cancel an in-flight open tween before resetting the popup.
			if p_wrap.has_meta("_open_tw"):
				var open_tw := p_wrap.get_meta("_open_tw") as Tween
				if open_tw != null and open_tw.is_valid():
					open_tw.kill()
			p_wrap.scale = Vector2.ONE
			p_wrap.modulate.a = 1.0

func _create_settings_icon_button(label_text: String, icon_text: String, is_on: bool, on_toggle: Callable) -> Control:
	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	
	var btn = Button.new()
	btn.custom_minimum_size = Vector2(48, 48)
	var style = StyleBoxFlat.new()
	style.bg_color = Color("4b7bec")
	style.corner_radius_top_left = 16
	style.corner_radius_top_right = 16
	style.corner_radius_bottom_left = 16
	style.corner_radius_bottom_right = 16
	style.border_width_bottom = 4
	style.border_color = Color("3867d6")
	btn.add_theme_stylebox_override("normal", style)
	btn.add_theme_stylebox_override("hover", style)
	btn.add_theme_stylebox_override("pressed", style)
	
	var icon = Label.new()
	icon.text = icon_text
	icon.add_theme_font_size_override("font_size", 24)
	icon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	icon.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	icon.set_anchors_preset(Control.PRESET_FULL_RECT)
	btn.add_child(icon)
	
	var slash = ColorRect.new()
	slash.color = Color("eb3b5a")
	slash.size = Vector2(75, 6)
	slash.pivot_offset = Vector2(37, 3)
	slash.position = Vector2(-2, 33)
	slash.rotation = deg_to_rad(45)
	slash.visible = not is_on
	btn.add_child(slash)
	
	var state = {"on": is_on}
	btn.pressed.connect(func():
		_play_sfx("ui_click")
		state.on = not state.on
		slash.visible = not state.on
		on_toggle.call(state.on)
	)
	
	var lbl = Label.new()
	lbl.text = label_text
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", Color("64748b"))
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	
	vbox.add_child(btn)
	vbox.add_child(lbl)
	
	return vbox

func _load_interim_sprite(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		return load(path)
	# Fallback to direct image load if not imported
	var img = Image.new()
	var err = img.load(path)
	if err == OK:
		return ImageTexture.create_from_image(img)
	return null


func _animate_individual_boarding(p: Dictionary, vehicle_id: int, slot_id: int, _exact_prog: float, wave_row_idx: int = 0) -> void:
	p["state"] = "BOARDING"
	var pv: PassengerView = p["view"]
	var pf: PathFollow2D = p.get("follower", null)

	# Preserve exact live position to prevent snapping
	var gpos = pv.global_position
	var entry_heading: Vector2 = pv._facing_dir if pv._facing_dir.length_squared() > 0.01 else Vector2.DOWN
	if pf != null and is_instance_valid(pf):
		pf.remove_child(pv)
		pf.queue_free()
		p["follower"] = null
	if pv.get_parent() != passenger_visuals:
		if pv.get_parent() != null:
			pv.get_parent().remove_child(pv)
		passenger_visuals.add_child(pv)
	pv.global_position = gpos
	pv._board_ground_t = 0.0
	pv.set_boarding_pose(0.0, 1.0, true)
	pv.set_waiting(false)
	pv.set_in_feeder_queue(false)

	var target_pos: Vector2
	var vv: VehicleView = _get_live_vehicle_view(vehicle_id)
	var final_local = _get_slot_world_pos(slot_id)

	if vv != null and is_instance_valid(vv) and vv.boarding_anchor != null:
		target_pos = vv.boarding_anchor.global_position
	else:
		target_pos = transit_layer.to_global(final_local)

	var lane_idx: int = p.get("lane", 0)
	var file_idx: int = lane_idx % 2 # Clean twin-file formation (left file vs right file)
	var row_rank: int = int(lane_idx / 2)
	var file_side: float = -1.0 if file_idx == 0 else 1.0
	# Lanes 0/1 walk abreast and lanes 2/3 follow as a second rank. The lateral
	# spread is one passenger body wide (a body is ~14 px) so the two files never
	# overlap, and the rank gap is handled in time below.
	var file_spread: float = 0.0 if NUM_LANES == 1 else file_side * 7.5
	pv.z_index = 100

	var p0_local: Vector2 = passenger_track_root.to_local(gpos)
	var tgt_local: Vector2 = passenger_track_root.to_local(target_pos)

	var board_curve := _scratch_board_curve
	board_curve.clear_points()

	var via_connector := not p.has("_vip_source") and stage_3d != null and stage_3d.has_background_glb() and _bg_queue_exit_world != Vector2.ZERO
	var connector_release := Vector2.ZERO
	var connector_turn := Vector2.ZERO
	var waypoints_g: Array[Vector2] = [gpos]
	if p.has("_vip_source"):
		var route_mid := gpos.lerp(target_pos, 0.52)
		route_mid.x = lerpf(route_mid.x, target_pos.x, 0.28) + file_spread
		waypoints_g.append(route_mid)
		waypoints_g.append(target_pos + Vector2(file_spread * 0.3, -12.0))
		waypoints_g.append(target_pos)
	elif via_connector:
		# All four lanes turn naturally from the incoming loop at its
		# right lip, then cross the opening as distinct parallel streams.
		# The destination is only used after the common apron checkpoint.
		var target_w := world_root.to_local(target_pos)
		var mouth := _bg_queue_exit_world
		var spacing: float = current_track_shape_def.lane_spacing
		var lane_x := mouth.x + (float(NUM_LANES - 1) * 0.5 - float(lane_idx)) * spacing * 1.14
		# Cross the apron ABOVE all parking rims and parked roofs.
		# Never drag the common lane downward with the lane spacing.
		var walk_y:=_bg_apron_walkway_world.y
		var throat := Vector2(lane_x, walk_y - spacing * 0.35)
		var release := Vector2(lane_x, walk_y)
		connector_release = world_root.to_global(release)
		var lateral_sign:=signf(target_w.x-lane_x)
		var turn_room:=minf(spacing*0.5,absf(target_w.x-lane_x)*0.35)
		var door_approach := Vector2(target_w.x-lateral_sign*turn_room,walk_y)
		connector_turn=world_root.to_global(door_approach)
		# Stay on the shared raised line until the destination's own
		# doorway, then make the final short approach to that bus only.
		for wp in [throat, release, door_approach, target_w]:
			waypoints_g.append(world_root.to_global(wp))
	else:
		var plat_y_local: float = 197.0
		if passenger_track_bg != null:
			var track_rend = passenger_track_bg.get_node_or_null("TrackRenderer") as CarJamTrackRenderer
			if track_rend != null and track_rend.plat_top_local > 50.0:
				plat_y_local = track_rend.plat_top_local

		var w1_y: float = lerpf(71.0, plat_y_local, 0.45) if (controller != null and controller.level_data != null and controller.level_data.level_id == 1) else minf(165.0, plat_y_local - 15.0)
		var w1_l := Vector2(clampf(p0_local.x * 0.35, -18.0, 18.0) + file_spread * 0.7, w1_y)
		var walk_y_l: float = maxf(plat_y_local + 14.0, minf(plat_y_local + 22.0, tgt_local.y - 16.0))
		var aisle_x_l: float = tgt_local.x + 4.0 + file_spread * 0.65
		var w2_l := Vector2(lerpf(w1_l.x, aisle_x_l, 0.30), walk_y_l + file_side * 2.0)
		var w3_l := Vector2(aisle_x_l, walk_y_l + file_side * 2.0)
		var w4_l := tgt_local + Vector2(-2.0 + file_spread * 0.42, -13.0)
		var w5_l := tgt_local + Vector2(file_spread * 0.18, 0.0)
		for wp_l in [w1_l, w2_l, w3_l, w4_l, w5_l]:
			waypoints_g.append(passenger_track_root.to_global(wp_l))

	# Filter duplicate consecutive points & attach smooth Catmull-Rom Bezier handles
	var clean_pts: Array[Vector2] = []
	for pt in waypoints_g:
		if clean_pts.is_empty() or clean_pts[-1].distance_squared_to(pt) > 4.0:
			clean_pts.append(pt)
	if clean_pts.size() < 2:
		clean_pts.append(target_pos)
	for wi in range(clean_pts.size()):
		var pt_c: Vector2 = clean_pts[wi]
		var handle_in := Vector2.ZERO
		var handle_out := Vector2.ZERO
		if wi > 0 and wi < clean_pts.size() - 1:
			var p_prev: Vector2 = clean_pts[wi - 1]
			var p_next: Vector2 = clean_pts[wi + 1]
			var chord: Vector2 = p_next - p_prev
			var tangent_dir: Vector2 = chord.normalized() if chord.length_squared() > 0.01 else Vector2.DOWN
			var d_in: float = minf(pt_c.distance_to(p_prev) * 0.42, 22.0)
			var d_out: float = minf(pt_c.distance_to(p_next) * 0.42, 22.0)
			handle_in = -tangent_dir * d_in
			handle_out = tangent_dir * d_out
		elif wi == 0 and clean_pts.size() >= 2:
			var to_w1: Vector2 = (clean_pts[1] - pt_c).normalized()
			var d0: Vector2 = (entry_heading * 0.45 + to_w1 * 0.55).normalized()
			handle_out = d0 * minf(pt_c.distance_to(clean_pts[1]) * 0.36, 15.0)
		elif wi == clean_pts.size() - 1 and clean_pts.size() >= 2:
			var d_last: Vector2 = (pt_c - clean_pts[wi - 1]).normalized()
			handle_in = -d_last * minf(pt_c.distance_to(clean_pts[wi - 1]) * 0.36, 14.0)
		if via_connector and clean_pts.size() == 5:
			# Cubic tangents: enter in the loop direction, straighten through
			# the throat, then begin the lateral steering only beyond release.
			var down := world_root.global_transform.basis_xform(Vector2.DOWN).normalized()
			if wi == 0:
				var first_delta := clean_pts[1] - pt_c
				var lateral := absf(first_delta.x)
				handle_out = entry_heading.normalized() * minf(lateral * 0.60, first_delta.length() * 0.35)
			elif wi == 1:
				handle_in = -down * minf(absf(pt_c.y - clean_pts[0].y) * 0.44, 12.0)
				handle_out = (clean_pts[2] - pt_c) * 0.33
			elif wi == 2:
				handle_in = (clean_pts[1] - pt_c) * 0.33
				handle_out = (clean_pts[3] - pt_c) * 0.33
			elif wi == 3:
				handle_in = (clean_pts[2] - pt_c) * 0.33
				# Limit the turn to the selected door's X span; no
				# curve overshoot into the neighbouring parking bay.
				handle_out = Vector2((clean_pts[4].x-pt_c.x)*0.50,0.0)
			else:
				handle_in = (clean_pts[3] - pt_c) * 0.33
		if via_connector and clean_pts.size()!=5:
			# A nearly aligned door may collapse a waypoint. Use bounded
			# segment handles in that short route too.
			handle_in=Vector2.ZERO
			handle_out=Vector2.ZERO
		board_curve.add_point(pt_c, handle_in, handle_out)

	board_curve.bake_interval = 0.75
	var curve_len: float = board_curve.get_baked_length()
	var sample_count: int = clampi(ceili(curve_len / 1.5) + 1, 32, 192)
	var pts := PackedVector2Array()
	var tans := PackedVector2Array()
	pts.resize(sample_count)
	tans.resize(sample_count)
	for si in range(sample_count):
		var dist_s: float = curve_len * (float(si) / float(sample_count - 1))
		pts[si] = board_curve.sample_baked(dist_s)
		var p_ahead := board_curve.sample_baked(minf(curve_len, dist_s + 5.0))
		var p_behind := board_curve.sample_baked(maxf(0.0, dist_s - 5.0))
		var td := p_ahead - p_behind
		tans[si] = td.normalized() if td.length_squared() > 0.0001 else Vector2.DOWN

	# Coordinated 2-row wave departure stagger & smooth brisk walk speed
	const BOARD_WALK_SPEED_PX: float = 186.0
	var flight_duration: float = clampf(curve_len / BOARD_WALK_SPEED_PX, 0.44, 2.35 if p.has("_vip_source") else 1.60)
	if via_connector:
		# Keep a steady readable running pace, scaled with the game world.
		# No artificial maximum duration that makes distant bays jump faster.
		var canvas_scale := world_root.get_global_transform_with_canvas().get_scale().x
		flight_duration = maxf(0.50, curve_len / maxf(1.0, 122.0 * canvas_scale))
	# Stagger the walkers so they do not pile up on the apron walkway. At the
	# 186 px/s walk speed the old timings separated the second rank by only ~6 px
	# (a body is ~14 px wide), so the four passengers of a row visibly overlapped.
	# The rank gap is now ~20 px of travel and the two files are a body apart.
	# REA intervals are lower bounds; physical clearance takes precedence.
	const REA_INDIVIDUAL_INTERVAL := 0.03
	const REA_GROUP_INTERVAL := 0.04
	var rank_clearance := maxf(0.105, 19.0 / BOARD_WALK_SPEED_PX)
	var start_delay: float = float(wave_row_idx) * maxf(REA_GROUP_INTERVAL, 0.075) + float(row_rank) * rank_clearance + float(file_idx) * REA_INDIVIDUAL_INTERVAL
	if via_connector:
		# Four separated lanes need no stationary wait on the moving loop.
		start_delay = 0.0

	_active_boarding_anims.append({
		"pid": p["id"],
		"vehicle_id": vehicle_id,
		"color_id": p["color_id"],
		"token": controller.session_token,
		"pv": pv,
		"pts": pts,
		"tans": tans,
		"start_scale": pv.scale,
		"elapsed": 0.0,
		"delay": start_delay,
		"duration": flight_duration,
		"via_connector": via_connector,
		"curve_len": curve_len,
		"connector_release_distance": board_curve.get_closest_offset(connector_release) if via_connector else 0.0,
		"connector_turn_distance": board_curve.get_closest_offset(connector_turn) if via_connector else 0.0,
		"p_dict": p
	})


func _tick_boarding_animations(delta: float) -> void:
	if _active_boarding_anims.is_empty():
		return
	var cur_token: int = controller.session_token if controller != null else -1
	var i: int = _active_boarding_anims.size() - 1
	while i >= 0:
		var anim: Dictionary = _active_boarding_anims[i]
		if anim["token"] != cur_token:
			_active_boarding_anims.remove_at(i)
			i -= 1
			continue
		var pv = anim["pv"]
		if not is_instance_valid(pv):
			_active_boarding_anims.remove_at(i)
			i -= 1
			continue

		anim["elapsed"] = float(anim["elapsed"]) + delta
		var elapsed: float = float(anim["elapsed"])
		var delay: float = float(anim["delay"])
		if elapsed < delay:
			pv.set_waiting(true)
			i -= 1
			continue

		var dur: float = maxf(0.001, float(anim["duration"]))
		var u: float = clampf((elapsed - delay) / dur, 0.0, 1.0)
		# Steady natural walking cruise with gentle start-up & door ease
		var s_curve: float = 0.5 - 0.5 * cos(u * PI)
		var t: float = u if anim.get("via_connector", false) else clampf(lerpf(u, s_curve, 0.25), 0.0, 1.0)

		var pts: PackedVector2Array = anim["pts"]
		var tans: PackedVector2Array = anim["tans"]
		var seg_max: int = pts.size() - 1
		var f_idx: float = t * float(seg_max)
		var i0: int = mini(seg_max - 1, maxi(0, int(f_idx)))
		var frac: float = clampf(f_idx - float(i0), 0.0, 1.0)
		pv.global_position = pts[i0].lerp(pts[i0 + 1], frac)
		var tang: Vector2 = tans[i0].lerp(tans[i0 + 1], frac)
		if tang.length_squared() > 0.0001:
			pv.set_movement_direction(tang.normalized())
		pv.set_waiting(false)

		# Stay smoothly grounded while running; crisp subtle doorway step-in ONLY at final door threshold (t > 0.90)
		var jump_height: float = 0.0
		var entry_scale: float = 1.0
		var start_pv_scale: Vector2 = anim["start_scale"]
		var door_start: float = 0.90
		if anim.get("via_connector", false):
			# Full-size, visible runners until the actual final few pixels.
			var door_dist := 6.0 * world_root.get_global_transform_with_canvas().get_scale().x
			door_start = 1.0 - clampf(door_dist / maxf(1.0, float(anim["curve_len"])), 0.015, 0.10)
		if t > door_start:
			var door_t: float = clampf((t - door_start) / maxf(0.001, 1.0 - door_start), 0.0, 1.0)
			jump_height = sin(door_t * PI) * 2.5
			entry_scale = lerpf(1.0, 0.50, clampf(door_t, 0.0, 1.0))
			pv.scale = start_pv_scale * entry_scale
			pv.modulate.a = clampf(1.0 - smoothstep(0.30, 1.0, door_t), 0.03, 1.0)
		else:
			pv.scale = start_pv_scale
			pv.modulate.a = 1.0

		pv._board_ground_t = clampf(t / 0.24, 0.0, 1.0)
		pv.set_boarding_pose(jump_height, entry_scale, true)
		if pv._render_2d:
			if pv._char_sprite != null:
				pv._char_sprite.position.y = -jump_height
			if pv._shadow_sprite != null:
				pv._shadow_sprite.position = Vector2(0.0, 20.0 + jump_height)
				pv._shadow_sprite.scale = Vector2(pv.BASE_SCALE * 1.5, pv.BASE_SCALE * 0.75)
				pv._shadow_sprite.modulate.a = 0.45

		if u >= 1.0:
			var pid: int = anim["pid"]
			var vid: int = anim["vehicle_id"]
			var cid: String = anim["color_id"]
			var tok: int = anim["token"]
			_active_boarding_anims.remove_at(i)
			_on_individual_boarded(pid, vid, cid, tok)
		i -= 1

func _on_individual_boarded(pid: int, vehicle_id: int, color_id: String, token: int) -> void:
	if token != controller.session_token:
		return
	var p = all_passengers.get(pid, null)
	if p == null:
		return
	if p.get("state", "") == "BOARDED":
		return # Idempotent rejection of duplicate callback

	# Authoritative commit FIRST
	var committed := controller.commit_boarding(pid, vehicle_id, color_id, token)
	if not committed:
		_rollback_uncommitted_passenger(p, pid)
		return

	# Atomic visual cleanup & capacity grant ONLY after successful commit
	p["state"] = "BOARDED"
	if is_instance_valid(p.get("view")):
		p["view"].queue_free()
		p["view"] = null
	_vehicle_incoming_runners[vehicle_id] = maxi(0, _vehicle_incoming_runners.get(vehicle_id, 0) - 1)
	var vip_source: Dictionary = p.get("_vip_source", {})
	if vip_source.is_empty() or vip_source.get("state") == "CIRCULATING":
		_oval_freed_capacity += 1
		var tid: int = p.get("track_id", 0)
		if tid < _tracks.size():
			_tracks[tid].freed_capacity += 1
	_rea_release_rollback_lane(p)
	p.erase("_vip_source")
	p.erase("_board_row")
	p.erase("_board_slot")
	p.erase("vehicle_id")
	_total_boarded_count += 1
	var vv: VehicleView = _get_live_vehicle_view(vehicle_id)
	if is_instance_valid(vv):
		# Maintain rigid, non-deformed bus body scale at all times
		var park_scale: float = _get_parking_bus_scale(vv)
		vv.scale = Vector2(park_scale, park_scale)
		if vv.get("_base_sprite") != null and vv._base_sprite != null:
			vv._base_sprite.scale = Vector2.ONE
	controller.check_terminal_states()

func _rollback_uncommitted_passenger(p: Dictionary, pid: int) -> void:
	if p == null:
		return
	# Release the seat hold this passenger took on its target bus. Without this the
	# bus keeps counting a phantom incoming boarder forever and
	# _find_leftmost_matching_slot() then stops choosing it, so the bus can never be
	# filled and the level becomes unwinnable.
	if p.has("vehicle_id"):
		var vid: int = p["vehicle_id"]
		_vehicle_incoming_runners[vid] = maxi(0, _vehicle_incoming_runners.get(vid, 0) - 1)
	# Drop the reservation too, otherwise it stays ACTIVE and try_reserve_boarding()
	# rejects this passenger for the rest of the session.
	if controller != null and controller.has_method("cancel_boarding_reservation"):
		controller.cancel_boarding_reservation(pid)
	_rea_release_rollback_lane(p)
	if p.has("_vip_source"):
		var source: Dictionary = p["_vip_source"]
		var row: PassengerRow = source["row"]
		var old_state: String = source["state"]
		var rows: Array = source["rows"]
		var slot: Dictionary = source["slot"]
		if old_state == "CIRCULATING" and not slot.is_empty() and slot.get("row", null) != null and slot["row"] != row:
			row = slot["row"]
		if not rows.has(row):
			rows.insert(clampi(int(source.get("row_index", rows.size())), 0, rows.size()), row)
		if not slot.is_empty():
			slot["row"] = row
		if not row.passengers.has(p):
			row.passengers.append(p)
		p["state"] = old_state
		p.erase("_vip_source")
		if old_state == "PENDING":
			if is_instance_valid(p.get("view")):
				p["view"].queue_free()
			p["view"] = null
			_pending_feeder_passengers.append(p)
		else:
			if old_state == "FEEDER":
				_feeder_passengers.append(p)
			else:
				circulating_ids.append(pid)
			if is_instance_valid(p.get("view")):
				var pv: PassengerView = p["view"]
				pv.modulate.a = 1.0
				pv.set_boarding_pose(0.0, 1.0, false)
				pv._board_ground_t = 0.0
		return
	# Restore visual opacity and scale
	if is_instance_valid(p.get("view")):
		var pv: PassengerView = p["view"]
		pv.modulate.a = 1.0
		pv.scale = Vector2(0.75, 0.75) if pv.has_meta("bg3d_scaled") else Vector2.ONE
		if pv.has_method("set_boarding_pose"):
			pv.set_boarding_pose(0.0, 1.0, false)
		pv._board_ground_t = 0.0
	p["state"] = "CIRCULATING"
	controller.set_passenger_state(pid, "CIRCULATING")
	# Put the passenger back on the exact row and slot it left. Re-adding it to an
	# arbitrary row made it jump to a different spot on the track.
	var home_row = p.get("_board_row", null)
	var home_slot: Dictionary = p.get("_board_slot", {}) if p.has("_board_slot") else {}
	if home_row != null:
		if not home_row.passengers.has(p):
			home_row.passengers.append(p)
		if not _circulating_rows.has(home_row):
			_circulating_rows.append(home_row)
		if not home_slot.is_empty() and home_slot.get("row", null) == null:
			home_slot["row"] = home_row
	else:
		# Fallback for a passenger we have no home row for.
		var found := false
		for row in _circulating_rows:
			if row.passengers.has(p):
				found = true
				break
		if not found and not _circulating_rows.is_empty():
			_circulating_rows.back().passengers.append(p)
	if not circulating_ids.has(pid):
		circulating_ids.append(pid)
	p.erase("_board_row")
	p.erase("_board_slot")
	p.erase("vehicle_id")
	print("[QA] Boarding commit rejected for passenger %d; safely rolled back to CIRCULATING." % pid)
	controller.check_terminal_states()
