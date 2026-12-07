class_name MatteUiControls
extends RefCounted

## Exact Supplied UI Asset Integration & Matched Component Builders for Bus Party.
## Uses the provided artwork under `res://assets/ui/supplied/` cleanly without altering visuals,
## overlaid with responsive Godot Control/Button hitboxes and live Fredoka labels.

const ClayStyle := preload("res://scripts/ui/style_helpers.gd")

# Exact Palette Tokens Matched to Supplied Art
const ROYAL_BLUE := Color("0D6FE6")
const ROYAL_BLUE_LIP := Color("0948B2")
const CYAN_RIM := Color("2EBFFF")
const CYAN_HILIGHT := Color("9EE9FF")
const NAVY_OUTLINE := Color("062F7A")
const INTERIOR_WHITE := Color("EAF2FE")
const INTERIOR_LIGHT_BLUE := Color("DCEBFF")
const INTERIOR_STROKE := Color("96C2F7")
const GREEN_MAIN := Color("3AB806")
const GREEN_LIP := Color("207902")
const GREEN_RIM := Color("82EE3C")
const RED_CLOSE := Color("E53935")
const RED_CLOSE_LIP := Color("9F1239")
const GOLD_COIN := Color("FACC15")
const GOLD_COIN_LIP := Color("B45309")
const UI_SHADOW := Color(0.02, 0.08, 0.24, 0.36)

# Compatibility Token Aliases
const SPLASH_SKY := Color("1D96EC")
const SPLASH_SIGN_NAVY := ROYAL_BLUE
const SPLASH_SIGN_RIM := CYAN_RIM
const SPLASH_INK_NAVY := NAVY_OUTLINE
const SPLASH_WELL_NAVY := NAVY_OUTLINE
const SPLASH_FRAME_PORCELAIN := INTERIOR_WHITE
const SPLASH_FRAME_WARM := INTERIOR_WHITE
const SPLASH_FRAME_LIP := ROYAL_BLUE_LIP
const SPLASH_GOLD_FACE := GOLD_COIN
const SPLASH_GOLD_LIP := GOLD_COIN_LIP
const SPLASH_GOLD_HILIGHT := Color("FEF08A")
const SPLASH_SHADOW := UI_SHADOW

# Exact Supplied Asset Paths
const TEX_PLAY_BTN := "res://assets/ui/supplied/play_button.png"
const TEX_SETTINGS_BTN := "res://assets/ui/supplied/settings_button.png"
const TEX_COIN_BAR := "res://assets/ui/supplied/coin_bar_clean.png"
const TEX_COIN_EMBLEM := "res://assets/ui/supplied/coin_bus_emblem.png"
const TEX_PAUSE_POPUP := "res://assets/ui/supplied/pause_popup.png"
const TEX_UNLOCK_POPUP := "res://assets/ui/supplied/unlock_100_popup.png"
const TEX_REWARD_POPUP := "res://assets/ui/supplied/reward_popup.png"
const TEX_POPUP_SHELL := "res://assets/ui/supplied/popup_shell_blank.png"
const TEX_NO_SPACE_CLEAN := "res://assets/ui/supplied/no_space_popup_clean.png"
const TEX_REWARD_COINS := "res://assets/ui/supplied/reward_coins_cluster.png"
const TEX_GREEN_PILL := "res://assets/ui/supplied/green_pill_blank.png"
const TEX_BLUE_PILL := "res://assets/ui/supplied/blue_pill_blank.png"
const TEX_BLUE_SQUARE := "res://assets/ui/supplied/blue_square_blank.png"
const TEX_ICON_PLAY := "res://assets/ui/supplied/icon_play_white.png"
const TEX_ICON_HOME := "res://assets/ui/supplied/icon_home_white.png"
const TEX_ICON_RETRY := "res://assets/ui/supplied/icon_retry_white.png"
const TEX_ICON_PAUSE := "res://assets/ui/supplied/icon_pause_white.png"


