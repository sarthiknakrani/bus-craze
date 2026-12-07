class_name HeroRoadBusRig
extends Node2D

## Shared animated hero orange party bus + synced curved-road dash rig
## used by both LoadingScreen and HomeBackgroundView so both screens display
## the same lively driving coach on the central island highway.

const CoastalSceneArtClass := preload("res://scripts/ui/coastal_scene_art.gd")

const HERO_BUS_CUTOUT_PATH := CoastalSceneArtClass.HERO_BUS_CUTOUT_PATH
const HERO_BUS_SHADOW_PATH := CoastalSceneArtClass.HERO_BUS_SHADOW_PATH
const HERO_WHEEL_DISC_PATH := CoastalSceneArtClass.HERO_WHEEL_DISC_PATH
const HERO_ROAD_DASH_PATH := "res://assets/loading/hero_road_dash.png"
const HERO_ROAD_OCCLUDER_PATH := "res://assets/loading/hero_road_occluder.png"

const BG_SOURCE_SIZE := Vector2(768.0, 1376.0)
const HERO_CUTOUT_HALF := CoastalSceneArtClass.HERO_CUTOUT_HALF
const LOADING_BUS_CENTER := Vector2(390.0, 720.0)
const LOADING_BUS_SCALE := 0.88
const HERO_OCCLUDER_POS := Vector2(200.0, 855.0)
const FRONT_WHEEL_POS := CoastalSceneArtClass.HERO_FRONT_WHEEL_POS
const FRONT_WHEEL_SCALE := CoastalSceneArtClass.HERO_FRONT_WHEEL_SCALE
const FRONT_WHEEL_TILT := CoastalSceneArtClass.HERO_FRONT_WHEEL_TILT
const REAR_WHEEL_POS := CoastalSceneArtClass.HERO_REAR_WHEEL_POS
const REAR_WHEEL_SCALE := CoastalSceneArtClass.HERO_REAR_WHEEL_SCALE
const REAR_WHEEL_TILT := CoastalSceneArtClass.HERO_REAR_WHEEL_TILT
const BUS_LANE_DIR := Vector2(-0.80, 0.60)
const ROAD_T_START := 0.0
const ROAD_T_END := 1.0
const FRONT_WHEEL_EFF_RADIUS := 28.0
const WHEEL_OMEGA := 4.4


var road_clip: Polygon2D
var road_motion_canvas: Node2D
var use_live_3d := true
var live_coach: HomeHeroCoach3D
var hero_bus_rig: Node2D
var headlight_beams: Node2D
var headlight_flares: Node2D
var motion_puffs_canvas: Node2D
var hero_bus_shadow: Sprite2D
var hero_bus_body: Node2D
var bus_3d_mat: ShaderMaterial = null
var front_wheel_mount: Node2D
var front_wheel_disc: Sprite2D
var front_wheel_mat: ShaderMaterial = null
var rear_wheel_mount: Node2D
var rear_wheel_disc: Sprite2D
var rear_wheel_mat: ShaderMaterial = null

var wheel_angle: float = 0.0
var bus_drive_time: float = 0.0
var bus_lane_offset: float = -9.0
var _prev_bus_s: float = -9.0
var _road_scroll: float = 0.0
var _cruise_origin_time: float = 3.0
var _road_arc_t: PackedFloat32Array = PackedFloat32Array()
var _road_arc_len: float = 105.07
var _dash_tex: Texture2D = null
var _shared_wheel_shader: Shader = null


func _init() -> void:
	name = "HeroSceneFX"
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR


