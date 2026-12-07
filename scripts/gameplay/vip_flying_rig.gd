class_name VIPFlyingRig
extends Node2D

## VIPFlyingRig: Crazy VIP Dual-Rotor Flying Bus Transformation Presentation System.
##
## Replaces the separate helicopter rescue sky-crane with an original, premium
## 2.5D transformation. The selected bus itself deploys two symmetrical retractable
## rotors from its long sides, powers up counter-rotating propellers, lifts vertically,
## flies via a smooth curved aerial path with banking and pitch tilt, lands softly in
## VIP slot 0 with suspension squash-and-stretch, retracts its rotors, and begins normal boarding.

signal flight_landed(vehicle_id: int)
signal flight_completed(vehicle_id: int)
# Compatibility signals matching previous system:
signal airlift_landed(vehicle_id: int)
signal airlift_completed(vehicle_id: int)

# --- Sequence Timings (seconds) ---
const DURATION_DEPLOY: float = 0.24
const DURATION_STARTUP: float = 0.32
const DURATION_LIFTOFF: float = 0.35
const DURATION_FLIGHT: float = 0.65
const DURATION_LANDING: float = 0.32
const DURATION_RETRACT: float = 0.22

# Reusable Rotator 3D Cover / Casing / Housing component
class RotorCover extends Node2D:
	var forward_dir: Vector2 = Vector2(0, -1)
	var cover_color: Color = Color("3b82f6")
	
	const HALF_LEN: float = 12.0
	const HALF_WID: float = 6.2

	func _ready() -> void:
		queue_redraw()

	func set_cover_color(col: Color) -> void:
		cover_color = col
		modulate = Color.WHITE
		queue_redraw()

	func _draw() -> void:
		var fwd := forward_dir.normalized()
		var side := Vector2(-fwd.y, fwd.x)
		
		# 1. Lower drop shadow for 2.5D depth and separation from bus body
		var sh_offset := Vector2(0.0, 2.2)
		_draw_capsule(sh_offset, fwd, side, HALF_LEN + 0.5, HALF_WID + 0.5, Color(0.02, 0.05, 0.10, 0.40))
		
		# 2. Bottom shadow / dark structural chassis underbody
		var base_dark := cover_color.darkened(0.50)
		_draw_capsule(Vector2.ZERO, fwd, side, HALF_LEN, HALF_WID, base_dark)
		
		# 3. Main 3D colored casing body (matching active vehicle color)
		var body_offset := Vector2(0.0, -0.6)
		_draw_capsule(body_offset, fwd, side, HALF_LEN - 0.8, HALF_WID - 0.7, cover_color)
		
		# 4. Sunlit top bevel / gloss ridge (lighter tint of vehicle color)
		var top_bevel_col := cover_color.lightened(0.35)
		_draw_capsule(body_offset + Vector2(0.0, -0.8), fwd, side, HALF_LEN - 2.2, HALF_WID - 2.0, top_bevel_col)
		
		# 5. Specular curved gloss highlight (translucent white reflection)
		var highlight_col := Color(1.0, 1.0, 1.0, 0.55)
		var hl_fwd_len := HALF_LEN * 0.55
		draw_line(
			body_offset - side * (HALF_WID * 0.45) - fwd * hl_fwd_len,
			body_offset - side * (HALF_WID * 0.45) + fwd * hl_fwd_len,
			highlight_col,
			1.6,
			true
		)
		
		# 6. Aerodynamic intake cone (front) & jet exhaust nozzle (rear)
		var intake_pos := fwd * (HALF_LEN - 1.2)
		var exhaust_pos := -fwd * (HALF_LEN - 1.5)
		# Intake outer cowling lip
		draw_circle(intake_pos, 3.2, Color("0f172a"))
		# Chrome intake spinner bullet
		draw_circle(intake_pos, 1.8, Color("e2e8f0"))
		draw_circle(intake_pos + Vector2(-0.4, -0.4), 0.7, Color.WHITE) # Specular glint
		# Rear exhaust vent
		draw_circle(exhaust_pos, 2.6, Color("0f172a"))
		draw_circle(exhaust_pos, 1.4, Color("1e293b"))
		
		# 7. Center rotor mast collar
		draw_circle(Vector2.ZERO, 4.6, Color("0f172a"))
		draw_circle(Vector2.ZERO, 3.2, base_dark)

	func _draw_capsule(pos: Vector2, fwd: Vector2, side: Vector2, h_len: float, h_wid: float, col: Color) -> void:
		var pts := PackedVector2Array()
		var segs := 10
		var front_center := pos + fwd * (h_len - h_wid)
		for i in range(segs + 1):
			var a := -PI * 0.5 + float(i) / float(segs) * PI
			pts.append(front_center + (side * cos(a) + fwd * sin(a)) * h_wid)
		var rear_center := pos - fwd * (h_len - h_wid)
		for i in range(segs + 1):
			var a := PI * 0.5 + float(i) / float(segs) * PI
			pts.append(rear_center + (side * cos(a) + fwd * sin(a)) * h_wid)
		draw_colored_polygon(pts, col)