static func load_ui_texture(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var res := load(path)
		if res is Texture2D:
			return res
	return null


static func create_ui_icon_rect(path: String, icon_size: Vector2, node_name: String = "SuppliedIcon") -> TextureRect:
	var tr := TextureRect.new()
	tr.name = node_name
	tr.texture = load_ui_texture(path)
	tr.ignore_texture_size = true
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	tr.custom_minimum_size = icon_size
	tr.size = icon_size
	tr.pivot_offset = icon_size * 0.5
	tr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tr.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


static func _make_solid_sb(col: Color, radius: float, pad_x: float = 0.0, pad_y: float = 0.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(int(round(radius)))
	sb.corner_detail = 12
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	return sb


static func _draw_rrect(ci: CanvasItem, rect: Rect2, col: Color, radius: float) -> void:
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


static func draw_matte_coin_emblem(ci: CanvasItem, center: Vector2, r: float) -> void:
	var tex := load_ui_texture(TEX_COIN_EMBLEM)
	if tex != null:
		var side := r * 2.15
		ci.draw_texture_rect(tex, Rect2(center.x - side * 0.5, center.y - side * 0.5, side, side), false)
		return
	ci.draw_circle(center + Vector2(0.0, r * 0.14), r, GOLD_COIN_LIP)
	ci.draw_circle(center, r, GOLD_COIN)


static func draw_splash_capsule_button(
		ci: CanvasItem,
		rect: Rect2,
		radius: float,
		dome_face: Color,
		dome_lip: Color,
		press_ratio: float,
		_outer_lip_col: Color = CYAN_RIM,
		_outer_face_col: Color = ROYAL_BLUE,
		_well_col: Color = NAVY_OUTLINE,
		_show_glint: bool = false
) -> void:
	var w := rect.size.x
	var h := rect.size.y
	if w <= 8.0 or h <= 8.0:
		return
	var ext := clampf(h * 0.11, 3.5, 6.0)
	var cur_ext := lerpf(ext, 1.0, clampf(press_ratio, 0.0, 1.0))
	var press_off := ext - cur_ext
	var bh := h - ext - 2.0
	var r := minf(radius, minf(w, bh) * 0.5)
	_draw_rrect(ci, Rect2(1.0, ext + 2.0, w - 2.0, bh), UI_SHADOW, r)
	_draw_rrect(ci, Rect2(0.0, press_off + cur_ext, w, bh), dome_lip, r)
	_draw_rrect(ci, Rect2(0.0, press_off, w, bh), dome_face.lerp(dome_lip, press_ratio * 0.22), r)


static func draw_splash_medallion_ring(
		ci: CanvasItem,
		center: Vector2,
		radius: float,
		inner_bg: Color = Color("55B4FF"),
		inner_lip: Color = CYAN_RIM
) -> void:
	ci.draw_circle(center + Vector2(0.0, radius * 0.08), radius, UI_SHADOW)
	ci.draw_circle(center + Vector2(0.0, radius * 0.04), radius, ROYAL_BLUE_LIP)
	ci.draw_circle(center, radius, inner_lip)
	ci.draw_circle(center, radius * 0.90, inner_bg)


static func draw_vector_icon(ci: CanvasItem, icon_kind: String, center: Vector2, s: float, col: Color = Color.WHITE, ink_col: Color = Color(0.02, 0.12, 0.35, 0.55)) -> void:
	var c_sh := center + Vector2(0.0, 1.8 * s)
	match icon_kind:
		"pause":
			for ox in [-4.5 * s, 4.5 * s]:
				_draw_rrect(ci, Rect2(c_sh.x + ox - 2.6 * s, c_sh.y - 8.2 * s, 5.2 * s, 16.4 * s), ink_col, 2.5 * s)
				_draw_rrect(ci, Rect2(center.x + ox - 2.6 * s, center.y - 8.2 * s, 5.2 * s, 16.4 * s), col, 2.5 * s)
		"close":
			for pass_i in range(2):
				var cc := c_sh if pass_i == 0 else center
				var ic := Color("7F0A26") if pass_i == 0 else col
				var d := 5.8 * s
				ci.draw_line(cc + Vector2(-d, -d), cc + Vector2(d, d), ic, 3.8 * s, true)
				ci.draw_line(cc + Vector2(d, -d), cc + Vector2(-d, d), ic, 3.8 * s, true)
		"sound":
			var spk_pts := PackedVector2Array([
				Vector2(center.x - 10.5 * s, center.y - 4.2 * s),
				Vector2(center.x - 5.2 * s, center.y - 4.2 * s),
				Vector2(center.x + 1.2 * s, center.y - 9.4 * s),
				Vector2(center.x + 1.2 * s, center.y + 9.4 * s),
				Vector2(center.x - 5.2 * s, center.y + 4.2 * s),
				Vector2(center.x - 10.5 * s, center.y + 4.2 * s),
			])
			ci.draw_colored_polygon(spk_pts, ROYAL_BLUE)
			ci.draw_arc(Vector2(center.x + 2.5 * s, center.y), 5.6 * s, -0.68, 0.68, 10, CYAN_HILIGHT, 2.5 * s, true)
			ci.draw_arc(Vector2(center.x + 2.5 * s, center.y), 9.6 * s, -0.62, 0.62, 10, ROYAL_BLUE, 2.3 * s, true)
		"music":
			var bar_pts := PackedVector2Array([
				Vector2(center.x - 3.5 * s, center.y - 9.8 * s),
				Vector2(center.x + 8.5 * s, center.y - 11.4 * s),
				Vector2(center.x + 8.5 * s, center.y - 7.4 * s),
				Vector2(center.x - 3.5 * s, center.y - 5.8 * s),
			])
			ci.draw_colored_polygon(bar_pts, ROYAL_BLUE)
			ci.draw_line(Vector2(center.x - 2.3 * s, center.y - 7.0 * s), Vector2(center.x - 2.3 * s, center.y + 6.8 * s), ROYAL_BLUE, 2.7 * s, true)
			ci.draw_line(Vector2(center.x + 7.2 * s, center.y - 9.0 * s), Vector2(center.x + 7.2 * s, center.y + 4.8 * s), ROYAL_BLUE, 2.7 * s, true)
			ci.draw_circle(Vector2(center.x - 5.4 * s, center.y + 7.2 * s), 4.0 * s, CYAN_HILIGHT)
			ci.draw_circle(Vector2(center.x - 5.4 * s, center.y + 7.2 * s), 3.3 * s, ROYAL_BLUE)
			ci.draw_circle(Vector2(center.x + 4.2 * s, center.y + 5.2 * s), 4.0 * s, CYAN_HILIGHT)
			ci.draw_circle(Vector2(center.x + 4.2 * s, center.y + 5.2 * s), 3.3 * s, ROYAL_BLUE)
		"vibration":
			_draw_rrect(ci, Rect2(center.x - 5.2 * s, center.y - 8.2 * s, 10.4 * s, 16.4 * s), ROYAL_BLUE, 2.6 * s)
			_draw_rrect(ci, Rect2(center.x - 3.6 * s, center.y - 5.6 * s, 7.2 * s, 10.4 * s), CYAN_HILIGHT, 1.4 * s)
			for side in [-1.0, 1.0]:
				ci.draw_arc(center, 8.6 * s, (-0.45 if side > 0 else PI - 0.45), (0.45 if side > 0 else PI + 0.45), 8, GOLD_COIN, 2.3 * s, true)
				ci.draw_arc(center, 11.8 * s, (-0.52 if side > 0 else PI - 0.52), (0.52 if side > 0 else PI + 0.52), 8, Color("F97316"), 2.0 * s, true)


## Builds interactive icon buttons using the exact supplied rounded blue square & settings gear PNGs.
static func create_icon_button(icon_kind: String, _bg_col: Color, _lip_col: Color, btn_size: Vector2, on_pressed: Callable, icon_override_path: String = "") -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = btn_size
	btn.size = btn_size
	btn.pivot_offset = btn_size * 0.5
	btn.focus_mode = Control.FOCUS_NONE
	btn.flat = true
	btn.mouse_filter = Control.MOUSE_FILTER_STOP
	var empty := StyleBoxEmpty.new()
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		btn.add_theme_stylebox_override(st, empty)

	if icon_kind == "settings" and load_ui_texture(TEX_SETTINGS_BTN) != null:
		var tr := TextureRect.new()
		tr.name = "SuppliedSettingsArt"
		tr.texture = load_ui_texture(TEX_SETTINGS_BTN)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(tr)
	elif (icon_kind == "pause" or icon_kind == "restart" or icon_kind == "feature") and load_ui_texture(TEX_BLUE_SQUARE) != null:
		var bg_tr := TextureRect.new()
		bg_tr.name = "SuppliedSquareBg"
		bg_tr.texture = load_ui_texture(TEX_BLUE_SQUARE)
		bg_tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bg_tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		bg_tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		bg_tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		bg_tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(bg_tr)
		if icon_override_path != "" and load_ui_texture(icon_override_path) != null:
			btn.clip_contents = false
			var icon_sz := Vector2(roundf(btn_size.x * 1.30), roundf(btn_size.y * 1.30))
			var lift_y := roundf(btn_size.y * 0.11)
			var f_tr := create_ui_icon_rect(icon_override_path, icon_sz, "FeatureIcon")
			f_tr.anchor_left = 0.5
			f_tr.anchor_top = 0.5
			f_tr.anchor_right = 0.5
			f_tr.anchor_bottom = 0.5
			f_tr.offset_left = -icon_sz.x * 0.5
			f_tr.offset_right = icon_sz.x * 0.5
			f_tr.offset_top = -icon_sz.y * 0.5 - lift_y
			f_tr.offset_bottom = icon_sz.y * 0.5 - lift_y
			btn.add_child(f_tr)
		elif icon_kind == "feature":
			pass
		elif icon_kind == "pause" and load_ui_texture(TEX_ICON_PAUSE) != null:
			var p_tr := create_ui_icon_rect(TEX_ICON_PAUSE, btn_size * 0.62, "PauseIcon")
			p_tr.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_KEEP_SIZE)
			btn.add_child(p_tr)
		elif icon_kind == "restart" and load_ui_texture(TEX_ICON_RETRY) != null:
			var r_tr := create_ui_icon_rect(TEX_ICON_RETRY, btn_size * 0.62, "RestartIcon")
			r_tr.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_KEEP_SIZE)
			btn.add_child(r_tr)
		else:
			var glyph := Control.new()
			glyph.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
			glyph.draw.connect(func():
				var s := clampf(minf(btn.size.x, btn.size.y) / 48.0, 0.7, 1.35)
				draw_vector_icon(glyph, icon_kind, btn.size * 0.5, s, Color.WHITE, NAVY_OUTLINE)
			)
			btn.add_child(glyph)
	else:
		var canvas := Control.new()
		canvas.name = "IconCanvas"
		canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
		canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
		canvas.draw.connect(func():
			var c := btn.size * 0.5
			var rad := minf(btn.size.x, btn.size.y) * 0.48
			canvas.draw_circle(c + Vector2(0.0, 2.5), rad, RED_CLOSE_LIP)
			canvas.draw_circle(c, rad, RED_CLOSE)
			var s := clampf(minf(btn.size.x, btn.size.y) / 44.0, 0.7, 1.35)
			draw_vector_icon(canvas, "close", c, s, Color.WHITE, Color("880B25"))
		)
		btn.add_child(canvas)

	btn.button_down.connect(func():
		btn.pivot_offset = btn.size * 0.5
		var tw := btn.create_tween()
		tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		tw.tween_property(btn, "scale", Vector2(0.94, 0.94), 0.05).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	)
	btn.button_up.connect(func():
		btn.pivot_offset = btn.size * 0.5
		var tw := btn.create_tween()
		tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		tw.tween_property(btn, "scale", Vector2.ONE, 0.07).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	)
	btn.mouse_exited.connect(func():
		if not btn.button_pressed and btn.scale != Vector2.ONE:
			btn.pivot_offset = btn.size * 0.5
			var tw := btn.create_tween()
			tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
			tw.tween_property(btn, "scale", Vector2.ONE, 0.07).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	)
	btn.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	btn.pressed.connect(func():
		_trigger_button_feedback(btn)
		if on_pressed.is_valid():
			on_pressed.call()
	)
	return btn


