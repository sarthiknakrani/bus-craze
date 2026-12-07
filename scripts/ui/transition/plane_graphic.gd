class_name PlaneGraphic
extends Node2D

## Stylized 2D Clay Cartoon Airplane for Bus Party Transitions.
## Sharp vector rendering, rounded clay proportions, cockpit shine, and engine contrails.

@export var plane_color: Color = Color("f8fafc") # Clean glossy white/cream
@export var accent_color: Color = Color("38bdf8") # Sky blue accent stripe
@export var cockpit_color: Color = Color("0284c7") # Deep sky cyan cockpit
@export var wing_tip_left: Color = Color("ef4444") # Red beacon
@export var wing_tip_right: Color = Color("22c55e") # Green beacon

var _propeller_angle: float = 0.0
var _contrail_timer: float = 0.0
var _particles: Array[Dictionary] = []

func _ready() -> void:
	queue_redraw()

func _process(delta: float) -> void:
	_propeller_angle += delta * 25.0
	
	# Update contrail particles
	_contrail_timer += delta
	if _contrail_timer >= 0.035:
		_contrail_timer = 0.0
		_spawn_contrail_puffs()
		
	var active_p: Array[Dictionary] = []
	for p in _particles:
		p.age += delta
		p.pos += p.vel * delta
		p.radius += delta * 18.0
		p.alpha = maxf(0.0, 1.0 - (p.age / p.lifetime))
		if p.age < p.lifetime:
			active_p.append(p)
	_particles = active_p
	queue_redraw()

func _spawn_contrail_puffs() -> void:
	# Spawn from left and right wing engine positions (in local coordinates)
	var left_eng := Vector2(-36.0, 24.0)
	var right_eng := Vector2(36.0, 24.0)
	for base_pos in [left_eng, right_eng]:
		_particles.append({
			"pos": base_pos + Vector2(randf_range(-3.0, 3.0), randf_range(0.0, 4.0)),
			"vel": Vector2(randf_range(-8.0, 8.0), randf_range(20.0, 50.0)),
			"radius": randf_range(6.0, 10.0),
			"age": 0.0,
			"lifetime": randf_range(0.35, 0.55),
			"alpha": 0.7
		})