# Reusable Rotator Propeller Blade component
class RotorBlade extends Node2D:
	var rotor_angle: float = 0.0
	var blade_color := Color("59687A")
	var rotor_speed: float = 0.0
	var blur_alpha: float = 0.0
	var dir_sign: float = 1.0 # 1.0 = CW, -1.0 = CCW
	const ROTOR_RADIUS: float = 17.0

	func _ready() -> void:
		queue_redraw()

	func _draw() -> void:
		# 1. High-speed Motion Blur Disc & Tip Streaks
		if blur_alpha > 0.02:
			var disc_pts := PackedVector2Array()
			var segs := 24
			for i in range(segs):
				var a := float(i) / float(segs) * TAU
				disc_pts.append(Vector2(cos(a), sin(a)) * ROTOR_RADIUS)
			draw_colored_polygon(disc_pts, Color(0.20, 0.28, 0.38, blur_alpha * 0.40))
			
			# Bright aviation yellow blade tip ring streak
			var tip_col := blade_color.lightened(0.40)
			tip_col.a = blur_alpha * 0.70
			draw_arc(Vector2.ZERO, ROTOR_RADIUS - 1.2, 0.0, TAU, 28, tip_col, 2.0, true)
			
			# Motion blur trail wedges behind each blade
			for b in range(3):
				var base_a := rotor_angle + float(b) * (TAU / 3.0)
				var trail_a := base_a - (0.45 * dir_sign)
				draw_arc(Vector2.ZERO, ROTOR_RADIUS * 0.75, minf(base_a, trail_a), maxf(base_a, trail_a), 6, Color(1.0, 1.0, 1.0, blur_alpha * 0.25), 3.0, false)
		
		# 2. Crisp Propeller Blades (3-Blade Assembly)
		for b in range(3):
			var a := rotor_angle + float(b) * (TAU / 3.0)
			var b_dir := Vector2(cos(a), sin(a))
			var b_perp := Vector2(-b_dir.y, b_dir.x)
			
			var root_pt := b_dir * 3.5
			var mid_pt := b_dir * (ROTOR_RADIUS * 0.6)
			var tip_pt := b_dir * ROTOR_RADIUS
			
			# Blade polygon (aerodynamic tapered paddle)
			var p_poly := PackedVector2Array([
				root_pt - b_perp * 1.5,
				mid_pt - b_perp * 2.4,
				tip_pt - b_perp * 1.2,
				tip_pt + b_perp * 1.2,
				mid_pt + b_perp * 1.8,
				root_pt + b_perp * 1.5
			])
			draw_colored_polygon(p_poly, blade_color.darkened(0.25)) # Matte carbon black blade
			
			# Leading edge metallic highlight
			draw_line(root_pt + b_perp * 1.2, tip_pt + b_perp * 0.8, blade_color.lightened(0.48), 1.2, true)
			
			# High-visibility yellow safety tip (outer 3.5 px)
			var tip_start := b_dir * (ROTOR_RADIUS - 3.5)
			var tip_poly := PackedVector2Array([
				tip_start - b_perp * 1.8,
				tip_pt - b_perp * 1.2,
				tip_pt + b_perp * 1.2,
				tip_start + b_perp * 1.8
			])
			draw_colored_polygon(tip_poly, blade_color.lightened(0.55)) # Bright neutral safety tip
		
		# Center rotor mast & chrome center spinner cap
		draw_circle(Vector2.ZERO, 3.8, Color("0f172a"))
		draw_circle(Vector2.ZERO, 2.0, Color("e2e8f0"))


