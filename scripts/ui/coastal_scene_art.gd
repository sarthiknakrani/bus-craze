class_name CoastalSceneArt
extends RefCounted

## Shared crisp matte 2.5D vector scene primitives used by LoadingScreen, HomeBackgroundView & TransitionCurtain.
## Keeps colors synchronized with CarJamVehicleData's calibrated palette with zero blur or plastic gloss.

# Original artwork plus independently sampled cabin driver and glass.
const HERO_BUS_CUTOUT_PATH := "res://assets/loading/hero_orange_bus_cutout.png"
const HERO_CABIN_SHADER := preload("res://shaders/hero_bus_cabin.gdshader")
const HERO_CABIN_DRIVER := preload("res://assets/loading/hero_cabin_driver.png")
const HERO_CABIN_GLASS := preload("res://assets/loading/hero_cabin_glass.png")
const HERO_CABIN_WHEEL_REPLACEMENT_PATH := "res://assets/loading/hero_cabin_wheel_replacement.png"
const HERO_BUS_SHADOW_PATH := "res://assets/loading/hero_orange_bus_shadow.png"
const HERO_WHEEL_DISC_PATH := "res://assets/loading/hero_wheel_disc.png"
const HERO_CUTOUT_HALF := Vector2(270.0, 230.0)
const HERO_FRONT_WHEEL_POS := Vector2(54.8, 164.5)
const HERO_FRONT_WHEEL_SCALE := Vector2((21.4 * 2.0) / 124.0, (35.4 * 2.0) / 124.0)
const HERO_FRONT_WHEEL_TILT := 0.15
const HERO_REAR_WHEEL_POS := Vector2(161.2, 105.2)
const HERO_REAR_WHEEL_SCALE := Vector2((17.6 * 2.0) / 124.0, (28.2 * 2.0) / 124.0)
const HERO_REAR_WHEEL_TILT := 0.14

const HERO_3D_WHEEL_SHADER_CODE := """
shader_type canvas_item;

uniform float spin_angle = 0.0;
uniform float sun_tilt = 0.0;

void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.0;
	float r = length(p);
	float alpha = 1.0 - smoothstep(0.93, 1.0, r);
	if (alpha <= 0.002) {
		COLOR = vec4(0.0);
	} else {
		float r_rot = -spin_angle;
		float cs = cos(r_rot);
		float sn = sin(r_rot);
		vec2 w = vec2(p.x * cs - p.y * sn, p.x * sn + p.y * cs);

		float a_local = atan(p.y + 0.0001, p.x);
		float tread = cos(a_local * 14.0);
		float shoulder = smoothstep(0.66, 0.94, r);
		vec3 rubber_col = vec3(0.095, 0.102, 0.120) + vec3(0.022, 0.024, 0.028) * tread * shoulder;
		float rubber_rim_sheen = smoothstep(0.58, 0.84, r) * (1.0 - smoothstep(0.84, 0.97, r)) * clamp(0.45 * w.x - 0.72 * w.y + 0.25, 0.0, 1.0);
		rubber_col += vec3(0.085, 0.092, 0.105) * rubber_rim_sheen;
		rubber_col *= mix(0.68, 1.08, clamp(0.55 + 0.35 * (-w.y * 0.4 + w.x * 0.45), 0.0, 1.0));

		float dish_m = smoothstep(0.59, 0.53, r);
		float rim_lip = smoothstep(0.57, 0.52, r) * (1.0 - smoothstep(0.52, 0.46, r));
		float hub_dome_m = smoothstep(0.32, 0.27, r);

		float spoke_wave = cos(a_local * 5.0);
		float spoke_pocket = smoothstep(-0.35, 0.65, spoke_wave) * smoothstep(0.27, 0.35, r) * (1.0 - smoothstep(0.44, 0.50, r));
		vec3 dish_col = mix(vec3(0.34, 0.36, 0.40), vec3(0.68, 0.71, 0.75), spoke_pocket);
		float lug_r = (r - 0.24) * 16.0;
		float lug_ring = exp(-(lug_r * lug_r)) * clamp(spoke_wave, 0.0, 1.0);
		dish_col = mix(dish_col, vec3(0.88, 0.90, 0.94), lug_ring * 0.65);

		float cavity_light = 0.74 + 0.34 * (-w.x * 0.65 - w.y * 0.75) + 0.14 * w.y;
		dish_col *= cavity_light;
		dish_col = mix(dish_col, vec3(0.82, 0.85, 0.89) * (0.80 + 0.28 * (-w.x * 0.6 - w.y * 0.8)), rim_lip);

		vec2 dome_n = w / 0.30;
		float nz_sq = max(0.0, 1.0 - dot(dome_n, dome_n));
		float nz = sqrt(nz_sq);
		vec3 n3 = normalize(vec3(dome_n.x, dome_n.y, nz + 0.05));
		float ndotl = clamp(dot(n3, normalize(vec3(-0.38, -0.58, 0.72))), 0.0, 1.0);
		float spec_h = clamp(dot(n3, normalize(vec3(-0.30, -0.46, 0.84))), 0.0, 1.0);
		float spec_sq = spec_h * spec_h;
		float spec_4 = spec_sq * spec_sq;
		vec3 dome_col = vec3(0.40, 0.43, 0.47) + vec3(0.42, 0.44, 0.46) * ndotl + vec3(0.28, 0.29, 0.31) * (spec_4 * spec_sq);

		vec3 final_col = mix(rubber_col, dish_col, dish_m);
		final_col = mix(final_col, dome_col, hub_dome_m);

		float arch_shadow = smoothstep(-0.10, -0.62, w.y);
		final_col *= mix(1.0, 0.46, arch_shadow * 0.65);

		float final_alpha = alpha * COLOR.a;
		COLOR = vec4(final_col * final_alpha, final_alpha);
	}
}
"""