func _draw() -> void:
	# 1. Contrail smoke puffs (drawn behind plane)
	for p in _particles:
		var c := Color(1.0, 1.0, 1.0, p.alpha * 0.75)
		draw_circle(p.pos, p.radius, c)
		# Inner soft core
		draw_circle(p.pos, p.radius * 0.6, Color(1.0, 1.0, 1.0, p.alpha * 0.9))

	# 2. Main Wings (Claymorphic swept wings)
	var wing_poly := PackedVector2Array([
		Vector2(-80.0, 18.0),  # Left wingtip
		Vector2(-20.0, -12.0), # Left root front
		Vector2(20.0, -12.0),  # Right root front
		Vector2(80.0, 18.0),   # Right wingtip
		Vector2(76.0, 26.0),   # Right wingtip rear
		Vector2(18.0, 14.0),   # Right root rear
		Vector2(-18.0, 14.0),  # Left root rear
		Vector2(-76.0, 26.0)   # Left wingtip rear
	])
	# Wing drop shadow / depth rim
	var wing_shadow := PackedVector2Array()
	for pt in wing_poly:
		wing_shadow.append(pt + Vector2(0.0, 4.0))
	draw_colored_polygon(wing_shadow, Color(0.1, 0.15, 0.25, 0.35))
	draw_colored_polygon(wing_poly, Color("e2e8f0"))
	
	# Wing leading edge highlights
	draw_line(Vector2(-78.0, 18.0), Vector2(-20.0, -11.0), Color.WHITE, 3.0)
	draw_line(Vector2(20.0, -11.0), Vector2(78.0, 18.0), Color.WHITE, 3.0)

	# Wingtip beacon lights
	draw_circle(Vector2(-78.0, 21.0), 4.0, wing_tip_left)
	draw_circle(Vector2(78.0, 21.0), 4.0, wing_tip_right)

	# 3. Twin Jet Turbines (under wings)
	for eng_x in [-36.0, 36.0]:
		var eng_rect := Rect2(eng_x - 7.0, 2.0, 14.0, 24.0)
		draw_rect(eng_rect.grow(1.5), Color(0.1, 0.1, 0.2, 0.25), true) # shadow
		draw_rect(eng_rect, Color("94a3b8"), true) # nacelle body
		# Engine intake (front)
		draw_circle(Vector2(eng_x, 2.0), 6.5, Color("334155"))
		draw_circle(Vector2(eng_x, 2.0), 3.5, Color("0284c7")) # fan hub
		# Exhaust rim (rear)
		draw_rect(Rect2(eng_x - 5.0, 23.0, 10.0, 4.0), Color("f97316"), true)

	# 4. Tail Horizontal Stabilizers
	var tail_poly := PackedVector2Array([
		Vector2(-38.0, 58.0),
		Vector2(-10.0, 46.0),
		Vector2(10.0, 46.0),
		Vector2(38.0, 58.0),
		Vector2(34.0, 64.0),
		Vector2(0.0, 56.0),
		Vector2(-34.0, 64.0)
	])
	draw_colored_polygon(tail_poly, Color("cbd5e1"))

	# 5. Main Fuselage (Rounded sleek cabin)
	# Body drop shadow
	draw_circle(Vector2(0.0, -32.0), 22.0, Color(0.0, 0.0, 0.0, 0.2))
	draw_circle(Vector2(0.0, 42.0), 18.0, Color(0.0, 0.0, 0.0, 0.2))
	draw_rect(Rect2(-21.0, -30.0, 42.0, 72.0), Color(0.0, 0.0, 0.0, 0.2), true)

	# Body base (Cream/White clay)
	draw_circle(Vector2(0.0, -34.0), 21.0, plane_color) # Nose
	draw_circle(Vector2(0.0, 40.0), 16.0, plane_color) # Tail base
	draw_rect(Rect2(-20.0, -34.0, 40.0, 74.0), plane_color, true)

	# Accent side stripes (sky blue / orange)
	draw_rect(Rect2(-19.0, -18.0, 38.0, 8.0), accent_color, true)
	draw_rect(Rect2(-19.0, -8.0, 38.0, 3.0), Color("f59e0b"), true) # Gold thin stripe

	# 6. Cockpit Windshield (Glossy curved visor)
	var cockpit_pts := PackedVector2Array([
		Vector2(-13.0, -36.0),
		Vector2(0.0, -44.0),
		Vector2(13.0, -36.0),
		Vector2(11.0, -28.0),
		Vector2(-11.0, -28.0)
	])
	draw_colored_polygon(cockpit_pts, cockpit_color)
	# Glass specular reflection line
	draw_line(Vector2(-9.0, -38.0), Vector2(-1.0, -42.0), Color(1.0, 1.0, 1.0, 0.8), 2.5)

	# 7. Passenger Cabin Windows (Circular portholes)
	for y in [-14.0, 2.0, 18.0, 32.0]:
		# Left porthole
		draw_circle(Vector2(-14.0, y), 3.5, Color("0f172a"))
		draw_circle(Vector2(-14.0, y), 2.5, Color("38bdf8"))
		draw_circle(Vector2(-15.0, y - 1.0), 1.0, Color.WHITE) # glint
		# Right porthole
		draw_circle(Vector2(14.0, y), 3.5, Color("0f172a"))
		draw_circle(Vector2(14.0, y), 2.5, Color("38bdf8"))
		draw_circle(Vector2(13.0, y - 1.0), 1.0, Color.WHITE) # glint

	# 8. Vertical Tail Fin (Clay dorsal fin)
	var fin_pts := PackedVector2Array([
		Vector2(-4.0, 22.0),
		Vector2(4.0, 22.0),
		Vector2(5.0, 58.0),
		Vector2(0.0, 68.0),
		Vector2(-5.0, 58.0)
	])
	draw_colored_polygon(fin_pts, accent_color)
	# Fin highlight
	draw_line(Vector2(-2.0, 26.0), Vector2(-3.0, 56.0), Color(1.0, 1.0, 1.0, 0.5), 2.0)