func build() -> void:
	if hero_bus_rig != null or not ResourceLoader.exists(HERO_WHEEL_DISC_PATH):
		return

	if ResourceLoader.exists(HERO_ROAD_DASH_PATH):
		_dash_tex = load(HERO_ROAD_DASH_PATH) as Texture2D

	road_clip = Polygon2D.new()
	road_clip.name = "RoadClipMask"
	road_clip.color = Color.WHITE
	road_clip.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	road_clip.polygon = PackedVector2Array([
		Vector2(149,933),Vector2(195,880),Vector2(250,830),Vector2(322,793),
		Vector2(389,785),Vector2(460,793),Vector2(535,808),Vector2(624,830),
		Vector2(564,850),Vector2(507,891),Vector2(451,946),Vector2(404,994),
		Vector2(332,997),Vector2(255,980),Vector2(192,961)
	])
	add_child(road_clip)

	road_motion_canvas = Node2D.new()
	road_motion_canvas.name = "RoadMotionCanvas"
	road_motion_canvas.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	road_motion_canvas.draw.connect(_draw_road_motion)
	road_clip.add_child(road_motion_canvas)

	hero_bus_rig = Node2D.new()
	hero_bus_rig.name = "HeroBusRig"
	hero_bus_rig.position = LOADING_BUS_CENTER + BUS_LANE_DIR * bus_lane_offset
	hero_bus_rig.scale = Vector2(LOADING_BUS_SCALE, LOADING_BUS_SCALE)
	add_child(hero_bus_rig)

	headlight_beams = Node2D.new()
	headlight_beams.name = "AsphaltHeadlightBeams"
	headlight_beams.draw.connect(_draw_headlight_beams)
	hero_bus_rig.add_child(headlight_beams)

	motion_puffs_canvas = Node2D.new()
	motion_puffs_canvas.name = "HeroMotionPuffs"
	motion_puffs_canvas.draw.connect(_draw_motion_puffs)
	hero_bus_rig.add_child(motion_puffs_canvas)

	if ResourceLoader.exists(HERO_BUS_SHADOW_PATH):
		hero_bus_shadow = Sprite2D.new()
		hero_bus_shadow.name = "HeroBusShadow"
		hero_bus_shadow.centered = false
		hero_bus_shadow.position = -HERO_CUTOUT_HALF
		hero_bus_shadow.scale = Vector2(0.5, 0.5)
		hero_bus_shadow.texture = load(HERO_BUS_SHADOW_PATH) as Texture2D
		hero_bus_shadow.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		hero_bus_rig.add_child(hero_bus_shadow)

	if _shared_wheel_shader == null:
		_shared_wheel_shader = Shader.new()
		_shared_wheel_shader.code = CoastalSceneArtClass.HERO_3D_WHEEL_SHADER_CODE
	var wheel_tex := load(HERO_WHEEL_DISC_PATH) as Texture2D

	var rear_rig := CoastalSceneArtClass.create_hero_wheel_mount("RearWheel", REAR_WHEEL_POS, REAR_WHEEL_SCALE, REAR_WHEEL_TILT, wheel_tex, _shared_wheel_shader)
	rear_wheel_mount = rear_rig["mount"]
	rear_wheel_disc = rear_rig["disc"]
	rear_wheel_mat = rear_rig["mat"]
	hero_bus_rig.add_child(rear_wheel_mount)

	var front_rig := CoastalSceneArtClass.create_hero_wheel_mount("FrontWheel", FRONT_WHEEL_POS, FRONT_WHEEL_SCALE, FRONT_WHEEL_TILT, wheel_tex, _shared_wheel_shader)
	front_wheel_mount = front_rig["mount"]
	front_wheel_disc = front_rig["disc"]
	front_wheel_mat = front_rig["mat"]
	hero_bus_rig.add_child(front_wheel_mount)

	if ResourceLoader.exists(HERO_BUS_CUTOUT_PATH):
		var body_pivot := Node2D.new()
		body_pivot.name = "HeroBusBodyPivot"
		body_pivot.position = Vector2.ZERO
		hero_bus_rig.add_child(body_pivot)
		var body_sp := Sprite2D.new()
		body_sp.name = "HeroBusBody"
		body_sp.centered = false
		body_sp.position = -HERO_CUTOUT_HALF
		body_sp.scale = Vector2(0.5, 0.5)
		body_sp.texture = load(HERO_BUS_CUTOUT_PATH) as Texture2D
		body_sp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		bus_3d_mat = CoastalSceneArtClass.create_hero_cabin_material()
		body_sp.material = bus_3d_mat
		body_pivot.add_child(body_sp)

		headlight_flares = Node2D.new()
		headlight_flares.name = "HeadlightFlares"
		headlight_flares.draw.connect(_draw_headlight_flares)
		body_pivot.add_child(headlight_flares)

		hero_bus_body = body_pivot

	if use_live_3d:
		live_coach=HomeHeroCoach3D.new()
		live_coach.name="RealHomeCoach"
		hero_bus_rig.add_child(live_coach)
		live_coach.build()
		if live_coach.ready_3d:
			hero_bus_body.visible=false
			front_wheel_mount.visible=false
			rear_wheel_mount.visible=false
			hero_bus_shadow.visible=false
			headlight_beams.visible=false
		else:
			live_coach.queue_free()
			live_coach=null

	if ResourceLoader.exists(HERO_ROAD_OCCLUDER_PATH):
		var occ := Sprite2D.new()
		occ.name = "HeroRoadOccluder"
		occ.centered = false
		occ.position = HERO_OCCLUDER_POS
		occ.scale = Vector2(0.5, 0.5)
		occ.texture = load(HERO_ROAD_OCCLUDER_PATH) as Texture2D
		occ.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		add_child(occ)

	_build_road_arc_table()


