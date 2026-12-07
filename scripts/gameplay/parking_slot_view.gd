extends Node2D
class_name ParkingSlotView

## 2.5D Recessed Parking Slot View
## Features an embossed/recessed asphalt bay well with inner shadow,
## 3D neon stencil border, glowing VIP slot badge, and 3D unlock button.

signal plus_tapped(slot_id: int)

var slot_id: int = 0
var slot_state: int = CarJamParkingManager.SlotState.EMPTY
var is_unlocked: bool = true
var bay_kind: int = CarJamParkingManager.BayKind.REGULAR

const SLOT_WIDTH: float = 31.0
const SLOT_HEIGHT: float = 55.4

var custom_width: float = 0.0
var custom_height: float = 0.0
var use_3d_background_bays: bool = false

var _vip_label: Label
var _draw_node: Node2D
var _last_plus_tap_msec: int = 0

func setup(id: int, p_unlocked: bool = true, p_w: float = 0.0, p_h: float = 0.0, p_kind: int = CarJamParkingManager.BayKind.REGULAR) -> void:
	slot_id = id
	is_unlocked = p_unlocked
	custom_width = p_w
	custom_height = p_h
	bay_kind = p_kind
	name = "Slot_%d" % id

	_build_visuals()

func set_state(p_state: int) -> void:
	slot_state = p_state
	_update_visual_state()

func set_unlocked(p_unlocked: bool) -> void:
	is_unlocked = p_unlocked
	_update_visual_state()

func _build_visuals() -> void:
	_draw_node = Node2D.new()
	add_child(_draw_node)
	_draw_node.draw.connect(_on_draw_lines)
	
	var w = custom_width if custom_width > 0.0 else SLOT_WIDTH
	_vip_label = Label.new()
	_vip_label.text = "VIP"
	_vip_label.add_theme_font_size_override("font_size", 10)
	_vip_label.add_theme_color_override("font_color", Color("EAB259"))
	_vip_label.add_theme_color_override("font_outline_color", Color("7a5310"))
	_vip_label.add_theme_constant_override("outline_size", 3)
	_vip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_vip_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_vip_label.position = Vector2(-w / 2.0, -10.0)
	_vip_label.size = Vector2(w, 20.0)
	_vip_label.visible = false
	add_child(_vip_label)

	var h = custom_height if custom_height > 0.0 else SLOT_HEIGHT
	var area := Area2D.new()
	area.name = "SlotTouchArea"
	var col_shape := CollisionShape2D.new()
	var rect_shape := RectangleShape2D.new()
	rect_shape.size = Vector2(w + 8.0, h + 8.0)
	col_shape.shape = rect_shape
	area.add_child(col_shape)
	area.input_pickable = true
	area.input_event.connect(_on_area_input)
	add_child(area)

	_update_visual_state()

func _on_area_input(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	var is_vip = (slot_id == 0)
	var is_locked = not is_unlocked and not is_vip
	if not is_locked:
		return
	var is_tap := false
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and not mb.double_click:
			is_tap = true
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed and not st.double_tap:
			is_tap = true
	if is_tap:
		var now := Time.get_ticks_msec()
		if now - _last_plus_tap_msec < 350:
			return
		_last_plus_tap_msec = now
		plus_tapped.emit(slot_id)

func play_unlock_animation() -> void:
	set_unlocked(true)
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector2(1.15, 1.15), 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "scale", Vector2.ONE, 0.10)

func _update_visual_state() -> void:
	var is_vip = (slot_id == 0)
	var is_locked = not is_unlocked and not is_vip
	if use_3d_background_bays:
		_vip_label.visible = false
	elif slot_state == CarJamParkingManager.SlotState.EMPTY and not is_locked:
		_vip_label.visible = is_vip
	else:
		_vip_label.visible = false
	_draw_node.queue_redraw()