# Reusable Rotator Assembly Node containing RotorCover and RotorBlade
class RotorAssembly extends Node2D:
	var cover: RotorCover
	var blade: RotorBlade
	
	func _init(p_name: String, p_fwd: Vector2, p_color: Color, p_dir_sign: float) -> void:
		name = p_name
		cover = RotorCover.new()
		cover.name = "RotorCover"
		cover.forward_dir = p_fwd
		cover.set_cover_color(p_color)
		add_child(cover)
		
		blade = RotorBlade.new()
		blade.name = "RotorBlade"
		blade.dir_sign = p_dir_sign
		blade.blade_color = p_color
		blade.z_index = 1 # Above cover
		add_child(blade)
	
	func set_color(p_color: Color) -> void:
		if cover != null:
			cover.set_cover_color(p_color)
		if blade != null:
			blade.blade_color = p_color
			blade.queue_redraw()
	
	func update_animation(p_angle: float, p_speed: float, p_blur: float) -> void:
		if blade != null:
			blade.rotor_angle = p_angle
			blade.rotor_speed = p_speed
			blade.blur_alpha = p_blur
			blade.queue_redraw()


# Rotor Rig child class attached directly to the vehicle view
class DualRotorNode extends Node2D:
	var forward_dir: Vector2 = Vector2(0, -1)
	var left_norm: Vector2 = Vector2(-1, 0)
	var right_norm: Vector2 = Vector2(1, 0)
	var bus_color: Color = Color("3b82f6")
	
	var arm_extension: float = 0.0 # 0.0 (retracted) to 1.0 (deployed)
	var rotor_speed: float = 0.0   # rad/s
	var rotor_angle_l: float = 0.0
	var rotor_angle_r: float = 0.0
	var blur_alpha: float = 0.0
	var is_retracted_hidden: bool = true
	
	var rotor_left: RotorAssembly = null
	var rotor_right: RotorAssembly = null
	
	const SIDE_DIST: float = 23.0
	const EXT_MAX: float = 22.0
	const ROTOR_RADIUS: float = 17.0
	
	func _ready() -> void:
		z_index = 8 # Above vehicle roof and gloss
		_create_rotors_if_needed()
	
	func _create_rotors_if_needed() -> void:
		if rotor_left == null:
			rotor_left = RotorAssembly.new("RotorLeft", forward_dir, bus_color, 1.0)
			add_child(rotor_left)
		if rotor_right == null:
			rotor_right = RotorAssembly.new("RotorRight", forward_dir, bus_color, -1.0)
			add_child(rotor_right)
	
	func setup_orientation(v_dir: int, p_color: Color) -> void:
		bus_color = p_color
		match v_dir:
			CarJamVehicleData.Direction.UP: forward_dir = Vector2(0, -1)
			CarJamVehicleData.Direction.DOWN: forward_dir = Vector2(0, 1)
			CarJamVehicleData.Direction.LEFT: forward_dir = Vector2(-1, 0)
			CarJamVehicleData.Direction.RIGHT: forward_dir = Vector2(1, 0)
			_: forward_dir = Vector2(0, -1)
		
		# Outward normal for the vehicle's left flank
		left_norm = Vector2(forward_dir.y, -forward_dir.x)
		right_norm = -left_norm
		
		_create_rotors_if_needed()
		if rotor_left != null:
			rotor_left.cover.forward_dir = forward_dir
			rotor_left.set_color(bus_color)
		if rotor_right != null:
			rotor_right.cover.forward_dir = forward_dir
			rotor_right.set_color(bus_color)
		
		_update_pod_positions()
		queue_redraw()
	
	func _update_pod_positions() -> void:
		var ext_px: float = lerpf(-SIDE_DIST + 7.0, EXT_MAX, clampf(arm_extension, 0.0, 1.0))
		var left_pod := left_norm * (SIDE_DIST + ext_px)
		var right_pod := right_norm * (SIDE_DIST + ext_px)
		
		var hide: bool = is_retracted_hidden and arm_extension <= 0.01
		if rotor_left != null:
			rotor_left.position = left_pod
			rotor_left.visible = not hide
			rotor_left.scale = Vector2.ONE * lerpf(0.28, 1.0, smoothstep(0.0, 1.0, arm_extension))
		if rotor_right != null:
			rotor_right.position = right_pod
			rotor_right.visible = not hide
			rotor_right.scale = Vector2.ONE * lerpf(0.28, 1.0, smoothstep(0.0, 1.0, arm_extension))
	
	func update_rotors(delta: float) -> void:
		if rotor_speed > 0.01:
			# Counter-rotating: Left CW, Right CCW
			rotor_angle_l += rotor_speed * delta
			rotor_angle_r -= rotor_speed * delta
			if rotor_angle_l > TAU: rotor_angle_l = fmod(rotor_angle_l, TAU)
			if rotor_angle_r < -TAU: rotor_angle_r = fmod(rotor_angle_r, TAU)
			
			# Motion blur emerges at higher speeds
			var target_blur := clampf((rotor_speed - 15.0) / 40.0, 0.0, 0.45)
			blur_alpha = move_toward(blur_alpha, target_blur, delta * 3.0)
		else:
			blur_alpha = move_toward(blur_alpha, 0.0, delta * 4.0)
		
		_update_pod_positions()
		
		if rotor_left != null:
			rotor_left.update_animation(rotor_angle_l, rotor_speed, blur_alpha)
		if rotor_right != null:
			rotor_right.update_animation(rotor_angle_r, rotor_speed, blur_alpha)
		
		queue_redraw()
	
	func _draw() -> void:
		if is_retracted_hidden and arm_extension <= 0.01:
			return
		
		var ext_px: float = lerpf(-SIDE_DIST + 7.0, EXT_MAX, clampf(arm_extension, 0.0, 1.0))
		var left_pod := left_norm * (SIDE_DIST + ext_px)
		var right_pod := right_norm * (SIDE_DIST + ext_px)
		
		# Draw Mechanical Retractable Arms connecting bus chassis to pods
		_draw_rotor_arm(left_norm * SIDE_DIST, left_pod, left_norm)
		_draw_rotor_arm(right_norm * SIDE_DIST, right_pod, right_norm)
	
	func _draw_rotor_arm(base_pos: Vector2, pod_pos: Vector2, norm: Vector2) -> void:
		# A. Base Mounting Bracket on bus flank
		var bracket_along := Vector2(-norm.y, norm.x)
		var b_p1 := base_pos - bracket_along * 7.0 - norm * 1.5
		var b_p2 := base_pos + bracket_along * 7.0 - norm * 1.5
		var b_p3 := base_pos + bracket_along * 5.0 + norm * 2.5
		var b_p4 := base_pos - bracket_along * 5.0 + norm * 2.5
		draw_colored_polygon(PackedVector2Array([b_p1, b_p2, b_p3, b_p4]), Color("1e293b"))
		draw_circle(base_pos, 2.2, Color("94a3b8")) # Pivot pin
		
		# B. Telescoping Hydraulic Arm
		# Outer casing (dark metallic)
		draw_line(base_pos, pod_pos, Color("0f172a"), 4.8, true)
		draw_line(base_pos, pod_pos, Color("334155"), 3.2, true)
		# Inner chrome hydraulic core
		var mid_pos := base_pos.lerp(pod_pos, 0.75)
		draw_line(base_pos, mid_pos, Color("cbd5e1"), 1.6, true)

