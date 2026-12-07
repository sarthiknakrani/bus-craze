class_name PremiumPopup
extends RefCounted

## Reusable Premium Matte 3D UI builder and animation toolkit.
## Composes separated layered components from res://assets/ui/premium_3d/
## with independent interactive TextureButtons, dynamic typography, and
## consistent physical press/release feedback.

const ASSET_ROOT := "res://assets/ui/premium_3d/"

# Common popup architecture
const TEX_POPUP_PANEL := ASSET_ROOT + "common/popup_panel.png"
const TEX_POPUP_HEADER := ASSET_ROOT + "common/popup_header.png"
const TEX_YELLOW_BUS := ASSET_ROOT + "common/yellow_bus.png"
const TEX_CLOUDS := ASSET_ROOT + "common/clouds.png"
const TEX_BTN_CLOSE := ASSET_ROOT + "common/btn_close.png"

# Home HUD assets
const TEX_COIN_COUNTER_BASE := ASSET_ROOT + "home/coin_counter_base.png"
const TEX_COIN_ICON := ASSET_ROOT + "home/coin_icon.png"
const TEX_BTN_ADD_COINS := ASSET_ROOT + "home/btn_add_coins.png"
const TEX_BTN_SETTINGS := ASSET_ROOT + "home/btn_settings.png"
const TEX_BTN_SHOP := ASSET_ROOT + "buttons/btn_shop.png"

# Gameplay HUD assets
const TEX_BTN_RESTART := ASSET_ROOT + "gameplay/btn_restart.png"
const TEX_BTN_PAUSE := ASSET_ROOT + "gameplay/btn_pause.png"
const TEX_BTN_BOOSTER_BASE := ASSET_ROOT + "gameplay/btn_booster_blue_base.png"
const TEX_BTN_BOOSTER_VIP := ASSET_ROOT + "gameplay/supplied_boosters/VIP_clean.png"
const TEX_BTN_BOOSTER_ARRANGE := ASSET_ROOT + "gameplay/supplied_boosters/Arrange_clean.png"
const TEX_BTN_BOOSTER_SHUFFLE := ASSET_ROOT + "gameplay/supplied_boosters/Jumble_clean.png"
const TEX_ICON_BOOSTER_VIP := ASSET_ROOT + "gameplay/supplied_boosters/icon_1_vip.png"
const TEX_ICON_BOOSTER_ARRANGE := ASSET_ROOT + "gameplay/supplied_boosters/icon_2_arrange.png"
const TEX_ICON_BOOSTER_JUMBLE := ASSET_ROOT + "gameplay/supplied_boosters/icon_3_jumble.png"

# Settings assets
const TEX_ICON_SOUND := ASSET_ROOT + "settings/icon_sound.png"
const TEX_ICON_MUSIC := ASSET_ROOT + "settings/icon_music.png"
const TEX_ICON_VIBRATION := ASSET_ROOT + "settings/icon_vibration.png"
const TEX_SETTINGS_ROW := ASSET_ROOT + "settings/settings_row.png"
const TEX_TOGGLE_ON_BASE := ASSET_ROOT + "settings/toggle_on_base.png"
const TEX_TOGGLE_OFF_BASE := ASSET_ROOT + "settings/toggle_off_base.png"
const TEX_TOGGLE_KNOB := ASSET_ROOT + "settings/toggle_knob.png"

# Independent action button assets
const TEX_BTN_YES := ASSET_ROOT + "buttons/btn_yes.png"
const TEX_BTN_PILL_BLUE_BLANK := ASSET_ROOT + "buttons/btn_pill_blue_blank.png"
const TEX_BTN_PILL_GREEN_BLANK := ASSET_ROOT + "buttons/btn_pill_green_blank.png"
const TEX_BTN_PILL_MUTED_BLANK := ASSET_ROOT + "buttons/btn_pill_muted_blank.png"
const TEX_BTN_NO := ASSET_ROOT + "buttons/btn_no.png"
const TEX_BTN_HOME := ASSET_ROOT + "buttons/btn_home.png"
const TEX_BTN_RESUME := ASSET_ROOT + "buttons/btn_resume.png"
const TEX_BTN_CANCEL := ASSET_ROOT + "buttons/btn_cancel.png"
const TEX_BTN_UNLOCK := ASSET_ROOT + "buttons/btn_unlock.png"
const TEX_BTN_RETRY := ASSET_ROOT + "buttons/btn_retry.png"
const TEX_BTN_PLAY_NOW := ASSET_ROOT + "buttons/btn_play_now.png"
const TEX_BTN_NEXT_LEVEL := ASSET_ROOT + "buttons/btn_next_level.png"