func fit_to_host(host_size: Vector2) -> void:
	if host_size.x <= 0.0 or host_size.y <= 0.0:
		return
	var is_landscape := host_size.x > host_size.y * 1.05
	var bg_scale := minf(host_size.x / BG_SOURCE_SIZE.x, host_size.y / BG_SOURCE_SIZE.y) if is_landscape else maxf(host_size.x / BG_SOURCE_SIZE.x, host_size.y / BG_SOURCE_SIZE.y)
	var bg_offset := (host_size - BG_SOURCE_SIZE * bg_scale) * 0.5
	position = bg_offset
	scale = Vector2(bg_scale, bg_scale)


func advance(dt: float, elapsed_time: float, trans_u: float, motion_mix: float, continuous_loop: bool = false) -> void:
	if hero_bus_rig == null or not is_instance_valid(hero_bus_rig):
		return

	bus_drive_time += dt
	var wheel_ramp := 1.0 if continuous_loop else lerpf(0.22, 1.0, clampf(elapsed_time / 0.55, 0.0, 1.0))
	var wheel_step := dt * WHEEL_OMEGA * wheel_ramp
	wheel_angle += wheel_step

	var cruise_t := 1.0 if continuous_loop else clampf(bus_drive_time / 3.0, 0.0, 1.0)
	var smooth_cruise := cruise_t * cruise_t * (3.0 - 2.0 * cruise_t)
	var base_s := lerpf(-9.0, 11.0, smooth_cruise)
	var loop_s: float = 0.0
	if continuous_loop:
		# Smooth breathing forward/backward cruise along the road lane while wheels & dashes roll endlessly
		loop_s = 11.0 - (1.0 - cos(maxf(0.0, bus_drive_time - _cruise_origin_time) * 0.65)) * 7.5
		base_s = loop_s
	var engine_surge := sin(wheel_angle * 0.5) * 0.9
	bus_lane_offset = base_s + engine_surge

	var bus_delta_s := (bus_lane_offset - _prev_bus_s) if dt > 0.0001 else 0.0
	_prev_bus_s = bus_lane_offset

	var wheel_travel_px := wheel_step * FRONT_WHEEL_EFF_RADIUS
	var dash_travel_px := maxf(0.0, wheel_travel_px - bus_delta_s)
	_road_scroll = fposmod(_road_scroll + dash_travel_px / maxf(1.0, _road_arc_len), 1.0)

	var susp := sin(wheel_angle * 1.45)
	var lift := absf(susp)
	var steer_yaw := sin(bus_drive_time * 1.6) * 0.45 + cos(cruise_t * PI) * 0.35
	if is_instance_valid(live_coach):
		live_coach.pose(bus_drive_time,wheel_angle,steer_yaw,lift,motion_mix)
	var q_ease := trans_u * trans_u * trans_u * (trans_u * (trans_u * 6.0 - 15.0) + 10.0)
	var body_y := -(lift * 2.2) * motion_mix
	var body_rot := (susp * 0.0065 + steer_yaw * 0.011) * motion_mix

	if hero_bus_body != null and is_instance_valid(hero_bus_body):
		hero_bus_body.position.y = body_y
		hero_bus_body.rotation = body_rot
	if bus_3d_mat != null:
		bus_3d_mat.set_shader_parameter("yaw_tilt", steer_yaw)
		bus_3d_mat.set_shader_parameter("pitch_tilt", susp * 0.75)
		bus_3d_mat.set_shader_parameter("glint_phase", fmod(bus_drive_time * 0.42, 1.8) - 0.15)
		bus_3d_mat.set_shader_parameter("motion_mix", motion_mix)

	if hero_bus_shadow != null and is_instance_valid(hero_bus_shadow):
		hero_bus_shadow.position.y = -HERO_CUTOUT_HALF.y
		hero_bus_shadow.scale = Vector2(0.5, 0.5) * (1.0 - lift * 0.015 * motion_mix)
		hero_bus_shadow.modulate.a = clampf(1.0 - lift * 0.14, 0.80, 1.0) * clampf((trans_u - 0.12) / 0.45, 0.0, 1.0)

	if front_wheel_mount != null and is_instance_valid(front_wheel_mount):
		front_wheel_mount.position.y = FRONT_WHEEL_POS.y - (lift * 0.35) * q_ease
	if rear_wheel_mount != null and is_instance_valid(rear_wheel_mount):
		rear_wheel_mount.position.y = REAR_WHEEL_POS.y - (lift * 0.35) * q_ease

	if front_wheel_disc != null and is_instance_valid(front_wheel_disc):
		front_wheel_disc.rotation -= wheel_step
	if rear_wheel_disc != null and is_instance_valid(rear_wheel_disc):
		rear_wheel_disc.rotation -= wheel_step
	if front_wheel_mat != null:
		front_wheel_mat.set_shader_parameter("spin_angle", wheel_angle)
	if rear_wheel_mat != null:
		rear_wheel_mat.set_shader_parameter("spin_angle", wheel_angle)

	if headlight_beams != null and is_instance_valid(headlight_beams):
		var hb_a := clampf((trans_u - 0.18) / 0.48, 0.0, 1.0)
		headlight_beams.visible = (hb_a > 0.01 and not is_instance_valid(live_coach))
		headlight_beams.modulate.a = hb_a
		if headlight_beams.visible:
			headlight_beams.queue_redraw()
	if headlight_flares != null and is_instance_valid(headlight_flares):
		var hf_a := clampf((trans_u - 0.14) / 0.42, 0.0, 1.0)
		headlight_flares.visible = (hf_a > 0.01)
		headlight_flares.modulate.a = hf_a
		if headlight_flares.visible:
			headlight_flares.queue_redraw()
	if motion_puffs_canvas != null and is_instance_valid(motion_puffs_canvas):
		motion_puffs_canvas.visible = (motion_mix > 0.01 and not is_instance_valid(live_coach))
		motion_puffs_canvas.modulate.a = motion_mix
		if motion_puffs_canvas.visible:
			motion_puffs_canvas.queue_redraw()
	if road_motion_canvas != null and is_instance_valid(road_motion_canvas):
		if continuous_loop:
			road_motion_canvas.modulate.a = 1.0
		if road_motion_canvas.visible and road_motion_canvas.modulate.a > 0.01:
			road_motion_canvas.queue_redraw()

	if continuous_loop:
		var phase_u := 0.5 - 0.5 * cos(maxf(0.0, bus_drive_time - _cruise_origin_time) * 0.65)
		var curve_arc := Vector2(-sin(phase_u * PI) * 3.5, -sin(phase_u * PI) * 1.5)
		hero_bus_rig.position = LOADING_BUS_CENTER + BUS_LANE_DIR * bus_lane_offset + curve_arc
		var sc := lerpf(LOADING_BUS_SCALE * 1.015, LOADING_BUS_SCALE * 0.96, phase_u)
		hero_bus_rig.scale = Vector2(sc, sc)
		hero_bus_rig.rotation = sin(bus_drive_time * 0.85) * 0.014 - 0.014 * sin(phase_u * PI)
	# Loading and home share the same exact road-space anchor.
	if is_instance_valid(live_coach):
		align_live_bus()