# --- State Variables ---
var _is_active: bool = false
var _vehicle_id: int = -1
var _target_vehicle_view: Node2D = null
var _rotor_rig: DualRotorNode = null
const GoldenSideFans := preload("res://scripts/gameplay/vip_side_fans_3d.gd")
var visual_vehicle: Node3D = null
var _golden_fans: Node3D = null
var _active_tween: Tween = null

# Ground presentation (shadows disabled beneath buses; metadata tracks vertical lift only)
var _ground_shadow_pos: Vector2 = Vector2.ZERO
var _wash_ripples: Array[Dictionary] = []

# Dynamic 2.5D flight offsets
var _altitude: float = 0.0
var _pitch_tilt: float = 0.0
var _bank_tilt: float = 0.0
var _micro_vibration: Vector2 = Vector2.ZERO

func _ready() -> void:
	z_index = 380 # Below transit_layer vehicles (400) but above board

func _process(delta: float) -> void:
	if not _is_active:
		return
	
	# Update rotor rig animation
	if is_instance_valid(_rotor_rig):
		_rotor_rig.update_rotors(delta)
		if is_instance_valid(_golden_fans):
			_golden_fans.update_pose(_rotor_rig.arm_extension, _rotor_rig.rotor_angle_l, _rotor_rig.rotor_angle_r)
	
	# Animate expanding rotor-wash ground ripples
	var next_ripples: Array[Dictionary] = []
	for r in _wash_ripples:
		r.radius += delta * 65.0
		r.alpha -= delta * 1.9
		if r.alpha > 0.0 and r.radius < 52.0:
			next_ripples.append(r)
	_wash_ripples = next_ripples
	
	queue_redraw()