static func _trigger_button_feedback(ctrl: Control) -> void:
	var tree := ctrl.get_tree() if ctrl.is_inside_tree() else null
	if tree == null or tree.root == null:
		return
	var sm = tree.root.get_node_or_null("SettingsManager")
	if sm != null and sm.has_method("play_ui_click"):
		sm.play_ui_click()
	var gc = tree.root.get_node_or_null("GameController")
	if gc != null and gc.has_method("haptic_light"):
		gc.haptic_light()


## Builds tactile textured 3D pill buttons using the exact supplied green & blue capsule PNGs.
static func create_pill_button(text: String, bg_col: Color, _lip_col: Color, btn_size: Vector2, font_size: int = 20, on_pressed: Callable = Callable(), icon_path: String = "") -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = btn_size
	btn.size = btn_size
	btn.pivot_offset = btn_size * 0.5
	btn.focus_mode = Control.FOCUS_NONE
	btn.flat = true
	btn.mouse_filter = Control.MOUSE_FILTER_STOP
	var empty := StyleBoxEmpty.new()
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		btn.add_theme_stylebox_override(st, empty)

	var is_green := bg_col.g > bg_col.r + 0.30 and bg_col.g > bg_col.b + 0.12
	var pill_tex_path := TEX_GREEN_PILL if is_green else TEX_BLUE_PILL
	var tr := TextureRect.new()
	tr.name = "PillArt"
	tr.texture = load_ui_texture(pill_tex_path)
	tr.ignore_texture_size = true
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	tr.set_anchors_preset(Control.PRESET_FULL_RECT)
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(tr)

	var hbox := HBoxContainer.new()
	hbox.name = "ContentHBox"
	hbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	hbox.offset_top = -2.0
	hbox.offset_bottom = -2.0
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_theme_constant_override("separation", 8)
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(hbox)

	if icon_path != "" and load_ui_texture(icon_path) != null:
		var isz := clampf(btn_size.y * 0.42, 18.0, 28.0)
		hbox.add_child(create_ui_icon_rect(icon_path, Vector2(isz, isz), "BtnLeftIcon"))

	var lbl := Label.new()
	lbl.name = "ButtonLabel"
	lbl.text = text
	lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var out_col := Color("145303") if is_green else NAVY_OUTLINE
	ClayStyle.apply_label_style(lbl, font_size, Color.WHITE, out_col, 4, Color(0.0, 0.06, 0.16, 0.50), Vector2(0, 2), true)
	hbox.add_child(lbl)

	btn.button_down.connect(func():
		btn.pivot_offset = btn.size * 0.5
		var tw := btn.create_tween()
		tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		tw.tween_property(btn, "scale", Vector2(0.94, 0.94), 0.05).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	)
	btn.button_up.connect(func():
		btn.pivot_offset = btn.size * 0.5
		var tw := btn.create_tween()
		tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		tw.tween_property(btn, "scale", Vector2.ONE, 0.07).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	)
	btn.mouse_exited.connect(func():
		if not btn.button_pressed and btn.scale != Vector2.ONE:
			btn.pivot_offset = btn.size * 0.5
			var tw := btn.create_tween()
			tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
			tw.tween_property(btn, "scale", Vector2.ONE, 0.07).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	)
	btn.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	btn.pressed.connect(func():
		_trigger_button_feedback(btn)
		if on_pressed.is_valid():
			on_pressed.call()
	)
	return btn