func align_live_bus()->void:
	if not is_instance_valid(live_coach):return
	var t:=_sample_road_t(clampf(0.54-bus_lane_offset/maxf(_road_arc_len,1.0),0.43,0.64))
	var road_point:=_eval_road_centerline(t)
	var forward:=-_eval_road_tangent(t).normalized()
	live_coach.align_to_road(road_point,forward,LOADING_BUS_SCALE*lerpf(1.0,0.96,t))



func copy_state_from(other: HeroRoadBusRig) -> void:
	if other == null or not is_instance_valid(other):
		return
	bus_drive_time = other.bus_drive_time
	wheel_angle = other.wheel_angle
	bus_lane_offset = other.bus_lane_offset
	_prev_bus_s = other._prev_bus_s
	_road_scroll = other._road_scroll
	_cruise_origin_time = other.bus_drive_time
	if front_wheel_disc != null and is_instance_valid(front_wheel_disc):
		front_wheel_disc.rotation = -wheel_angle
	if rear_wheel_disc != null and is_instance_valid(rear_wheel_disc):
		rear_wheel_disc.rotation = -wheel_angle
	advance(0.0, bus_drive_time, 1.0, 1.0, true)


func set_preview_state(t_sec: float, continuous_loop: bool = false) -> void:
	var t := maxf(0.0, t_sec)
	bus_drive_time = t
	wheel_angle = t * WHEEL_OMEGA
	if continuous_loop:
		_cruise_origin_time = 3.0
		var loop_s := 11.0 - (1.0 - cos(maxf(0.0, bus_drive_time - _cruise_origin_time) * 0.65)) * 7.5
		bus_lane_offset = loop_s + sin(wheel_angle * 0.5) * 0.9
	else:
		var cruise_t := clampf(bus_drive_time / 3.0, 0.0, 1.0)
		var smooth_cruise := cruise_t * cruise_t * (3.0 - 2.0 * cruise_t)
		bus_lane_offset = lerpf(-9.0, 11.0, smooth_cruise) + sin(wheel_angle * 0.5) * 0.9
	_prev_bus_s = bus_lane_offset
	if front_wheel_disc != null and is_instance_valid(front_wheel_disc):
		front_wheel_disc.rotation = -wheel_angle
	if rear_wheel_disc != null and is_instance_valid(rear_wheel_disc):
		rear_wheel_disc.rotation = -wheel_angle
	advance(0.0, t, 1.0, 1.0, continuous_loop)


