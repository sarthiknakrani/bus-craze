extends Node2D
class_name VehicleView

signal tapped(vehicle_id: int)

var vehicle_id: int = -1
var vehicle_code: String = "A"
var vehicle_color: Color = Color("49AAFB")
var vehicle_color_id: String = "blue"
var vehicle_dir: int = 0
var vehicle_capacity: int = 4
var vehicle_footprint: Array[Vector2i] = [Vector2i.ZERO]
var passenger_occupancy: int = 0
var is_in_parking: bool = false
var is_mystery: bool = false

const CELL_SIZE: float = 78.0

# Canonical short bus dimensions (proportional without distortion)
const CANONICAL_BODY_LENGTH: float = 102.0
const CANONICAL_BODY_WIDTH_V: float = 48.0
const CANONICAL_BODY_WIDTH_H: float = 46.0
const CANONICAL_CANVAS_WIDTH: float = 62.0
const CANONICAL_CANVAS_HEIGHT: float = 110.0

# Authoritative visual scale factor (115% * 0.95 = 109.25% of original: 0.733125 * 0.95 = 0.69646875)
const BUS_VISUAL_SCALE: float = 0.69646875

# Board bus cell-fit parameters (aligned with authoritative BUS_VISUAL_SCALE)
const BOARD_BUS_TARGET_WIDTH: float = CANONICAL_BODY_WIDTH_V
const BOARD_ANCHOR_SHIFT: float = 0.0

var board_scale_factor: float = 1.0
var board_anchor_offset: Vector2 = Vector2.ZERO
# The gameplay board assigns its actual grid cell size and visual scale
# before _ready(), so touch targets stay within their logical footprints.
var board_hitbox_cell_size: float = 0.0
var board_hitbox_visual_scale: float = 1.0

# Rendered target dimensions across board, transit and parking
const RENDERED_BODY_LENGTH: float = CANONICAL_BODY_LENGTH * BUS_VISUAL_SCALE # 86.7
const RENDERED_BODY_WIDTH_V: float = CANONICAL_BODY_WIDTH_V * BUS_VISUAL_SCALE # 40.8
const RENDERED_BODY_WIDTH_H: float = CANONICAL_BODY_WIDTH_H * BUS_VISUAL_SCALE # 39.1
const RENDERED_CANVAS_WIDTH: float = CANONICAL_CANVAS_WIDTH * BUS_VISUAL_SCALE # 52.7
const RENDERED_CANVAS_HEIGHT: float = CANONICAL_CANVAS_HEIGHT * BUS_VISUAL_SCALE # 93.5

var _badge_node: Node2D
var _badge_label: Label
var _touch_area: Area2D

# Mystery "?" reveal UI: large centered "?" mark + dark scrim. Both fade out
# when the player taps the bus for the first time (handled by reveal_mystery()).
var _mystery_overlay: Label = null
var _mystery_scrim: ColorRect = null
var _mystery_reveal_tween: Tween = null
var _badge_tween: Tween = null
var _pop_tween: Tween = null
var _arrow_cover: Node2D = null
var _arrow_visible: bool = true
var _exhaust_smoke: CPUParticles2D = null
static var _smoke_texture: Texture2D = null

# Sprite nodes for modular art replacement
var _shadow_sprite: Sprite2D
var _base_sprite: Sprite2D
var _roof_sprite: Sprite2D
var _glass_sprite: Sprite2D
var _arrow_sprite: Sprite2D
var _wheels: Array[Sprite2D] = []
var boarding_anchor: Marker2D
var boarding_layer: Node2D

func _update_mystery_visuals() -> void:
	if _mystery_overlay == null or _mystery_scrim == null:
		return
	_mystery_overlay.visible = is_mystery
	_mystery_scrim.visible = is_mystery

func setup(p_id: int, p_code: String, p_col_id: String, p_dir: int, p_cap: int, p_footprint: Array[Vector2i] = [Vector2i.ZERO], p_is_mystery: bool = false) -> void:
	vehicle_id = p_id
	vehicle_code = p_code
	vehicle_color_id = p_col_id.to_lower()
	vehicle_color = CarJamVehicleData.color_to_rgb(p_col_id)
	vehicle_dir = p_dir
	vehicle_capacity = p_cap
	vehicle_footprint = p_footprint
	passenger_occupancy = 0
	is_in_parking = false
	is_mystery = p_is_mystery
	name = "Vehicle_%s" % p_code

	_build_visuals()