## Creates an actual interactive Godot hotspot Button anchored directly over a baked visual button rect.
static func create_hotspot_button(btn_name: String, norm_rect: Rect2, on_pressed: Callable, feedback_target: Control = null, is_circle: bool = false) -> Button:
	var btn := Button.new()
	btn.name = btn_name
	btn.anchor_left = norm_rect.position.x
	btn.anchor_top = norm_rect.position.y
	btn.anchor_right = norm_rect.size.x
	btn.anchor_bottom = norm_rect.size.y
	btn.offset_left = 0.0
	btn.offset_top = 0.0
	btn.offset_right = 0.0
	btn.offset_bottom = 0.0
	btn.focus_mode = Control.FOCUS_NONE
	btn.flat = true
	btn.mouse_filter = Control.MOUSE_FILTER_STOP
	var empty := StyleBoxEmpty.new()
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		btn.add_theme_stylebox_override(st, empty)

	var hl := Control.new()
	hl.name = "TouchHighlight"
	hl.set_anchors_preset(Control.PRESET_FULL_RECT)
	hl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hl.set_meta("hl_alpha", 0.0)
	hl.draw.connect(func():
		var a := float(hl.get_meta("hl_alpha", 0.0))
		if a <= 0.01:
			return
		if is_circle:
			var r := minf(hl.size.x, hl.size.y) * 0.48
			hl.draw_circle(hl.size * 0.5, r, Color(0.0, 0.06, 0.20, a))
		else:
			_draw_rrect(hl, Rect2(Vector2.ZERO, hl.size), Color(0.0, 0.06, 0.20, a), hl.size.y * 0.45)
	)
	btn.add_child(hl)

	btn.button_down.connect(func():
		hl.set_meta("hl_alpha", 0.22)
		hl.queue_redraw()
		if feedback_target != null and is_instance_valid(feedback_target):
			feedback_target.pivot_offset = feedback_target.size * 0.5
			var tw := feedback_target.create_tween()
			tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
			tw.tween_property(feedback_target, "scale", feedback_target.scale * Vector2(0.975, 0.975), 0.05)
	)
	btn.button_up.connect(func():
		hl.set_meta("hl_alpha", 0.0)
		hl.queue_redraw()
		if feedback_target != null and is_instance_valid(feedback_target):
			var base_s := float(feedback_target.get_meta("base_scale", 1.0))
			var tw := feedback_target.create_tween()
			tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
			tw.tween_property(feedback_target, "scale", Vector2(base_s, base_s), 0.07).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	)
	btn.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	btn.pressed.connect(func():
		_trigger_button_feedback(btn)
		if on_pressed.is_valid():
			on_pressed.call()
	)
	return btn