func _build_road_arc_table() -> void:
	const SAMPLES := 64
	var cum_dists := PackedFloat32Array()
	var t_vals := PackedFloat32Array()
	cum_dists.resize(SAMPLES + 1)
	t_vals.resize(SAMPLES + 1)
	var total := 0.0
	var prev_pt := _eval_road_centerline(ROAD_T_START)
	cum_dists[0] = 0.0
	t_vals[0] = ROAD_T_START
	for k in range(1, SAMPLES + 1):
		var t := lerpf(ROAD_T_START, ROAD_T_END, float(k) / float(SAMPLES))
		var pt := _eval_road_centerline(t)
		total += prev_pt.distance_to(pt)
		cum_dists[k] = total
		t_vals[k] = t
		prev_pt = pt
	_road_arc_len = maxf(1.0, total)
	_road_arc_t.resize(SAMPLES + 1)
	var j := 0
	for k in range(SAMPLES + 1):
		var target_d := (float(k) / float(SAMPLES)) * _road_arc_len
		while j < SAMPLES - 1 and cum_dists[j + 1] < target_d:
			j += 1
		var seg_d := maxf(0.0001, cum_dists[j + 1] - cum_dists[j])
		var frac := clampf((target_d - cum_dists[j]) / seg_d, 0.0, 1.0)
		_road_arc_t[k] = lerpf(t_vals[j], t_vals[j + 1], frac)


func _sample_road_t(u_arc: float) -> float:
	if _road_arc_t.is_empty():
		return lerpf(ROAD_T_START, ROAD_T_END, clampf(u_arc, 0.0, 1.0))
	var clamped := clampf(u_arc, 0.0, 1.0)
	var max_idx := _road_arc_t.size() - 1
	var pos := clamped * float(max_idx)
	var idx := mini(int(floor(pos)), max_idx - 1)
	var frac := pos - float(idx)
	return lerpf(_road_arc_t[idx], _road_arc_t[idx + 1], frac)


func _draw_headlight_beams() -> void:
	if headlight_beams == null:
		return
	var pulse := 0.88 + 0.12 * sin(bus_drive_time * 4.5)
	var beam_col := Color(1.0, 0.92, 0.48, 0.14 * pulse)
	var core_col := Color(1.0, 0.96, 0.68, 0.09 * pulse)
	var zero_col := Color(1.0, 0.92, 0.48, 0.0)
	var lamps := [
		[Vector2(-152.0, 125.0), Vector2(-216.0, 208.0), Vector2(-156.0, 224.0)],
		[Vector2(-46.0, 144.0), Vector2(-118.0, 232.0), Vector2(-42.0, 248.0)],
	]
	for cone in lamps:
		var pts := PackedVector2Array([cone[0] + Vector2(-4, 0), cone[0] + Vector2(6, 2), cone[2], cone[1]])
		var cols := PackedColorArray([beam_col, beam_col, zero_col, zero_col])
		headlight_beams.draw_polygon(pts, cols)
		var inner_pts := PackedVector2Array([cone[0], cone[0] + Vector2(2, 2), (cone[1] + cone[2]) * 0.5 + Vector2(10, -18), (cone[1] + cone[2]) * 0.5 - Vector2(10, 18)])
		var inner_cols := PackedColorArray([core_col, core_col, zero_col, zero_col])
		headlight_beams.draw_polygon(inner_pts, inner_cols)