func _ready() -> void:
	_setup_touch_area()
	_setup_capacity_badge()
	process_mode = Node.PROCESS_MODE_INHERIT
	set_process(is_in_parking or is_mystery)

func set_occupancy(occ: int) -> void:
	passenger_occupancy = occ
	if _badge_label != null:
		var rem := maxi(0, vehicle_capacity - passenger_occupancy)
		_badge_label.text = str(rem)

static func get_roof_color(color_id: String) -> Color:
	var c := CarJamVehicleData.color_to_rgb(color_id)
	return c if c != Color.WHITE else Color("4E8FCB")

func set_parking_mode(in_parking: bool) -> void:
	is_in_parking = in_parking
	set_process(is_in_parking or is_mystery)
	if in_parking:
		set_exhaust_smoke_active(false)
		_arrow_visible = false
		if _arrow_sprite != null:
			_arrow_sprite.visible = false
		if _arrow_cover != null:
			_arrow_cover.visible = false
		_update_bus_texture()
	else:
		if _arrow_cover != null:
			_arrow_cover.visible = false
	var b3d = get_meta("bus_3d", null)
	if b3d != null and is_instance_valid(b3d) and b3d.has_method("set_arrow_visible"):
		b3d.set_arrow_visible(_arrow_visible and not in_parking)
	if _badge_node != null:
		_badge_node.visible = in_parking
		if in_parking:
			_update_badge_transform()
	if in_parking and _base_sprite != null:
		_base_sprite.position = Vector2.ZERO
		_base_sprite.scale = Vector2.ONE

## Forces the arrow-cover child draw node to repaint immediately.
## Must be called whenever _arrow_cover.visible is set to true so the
## procedural roof-colour rectangle actually appears on-screen.
func _redraw_arrow_cover() -> void:
	pass

static func _get_smoke_texture() -> Texture2D:
	if _smoke_texture != null:
		return _smoke_texture
	var sz := 32
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	# Overlapping puffy white cartoon cloud lobes with delicate pale rim so white smoke pops cleanly on white courtyard
	var lobes := [
		Vector3(16.0, 16.0, 9.6),
		Vector3(10.8, 17.6, 7.2),
		Vector3(21.2, 17.6, 7.0),
		Vector3(15.8, 11.2, 6.8),
	]
	for y in sz:
		for x in sz:
			var a := 0.0
			for l in lobes:
				var d: float = Vector2(float(x), float(y)).distance_to(Vector2(l.x, l.y))
				var la: float = clampf(1.0 - (d / l.z), 0.0, 1.0)
				la = smoothstep(0.0, 0.85, la)
				a = maxf(a, la)
			# Bright pure white inner puff transitioning softly to faint cool mist rim at outer edge
			var rim_mix: float = clampf((0.62 - a) / 0.45, 0.0, 1.0)
			var col: Color = Color(1.0, 1.0, 1.0, a).lerp(Color(0.76, 0.82, 0.90, a), rim_mix * 0.55)
			img.set_pixel(x, y, col)
	_smoke_texture = ImageTexture.create_from_image(img)
	return _smoke_texture

func _setup_exhaust_smoke() -> void:
	if _exhaust_smoke != null and is_instance_valid(_exhaust_smoke):
		_update_exhaust_position()
		return
	_exhaust_smoke = CPUParticles2D.new()
	_exhaust_smoke.name = "ExhaustDust"
	_exhaust_smoke.z_as_relative = false
	_exhaust_smoke.z_index = 4
	_exhaust_smoke.local_coords = false
	_exhaust_smoke.emitting = false
	_exhaust_smoke.amount = 30
	_exhaust_smoke.lifetime = 0.48
	_exhaust_smoke.one_shot = false
	_exhaust_smoke.explosiveness = 0.0
	_exhaust_smoke.randomness = 0.35
	_exhaust_smoke.spread = 42.0
	_exhaust_smoke.gravity = Vector2(0.0, -5.0)
	_exhaust_smoke.initial_velocity_min = 14.0
	_exhaust_smoke.initial_velocity_max = 32.0
	_exhaust_smoke.damping_min = 20.0
	_exhaust_smoke.damping_max = 30.0
	_exhaust_smoke.scale_amount_min = 0.82
	_exhaust_smoke.scale_amount_max = 1.38

	var scale_curve := Curve.new()
	scale_curve.add_point(Vector2(0.0, 0.65))
	scale_curve.add_point(Vector2(0.42, 1.42))
	scale_curve.add_point(Vector2(1.0, 1.22))
	_exhaust_smoke.scale_amount_curve = scale_curve

	var grad := Gradient.new()
	# Bright billowing white smoke visible on both buses and cars heading to parking slots
	grad.set_color(0, Color(1.0, 1.0, 1.0, 0.96))
	grad.add_point(0.45, Color(0.98, 0.99, 1.0, 0.78))
	grad.set_color(2, Color(0.92, 0.95, 1.0, 0.0))
	_exhaust_smoke.color_ramp = grad

	_exhaust_smoke.texture = _get_smoke_texture()
	_update_exhaust_position()
	add_child(_exhaust_smoke)