static var _cached_wheel_shader: Shader = null


static func create_hero_wheel_mount(prefix: String, pos: Vector2, wheel_scale: Vector2, tilt: float, wheel_tex: Texture2D, wheel_shader: Shader = null) -> Dictionary:
	var mount := Node2D.new()
	mount.name = prefix + "Mount"
	mount.position = pos
	mount.rotation = tilt
	mount.scale = wheel_scale

	var well := Polygon2D.new()
	well.name = prefix + "Well"
	well.color = Color(0.045, 0.052, 0.068, 1.0)
	var pts := PackedVector2Array()
	for i in range(28):
		var a := (TAU * float(i)) / 28.0
		var rx := 62.0 if cos(a) < 0.0 else 59.0
		var ry := 82.0 if sin(a) < 0.0 else 58.0
		pts.append(Vector2(cos(a) * rx, sin(a) * ry - 4.0))
	well.polygon = pts
	mount.add_child(well)

	var disc := Sprite2D.new()
	disc.name = prefix + "Disc"
	disc.centered = true
	disc.texture = wheel_tex
	disc.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	if wheel_shader == null:
		if _cached_wheel_shader == null:
			_cached_wheel_shader = Shader.new()
			_cached_wheel_shader.code = HERO_3D_WHEEL_SHADER_CODE
		wheel_shader = _cached_wheel_shader
	var w_mat := ShaderMaterial.new()
	w_mat.shader = wheel_shader
	disc.material = w_mat
	mount.add_child(disc)
	return {"mount": mount, "disc": disc, "mat": w_mat}


# A separate material per bus preserves independent animated lighting.
static func create_hero_cabin_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = HERO_CABIN_SHADER
	mat.set_shader_parameter("cabin_driver", HERO_CABIN_DRIVER)
	mat.set_shader_parameter("cabin_glass", HERO_CABIN_GLASS)
	mat.set_shader_parameter("cabin_wheel_replacement", load(HERO_CABIN_WHEEL_REPLACEMENT_PATH) as Texture2D)
	return mat

