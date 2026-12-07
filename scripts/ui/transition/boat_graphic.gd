class_name BoatGraphic
extends Node2D

## Stylized 2D Clay Cartoon Ferry / Cruise Boat for Bus Party Transitions.
## Sharp vector rendering, layered hull, cabin windows, funnel smoke rings, and foamy water wake.

@export var hull_color: Color = Color("ef4444") # Vibrant coral red hull
@export var deck_color: Color = Color("fffdf7") # Cream clay deck
@export var cabin_color: Color = Color("38bdf8") # Sky blue passenger cabin
@export var trim_color: Color = Color("1e293b") # Deep slate trim

var _smoke_timer: float = 0.0
var _wake_timer: float = 0.0
var _smoke_rings: Array[Dictionary] = []
var _wake_waves: Array[Dictionary] = []
var _bob_time: float = 0.0

func _ready() -> void:
	queue_redraw()

func _process(delta: float) -> void:
	_bob_time += delta * 4.0
	
	# Spawn chimney smoke rings
	_smoke_timer += delta
	if _smoke_timer >= 0.08:
		_smoke_timer = 0.0
		_smoke_rings.append({
			"pos": Vector2(0.0, 10.0), # Funnel position
			"vel": Vector2(randf_range(-6.0, 6.0), randf_range(25.0, 45.0)),
			"radius": 5.0,
			"age": 0.0,
			"lifetime": 0.5,
			"alpha": 0.8
		})
		
	# Spawn water wake waves
	_wake_timer += delta
	if _wake_timer >= 0.04:
		_wake_timer = 0.0
		# Stern wake
		_wake_waves.append({
			"pos": Vector2(0.0, 46.0),
			"width": 20.0,
			"vel_y": randf_range(15.0, 30.0),
			"age": 0.0,
			"lifetime": 0.55,
			"alpha": 0.8
		})
		
	# Update smoke
	var active_s: Array[Dictionary] = []
	for s in _smoke_rings:
		s.age += delta
		s.pos += s.vel * delta
		s.radius += delta * 15.0
		s.alpha = maxf(0.0, 1.0 - (s.age / s.lifetime))
		if s.age < s.lifetime:
			active_s.append(s)
	_smoke_rings = active_s

	# Update wake
	var active_w: Array[Dictionary] = []
	for w in _wake_waves:
		w.age += delta
		w.pos.y += w.vel_y * delta
		w.width += delta * 70.0
		w.alpha = maxf(0.0, 1.0 - (w.age / w.lifetime))
		if w.age < w.lifetime:
			active_w.append(w)
	_wake_waves = active_w

	queue_redraw()