func _update_exhaust_position() -> void:
	if _exhaust_smoke == null:
		return
	var front_native := Vector2(0, -1)
	match vehicle_dir:
		CarJamVehicleData.Direction.DOWN: front_native = Vector2(0, 1)
		CarJamVehicleData.Direction.UP: front_native = Vector2(0, -1)
		CarJamVehicleData.Direction.LEFT: front_native = Vector2(-1, 0)
		CarJamVehicleData.Direction.RIGHT: front_native = Vector2(1, 0)

	var rear_dir := -front_native
	var b3d = get_meta("bus_3d", null)
	var is_car: bool = (b3d != null and is_instance_valid(b3d) and b3d.variant_name == "car")
	var rear_dist: float = CANONICAL_BODY_LENGTH * (0.26 if is_car else 0.32)
	_exhaust_smoke.position = rear_dir * rear_dist
	_exhaust_smoke.direction = rear_dir

func set_exhaust_smoke_active(p_active: bool, p_speed_scale: float = 1.0) -> void:
	if not p_active and (_exhaust_smoke == null or not is_instance_valid(_exhaust_smoke)):
		return
	if _exhaust_smoke == null:
		_setup_exhaust_smoke()
	if _exhaust_smoke != null:
		_exhaust_smoke.emitting = p_active
		_exhaust_smoke.spread = 28.0
		_exhaust_smoke.speed_scale = clampf(p_speed_scale, 0.35, 2.1)

var _last_badge_pos: Vector2 = Vector2(INF, INF)

func _process(_delta: float) -> void:
	if _badge_node != null and _badge_node.visible:
		if not _last_badge_pos.is_equal_approx(global_position):
			_update_badge_transform()
			_last_badge_pos = global_position
	if _mystery_overlay != null and _mystery_overlay.visible:
		var target_r: float = -global_rotation
		if not is_equal_approx(_mystery_overlay.rotation, target_r):
			_mystery_overlay.rotation = target_r

func _update_badge_transform() -> void:
	if _badge_node == null:
		return
	# In parking bay (-22 deg), rear of bus is along the longitudinal bay axis Vector2(0, 1).rotated(-22 deg).
	# Centering compact badge along this axis at rear bumper (+36px) hugs the -20% smaller bus/car cleanly.
	var rear_vec := -Vector2(CarJamVehicleData.dir_to_vector(vehicle_dir)).rotated(global_rotation)
	_badge_node.global_position = global_position + rear_vec * 31.0 * absf(global_scale.x)
	_badge_node.global_rotation = 0.0

func _get_color_string() -> String:
	var valid_colors := ["red", "blue", "yellow", "orange", "green", "purple", "pink", "brown", "cyan"]
	if vehicle_color_id in valid_colors:
		return vehicle_color_id
	for c in valid_colors:
		if vehicle_color.is_equal_approx(CarJamVehicleData.color_to_rgb(c)):
			return c
	return "red"

func _get_direction_string() -> String:
	match vehicle_dir:
		CarJamVehicleData.Direction.UP: return "up"
		CarJamVehicleData.Direction.LEFT: return "left"
		CarJamVehicleData.Direction.RIGHT: return "right"
		_: return "down"

func _update_bus_texture() -> void:
	# Replaced by real 3D BusVisual3D mesh/material pipeline (no 2D sprite textures).
	if _base_sprite != null:
		_base_sprite.visible = false
		_base_sprite.texture = null