## Builds the static 2D hero party bus assembly matching LoadingScreen's orange coach.
static func create_static_hero_bus() -> Node2D:
	var rig := Node2D.new()
	rig.name = "HeroBus"
	rig.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

	if ResourceLoader.exists(HERO_BUS_SHADOW_PATH):
		var shadow := Sprite2D.new()
		shadow.name = "HeroBusShadow"
		shadow.centered = false
		shadow.position = -HERO_CUTOUT_HALF
		shadow.scale = Vector2(0.5, 0.5)
		shadow.texture = load(HERO_BUS_SHADOW_PATH) as Texture2D
		shadow.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		rig.add_child(shadow)

	if ResourceLoader.exists(HERO_WHEEL_DISC_PATH):
		var wheel_tex := load(HERO_WHEEL_DISC_PATH) as Texture2D
		var rear_rig := create_hero_wheel_mount("RearWheel", HERO_REAR_WHEEL_POS, HERO_REAR_WHEEL_SCALE, HERO_REAR_WHEEL_TILT, wheel_tex)
		rig.add_child(rear_rig["mount"])
		var front_rig := create_hero_wheel_mount("FrontWheel", HERO_FRONT_WHEEL_POS, HERO_FRONT_WHEEL_SCALE, HERO_FRONT_WHEEL_TILT, wheel_tex)
		rig.add_child(front_rig["mount"])

	if ResourceLoader.exists(HERO_BUS_CUTOUT_PATH):
		var body_sp := Sprite2D.new()
		body_sp.name = "HeroBusBody"
		body_sp.centered = false
		body_sp.position = -HERO_CUTOUT_HALF
		body_sp.scale = Vector2(0.5, 0.5)
		body_sp.texture = load(HERO_BUS_CUTOUT_PATH) as Texture2D
		body_sp.material = create_hero_cabin_material()
		body_sp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		rig.add_child(body_sp)

	return rig

static func draw_rrect(ci: CanvasItem, rect: Rect2, col: Color, radius: float) -> void:
	var cr := minf(radius, minf(rect.size.x, rect.size.y) * 0.5)
	if cr <= 1.0:
		ci.draw_rect(rect, col, true)
		return
	var pts := PackedVector2Array()
	var segs := 8
	var corners := [
		Vector2(rect.position.x + rect.size.x - cr, rect.position.y + cr),
		Vector2(rect.position.x + rect.size.x - cr, rect.position.y + rect.size.y - cr),
		Vector2(rect.position.x + cr, rect.position.y + rect.size.y - cr),
		Vector2(rect.position.x + cr, rect.position.y + cr),
	]
	var starts := [-PI * 0.5, 0.0, PI * 0.5, PI]
	for idx in range(4):
		var c: Vector2 = corners[idx]
		var a0: float = starts[idx]
		for si in range(segs + 1):
			var ang := a0 + (float(si) / float(segs)) * (PI * 0.5)
			pts.append(c + Vector2(cos(ang), sin(ang)) * cr)
	ci.draw_colored_polygon(pts, col)


static func draw_cloud(ci: CanvasItem, center: Vector2, s: float, col: Color = Color("F8FAFC")) -> void:
	var base_shadow := Color("D8EEFE")
	draw_rrect(ci, Rect2(center.x - 42.0 * s, center.y - 6.0 * s, 84.0 * s, 26.0 * s), base_shadow, 13.0 * s)
	ci.draw_circle(center + Vector2(-22.0, -2.0) * s, 16.0 * s, col)
	ci.draw_circle(center + Vector2(0.0, -10.0) * s, 21.0 * s, col)
	ci.draw_circle(center + Vector2(22.0, -1.0) * s, 15.0 * s, col)
	draw_rrect(ci, Rect2(center.x - 37.0 * s, center.y - 8.0 * s, 74.0 * s, 24.0 * s), col, 12.0 * s)