## Builds a complete popup shell using the exact extracted `popup_shell_blank.png` artwork
## (yellow bus on clouds, curved blue header ribbon, red 'X' close button, light-blue card well).
static func create_supplied_popup_shell(card_width: float, header_title: String, on_close: Callable) -> Dictionary:
	# Native shell ratio: 561 x 551 (~0.982 height/width)
	var card_height := roundf(card_width * (551.0 / 561.0))
	var wrapper := Control.new()
	wrapper.name = "ModalWrapper"
	wrapper.custom_minimum_size = Vector2(card_width, card_height)
	wrapper.size = Vector2(card_width, card_height)
	wrapper.pivot_offset = wrapper.size * 0.5
	wrapper.set_meta("base_scale", 1.0)
	wrapper.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var art := TextureRect.new()
	art.name = "PopupShellArt"
	art.texture = load_ui_texture(TEX_POPUP_SHELL)
	art.ignore_texture_size = true
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	art.set_anchors_preset(Control.PRESET_FULL_RECT)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrapper.add_child(art)

	# Curved blue ribbon title label centered over supplied header ribbon
	var hdr_lbl := Label.new()
	hdr_lbl.name = "HeaderLabel"
	hdr_lbl.text = header_title
	hdr_lbl.anchor_left = 0.21
	hdr_lbl.anchor_right = 0.78
	hdr_lbl.anchor_top = 0.165
	hdr_lbl.anchor_bottom = 0.295
	hdr_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hdr_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hdr_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fs := clampi(int(round(card_width * 0.068)), 18, 26)
	ClayStyle.apply_label_style(hdr_lbl, fs, Color.WHITE, NAVY_OUTLINE, 5, Color(0.02, 0.08, 0.22, 0.50), Vector2(0, 2), true)
	wrapper.add_child(hdr_lbl)

	# Interactive red 'X' close button over exact supplied circle
	var close_btn := create_hotspot_button("CloseButton", Rect2(0.825, 0.205, 0.995, 0.355), on_close, wrapper, true)
	wrapper.add_child(close_btn)

	# Interior content box positioned cleanly inside the light-blue well
	var content_vbox := VBoxContainer.new()
	content_vbox.name = "MainVBox"
	content_vbox.anchor_left = 0.115
	content_vbox.anchor_right = 0.885
	content_vbox.anchor_top = 0.365
	content_vbox.anchor_bottom = 0.915
	content_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	content_vbox.add_theme_constant_override("separation", 12)
	wrapper.add_child(content_vbox)

	return {"wrapper": wrapper, "vbox": content_vbox, "header_label": hdr_lbl, "close_button": close_btn}