# Central popup illustrations
const TEX_COIN_STACK := ASSET_ROOT + "illustrations/coin_stack.png"
const TEX_PAUSE_ILLUSTRATION := ASSET_ROOT + "illustrations/pause_illustration.png"
const TEX_RESTART_ILLUSTRATION := ASSET_ROOT + "illustrations/restart_illustration.png"
const TEX_NO_SPACE_BUSES := ASSET_ROOT + "illustrations/no_space_buses.png"
const TEX_WARNING_ICON := ASSET_ROOT + "illustrations/warning_icon.png"

const COL_NAVY_TEXT := Color("0D264A")
const COL_RED_WARN := Color("B61E24")
const COL_GOLD_REWARD := Color("FFC928")

static var _tex_cache: Dictionary = {}
static var _sparkle_tex: ImageTexture = null


static func load_tex(path: String) -> Texture2D:
	if _tex_cache.has(path):
		return _tex_cache[path] as Texture2D
	if not ResourceLoader.exists(path):
		return null
	var loaded := ResourceLoader.load(path) as Texture2D
	if loaded != null:
		_tex_cache[path] = loaded
	return loaded


static func make_tex_rect(tex_path: String, size_px: Vector2, node_name: String = "Art") -> TextureRect:
	var rect := TextureRect.new()
	rect.name = node_name
	rect.texture = load_tex(tex_path)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	rect.custom_minimum_size = size_px
	rect.size = size_px
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.process_mode = Node.PROCESS_MODE_ALWAYS
	return rect


static func _play_click_feedback() -> void:
	var ml := Engine.get_main_loop()
	var st := ml as SceneTree
	if st == null or st.root == null:
		return
	var sm := st.root.get_node_or_null("SettingsManager")
	if sm != null and sm.has_method("play_ui_click"):
		sm.play_ui_click()
	var gc := st.root.get_node_or_null("GameController")
	if gc != null and gc.has_method("haptic_light"):
		gc.haptic_light()


static func set_button_disabled(btn: TextureButton, is_disabled: bool) -> void:
	if not is_instance_valid(btn):
		return
	btn.disabled = is_disabled
	if btn.has_meta("_press_tw"):
		var prev := btn.get_meta("_press_tw") as Tween
		if prev != null and prev.is_valid():
			prev.kill()
	btn.scale = Vector2.ONE
	var vis := btn.get_node_or_null("VisualWrap") as Control
	if is_instance_valid(vis):
		vis.scale = Vector2.ONE
	btn.modulate = Color(0.68, 0.72, 0.78, 0.82) if is_disabled else Color.WHITE


static func _get_press_visual_target(btn: TextureButton) -> Control:
	var vis := btn.get_node_or_null("VisualWrap") as Control
	return vis if is_instance_valid(vis) else btn