func _draw() -> void:
	# 1. Water Wake / Stern Wash (drawn underneath boat)
	for w in _wake_waves:
		var c := Color(1.0, 1.0, 1.0, w.alpha * 0.6)
		# Arc / V-shaped wake wave
		var hw: float = w.width * 0.5
		var pts := PackedVector2Array([
			w.pos + Vector2(-hw, 8.0),
			w.pos + Vector2(0.0, 0.0),
			w.pos + Vector2(hw, 8.0)
		])
		draw_polyline(pts, c, 3.5)
		draw_circle(w.pos + Vector2(-hw * 0.6, 4.0), 3.0, Color(1.0, 1.0, 1.0, w.alpha * 0.4))
		draw_circle(w.pos + Vector2(hw * 0.6, 4.0), 3.0, Color(1.0, 1.0, 1.0, w.alpha * 0.4))

	# 2. Chimney Smoke Rings
	for s in _smoke_rings:
		var c := Color(1.0, 1.0, 1.0, s.alpha * 0.8)
		draw_arc(s.pos, s.radius, 0.0, TAU, 16, c, 3.0)
		draw_circle(s.pos, s.radius * 0.4, Color(1.0, 1.0, 1.0, s.alpha * 0.5))

	# 3. Main Hull (Clay boat contour)
	# Hull shadow
	var hull_shadow := PackedVector2Array([
		Vector2(0.0, -48.0),   # Bow point
		Vector2(28.0, -10.0),  # Mid right
		Vector2(26.0, 48.0),   # Stern right
		Vector2(-26.0, 48.0),  # Stern left
		Vector2(-28.0, -10.0)  # Mid left
	])
	var sh_pts := PackedVector2Array()
	for pt in hull_shadow:
		sh_pts.append(pt + Vector2(0.0, 6.0))
	draw_colored_polygon(sh_pts, Color(0.05, 0.1, 0.2, 0.35))

	# Lower Hull (Red/Coral clay base)
	draw_colored_polygon(hull_shadow, hull_color)

	# Hull depth bottom rim
	draw_line(Vector2(-26.0, 48.0), Vector2(26.0, 48.0), Color("991b1b"), 5.0)

	# 4. Upper Deck (Cream/White clay layer)
	var deck_pts := PackedVector2Array([
		Vector2(0.0, -42.0),
		Vector2(23.0, -8.0),
		Vector2(21.0, 42.0),
		Vector2(-21.0, 42.0),
		Vector2(-23.0, -8.0)
	])
	draw_colored_polygon(deck_pts, deck_color)
	draw_line(Vector2(0.0, -42.0), Vector2(23.0, -8.0), Color.WHITE, 2.5)
	draw_line(Vector2(-23.0, -8.0), Vector2(0.0, -42.0), Color.WHITE, 2.5)

	# 5. Passenger Cabin (Glossy blue tiered cabin)
	var cabin_rect := Rect2(-15.0, -16.0, 30.0, 44.0)
	# Cabin shadow
	draw_rect(cabin_rect.grow(1.5), Color(0.1, 0.15, 0.25, 0.25), true)
	# Cabin body
	draw_rect(cabin_rect, cabin_color, true)
	# Cabin roof highlight
	draw_line(Vector2(-15.0, -16.0), Vector2(15.0, -16.0), Color.WHITE, 3.0)

	# 6. Cabin Windows (Rows of rounded glowing windows)
	for cy in [-10.0, 2.0, 14.0]:
		# Left window
		draw_rect(Rect2(-11.0, cy, 7.0, 7.0), Color("0369a1"), true)
		draw_rect(Rect2(-10.0, cy + 1.0, 3.0, 3.0), Color.WHITE, true) # glint
		# Right window
		draw_rect(Rect2(4.0, cy, 7.0, 7.0), Color("0369a1"), true)
		draw_rect(Rect2(5.0, cy + 1.0, 3.0, 3.0), Color.WHITE, true) # glint

	# 7. Bridge / Wheelhouse (Upper deck level)
	var bridge_rect := Rect2(-11.0, -28.0, 22.0, 12.0)
	draw_rect(bridge_rect, Color("f8fafc"), true)
	draw_line(Vector2(-11.0, -28.0), Vector2(11.0, -28.0), Color.WHITE, 2.0)
	# Bridge windshield (black/cyan glass)
	draw_rect(Rect2(-8.0, -26.0, 16.0, 6.0), Color("0284c7"), true)
	draw_line(Vector2(-6.0, -25.0), Vector2(-1.0, -25.0), Color.WHITE, 1.5)

	# 8. Smokestack / Steam Funnel
	var funnel_rect := Rect2(-6.0, 4.0, 12.0, 16.0)
	draw_rect(funnel_rect, Color("f97316"), true) # Orange funnel
	draw_rect(Rect2(-6.0, 4.0, 12.0, 4.0), Color("1e293b"), true) # Black lip rim
	draw_line(Vector2(-6.0, 5.0), Vector2(6.0, 5.0), Color("e2e8f0"), 1.5)

	# 9. Lifebuoy (Round clay torus on side of cabin)
	var buoy_pos := Vector2(12.0, 24.0)
	draw_circle(buoy_pos, 5.0, Color.WHITE)
	draw_circle(buoy_pos, 2.5, cabin_color)
	draw_line(buoy_pos + Vector2(-5, 0), buoy_pos + Vector2(-3, 0), Color("ef4444"), 2.0)
	draw_line(buoy_pos + Vector2(3, 0), buoy_pos + Vector2(5, 0), Color("ef4444"), 2.0)
	draw_line(buoy_pos + Vector2(0, -5), buoy_pos + Vector2(0, -3), Color("ef4444"), 2.0)
	draw_line(buoy_pos + Vector2(0, 3), buoy_pos + Vector2(0, 5), Color("ef4444"), 2.0)

	# 10. Bow Wave Sprays (Foamy water crest at bow tip)
	var bow_tip := Vector2(0.0, -46.0)
	draw_circle(bow_tip + Vector2(-6.0, 4.0), 4.5, Color(1.0, 1.0, 1.0, 0.75))
	draw_circle(bow_tip + Vector2(6.0, 4.0), 4.5, Color(1.0, 1.0, 1.0, 0.75))
	draw_circle(bow_tip + Vector2(-12.0, 10.0), 3.5, Color(1.0, 1.0, 1.0, 0.6))
	draw_circle(bow_tip + Vector2(12.0, 10.0), 3.5, Color(1.0, 1.0, 1.0, 0.6))