func _build_visuals() -> void:
	# Clear existing interim visuals
	for c in get_children():
		if c is NinePatchRect or c is Sprite2D or c.name == "ArrowCover" or c.name.begins_with("3D"):
			c.queue_free()
	_wheels.clear()

	# Keep hidden Sprite2D proxy for legacy transform/test compatibility (renders nothing; 3D BusVisual3D renders the coach)
	_base_sprite = Sprite2D.new()
	_base_sprite.visible = false
	_base_sprite.texture = null
	add_child(_base_sprite)

	# Disable 2D arrow cover (roof arrow is part of the 3D BusVisual3D model)
	_arrow_cover = Node2D.new()
	_arrow_cover.name = "ArrowCover"
	_arrow_cover.visible = false
	add_child(_arrow_cover)

	_apply_bus_cell_fit()
	if _exhaust_smoke != null:
		_update_exhaust_position()
	_setup_boarding_and_mystery()
	set_process(is_in_parking or is_mystery)

func set_color(new_color_id: String) -> void:
	vehicle_color_id = new_color_id.to_lower()
	vehicle_color = CarJamVehicleData.color_to_rgb(new_color_id)
	_update_bus_texture()
	_apply_bus_cell_fit()
	if _arrow_cover != null:
		for c in _arrow_cover.get_children():
			if c is CanvasItem:
				c.queue_redraw()

func play_jumble_pop() -> void:
	var tw := create_tween()
	var orig_scale: Vector2 = scale
	tw.tween_property(self, "scale", orig_scale * Vector2(1.14, 1.14), 0.12).set_trans(Tween.TRANS_SINE)
	tw.tween_property(self, "scale", orig_scale, 0.14).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)

func _setup_boarding_and_mystery() -> void:
	# Boarding Layer and Anchor
	if not boarding_layer:
		boarding_layer = Node2D.new()
		boarding_layer.name = "BoardingLayer"
	elif boarding_layer.get_parent() != null:
		boarding_layer.get_parent().remove_child(boarding_layer)
	add_child(boarding_layer)

	if not boarding_anchor:
		boarding_anchor = Marker2D.new()
		boarding_anchor.name = "BoardingAnchor"
	elif boarding_anchor.get_parent() != null:
		boarding_anchor.get_parent().remove_child(boarding_anchor)
	boarding_layer.add_child(boarding_anchor)
	boarding_anchor.position = Vector2(0, 0)

	# Mystery "?" overlay + scrim: shown while is_mystery, hidden permanently after reveal_mystery().
	if _mystery_overlay == null:
		_mystery_overlay = Label.new()
		_mystery_overlay.name = "MysteryBadge"
		_mystery_overlay.text = "?"
		_mystery_overlay.add_theme_font_size_override("font_size", 46)
		_mystery_overlay.add_theme_color_override("font_color", Color("fef3c7"))
		_mystery_overlay.add_theme_color_override("font_outline_color", Color("0f172a"))
		_mystery_overlay.add_theme_constant_override("outline_size", 8)
		_mystery_overlay.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_mystery_overlay.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_mystery_overlay.size = Vector2(80.0, 80.0)
		_mystery_overlay.pivot_offset = Vector2(40.0, 40.0)
		_mystery_overlay.position = Vector2(-40.0, -40.0)
		_mystery_overlay.z_as_relative = false
		_mystery_overlay.z_index = 22
		_mystery_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not _mystery_overlay.is_inside_tree():
		add_child(_mystery_overlay)
	_mystery_overlay.rotation = -global_rotation

	if _mystery_scrim == null:
		_mystery_scrim = ColorRect.new()
		_mystery_scrim.name = "MysteryScrim"
		_mystery_scrim.color = Color(0.16, 0.18, 0.24, 0.0)
		_mystery_scrim.custom_minimum_size = Vector2(120.0, 200.0)
		_mystery_scrim.size = Vector2(120.0, 200.0)
		_mystery_scrim.position = Vector2(-60.0, -100.0)
		_mystery_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not _mystery_scrim.is_inside_tree():
		add_child(_mystery_scrim)
	if _mystery_overlay.is_inside_tree():
		move_child(_mystery_overlay, get_child_count() - 1)

	_update_mystery_visuals()