func _draw_headlight_flares() -> void:
	if headlight_flares == null:
		return
	var pulse := 0.86 + 0.14 * sin(bus_drive_time * 4.5)
	for pos in [Vector2(-155.0, 120.0), Vector2(-45.0, 138.0)]:
		headlight_flares.draw_circle(pos, 22.0, Color(1.0, 0.93, 0.46, 0.14 * pulse))
		headlight_flares.draw_circle(pos, 13.0, Color(1.0, 0.97, 0.72, 0.20 * pulse))


func _draw_motion_puffs() -> void:
	if motion_puffs_canvas == null:
		return
	for i in range(3):
		var ph := fposmod(bus_drive_time * 1.15 + float(i) * 0.333, 1.0)
		var a := sin(ph * PI) * 0.22
		var dir := Vector2(1.0, -0.56).normalized()
		var base := REAR_WHEEL_POS + Vector2(16.0, 18.0) + dir * (ph * 46.0)
		var drift_y := -sin(ph * PI) * 6.0
		var r := lerpf(4.5, 9.5, ph)
		motion_puffs_canvas.draw_circle(base + Vector2(0.0, drift_y), r, Color(0.92, 0.95, 1.0, a))


func _eval_road_centerline(t: float) -> Vector2:
	var b0 := Vector2(267.0, 961.0)
	var b1 := Vector2(355.0, 860.0)
	var b2 := Vector2(502.0, 807.0)
	var u := 1.0 - t
	return (u * u) * b0 + (2.0 * u * t) * b1 + (t * t) * b2


func _eval_road_tangent(t: float) -> Vector2:
	var b0 := Vector2(267.0, 961.0)
	var b1 := Vector2(355.0, 860.0)
	var b2 := Vector2(502.0, 807.0)
	return 2.0 * (1.0 - t) * (b1 - b0) + 2.0 * t * (b2 - b1)


func _draw_road_motion() -> void:
	if road_motion_canvas == null:
		return
	const DASH_COUNT := 3
	for i in range(DASH_COUNT):
		var u := fposmod(float(i) / float(DASH_COUNT) + _road_scroll, 1.0)
		var persp := lerpf(1.0, 0.80, u)
		var du_half := (15.0 * persp) / maxf(1.0, _road_arc_len)
		var u0 := u - du_half
		var u1 := u + du_half
		var t0 := _sample_road_t(clampf(u0, 0.0, 1.0)) + minf(0.0, u0)
		var t1 := _sample_road_t(clampf(u1, 0.0, 1.0)) + maxf(0.0, u1 - 1.0)

		var p0 := _eval_road_centerline(t0)
		var p1 := _eval_road_centerline(t1)
		var n0 := _eval_road_tangent(t0).normalized()
		var n1 := _eval_road_tangent(t1).normalized()
		n0 = Vector2(-n0.y, n0.x)
		n1 = Vector2(-n1.y, n1.x)

		var hw0 := 6.6 * persp
		var hw1 := 6.0 * persp
		var pts := PackedVector2Array([
			p0 - n0 * hw0,
			p0 + n0 * hw0,
			p1 + n1 * hw1,
			p1 - n1 * hw1,
		])
		var col := Color(1.0, 1.0, 1.0, 0.96)
		if _dash_tex != null:
			var uvs := PackedVector2Array([
				Vector2(0.0, 1.0),
				Vector2(1.0, 1.0),
				Vector2(1.0, 0.0),
				Vector2(0.0, 0.0),
			])
			road_motion_canvas.draw_polygon(pts, PackedColorArray([col, col, col, col]), uvs, _dash_tex)
		else:
			road_motion_canvas.draw_colored_polygon(pts, col)