static func _animate_button_press(btn: TextureButton) -> void:
	if not is_instance_valid(btn) or btn.disabled:
		return
	if btn.has_meta("_press_tw"):
		var prev := btn.get_meta("_press_tw") as Tween
		if prev != null and prev.is_valid():
			prev.kill()
	var target := _get_press_visual_target(btn)
	target.pivot_offset = target.size * 0.5
	var press_sc := float(btn.get_meta("_press_scale", 0.94))
	var press_dur := float(btn.get_meta("_press_dur", 0.05))
	var tw := btn.create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(target, "scale", Vector2(press_sc, press_sc), press_dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	btn.set_meta("_press_tw", tw)


static func _animate_button_release(btn: TextureButton) -> void:
	if not is_instance_valid(btn):
		return
	if btn.has_meta("_press_tw"):
		var prev := btn.get_meta("_press_tw") as Tween
		if prev != null and prev.is_valid():
			prev.kill()
	var target := _get_press_visual_target(btn)
	target.pivot_offset = target.size * 0.5
	var target_col := Color(0.68, 0.72, 0.78, 0.82) if btn.disabled else Color.WHITE
	var rel_dur := float(btn.get_meta("_release_dur", 0.07))
	var tw := btn.create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.set_parallel(true)
	tw.tween_property(target, "scale", Vector2.ONE, rel_dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(btn, "modulate", target_col, rel_dur)
	btn.set_meta("_press_tw", tw)


## Creates an independent TextureButton with non-shrinking sharp hitbox,
## simple push-back visual feedback on child VisualWrap, click audio, and ACTION_MODE_BUTTON_RELEASE safety.
static func create_texture_button(
	tex_path: String,
	target_size: Vector2,
	on_pressed: Callable = Callable(),
	node_name: String = "ActionButton",
	options: Dictionary = {}
) -> TextureButton:
	var btn := TextureButton.new()
	btn.name = node_name
	var tex := load_tex(tex_path)
	btn.texture_normal = tex
	btn.self_modulate = Color(1.0, 1.0, 1.0, 0.0)
	btn.ignore_texture_size = true
	btn.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	btn.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	btn.custom_minimum_size = target_size
	btn.size = target_size
	btn.pivot_offset = target_size * 0.5
	btn.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_filter = Control.MOUSE_FILTER_STOP
	btn.process_mode = Node.PROCESS_MODE_ALWAYS
	btn.set_meta("_base_y", 0.0)
	if options.has("press_scale"):
		btn.set_meta("_press_scale", float(options["press_scale"]))
	if options.has("press_dur"):
		btn.set_meta("_press_dur", float(options["press_dur"]))
	if options.has("release_dur"):
		btn.set_meta("_release_dur", float(options["release_dur"]))

	var vis_wrap := Control.new()
	vis_wrap.name = "VisualWrap"
	vis_wrap.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vis_wrap.pivot_offset = target_size * 0.5
	vis_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vis_wrap.process_mode = Node.PROCESS_MODE_ALWAYS
	btn.add_child(vis_wrap)

	var art := TextureRect.new()
	art.name = "ButtonArt"
	art.texture = tex
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.process_mode = Node.PROCESS_MODE_ALWAYS
	vis_wrap.add_child(art)

	btn.resized.connect(func():
		btn.pivot_offset = btn.size * 0.5
		if is_instance_valid(vis_wrap):
			vis_wrap.pivot_offset = btn.size * 0.5
	)

	btn.button_down.connect(func():
		_animate_button_press(btn)
	)
	btn.button_up.connect(func():
		_animate_button_release(btn)
	)
	btn.mouse_exited.connect(func():
		var t := _get_press_visual_target(btn)
		if not btn.button_pressed and t.scale != Vector2.ONE:
			_animate_button_release(btn)
	)
	btn.pressed.connect(func():
		if btn.disabled:
			return
		_play_click_feedback()
		if on_pressed.is_valid():
			on_pressed.call()
	)
	return btn


## Wraps an independent TextureButton inside a non-animating fixed slot Control
## so HBoxContainer / VBoxContainer layouts never suppress the button's +3px press depth.
static func create_slotted_button(
	tex_path: String,
	target_size: Vector2,
	on_pressed: Callable = Callable(),
	node_name: String = "ActionButton",
	anim_opts: Dictionary = {}
) -> Dictionary:
	var slot := Control.new()
	slot.name = node_name + "Slot"
	slot.custom_minimum_size = target_size
	slot.size = target_size
	slot.mouse_filter = Control.MOUSE_FILTER_PASS
	slot.process_mode = Node.PROCESS_MODE_ALWAYS

	var btn := create_texture_button(tex_path, target_size, on_pressed, node_name, anim_opts)
	btn.position = Vector2.ZERO
	btn.set_meta("_base_y", 0.0)
	slot.add_child(btn)
	return {"slot": slot, "button": btn}


## Independent animated Settings toggle row using NinePatchRect on settings_row.png,
## icon, label, toggle_off_base, toggle_on_base, and smooth 150ms animated toggle_knob.
static func create_toggle_row(
	title_text: String,
	icon_path: String,
	initial_on: bool,
	on_toggle: Callable,
	row_size: Vector2 = Vector2(304.0, 52.0)
) -> Control:
	var row := Control.new()
	row.name = title_text + "Row"
	row.custom_minimum_size = row_size
	row.size = row_size
	row.mouse_filter = Control.MOUSE_FILTER_STOP
	row.process_mode = Node.PROCESS_MODE_ALWAYS

	var row_bg := make_tex_rect(TEX_SETTINGS_ROW, row_size, "RowBg")
	row_bg.stretch_mode = TextureRect.STRETCH_SCALE
	row_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.add_child(row_bg)

	var icon_sz := clampf(row_size.y * 0.58, 24.0, 32.0)
	var icon_x := 16.0
	var icon := make_tex_rect(icon_path, Vector2(icon_sz, icon_sz), title_text + "Icon")
	icon.position = Vector2(icon_x, (row_size.y - icon_sz) * 0.5)
	row.add_child(icon)

	var track_h := clampf(row_size.y * 0.72, 34.0, 40.0)
	var track_w := roundf(track_h * (344.0 / 186.0))
	var lbl := Label.new()
	lbl.name = "Label"
	lbl.text = title_text
	lbl.position = Vector2(icon_x + icon_sz + 12.0, -1.0)
	lbl.size = Vector2(maxf(80.0, row_size.x - track_w - 28.0 - (icon_x + icon_sz)), row_size.y)
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ClayStyle.apply_label_style(lbl, 20, COL_NAVY_TEXT, Color.TRANSPARENT, 0, Color(1, 1, 1, 0.35), Vector2(0, 1), true)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(lbl)

	var switch_wrap := Control.new()
	switch_wrap.name = "ToggleSwitch"
	switch_wrap.size = Vector2(track_w, track_h)
	switch_wrap.position = Vector2(row_size.x - track_w - 10.0, (row_size.y - track_h) * 0.5)
	switch_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(switch_wrap)

	var off_base := make_tex_rect(TEX_TOGGLE_OFF_BASE, Vector2(track_w, track_h), "ToggleOffBase")
	off_base.stretch_mode = TextureRect.STRETCH_SCALE
	switch_wrap.add_child(off_base)

	var on_base := make_tex_rect(TEX_TOGGLE_ON_BASE, Vector2(track_w, track_h), "ToggleOnBase")
	on_base.stretch_mode = TextureRect.STRETCH_SCALE
	on_base.position = Vector2.ZERO
	on_base.modulate.a = 1.0 if initial_on else 0.0
	switch_wrap.add_child(on_base)

	var knob_sz := roundf(track_h * 0.70)
	var knob_y := (track_h - knob_sz) * 0.5 - 0.5
	var x_off := track_h * 0.14
	var x_on := track_w - knob_sz - track_h * 0.14

	var knob := make_tex_rect(TEX_TOGGLE_KNOB, Vector2(knob_sz, knob_sz), "ToggleKnob")
	knob.position = Vector2(x_on if initial_on else x_off, knob_y)
	knob.pivot_offset = Vector2(knob_sz, knob_sz) * 0.5
	switch_wrap.add_child(knob)

	var hit_btn := Button.new()
	hit_btn.name = "ToggleHitButton"
	hit_btn.flat = true
	hit_btn.focus_mode = Control.FOCUS_NONE
	hit_btn.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	hit_btn.mouse_filter = Control.MOUSE_FILTER_STOP
	hit_btn.process_mode = Node.PROCESS_MODE_ALWAYS
	hit_btn.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hit_btn.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	hit_btn.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	hit_btn.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	hit_btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	hit_btn.add_theme_stylebox_override("disabled", StyleBoxEmpty.new())
	row.add_child(hit_btn)

	var state := {"on": initial_on, "tween": null}
	row.set_meta("toggle_btn", hit_btn)
	row.set_meta("knob", knob)
	row.set_meta("is_on", initial_on)

	var apply_state := func(new_on: bool, animate: bool) -> void:
		state["on"] = new_on
		row.set_meta("is_on", new_on)
		if state["tween"] is Tween and (state["tween"] as Tween).is_valid():
			(state["tween"] as Tween).kill()
		var target_x := x_on if new_on else x_off
		var target_a := 1.0 if new_on else 0.0
		if not animate or not row.is_inside_tree():
			knob.position.x = target_x
			knob.scale = Vector2.ONE
			on_base.modulate.a = target_a
			return
		var tw := row.create_tween()
		tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		tw.set_parallel(true)
		tw.tween_property(knob, "position:x", target_x, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(on_base, "modulate:a", target_a, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		state["tween"] = tw

	row.set_meta("apply_toggle_state", apply_state)
	hit_btn.pressed.connect(func():
		var next_on := not bool(state["on"])
		apply_state.call(next_on, true)
		_play_click_feedback()
		if on_toggle.is_valid():
			on_toggle.call(next_on)
	)
	return row


## Shared persistent settings controls for both home and in-game settings.
static func add_settings_rows(container: VBoxContainer, manager: Node, row_size: Vector2) -> void:
	for config in [
		["Sound", TEX_ICON_SOUND, "sound_enabled", "set_sound"],
		["Music", TEX_ICON_MUSIC, "music_enabled", "set_music"],
		["Vibration", TEX_ICON_VIBRATION, "haptics_enabled", "set_haptics"]
	]:
		var getter: String = config[2]
		var setter: String = config[3]
		var enabled: bool = manager.call(getter) if is_instance_valid(manager) and manager.has_method(getter) else true
		var row := create_toggle_row(config[0], config[1], enabled, func(on: bool):
			if is_instance_valid(manager) and manager.has_method(setter):
				manager.call(setter, on)
		, row_size)
		row.set_meta("settings_getter", getter)
		container.add_child(row)


static func sync_settings_rows(container: Control, manager: Node) -> void:
	if not is_instance_valid(container) or not is_instance_valid(manager):
		return
	for row in container.get_children():
		if row.has_meta("settings_getter") and row.has_meta("apply_toggle_state"):
			var getter: String = row.get_meta("settings_getter")
			var apply_state: Callable = row.get_meta("apply_toggle_state")
			if manager.has_method(getter) and apply_state.is_valid():
				apply_state.call(bool(manager.call(getter)), false)


static func _get_responsive_panel_width(panel_aspect: float = 0.780) -> float:
	var ml := Engine.get_main_loop()
	var st := ml as SceneTree
	if st != null and st.root != null:
		var vp := st.root.get_visible_rect().size
		if vp.x > 0.0 and vp.y > 0.0:
			var max_w_for_h := (vp.y * 0.88) / maxf(0.4, panel_aspect + 0.34)
			return clampf(minf(minf(vp.x * 0.905, vp.y * 0.46), max_w_for_h), 280.0, 386.0)
	return 352.0


static func compute_pair_button_size(content_w: float, sep: float = 10.0, btn_aspect: float = 132.0 / 319.0) -> Vector2:
	var max_w := floorf((content_w - sep - 2.0) * 0.5)
	var bw := clampf(max_w, 108.0, 146.0)
	var bh := clampf(roundf(bw * btn_aspect), 46.0, 60.0)
	return Vector2(bw, bh)


## Builds the standard separated Premium 3D Popup hierarchy (clean single card, NO bus crown):
## DimOverlay + PopupContainer (Background, Content, HeaderGroup, CloseButton).
## Returns handles so every popup can customize Title & Content cleanly and animate open/close.
static func build_popup(
	root_name: String,
	title_text: String,
	on_close: Callable,
	options: Dictionary = {}
) -> Dictionary:
	var layer := Control.new()
	layer.name = root_name
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	layer.z_index = int(options.get("z_index", 140))

	var dim := ColorRect.new()
	dim.name = "DimOverlay"
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.03, 0.07, 0.16, 0.58)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.process_mode = Node.PROCESS_MODE_ALWAYS
	dim.modulate.a = 0.0
	layer.add_child(dim)

	var panel_aspect := float(options.get("panel_aspect", 0.780))
	var panel_w := float(options.get("panel_width", _get_responsive_panel_width(panel_aspect)))
	var panel_h := panel_w * panel_aspect
	var s := panel_w / 773.0
	var sc := panel_w / 352.0

	var header_w := maxf(540.0 * s, float(options.get("min_header_width", 244.0)))
	var header_h := header_w * (135.0 / 541.0)
	var close_sz := maxf(46.0, 106.0 * s)

	var header_lift := header_h * 0.52
	var crown_h := ceilf(header_lift + 4.0 * s)
	var box_w := panel_w
	var box_h := crown_h + panel_h
	var y_bias := 0.0

	var popup_box := Control.new()
	popup_box.name = "PopupContainer"
	popup_box.anchor_left = 0.5
	popup_box.anchor_top = 0.5
	popup_box.anchor_right = 0.5
	popup_box.anchor_bottom = 0.5
	popup_box.offset_left = -box_w * 0.5
	popup_box.offset_right = box_w * 0.5
	popup_box.offset_top = -box_h * 0.5 - y_bias
	popup_box.offset_bottom = box_h * 0.5 - y_bias
	popup_box.pivot_offset = Vector2(box_w, box_h) * 0.5
	popup_box.scale = Vector2(0.92, 0.92)
	popup_box.modulate.a = 0.0
	popup_box.mouse_filter = Control.MOUSE_FILTER_PASS
	popup_box.process_mode = Node.PROCESS_MODE_ALWAYS
	layer.add_child(popup_box)

	var header_y := crown_h - header_lift

	# 1. Single clean 9-sliced ice-blue card (ZERO bus crown, ZERO double inner borders)
	var bg_s := panel_w / 797.0
	var bg := NinePatchRect.new()
	bg.name = "Background"
	bg.texture = load_tex(TEX_POPUP_PANEL)
	bg.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	bg.patch_margin_left = 148
	bg.patch_margin_top = 148
	bg.patch_margin_right = 148
	bg.patch_margin_bottom = 148
	bg.axis_stretch_horizontal = NinePatchRect.AXIS_STRETCH_MODE_STRETCH
	bg.axis_stretch_vertical = NinePatchRect.AXIS_STRETCH_MODE_STRETCH
	bg.size = Vector2(797.0, panel_h / maxf(bg_s, 0.01))
	bg.scale = Vector2(bg_s, bg_s)
	bg.position = Vector2(0.0, crown_h)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.process_mode = Node.PROCESS_MODE_ALWAYS
	popup_box.add_child(bg)

	# 2. Symmetrical safe interior Content bounds strictly inside the single azure border
	# (popup_panel.png bottom azure lip is ~50px / ~22px scaled, so keep 32px*sc / 68px*bg_s bottom inset)
	var pad_x := 24.0 * sc
	var content_top := header_y + header_h + 8.0 * sc
	var content_bot := crown_h + panel_h - maxf(32.0 * sc, 68.0 * bg_s)
	var content := Control.new()
	content.name = "Content"
	content.position = Vector2(pad_x, content_top)
	content.size = Vector2(panel_w - pad_x * 2.0, content_bot - content_top)
	content.mouse_filter = Control.MOUSE_FILTER_PASS
	content.process_mode = Node.PROCESS_MODE_ALWAYS
	popup_box.add_child(content)

	# 3. Curved Plump Blue Header Panel + Crisp Raised White Title (NO bus atop header)
	var header_group := Control.new()
	header_group.name = "HeaderGroup"
	header_group.position = Vector2((panel_w - header_w) * 0.5, header_y)
	header_group.size = Vector2(header_w, header_h)
	header_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	popup_box.add_child(header_group)

	var header_art := make_tex_rect(TEX_POPUP_HEADER, Vector2(header_w, header_h), "Header")
	header_art.stretch_mode = TextureRect.STRETCH_SCALE
	header_art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	header_group.add_child(header_art)

	var title_font_sz := int(options.get("title_font_size", 30 if title_text.length() <= 10 else 26))
	var title_lbl := Label.new()
	title_lbl.name = "Title"
	title_lbl.text = title_text
	title_lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	title_lbl.offset_top = -4.0
	title_lbl.offset_bottom = 0.0
	title_lbl.offset_left = 14.0
	title_lbl.offset_right = -14.0
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ClayStyle.apply_label_style(
		title_lbl,
		title_font_sz,
		Color.WHITE,
		Color("0D2F64"),
		3,
		Color(0.02, 0.08, 0.24, 0.58),
		Vector2(0, 3),
		true
	)
	header_group.add_child(title_lbl)

	# 4. Independent Red Close Button overlapping top-right cyan rim snugly
	var close_btn := create_texture_button(TEX_BTN_CLOSE, Vector2(close_sz, close_sz), on_close, "CloseButton")
	var close_pos := Vector2(panel_w - close_sz * 0.96, crown_h - close_sz * 0.24)
	close_btn.position = close_pos
	close_btn.set_meta("_base_y", close_pos.y)
	popup_box.add_child(close_btn)

	return {
		"root": layer,
		"dim": dim,
		"popup_container": popup_box,
		"clouds": null,
		"bus": null,
		"background": bg,
		"content": content,
		"content_size": content.size,
		"header": header_art,
		"title_label": title_lbl,
		"close_button": close_btn,
		"panel_width": panel_w,
		"panel_height": panel_h,
	}


static func animate_open(popup_handles: Dictionary) -> void:
	var dim := popup_handles.get("dim") as Control
	var box := popup_handles.get("popup_container") as Control
	if not is_instance_valid(box):
		return
	if box.has_meta("_open_tw"):
		var prev := box.get_meta("_open_tw") as Tween
		if prev != null and prev.is_valid():
			prev.kill()
	box.scale = Vector2(0.90, 0.90)
	box.modulate.a = 0.0
	if is_instance_valid(dim):
		dim.modulate.a = 0.0
	if not box.is_inside_tree():
		box.scale = Vector2.ONE
		box.modulate.a = 1.0
		if is_instance_valid(dim):
			dim.modulate.a = 1.0
		return
	var tw := box.create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.set_parallel(true)
	if is_instance_valid(dim):
		tw.tween_property(dim, "modulate:a", 1.0, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(box, "modulate:a", 1.0, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(box, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	box.set_meta("_open_tw", tw)


static func animate_close(popup_handles: Dictionary, on_finished: Callable = Callable()) -> void:
	var root := popup_handles.get("root") as Control
	var dim := popup_handles.get("dim") as Control
	var box := popup_handles.get("popup_container") as Control
	if not is_instance_valid(root):
		return
	if root.has_meta("_closing") and bool(root.get_meta("_closing")):
		return
	root.set_meta("_closing", true)
	if not is_instance_valid(box) or not box.is_inside_tree():
		if on_finished.is_valid():
			on_finished.call()
		else:
			root.queue_free()
		return
	if box.has_meta("_open_tw"):
		var prev := box.get_meta("_open_tw") as Tween
		if prev != null and prev.is_valid():
			prev.kill()
	var tw := box.create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_interval(0.05)
	if is_instance_valid(dim):
		tw.tween_property(dim, "modulate:a", 0.0, 0.11).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(box, "modulate:a", 0.0, 0.11).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	else:
		tw.tween_property(box, "modulate:a", 0.0, 0.11).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func():
		if on_finished.is_valid():
			on_finished.call()
		elif is_instance_valid(root):
			root.queue_free()
	)


static func _get_sparkle_texture() -> ImageTexture:
	if _sparkle_tex != null:
		return _sparkle_tex
	var sz := 24
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var c := float(sz - 1) * 0.5
	for y in sz:
		for x in sz:
			var dx := (float(x) - c) / c
			var dy := (float(y) - c) / c
			var d := sqrt(dx * dx + dy * dy)
			var star := clampf(1.0 - maxf(absf(dx) * 2.2, absf(dy) * 0.45), 0.0, 1.0) + clampf(1.0 - maxf(absf(dy) * 2.2, absf(dx) * 0.45), 0.0, 1.0)
			var glow := clampf(1.0 - d, 0.0, 1.0)
			glow = glow * glow
			var a := clampf(glow * 0.72 + star * 0.45 * clampf(1.0 - d * 0.85, 0.0, 1.0), 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 0.94, 0.56, a))
	_sparkle_tex = ImageTexture.create_from_image(img)
	return _sparkle_tex

## Shared Claim / level reward effect. Purely visual: callers own currency writes.
## The layer belongs to the supplied parent, so leaving gameplay cancels its tweens.
static func play_coin_collection(parent: Node, start_pos: Vector2, target_pos: Vector2, amount: int, target_getter: Callable, on_arrival: Callable, on_finished: Callable) -> CanvasLayer:
	var fx_layer := CanvasLayer.new()
	fx_layer.name = "CoinCollectionFX"
	fx_layer.layer = 125
	fx_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	parent.add_child(fx_layer)

	var fx_root := Control.new()
	fx_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fx_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fx_layer.add_child(fx_root)

	var sparkle_tex := _get_sparkle_texture()
	var coin_tex := PremiumPopup.load_tex(PremiumPopup.TEX_COIN_ICON)

	# 1. Golden Origin Ring + Burst Sparkles + Floating "+50" Pop
	var burst_ring := TextureRect.new()
	burst_ring.texture = sparkle_tex
	burst_ring.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	burst_ring.stretch_mode = TextureRect.STRETCH_SCALE
	burst_ring.custom_minimum_size = Vector2(56, 56)
	burst_ring.size = Vector2(56, 56)
	burst_ring.pivot_offset = Vector2(28, 28)
	burst_ring.global_position = start_pos - Vector2(28, 28)
	burst_ring.scale = Vector2(0.35, 0.35)
	burst_ring.modulate = Color(1.0, 0.92, 0.45, 0.92)
	burst_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fx_root.add_child(burst_ring)
	var ring_tw := fx_root.create_tween()
	ring_tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	ring_tw.tween_property(burst_ring, "scale", Vector2(2.2, 2.2), 0.32).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	ring_tw.parallel().tween_property(burst_ring, "modulate:a", 0.0, 0.32).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	ring_tw.tween_callback(func():
		if is_instance_valid(burst_ring):
			burst_ring.queue_free()
	)

	var pop_lbl := Label.new()
	pop_lbl.text = "+%d" % amount
	pop_lbl.custom_minimum_size = Vector2(72, 28)
	pop_lbl.size = Vector2(72, 28)
	pop_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pop_lbl.global_position = start_pos - Vector2(36, 20)
	pop_lbl.scale = Vector2(0.5, 0.5)
	pop_lbl.pivot_offset = Vector2(36, 14)
	pop_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ClayStyle.apply_label_style(pop_lbl, 20, Color("FFE14D"), Color("072759"), 4, Color(0, 0, 0, 0.32), Vector2(0, 1.5), true)
	fx_root.add_child(pop_lbl)
	var lbl_tw := fx_root.create_tween()
	lbl_tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	lbl_tw.tween_property(pop_lbl, "scale", Vector2(1.12, 1.12), 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	lbl_tw.parallel().tween_property(pop_lbl, "global_position:y", start_pos.y - 46.0, 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	lbl_tw.tween_property(pop_lbl, "scale", Vector2.ONE, 0.08)
	lbl_tw.parallel().tween_property(pop_lbl, "modulate:a", 0.0, 0.32).set_delay(0.18)

	# 2. Creative Staggered Bus-Coin Ribbon -> Coin Collector
	var total_coins := 10
	var coin_sz := Vector2(30, 30)
	var set_mgr := parent.get_tree().root.get_node_or_null("SettingsManager")
	var arrived := [0]
	for i in range(total_coins):
		var delay := float(i) * 0.045
		var coin_tw := fx_root.create_tween()
		coin_tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		coin_tw.tween_interval(delay)
		coin_tw.tween_callback(func():
			if not is_instance_valid(fx_root):
				return
			var coin := TextureRect.new()
			coin.texture = coin_tex
			coin.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			coin.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			coin.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			coin.custom_minimum_size = coin_sz
			coin.size = coin_sz
			coin.pivot_offset = coin_sz * 0.5
			coin.mouse_filter = Control.MOUSE_FILTER_IGNORE
			coin.global_position = start_pos - coin_sz * 0.5
			coin.scale = Vector2(0.25, 0.25)
			fx_root.add_child(coin)

			var ang := (float(i) / float(total_coins)) * TAU + randf_range(-0.32, 0.32)
			var scatter := Vector2(cos(ang) * randf_range(16.0, 30.0), sin(ang) * randf_range(10.0, 20.0))
			var p0 := start_pos + scatter

			# Stage A: Crisp spring burst from Claim button
			var pop_tw := fx_root.create_tween()
			pop_tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
			pop_tw.tween_property(coin, "global_position", p0 - coin_sz * 0.5, 0.13).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			pop_tw.parallel().tween_property(coin, "scale", Vector2(1.06, 1.06), 0.13).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

			# Stage B: Graceful arched flight with 3D coin tumble & sparkle dust
			var live_target: Vector2 = target_getter.call() if target_getter.is_valid() else target_pos
			var mid := (p0 + live_target) * 0.5
			var seg_dir := (live_target - p0).normalized()
			var perp := Vector2(-seg_dir.y, seg_dir.x)
			var curve_side := 1.0 if (i % 2 == 0) else -0.75
			var ctrl := mid + perp * randf_range(44.0, 88.0) * curve_side
			var spark_spawned := [0]

			pop_tw.tween_method(func(t: float):
				if not is_instance_valid(coin):
					return
				var inv := 1.0 - t
				var current_target: Vector2 = target_getter.call() if target_getter.is_valid() else live_target
				var pos := inv * inv * p0 + 2.0 * inv * t * ctrl + t * t * current_target
				coin.global_position = pos - coin_sz * 0.5
				var arc_s := lerpf(1.04, 0.88, t) + sin(t * PI) * 0.28
				var spin_x := 0.72 + 0.28 * cos(t * TAU * 1.5 + float(i) * 0.6)
				coin.scale = Vector2(arc_s * spin_x, arc_s)
				coin.rotation = sin(t * PI) * 0.26 * curve_side
				if (spark_spawned[0] == 0 and t >= 0.28) or (spark_spawned[0] == 1 and t >= 0.62):
					spark_spawned[0] += 1
					var sp := TextureRect.new()
					sp.texture = sparkle_tex
					sp.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
					sp.stretch_mode = TextureRect.STRETCH_SCALE
					sp.size = Vector2(16, 16)
					sp.pivot_offset = Vector2(8, 8)
					sp.global_position = pos - Vector2(8, 8)
					sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
					fx_root.add_child(sp)
					var stw := fx_root.create_tween()
					stw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
					stw.tween_property(sp, "scale", Vector2(0.15, 0.15), 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
					stw.parallel().tween_property(sp, "modulate:a", 0.0, 0.24)
					stw.tween_callback(func():
						if is_instance_valid(sp):
							sp.queue_free()
					)
			, 0.0, 1.0, 0.48).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)

			# Stage C: Collector impact pulse + rolling balance update
			pop_tw.tween_callback(func():
				if is_instance_valid(coin):
					coin.queue_free()
				var hit_pos: Vector2 = target_getter.call() if target_getter.is_valid() else target_pos
				var flash := TextureRect.new()
				flash.texture = sparkle_tex
				flash.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				flash.stretch_mode = TextureRect.STRETCH_SCALE
				flash.size = Vector2(36, 36)
				flash.pivot_offset = Vector2(18, 18)
				flash.global_position = hit_pos - Vector2(18, 18)
				flash.scale = Vector2(0.45, 0.45)
				flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
				fx_root.add_child(flash)
				var ftw := fx_root.create_tween()
				ftw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
				ftw.tween_property(flash, "scale", Vector2(1.45, 1.45), 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
				ftw.parallel().tween_property(flash, "modulate:a", 0.0, 0.18)
				ftw.tween_callback(func():
					if is_instance_valid(flash):
						flash.queue_free()
				)
				if i % 2 == 0 and set_mgr != null and set_mgr.has_method("play_sfx"):
					set_mgr.play_sfx("ui_click")
				arrived[0] += 1
				if on_arrival.is_valid():
					on_arrival.call(arrived[0], total_coins)
			)
		)

	var end_tw := fx_layer.create_tween()
	end_tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	end_tw.tween_interval(1.12)
	end_tw.tween_callback(func():
		if on_finished.is_valid():
			on_finished.call()
		if is_instance_valid(fx_layer):
			fx_layer.queue_free()
	)
	return fx_layer