func _on_draw_lines() -> void:
	var is_vip = (slot_id == 0)
	var is_plus = (bay_kind == CarJamParkingManager.BayKind.PLUS)
	var is_locked = not is_unlocked and not is_vip
	if use_3d_background_bays:
		# CarJamStage3D renders full 3D architectural bays and 3D "+" pedestals.
		# Keep Area2D touch target active without double-drawing a flat 2D sticker.
		return
	var is_unlocked_plus = is_plus and is_unlocked
	var is_reserved = (slot_state == CarJamParkingManager.SlotState.RESERVED)
	var is_departing = (slot_state == CarJamParkingManager.SlotState.DEPARTING)

	var w = custom_width if custom_width > 0.0 else SLOT_WIDTH
	var h = custom_height if custom_height > 0.0 else SLOT_HEIGHT
	var hw = w / 2.0
	var hh = h / 2.0
	var r: float = 6.0

	# 1. 2.5D Recessed Asphalt Well with Inner Depth Shadow
	# Outer subtle drop shadow around well
	var sb_shadow := StyleBoxFlat.new()
	sb_shadow.bg_color = Color(0.0, 0.0, 0.0, 0.22)
	sb_shadow.set_corner_radius_all(int(r + 1.0))
	sb_shadow.draw(_draw_node.get_canvas_item(), Rect2(-hw - 1.0, -hh - 1.0, w + 2.0, h + 2.0))

	# Recessed base floor (uniform neutral dark well cleanly showing only colored border)
	var sb_floor := StyleBoxFlat.new()
	var floor_color_locked := Color("2b2c36")
	var floor_color_vip := Color("2c2518")
	var floor_color_plus_unlocked := Color("253d28")
	var floor_color_default := Color("2b2c36")
	sb_floor.bg_color = floor_color_locked if is_locked else (floor_color_vip if is_vip else (floor_color_plus_unlocked if is_unlocked_plus else floor_color_default))
	sb_floor.set_corner_radius_all(int(r))
	sb_floor.draw(_draw_node.get_canvas_item(), Rect2(-hw, -hh, w, h))

	# Top and left inner shadow for 3D indentation
	var inner_top_shade = PackedVector2Array([
		Vector2(-hw + r, -hh), Vector2(hw - r, -hh),
		Vector2(hw - r, -hh + 3.0), Vector2(-hw + r, -hh + 3.0)
	])
	_draw_node.draw_colored_polygon(inner_top_shade, Color(0.0, 0.0, 0.0, 0.38))

	# 2. 3D Painted Stencil Outline (smooth top 70% U-shape bay, bottom 30% open cleanly)
	var outline_color: Color = Color("ffc34b") if is_vip else (Color("32b95d") if is_unlocked_plus else (Color("32c45e", 0.96) if is_locked else Color("d3d6e0")))
	if is_departing:
		outline_color = Color("d3d6e0")

	var stencil_pts := PackedVector2Array()
	var y_cut: float = hh - 0.30 * h
	# Right edge from bottom 30% cutoff up to top-right corner
	stencil_pts.append(Vector2(hw, y_cut))
	stencil_pts.append(Vector2(hw, -hh + r))
	var c_tr := Vector2(hw - r, -hh + r)
	for k in range(1, 9):
		var ang: float = 0.0 - (float(k) / 8.0) * (PI / 2.0)
		stencil_pts.append(c_tr + Vector2(cos(ang), sin(ang)) * r)

	# Top edge to top-left corner
	stencil_pts.append(Vector2(-hw + r, -hh))
	var c_tl := Vector2(-hw + r, -hh + r)
	for k in range(1, 9):
		var ang: float = -PI / 2.0 - (float(k) / 8.0) * (PI / 2.0)
		stencil_pts.append(c_tl + Vector2(cos(ang), sin(ang)) * r)

	# Left edge down to bottom 30% cutoff
	stencil_pts.append(Vector2(-hw, y_cut))

	# Draw subtle bevel shadow directly beneath painted stencil lines
	_draw_node.draw_polyline(stencil_pts, Color(0.14, 0.16, 0.20, 0.35), 3.4, true)

	# Prominent crisp matte painted stencil without glow halo
	_draw_node.draw_polyline(stencil_pts, outline_color, 2.7, true)

	# Small green "+" indicator on unlocked PLUS bays (top-right of slot)
	if is_unlocked_plus:
		var plus_col := Color("86efac")
		var cx: float = hw - 7.5
		var cy: float = -hh + 7.5
		_draw_node.draw_line(Vector2(cx - 2.5, cy), Vector2(cx + 2.5, cy), plus_col, 1.2)
		_draw_node.draw_line(Vector2(cx, cy - 2.5), Vector2(cx, cy + 2.5), plus_col, 1.2)

	# 3. Locked slot clean green "+" icon directly inside dark bay
	if is_locked:
		var btn_pos := Vector2(0, 0)
		var g_plus := Color("4CE87A")
		_draw_node.draw_line(btn_pos + Vector2(-4.5, 0), btn_pos + Vector2(4.5, 0), g_plus, 2.2, true)
		_draw_node.draw_line(btn_pos + Vector2(0, -4.5), btn_pos + Vector2(0, 4.5), g_plus, 2.2, true)

	# 4. Clean parking slots: No directional arrows, chevrons, or diagonal hatch lines
	# Slots remain clean and uncluttered in all states (reserved, occupied, departing).