static func draw_palm(ci: CanvasItem, base: Vector2, s: float, sway_rad: float = 0.0, flip_x: float = 1.0) -> void:
	var trunk_dark := Color("92400E")
	var trunk_lit := Color("B45309")
	var lean := (16.0 * flip_x + sin(sway_rad) * 5.0) * s
	var top := base + Vector2(lean, -64.0 * s)
	var mid := base + Vector2(lean * 0.45, -34.0 * s)
	var pts := PackedVector2Array([
		base + Vector2(-5.5 * s, 0.0),
		mid + Vector2(-4.2 * s, 0.0),
		top + Vector2(-3.0 * s, 0.0),
		top + Vector2(3.0 * s, 0.0),
		mid + Vector2(4.2 * s, 0.0),
		base + Vector2(5.5 * s, 0.0),
	])
	ci.draw_colored_polygon(pts, trunk_dark)
	var pts_lit := PackedVector2Array([
		base + Vector2(-2.0 * s, 0.0),
		mid + Vector2(-1.5 * s, 0.0),
		top + Vector2(-1.0 * s, 0.0),
		top + Vector2(2.6 * s, 0.0),
		mid + Vector2(3.5 * s, 0.0),
		base + Vector2(4.2 * s, 0.0),
	])
	ci.draw_colored_polygon(pts_lit, trunk_lit)

	# Stylized crisp matte palm fronds
	var frond_angles := [-2.65, -2.05, -0.95, -0.35, 0.35]
	for fi in range(frond_angles.size()):
		var a := float(frond_angles[fi]) + sway_rad * 0.35
		var fcol := Color("16A34A") if fi % 2 == 0 else Color("23AD49")
		var dir := Vector2(cos(a) * flip_x, sin(a))
		var tip := top + dir * (28.0 * s) + Vector2(0.0, 9.0 * s)
		var perp := Vector2(-dir.y, dir.x) * (7.5 * s)
		var f_poly := PackedVector2Array([
			top,
			top + dir * (14.0 * s) + perp,
			tip,
			top + dir * (13.0 * s) - perp * 0.35,
		])
		ci.draw_colored_polygon(f_poly, fcol)


static func draw_sailboat(ci: CanvasItem, pos: Vector2, s: float, sail_col: Color, bob_rad: float = 0.0) -> void:
	var p := pos + Vector2(0.0, sin(bob_rad) * 2.2 * s)
	# Calm coastal water wake
	draw_rrect(ci, Rect2(p.x - 18.0 * s, p.y + 4.5 * s, 36.0 * s, 4.0 * s), Color("7DD3FC"), 2.0 * s)
	# Matte hull
	var hull := PackedVector2Array([
		p + Vector2(-15.0 * s, -1.0 * s),
		p + Vector2(15.0 * s, -1.0 * s),
		p + Vector2(10.5 * s, 6.0 * s),
		p + Vector2(-10.5 * s, 6.0 * s),
	])
	ci.draw_colored_polygon(hull, Color("1E3A5F"))
	# Main & jib sails
	var main_sail := PackedVector2Array([
		p + Vector2(-1.0 * s, -28.0 * s),
		p + Vector2(11.0 * s, -3.5 * s),
		p + Vector2(-1.0 * s, -3.5 * s),
	])
	ci.draw_colored_polygon(main_sail, sail_col)
	var jib := PackedVector2Array([
		p + Vector2(-3.0 * s, -22.0 * s),
		p + Vector2(-3.0 * s, -3.5 * s),
		p + Vector2(-12.0 * s, -3.5 * s),
	])
	ci.draw_colored_polygon(jib, Color.WHITE)