func _draw() -> void:
	if not _is_active or _wash_ripples.is_empty():
		return
	for r in _wash_ripples:
		var ripple_col := Color(1.0, 1.0, 1.0, r.alpha * 0.28)
		draw_arc(_ground_shadow_pos, r.radius, 0.0, TAU, 24, ripple_col, 1.6, true)

## Starts the full cinematic Dual-Rotor VIP Transformation and Flight sequence.
func start_flight(
		vehicle_view: Node2D,
		start_pos: Vector2,
		slot_pos: Vector2,
		target_scale: Vector2,
		slot_rotation: float,
		token: int,
		controller: Node,
		vehicle_id: int,
		on_land_callback: Callable = Callable()
) -> void:
	if vehicle_view == null or not is_instance_valid(vehicle_view):
		return
	
	_target_vehicle_view = vehicle_view
	_vehicle_id = vehicle_id
	_is_active = true
	
	var start_rot: float = vehicle_view.rotation
	var start_scale: Vector2 = vehicle_view.scale
	var v_dir: int = vehicle_view.get("vehicle_dir") if vehicle_view.get("vehicle_dir") != null else 0
	var bus_col: Color = vehicle_view.vehicle_color if "vehicle_color" in vehicle_view else Color("3b82f6")
	
	# Determine target parking angle
	var final_rot_target := slot_rotation
	match v_dir:
		CarJamVehicleData.Direction.DOWN: final_rot_target = PI + slot_rotation
		CarJamVehicleData.Direction.UP: final_rot_target = 0.0 + slot_rotation
		CarJamVehicleData.Direction.LEFT: final_rot_target = PI / 2.0 + slot_rotation
		CarJamVehicleData.Direction.RIGHT: final_rot_target = -PI / 2.0 + slot_rotation
	
	# Attach DualRotorNode to vehicle view
	_rotor_rig = DualRotorNode.new()
	_rotor_rig.name = "VIPDualRotorRig"
	_rotor_rig.setup_orientation(v_dir, bus_col)
	vehicle_view.add_child(_rotor_rig)
	# Retain the existing rotor timing and 2D compatibility fallback, but show
	# only the supplied 3D fans when the actual vehicle visual is available.
	if is_instance_valid(visual_vehicle):
		var fans := GoldenSideFans.new()
		var save := get_tree().root.get_node_or_null("SaveManager")
		var selected_id: int = save.get_equipped_vip_fan() if save != null else 7
		if fans.attach_to(visual_vehicle, selected_id):
			_golden_fans = fans
			_rotor_rig.hide()
		else:
			fans.free()
	
	# Ground anchor for vertical 3D lift calculation (zero shadow drawn)
	_ground_shadow_pos = start_pos
	
	if _active_tween != null and _active_tween.is_valid():
		_active_tween.kill()
	_active_tween = create_tween()
	
	# --------------------------------------------------------------------------
	# PHASE B: Rotor Deployment (0.24s)
	# Arms emerge and telescope symmetrically with satisfying mechanical overshoot
	# --------------------------------------------------------------------------
	_active_tween.tween_property(_rotor_rig, "arm_extension", 1.0, DURATION_DEPLOY) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_active_tween.parallel().tween_property(_rotor_rig, "rotor_speed", 22.0, DURATION_DEPLOY).set_trans(Tween.TRANS_SINE)
	
	# --------------------------------------------------------------------------
	# PHASE C: Propeller Startup (0.32s)
	# Propellers accelerate from standstill, counter-rotating, body rumbles
	# --------------------------------------------------------------------------
	_active_tween.tween_callback(func():
		_spawn_ground_wind(start_pos)
	)
	_active_tween.tween_property(_rotor_rig, "rotor_speed", 62.0, DURATION_STARTUP) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	
	# --------------------------------------------------------------------------
	# PHASE D: Vertical Lift-Off (0.35s)
	# Smoothly rises, slight pitch tilt, scale enlargement, shadow softens
	# --------------------------------------------------------------------------
	var liftoff_callable := func(p: float):
		if not is_instance_valid(vehicle_view): return
		var lift_y: float = -38.0 * p
		_altitude = 38.0 * p
		vehicle_view.position = start_pos + Vector2(0.0, lift_y)
		# 3D scale enlargement communicating height toward camera
		vehicle_view.scale = start_scale * (1.0 + 0.12 * p)
		# Slight pitch tilt during vertical thrust
		_pitch_tilt = deg_to_rad(-3.5) * p
		vehicle_view.rotation = start_rot
		vehicle_view.set_meta("vip_altitude_px", _altitude)
		vehicle_view.set_meta("vip_scale_boost", 1.0 + 0.12 * p)
		vehicle_view.set_meta("vip_pitch_rad", _pitch_tilt)
		vehicle_view.set_meta("vip_bank_rad", 0.0)
		if vehicle_view.get_parent() is CanvasItem:
			vehicle_view.set_meta("vip_ground_canvas_pos", (vehicle_view.get_parent() as CanvasItem).get_global_transform_with_canvas() * start_pos)
	
	_active_tween.tween_callback(func():
		_spawn_ground_wind(start_pos)
	)
	_active_tween.tween_method(liftoff_callable, 0.0, 1.0, DURATION_LIFTOFF) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	
	# --------------------------------------------------------------------------
	# PHASE E: Flying to VIP Parking (0.65s)
	# Cubic Bezier aerial transit with dynamic banking, pitch flare, wind trails
	# --------------------------------------------------------------------------
	var air_start := start_pos + Vector2(0.0, -38.0)
	var air_end := slot_pos + Vector2(0.0, -34.0)
	var mid_y: float = minf(start_pos.y, slot_pos.y) - 150.0
	var p0 := air_start
	var p1 := Vector2(start_pos.x * 0.7 + slot_pos.x * 0.3, mid_y - 20.0)
	var p2 := Vector2(start_pos.x * 0.2 + slot_pos.x * 0.8, mid_y)
	var p3 := air_end
	
	var flight_dir_x: float = signf(slot_pos.x - start_pos.x)
	var max_bank: float = deg_to_rad(13.0) * flight_dir_x
	
	var flight_callable := func(t: float):
		if not is_instance_valid(vehicle_view): return
		# Cubic Bezier curve for aerial position
		var u := 1.0 - t
		var pos_bezier: Vector2 = u*u*u*p0 + 3.0*u*u*t*p1 + 3.0*u*t*t*p2 + t*t*t*p3
		# Gentle floating bob
		var bob: float = sin(t * TAU * 3.0) * 1.8
		vehicle_view.position = pos_bezier + Vector2(0.0, bob)
		
		# Dynamic banking roll tilt into curves
		var bank: float = max_bank * sin(t * PI)
		_bank_tilt = bank
		# Pitch tilt: nose down in first half, flare up in second half
		var pitch: float = lerpf(deg_to_rad(-3.5), 0.0, t) - deg_to_rad(2.5) * sin(t * PI)
		_pitch_tilt = pitch
		
		# Base heading blend towards parking orientation
		var cur_heading := lerp_angle(start_rot, final_rot_target, t)
		vehicle_view.rotation = cur_heading
		
		# Scale blend toward target parking scale with altitude bulge
		var alt_scale: float = lerpf(1.12, 1.0, t) + 0.08 * sin(t * PI)
		vehicle_view.scale = start_scale.lerp(target_scale, t) * alt_scale
		vehicle_view.set_meta("vip_altitude_px", lerpf(38.0, 34.0, t) + 28.0 * sin(t * PI))
		vehicle_view.set_meta("vip_scale_boost", alt_scale)
		vehicle_view.set_meta("vip_pitch_rad", pitch)
		vehicle_view.set_meta("vip_bank_rad", bank)
		
		# Ground reference tracks directly below without shadow rendering
		_ground_shadow_pos = start_pos.lerp(slot_pos, t)
		if vehicle_view.get_parent() is CanvasItem:
			vehicle_view.set_meta("vip_ground_canvas_pos", (vehicle_view.get_parent() as CanvasItem).get_global_transform_with_canvas() * _ground_shadow_pos)
		
		# Periodic rotor wash ripples
		if randf() < 0.28:
			_spawn_ground_wind(_ground_shadow_pos)
	
	_active_tween.tween_method(flight_callable, 0.0, 1.0, DURATION_FLIGHT) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	
	# --------------------------------------------------------------------------
	# PHASE F: Soft Controlled Landing (0.32s)
	# Hovers over slot 0, descends, suspension touchdown bounce
	# --------------------------------------------------------------------------
	var landing_callable := func(p: float):
		if not is_instance_valid(vehicle_view): return
		vehicle_view.position = air_end.lerp(slot_pos, p)
		vehicle_view.scale = target_scale
		vehicle_view.rotation = final_rot_target
		vehicle_view.set_meta("vip_altitude_px", lerpf(34.0, 0.0, p))
		vehicle_view.set_meta("vip_scale_boost", 1.0)
		vehicle_view.set_meta("vip_pitch_rad", 0.0)
		vehicle_view.set_meta("vip_bank_rad", 0.0)
		
		_ground_shadow_pos = slot_pos
		if vehicle_view.get_parent() is CanvasItem:
			vehicle_view.set_meta("vip_ground_canvas_pos", (vehicle_view.get_parent() as CanvasItem).get_global_transform_with_canvas() * _ground_shadow_pos)
	
	_active_tween.tween_method(landing_callable, 0.0, 1.0, DURATION_LANDING) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	
	# Touchdown bounce and landing completion hook
	_active_tween.tween_callback(func():
		if not is_instance_valid(vehicle_view): return
		
		# Lock exact slot transform
		vehicle_view.position = slot_pos
		vehicle_view.rotation = final_rot_target
		vehicle_view.z_index = 10
		vehicle_view.set_meta("vip_altitude_px", 0.0)
		vehicle_view.set_meta("vip_scale_boost", 1.0)
		vehicle_view.set_meta("vip_pitch_rad", 0.0)
		vehicle_view.set_meta("vip_bank_rad", 0.0)
		vehicle_view.remove_meta("vip_ground_canvas_pos")
		
		# Tactile suspension compression bounce (squash and stretch)
		var tw_bounce := vehicle_view.create_tween()
		tw_bounce.tween_property(vehicle_view, "scale", target_scale * 0.985, 0.07).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw_bounce.tween_property(vehicle_view, "scale", target_scale, 0.13).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		
		_spawn_ground_wind(slot_pos)
		
		if on_land_callback.is_valid():
			on_land_callback.call()
		
		emit_signal("flight_landed", vehicle_id)
		emit_signal("airlift_landed", vehicle_id)
	)
	
	# --------------------------------------------------------------------------
	# PHASE G: Rotor Retraction (0.22s)
	# Propellers spin down, blades align, arms smoothly fold back into chassis
	# --------------------------------------------------------------------------
	_active_tween.tween_interval(0.04)
	if is_instance_valid(_rotor_rig):
		_active_tween.parallel().tween_property(_rotor_rig, "rotor_speed", 0.0, DURATION_RETRACT * 0.6) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_active_tween.parallel().tween_property(_rotor_rig, "arm_extension", 0.0, DURATION_RETRACT) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	
	# Final cleanup: remove rig node and commit arrival
	_active_tween.tween_callback(func():
		if is_instance_valid(_rotor_rig):
			_rotor_rig.queue_free()
			_rotor_rig = null
		_retire_golden_fans()
		
		if is_instance_valid(vehicle_view):
			vehicle_view.z_index = 10
			if vehicle_view.has_method("set_parking_mode"):
				vehicle_view.set_parking_mode(true)
		
		# PHASE H: Normal Boarding Commit
		if is_instance_valid(controller):
			controller.on_vehicle_arrived_at_slot(vehicle_id, 0, token)
		
		emit_signal("flight_completed", vehicle_id)
		emit_signal("airlift_completed", vehicle_id)
		_is_active = false
		queue_free()
	)