## Builds clean Settings Toggle Row matched to supplied light-blue & royal-blue aesthetic.
static func create_matte_toggle_row(text: String, icon_kind: String, is_on: bool, on_toggle: Callable) -> Control:
	var row_wrapper := Control.new()
	row_wrapper.name = "%sRow" % text
	row_wrapper.process_mode = Node.PROCESS_MODE_ALWAYS
	row_wrapper.custom_minimum_size = Vector2(260, 48)
	row_wrapper.size = Vector2(260, 48)
	row_wrapper.size_flags_horizontal = Control.SIZE_SHRINK_CENTER

	var row_card := Panel.new()
	row_card.set_anchors_preset(Control.PRESET_FULL_RECT)
	row_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row_sb := _make_solid_sb(Color("D8E9FE"), 18.0)
	row_sb.border_width_left = 2
	row_sb.border_width_right = 2
	row_sb.border_width_top = 2
	row_sb.border_width_bottom = 3
	row_sb.border_color = Color("8BBDF8")
	row_card.add_theme_stylebox_override("panel", row_sb)
	row_wrapper.add_child(row_card)

	var hbox := HBoxContainer.new()
	hbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	hbox.offset_left = 12.0
	hbox.offset_right = -10.0
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_theme_constant_override("separation", 8)
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row_wrapper.add_child(hbox)

	var icon_box := Control.new()
	icon_box.custom_minimum_size = Vector2(28, 28)
	icon_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_box.draw.connect(func():
		draw_vector_icon(icon_box, icon_kind, icon_box.size * 0.5, 0.88)
	)
	hbox.add_child(icon_box)

	var label := Label.new()
	label.text = text
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ClayStyle.apply_label_style(label, 17, NAVY_OUTLINE, Color.TRANSPARENT, 0, Color.TRANSPARENT, Vector2.ZERO, true)
	hbox.add_child(label)

	var toggle_container := Control.new()
	toggle_container.name = "ToggleTrack"
	toggle_container.custom_minimum_size = Vector2(64, 34)
	toggle_container.size = Vector2(64, 34)
	toggle_container.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	toggle_container.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var track_off := Panel.new()
	track_off.name = "TrackOff"
	track_off.set_anchors_preset(Control.PRESET_FULL_RECT)
	track_off.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var off_sb := _make_solid_sb(Color("4D75AD"), 17.0)
	off_sb.border_width_left = 2
	off_sb.border_width_right = 2
	off_sb.border_width_top = 2
	off_sb.border_width_bottom = 3
	off_sb.border_color = ROYAL_BLUE_LIP
	track_off.add_theme_stylebox_override("panel", off_sb)
	toggle_container.add_child(track_off)

	var track_on := Panel.new()
	track_on.name = "TrackOn"
	track_on.set_anchors_preset(Control.PRESET_FULL_RECT)
	track_on.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var on_sb := _make_solid_sb(GREEN_MAIN, 17.0)
	on_sb.border_width_left = 2
	on_sb.border_width_right = 2
	on_sb.border_width_top = 2
	on_sb.border_width_bottom = 3
	on_sb.border_color = GREEN_LIP
	track_on.add_theme_stylebox_override("panel", on_sb)
	track_on.modulate.a = 1.0 if is_on else 0.0
	toggle_container.add_child(track_on)

	var knob_sz := 22.0
	var knob := Panel.new()
	knob.name = "Knob"
	knob.custom_minimum_size = Vector2(knob_sz, knob_sz)
	knob.size = Vector2(knob_sz, knob_sz)
	knob.pivot_offset = Vector2(knob_sz * 0.5, knob_sz * 0.5)
	knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var k_sb := _make_solid_sb(Color.WHITE, 11.0)
	k_sb.border_width_left = 1
	k_sb.border_width_right = 1
	k_sb.border_width_bottom = 2
	k_sb.border_color = Color("B8D6FA")
	knob.add_theme_stylebox_override("panel", k_sb)

	var x_off := 5.0
	var x_on := 64.0 - knob_sz - 5.0
	knob.position = Vector2(x_on if is_on else x_off, (34.0 - knob_sz) * 0.5 - 1.0)
	toggle_container.add_child(knob)
	hbox.add_child(toggle_container)

	# Full-row Button using ACTION_MODE_BUTTON_RELEASE prevents ScreenTouch+emulated MouseButton double-toggles on Android
	var hit_btn := Button.new()
	hit_btn.name = "ToggleHitButton"
	hit_btn.process_mode = Node.PROCESS_MODE_ALWAYS
	hit_btn.flat = true
	hit_btn.focus_mode = Control.FOCUS_NONE
	hit_btn.mouse_filter = Control.MOUSE_FILTER_STOP
	hit_btn.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	var empty_sb := StyleBoxEmpty.new()
	hit_btn.add_theme_stylebox_override("normal", empty_sb)
	hit_btn.add_theme_stylebox_override("hover", empty_sb)
	hit_btn.add_theme_stylebox_override("pressed", empty_sb)
	hit_btn.add_theme_stylebox_override("focus", empty_sb)
	hit_btn.set_anchors_preset(Control.PRESET_FULL_RECT)
	row_wrapper.add_child(hit_btn)

	var state := {"on": is_on}
	row_wrapper.set_meta("state", state)
	row_wrapper.set_meta("toggle_btn", hit_btn)
	hit_btn.pressed.connect(func():
		_trigger_button_feedback(hit_btn)
		state["on"] = not bool(state["on"])
		var target_x := x_on if state["on"] else x_off
		var target_alpha := 1.0 if state["on"] else 0.0
		var tw := toggle_container.create_tween()
		tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		tw.set_parallel(true)
		tw.tween_property(knob, "position:x", target_x, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(track_on, "modulate:a", target_alpha, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		if on_toggle.is_valid():
			on_toggle.call(state["on"])
	)
	return row_wrapper