static func draw_matte_bus(
	ci: CanvasItem,
	center: Vector2,
	facing_sign: float,
	s: float,
	body_col: Color,
	roof_col: Color,
	wheel_ang: float,
	with_ground_pad: bool = true
) -> void:
	var bw := 58.0 * s
	var bh := 26.0 * s
	var depth_col := body_col.darkened(0.26)
	var roof_edge := roof_col.darkened(0.22)

	if with_ground_pad:
		# Crisp matte road ellipse (non-blurry road contact marker under miniature cartoon vehicle)
		var g_pts := PackedVector2Array()
		for i in range(18):
			var a := (float(i) / 18.0) * TAU
			g_pts.append(center + Vector2(cos(a) * 32.0 * s, (13.0 + sin(a) * 4.5) * s))
		ci.draw_colored_polygon(g_pts, Color(0.08, 0.13, 0.22, 0.28))

	# Side body 2.5D bevel base
	draw_rrect(ci, Rect2(center.x - bw * 0.5, center.y - bh * 0.5 + 3.0 * s, bw, bh), depth_col, 8.5 * s)
	# Matte main body
	draw_rrect(ci, Rect2(center.x - bw * 0.5, center.y - bh * 0.5, bw, bh), body_col, 8.5 * s)
	# Matte raised roof rack / cap
	draw_rrect(ci, Rect2(center.x - bw * 0.38, center.y - bh * 0.5 - 4.5 * s, bw * 0.76, 6.0 * s), roof_edge, 3.0 * s)
	draw_rrect(ci, Rect2(center.x - bw * 0.38, center.y - bh * 0.5 - 6.0 * s, bw * 0.76, 5.5 * s), roof_col, 3.0 * s)

	# Destination stripe + bumper trim
	draw_rrect(ci, Rect2(center.x - bw * 0.46, center.y + 3.5 * s, bw * 0.92, 3.5 * s), Color("FACC15"), 1.6 * s)
	draw_rrect(ci, Rect2(center.x - bw * 0.48, center.y + 8.5 * s, bw * 0.96, 4.0 * s), Color("1E293B"), 2.0 * s)

	# Front windshield + 2 crisp cabin windows
	var win_col := Color("BAE6FD")
	var win_top := center.y - bh * 0.34
	var win_h := 9.2 * s
	var front_x := center.x + facing_sign * (bw * 0.26)
	var front_w := 14.0 * s
	draw_rrect(ci, Rect2(front_x - front_w * 0.5, win_top, front_w, win_h), win_col, 2.5 * s)
	draw_rrect(ci, Rect2(center.x - 10.5 * s - 5.5 * s * facing_sign, win_top, 13.0 * s, win_h), win_col, 2.2 * s)
	draw_rrect(ci, Rect2(center.x - 24.5 * s * facing_sign - (6.0 * s if facing_sign > 0 else 5.0 * s), win_top, 11.0 * s, win_h), win_col, 2.2 * s)

	# Warm matte headlight dot
	var hl_x := center.x + facing_sign * (bw * 0.47)
	ci.draw_circle(Vector2(hl_x, center.y + 4.5 * s), 2.3 * s, Color("FEF08A"))

	# Rotating tires + 3-spoke matte hubcaps
	for wx in [-17.5 * s, 17.5 * s]:
		var wc := center + Vector2(wx, bh * 0.5 - 1.5 * s)
		ci.draw_circle(wc, 6.2 * s, Color("0F172A"))
		ci.draw_circle(wc, 3.3 * s, Color("E2E8F0"))
		for si in range(3):
			var ang := wheel_ang * facing_sign + float(si) * (TAU / 3.0)
			ci.draw_line(wc, wc + Vector2(cos(ang), sin(ang)) * (2.9 * s), Color("334155"), maxf(1.2, 1.3 * s), true)