func _spawn_ground_wind(pos: Vector2) -> void:
	_wash_ripples.append({"radius": 6.0, "alpha": 0.85})
	_wash_ripples.append({"radius": 12.0, "alpha": 0.65})

## Compatibility helper matching VIPAirLift interface
func start_rescue(
		vehicle_view: Node2D,
		start_pos: Vector2,
		slot_pos: Vector2,
		target_scale: Vector2,
		slot_rotation: float,
		token: int,
		controller: Node,
		vehicle_id: int,
		on_land_callback: Callable = Callable()
) -> void:
	start_flight(vehicle_view, start_pos, slot_pos, target_scale, slot_rotation, token, controller, vehicle_id, on_land_callback)

## Clean cancellation for restarts / scene changes mid-flight
func _retire_golden_fans() -> void:
	if is_instance_valid(_golden_fans):
		_golden_fans.retire()
	_golden_fans = null

func _exit_tree() -> void:
	_retire_golden_fans()

func cancel_flight() -> void:
	_retire_golden_fans()
	if _active_tween != null and _active_tween.is_valid():
		_active_tween.kill()
		_active_tween = null
	if is_instance_valid(_rotor_rig):
		_rotor_rig.queue_free()
		_rotor_rig = null
	_is_active = false
	queue_free()

func cancel_rescue() -> void:
	cancel_flight()