## Computes uniform scale so the bus visible body occupies ~74px of the 78px cell
## (leaves ~4px gap between parallel neighbors) and anchors the bus front towards
## the leading edge along its escape direction.
## Uses the canonical visible body width (not the canvas dimension, which includes
## ~7px of transparent padding on each side) to avoid undersizing the bus on board.
func _apply_bus_cell_fit() -> void:
	if _base_sprite == null or _base_sprite.texture == null:
		return
	board_scale_factor = 1.0
	_base_sprite.scale = Vector2.ONE
	_base_sprite.position = Vector2.ZERO

	# Keep touch area collision shape synchronized with sprite scale and offset
	if _touch_area != null and _touch_area.get_child_count() > 0:
		var cs = _touch_area.get_child(0) as CollisionShape2D
		if cs != null and cs.shape is RectangleShape2D:
			_update_touch_shape(cs.shape as RectangleShape2D, cs)

func _setup_touch_area() -> void:
	if _touch_area != null: return
	_touch_area = Area2D.new()
	_touch_area.name = "TouchArea"
	var col_shape := CollisionShape2D.new()
	var rect_shape := RectangleShape2D.new()
	
	_update_touch_shape(rect_shape, col_shape)
	
	col_shape.shape = rect_shape
	_touch_area.add_child(col_shape)
	_touch_area.input_event.connect(_on_touch_input)
	add_child(_touch_area)

func _update_touch_shape(rect_shape: RectangleShape2D, col_shape: CollisionShape2D) -> void:
	var is_vert: bool = (vehicle_dir == CarJamVehicleData.Direction.UP or
			vehicle_dir == CarJamVehicleData.Direction.DOWN)
	var eff_w_v: float = CANONICAL_BODY_WIDTH_V * 1.20
	var eff_w_h: float = CANONICAL_BODY_WIDTH_H * 1.20
	var eff_l: float = CANONICAL_BODY_LENGTH * 0.90
	var body_w: float = (eff_w_v if is_vert else eff_l) * board_scale_factor
	var body_h: float = (eff_l if is_vert else eff_w_h) * board_scale_factor
	var hit_size := Vector2(body_w * 0.86, body_h * 0.86)
	if board_hitbox_cell_size > 0.0 and not vehicle_footprint.is_empty():
		# Fit to occupied grid cells rather than the oversized art bounds.
		# Neighboring buses cannot share a hit area even when their art scale changes.
		var min_cell := vehicle_footprint[0]
		var max_cell := min_cell
		for cell in vehicle_footprint:
			min_cell = Vector2i(mini(min_cell.x, cell.x), mini(min_cell.y, cell.y))
			max_cell = Vector2i(maxi(max_cell.x, cell.x), maxi(max_cell.y, cell.y))
		var footprint_size := Vector2(max_cell - min_cell + Vector2i.ONE)
		var limit := footprint_size * board_hitbox_cell_size * 0.90 / maxf(board_hitbox_visual_scale, 0.01)
		hit_size = Vector2(minf(hit_size.x, limit.x), minf(hit_size.y, limit.y))
		col_shape.position = Vector2.ZERO
	elif _base_sprite != null:
		col_shape.position = _base_sprite.position
	rect_shape.size = hit_size

var is_dispatched: bool = false
var _shake_tween: Tween
var _orig_board_pos: Vector2 = Vector2.ZERO
var _is_shaking: bool = false