static func draw_matte_passenger(
	ci: CanvasItem,
	foot_pos: Vector2,
	s: float,
	col: Color,
	bob_phase: float,
	wave_arm: bool = true
) -> void:
	var hop := absf(sin(bob_phase)) * 2.2 * s
	var p := foot_pos - Vector2(0.0, hop)
	var shade := col.darkened(0.24)

	# Ground oval anchor
	var g_pts := PackedVector2Array()
	for i in range(12):
		var a := (float(i) / 12.0) * TAU
		g_pts.append(foot_pos + Vector2(cos(a) * 6.5 * s, sin(a) * 2.4 * s))
	ci.draw_colored_polygon(g_pts, Color(0.08, 0.13, 0.22, 0.24))

	# Legs
	draw_rrect(ci, Rect2(p.x - 4.4 * s, p.y - 7.5 * s, 3.6 * s, 7.5 * s), shade, 1.8 * s)
	draw_rrect(ci, Rect2(p.x + 0.8 * s, p.y - 7.5 * s, 3.6 * s, 7.5 * s), shade, 1.8 * s)
	# Matte rounded torso matching bus hue identically
	draw_rrect(ci, Rect2(p.x - 6.6 * s, p.y - 18.5 * s, 13.2 * s, 12.2 * s), shade, 5.2 * s)
	draw_rrect(ci, Rect2(p.x - 6.6 * s, p.y - 19.6 * s, 13.2 * s, 11.4 * s), col, 5.2 * s)
	# Arms (gentle cheering/waiting wave)
	var arm_up := -2.5 * s + (sin(bob_phase * 1.4) * 3.8 * s if wave_arm else 0.0)
	ci.draw_line(p + Vector2(-6.5 * s, -15.5 * s), p + Vector2(-9.5 * s, -11.0 * s), col, maxf(2.0, 2.8 * s), true)
	ci.draw_line(p + Vector2(6.5 * s, -15.5 * s), p + Vector2(10.0 * s, -15.0 * s + arm_up), col, maxf(2.0, 2.8 * s), true)
	# Round matte head (matched solid character color matching in-game 3D style)
	ci.draw_circle(p + Vector2(0.0, -24.5 * s), 6.8 * s, shade)
	ci.draw_circle(p + Vector2(0.0, -25.4 * s), 6.6 * s, col)


static func draw_bus_party_crest(ci: CanvasItem, center: Vector2, ui_scale: float, font: Font) -> void:
	var pw := 272.0 * ui_scale
	var ph := 90.0 * ui_scale
	var px := center.x - pw * 0.5
	var py := center.y - ph * 0.5

	# Matte 2.5D deep marine signboard bevel & cream inlay
	draw_rrect(ci, Rect2(px, py + 6.0 * ui_scale, pw, ph), Color("0F243D"), 22.0 * ui_scale)
	draw_rrect(ci, Rect2(px, py, pw, ph), Color("1E3A5F"), 22.0 * ui_scale)
	draw_rrect(ci, Rect2(px + 6.0 * ui_scale, py + 6.0 * ui_scale, pw - 12.0 * ui_scale, ph - 12.0 * ui_scale), Color("FFFDF5"), 17.0 * ui_scale)

	# Small signature multicolor bus badge anchored on top rim of signboard
	draw_matte_bus(ci, Vector2(center.x, py + 4.0 * ui_scale), 1.0, 0.72 * ui_scale, Color("1D76E8"), Color("FACC15"), 0.4, false)

	if font != null:
		var fs := maxi(22, int(round(35.0 * ui_scale)))
		var full := "BUS PARTY"
		var full_sz := font.get_string_size(full, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		var bus_sz := font.get_string_size("BUS ", HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		var tx := center.x - full_sz.x * 0.5
		var ty := center.y + 18.0 * ui_scale
		# Crisp matte 2.5D text step-extrusion
		ci.draw_string(font, Vector2(tx, ty + 3.0 * ui_scale), "BUS", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("991B1B"))
		ci.draw_string(font, Vector2(tx, ty), "BUS", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("DF292F"))
		ci.draw_string(font, Vector2(tx + bus_sz.x, ty + 3.0 * ui_scale), "PARTY", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("1E40AF"))
		ci.draw_string(font, Vector2(tx + bus_sz.x, ty), "PARTY", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("1D76E8"))

	# Calibrated 4-color route indicator dots under title
	var route_y := center.y + 30.0 * ui_scale
	draw_rrect(ci, Rect2(center.x - 84.0 * ui_scale, route_y - 1.5 * ui_scale, 168.0 * ui_scale, 3.0 * ui_scale), Color("CBD5E1"), 1.5 * ui_scale)
	var dot_cols := [Color("DF292F"), Color("1D76E8"), Color("F2C40B"), Color("23AD49")]
	for di in range(4):
		var dx := center.x + (float(di) - 1.5) * 24.0 * ui_scale
		ci.draw_circle(Vector2(dx, route_y), 4.6 * ui_scale, dot_cols[di])