func _on_touch_input(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if is_dispatched or is_in_parking:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and not mb.double_click:
			tapped.emit(vehicle_id)
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed and not st.double_tap:
			tapped.emit(vehicle_id)

## Smoothly lifts and lands the bus to its new board position during an Arrange move.
## Calls on_complete when the animation finishes (model is already updated by then).
func play_arrange_move(new_pos: Vector2, on_complete: Callable) -> void:
	var original_scale := scale
	var tw := create_tween()
	tw.tween_interval(0.05)
	tw.tween_property(self, "scale", original_scale * 1.1, 0.12)
	tw.parallel().tween_property(self, "position", new_pos, 0.30).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(self, "scale", original_scale, 0.10).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	tw.tween_callback(on_complete)

var _highlight_tween: Tween = null

func play_blocker_highlight() -> void:
	if _highlight_tween != null and _highlight_tween.is_valid():
		_highlight_tween.kill()
	modulate = Color(1.35, 1.35, 1.35, 1.0)
	_highlight_tween = create_tween()
	_highlight_tween.tween_property(self, "modulate", Color.WHITE, 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

## Visible cue for a bus that is stuck in transit waiting for the way ahead.
## The 3D stage reads vv.modulate as a highlight (car_jam_stage_3d.gd), so a
## modulate pulse shows up in both the 2D sprite and the 3D coach.
func play_yield_pulse() -> void:
	if _highlight_tween != null and _highlight_tween.is_valid():
		_highlight_tween.kill()
	modulate = Color(1.30, 1.30, 1.30, 1.0)
	_highlight_tween = create_tween()
	_highlight_tween.tween_property(self, "modulate", Color.WHITE, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_highlight_tween.tween_property(self, "modulate", Color(1.30, 1.30, 1.30, 1.0), 0.10).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_highlight_tween.tween_property(self, "modulate", Color.WHITE, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

## A blocked-tap tween must not keep writing a dispatched vehicle's position
## after it has been reparented into the transit layer.
func cancel_board_shake() -> void:
	var b3d = get_meta("bus_3d", null)
	if is_instance_valid(b3d) and b3d.has_method("cancel_blocked_reaction"):
		b3d.cancel_blocked_reaction()
	if _shake_tween != null and _shake_tween.is_valid():
		_shake_tween.kill()
	if _is_shaking:
		position = _orig_board_pos
		_is_shaking = false


func play_blocked_shake() -> void:
	if is_in_parking or is_dispatched:
		return
	if not _is_shaking:
		_orig_board_pos = position
		_is_shaking = true
	elif _shake_tween != null and _shake_tween.is_valid():
		_shake_tween.kill()
		position = _orig_board_pos

	var nudge_vec := Vector2(CarJamVehicleData.dir_to_vector(vehicle_dir)) * 5.0
	_shake_tween = create_tween()
	_shake_tween.tween_property(self, "position", _orig_board_pos + nudge_vec, 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_shake_tween.tween_property(self, "position", _orig_board_pos, 0.16).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_shake_tween.tween_callback(func():
		position = _orig_board_pos
		_is_shaking = false
	)

func play_angry_shake() -> void:
	if not _is_shaking:
		_orig_board_pos = position
		_is_shaking = true
	elif _shake_tween != null and _shake_tween.is_valid():
		_shake_tween.kill()
		position = _orig_board_pos

	_shake_tween = create_tween()
	# Two extra-strong horizontal shakes (10px, 0.18s each, EASE_BACK)
	_shake_tween.tween_property(self, "position", _orig_board_pos + Vector2(10.0, 0), 0.045).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_shake_tween.tween_property(self, "position", _orig_board_pos - Vector2(10.0, 0), 0.09).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN_OUT)
	_shake_tween.tween_property(self, "position", _orig_board_pos, 0.045).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_shake_tween.tween_property(self, "position", _orig_board_pos + Vector2(10.0, 0), 0.045).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_shake_tween.tween_property(self, "position", _orig_board_pos - Vector2(10.0, 0), 0.09).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN_OUT)
	_shake_tween.tween_property(self, "position", _orig_board_pos, 0.045).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_shake_tween.tween_callback(func():
		position = _orig_board_pos
		_is_shaking = false
	)

func set_arrow_visible(p_vis: bool) -> void:
	_arrow_visible = p_vis
	if _arrow_sprite != null:
		_arrow_sprite.visible = p_vis
	if _arrow_cover != null:
		_arrow_cover.visible = false
	var b3d = get_meta("bus_3d", null)
	if b3d != null and is_instance_valid(b3d) and b3d.has_method("set_arrow_visible"):
		b3d.set_arrow_visible(p_vis and not is_in_parking)
	_update_bus_texture()

## Called by the controller after a successful tap on a mystery bus. Animates the
## "?" overlay and dark scrim out, then flips is_mystery=false so the bus's true
## color is exposed. Safe to call from a non-mystery bus (no-op).
func reveal_mystery() -> void:
	if not is_mystery:
		return
	is_mystery = false
	set_process(is_in_parking or is_mystery)
	if _mystery_reveal_tween != null and _mystery_reveal_tween.is_valid():
		_mystery_reveal_tween.kill()
	if _mystery_overlay != null and is_instance_valid(_mystery_overlay):
		_mystery_reveal_tween = create_tween()
		_mystery_reveal_tween.set_parallel(true)
		_mystery_reveal_tween.tween_property(_mystery_overlay, "modulate:a", 0.0, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_mystery_reveal_tween.tween_property(_mystery_scrim, "modulate:a", 0.0, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		# Pop the ? badge inward as it fades for a satisfying reveal moment.
		_mystery_reveal_tween.tween_property(_mystery_overlay, "scale", Vector2(0.4, 0.4), 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		_mystery_reveal_tween.tween_callback(_on_reveal_complete)

func _on_reveal_complete() -> void:
	if _mystery_overlay != null and is_instance_valid(_mystery_overlay):
		_mystery_overlay.visible = false
		_mystery_overlay.modulate.a = 1.0
		_mystery_overlay.scale = Vector2.ONE
	if _mystery_scrim != null and is_instance_valid(_mystery_scrim):
		_mystery_scrim.visible = false
		_mystery_scrim.modulate.a = 1.0
	_mystery_reveal_tween = null

func play_badge_pulse() -> void:
	if _badge_node != null:
		if _badge_tween != null and _badge_tween.is_valid():
			_badge_tween.kill()
		_badge_node.scale = Vector2.ONE
		_badge_tween = create_tween()
		_badge_tween.tween_property(_badge_node, "scale", Vector2(1.15, 1.15), 3.0 / 60.0).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_badge_tween.tween_property(_badge_node, "scale", Vector2(1.0, 1.0), 5.0 / 60.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

func play_boarding_pop() -> void:
	play_badge_pulse()
	var b3d = get_meta("bus_3d", null)
	if b3d != null and is_instance_valid(b3d) and b3d.has_method("play_boarding_bounce"):
		b3d.play_boarding_bounce()
	if _base_sprite != null and _base_sprite.visible:
		if _pop_tween != null and _pop_tween.is_valid():
			_pop_tween.kill()
		_base_sprite.scale = Vector2(1.06, 1.06)
		_pop_tween = create_tween()
		_pop_tween.tween_property(_base_sprite, "scale", Vector2.ONE, 8.0 / 60.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _setup_capacity_badge() -> void:
	if _badge_node != null: return
	
	# Compact claymorphism pill badge matching bus color, styled with crisp white border and bold white text
	# Sized (40 x 24 px) to fit comfortably within the 48px slot without colliding with neighbor slots
	_badge_node = Node2D.new()
	_badge_node.name = "CapacityBadge"
	_badge_node.position = Vector2(0, 36.0)
	_badge_node.visible = false
	_badge_node.z_as_relative = false
	_badge_node.z_index = 20

	_badge_label = Label.new()
	_badge_label.text = str(vehicle_capacity)
	_badge_label.add_theme_font_size_override("font_size", 16)
	_badge_label.add_theme_color_override("font_color", Color.WHITE)
	_badge_label.add_theme_color_override("font_outline_color", Color(0.06, 0.10, 0.18, 0.90))
	_badge_label.add_theme_constant_override("outline_size", 3)
	_badge_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.65))
	_badge_label.add_theme_constant_override("shadow_offset_x", 0)
	_badge_label.add_theme_constant_override("shadow_offset_y", 1)
	_badge_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_badge_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_badge_label.position = Vector2(-16.0, -11.0)
	_badge_label.size = Vector2(32.0, 22.0)
	_badge_node.add_child(_badge_label)

	add_child(_badge_node)

func _load_interim_sprite(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		return load(path)
	# Fallback to direct image load if not imported
	var img = Image.new()
	var err = img.load(path)
	if err == OK:
		var tex := ImageTexture.create_from_image(img)
		tex.resource_path = path
		return tex
	return null

## Returns the unscaled pixel dimensions of the bus when rotated into parking (facing UP)
func get_unscaled_parked_size() -> Vector2:
	if _base_sprite != null and _base_sprite.texture != null:
		var tex_sz := _base_sprite.texture.get_size()
		# When parked vertical UP:
		# LEFT / RIGHT buses are rotated 90 degrees, so width is tex_sz.y, length is tex_sz.x
		if vehicle_dir == CarJamVehicleData.Direction.LEFT or vehicle_dir == CarJamVehicleData.Direction.RIGHT:
			return Vector2(tex_sz.y, tex_sz.x)
		else:
			return Vector2(tex_sz.x, tex_sz.y)
	
	# Authoritative canonical short bus parked dimensions matching parking slot (62x110)
	return Vector2(CANONICAL_CANVAS_WIDTH, CANONICAL_CANVAS_HEIGHT)

## Returns the rendered pixel dimensions of the bus when rotated into parking (facing UP) at BUS_VISUAL_SCALE
func get_rendered_parked_size() -> Vector2:
	return get_unscaled_parked_size() * BUS_VISUAL_SCALE
