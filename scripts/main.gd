extends Node

## Home Screen Controller for "Bus Party" using exact supplied UI assets:
## - Top-left: Supplied Coin Counter (`coin_bar_clean.png` + live balance + interactive '+')
## - Top-right: Supplied Settings Button (`settings_button.png`)
## - Bottom-center: Supplied Play Button (`play_button.png`)
## - Center: Spacious unobstructed 3D globe backdrop (`NO BUS PARTY title/logo`, `NO level containers`)
## - Settings Popup: Matched supplied royal-blue popup shell (`popup_shell_blank.png`) + haptics toggle

const BG_COLOR := Color("1477C2")
const ClayStyle := preload("res://scripts/ui/style_helpers.gd")
const CoinCounterHUDClass := preload("res://scripts/ui/coin_counter_hud.gd")
const LoadingScreenClass := preload("res://scripts/ui/loading_screen.gd")
const MatteBluePlayButton := preload("res://scripts/ui/matte_blue_play_button.gd")
const HomeBackgroundViewClass := preload("res://scripts/ui/home_background_view.gd")
const UiControls := preload("res://scripts/ui/matte_ui_controls.gd")
const ShopPopupClass := preload("res://scripts/ui/vip_fan_shop.gd")

var _home_screen: Control
var _coastal_buildings: Control

var _coin_bar: Control
var _coin_label: Label
var _plus_btn: BaseButton

var _shop_btn: BaseButton
var _settings_btn: BaseButton
var _settings_btn_normal_pos: Vector2 = Vector2.ZERO

var _play_btn: BaseButton
var _play_btn_normal_pos: Vector2 = Vector2.ZERO

var _current_scale_bg: float = 1.0
var _settings_overlay: Control
var _shop_overlay: CanvasLayer
var _loading_screen: Control = null
var _is_starting_gameplay: bool = false
var _home_hud_revealed: bool = true
static var _initial_loading_done: bool = false


func _ready() -> void:
	# Keep the editor preview and mobile builds on the same frame budget.
	# An uncapped preview needlessly competes with the editor's GPU work.
	if DisplayServer.get_name() != "headless":
		Engine.max_fps = 60
	_is_starting_gameplay = false
	# App icon is configured in project.godot and native export settings.
	_build_ui()
	var vp := get_viewport()
	if vp != null and not vp.size_changed.is_connected(_on_viewport_size_changed):
		vp.size_changed.connect(_on_viewport_size_changed)
	_update_layout()

	if not _initial_loading_done:
		_show_startup_loading_screen()


func _on_viewport_size_changed() -> void:
	_update_layout()


func _show_startup_loading_screen() -> void:
	if DisplayServer.get_name() == "headless":
		_initial_loading_done = true
		return

	if _loading_screen != null and is_instance_valid(_loading_screen):
		_loading_screen.queue_free()

	_loading_screen = LoadingScreenClass.new()
	_loading_screen.show_text_splash = true
	if _loading_screen.has_method("get_hero_bus_rig"):
		_loading_screen.set("handoff_to_home", true)
	_prepare_home_hud_for_reveal()
	if _loading_screen.has_signal("dismiss_started"):
		_loading_screen.dismiss_started.connect(func():
			if _coastal_buildings != null and is_instance_valid(_coastal_buildings) and _coastal_buildings.has_method("sync_hero_bus_from") and _loading_screen != null and _loading_screen.has_method("get_hero_bus_rig"):
				_coastal_buildings.blend_loading_background(_loading_screen.take_loading_background())
				_coastal_buildings.adopt_hero_bus(_loading_screen.take_hero_bus_rig())
			_animate_home_hud_reveal()
		)
	_loading_screen.loading_completed.connect(func():
		_initial_loading_done = true
		_loading_screen = null
		if not _home_hud_revealed:
			_animate_home_hud_reveal()
	)
	_loading_screen.tree_exited.connect(func():
		if not _home_hud_revealed and is_inside_tree():
			_loading_screen = null
			_show_home_hud_immediate()
	)
	add_child(_loading_screen)


## Public API to summon loading screen on scene transitions
func show_loading_screen(on_finish: Callable = Callable()) -> Control:
	if _loading_screen != null and is_instance_valid(_loading_screen):
		_loading_screen.queue_free()

	_loading_screen = LoadingScreenClass.new()
	_loading_screen.loading_completed.connect(func():
		_loading_screen = null
		if on_finish.is_valid():
			on_finish.call()
	)
	add_child(_loading_screen)
	return _loading_screen


func _build_ui() -> void:
	for c in get_children():
		if c != _loading_screen:
			c.queue_free()

	_home_screen = Control.new()
	_home_screen.name = "HomeScreen"
	_home_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	_home_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_home_screen)

	# 1. Existing 3D-Illustrated Coastal Globe Background (spacious & unobstructed)
	_coastal_buildings = HomeBackgroundViewClass.new()
	_coastal_buildings.name = "CoastalBuildings"
	_coastal_buildings.defer_hero_build = not _initial_loading_done and DisplayServer.get_name()!="headless"
	_home_screen.add_child(_coastal_buildings)

	# 2. Exact Supplied Coin Counter (Top-Left)
	var coin_hud := CoinCounterHUDClass.new()
	coin_hud.name = "CoinBar"
	coin_hud.z_index = 3
	coin_hud.set_custom_action("PLAY NOW!", Callable(self, "_on_play_pressed"))
	_home_screen.add_child(coin_hud)
	_coin_bar = coin_hud
	_coin_label = coin_hud.balance_label
	_plus_btn = coin_hud.plus_button

	_update_coin_display()
	var sm := _get_save_manager()
	if sm != null and sm.has_signal("coins_changed"):
		sm.coins_changed.connect(func(_new_bal): _update_coin_display())

	# 3. Independent 3D Shop & Settings Buttons (Top-Right)
	var shop_btn := PremiumPopup.create_texture_button(
		PremiumPopup.TEX_BTN_SHOP,
		Vector2(56, 56),
		func(): _on_shop_pressed(),
		"ShopButton"
	)
	shop_btn.z_index = 3
	_shop_btn = shop_btn
	_home_screen.add_child(_shop_btn)
	_shop_btn.tooltip_text = "Shop"
	# Reuse the approved blue cart artwork; label the entry clearly for future fan purchases.
	var shop_caption := Label.new()
	shop_caption.name = "ShopCaption"
	shop_caption.text = "SHOP"
	shop_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	shop_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ClayStyle.apply_label_style(shop_caption, 12, Color.WHITE, Color("183454"), 2, Color(0, 0, 0, 0.35), Vector2(0, 1), true)
	var shop_wrap := _shop_btn.find_child("VisualWrap", false, false) as Control
	if shop_wrap != null:
		shop_wrap.add_child(shop_caption)
		shop_caption.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		shop_caption.offset_top = 1.0
		shop_caption.offset_bottom = 18.0

	var settings_btn := PremiumPopup.create_texture_button(
		PremiumPopup.TEX_BTN_SETTINGS,
		Vector2(56, 56),
		func(): _on_settings_pressed(),
		"SettingsButton"
	)
	settings_btn.z_index = 3
	_settings_btn = settings_btn
	_home_screen.add_child(_settings_btn)

	# 4. Exact Approved 3D Play Button (Bottom-Center)
	var play_btn := MatteBluePlayButton.new()
	play_btn.custom_minimum_size = Vector2(250, 109)
	play_btn.size = Vector2(250, 109)
	play_btn.name = "PlayButton"
	play_btn.button_down.connect(func():
		_trigger_haptic()
	)
	play_btn.pressed.connect(func():
		_on_play_pressed()
	)
	play_btn.z_index = 3
	_play_btn = play_btn
	_home_screen.add_child(_play_btn)


func _update_coin_display() -> void:
	if _coin_label != null and is_instance_valid(_coin_label):
		var bal: int = 100
		var sm := _get_save_manager()
		if sm != null and sm.has_method("get_coins"):
			bal = sm.get_coins()
		_coin_label.text = _format_number(bal)


func _format_number(num: int) -> String:
	var s := str(num)
	var result := ""
	var count := 0
	for i in range(s.length() - 1, -1, -1):
		result = s[i] + result
		count += 1
		if count % 3 == 0 and i > 0:
			result = "," + result
	return result


func _get_save_manager() -> Node:
	if is_inside_tree() and get_tree() and get_tree().root:
		return get_tree().root.get_node_or_null("SaveManager")
	return null


func _get_game_controller() -> Node:
	if is_inside_tree() and get_tree() and get_tree().root:
		return get_tree().root.get_node_or_null("GameController")
	return null


func _get_settings_manager() -> Node:
	if is_inside_tree() and get_tree() and get_tree().root:
		return get_tree().root.get_node_or_null("SettingsManager")
	return null


func _trigger_haptic() -> void:
	var gc := _get_game_controller()
	if gc != null and gc.has_method("haptic_light"):
		gc.haptic_light()


func _on_play_pressed() -> void:
	if _is_starting_gameplay or _loading_screen != null:
		return
	if (_settings_overlay != null and is_instance_valid(_settings_overlay)) or (_shop_overlay != null and is_instance_valid(_shop_overlay)):
		return
	var gc := _get_game_controller()
	if gc != null and gc.has_method("start_level"):
		_is_starting_gameplay = true
		if _play_btn != null and is_instance_valid(_play_btn):
			_play_btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sm = _get_save_manager()
		var max_u: int = sm.get_max_unlocked_level() if (sm != null and sm.has_method("get_max_unlocked_level")) else 1
		var lvl: int = 1
		if sm != null and sm.has_method("get_current_level"):
			var saved_lvl = sm.get_current_level()
			if saved_lvl > 0:
				lvl = saved_lvl
		elif "current_level_number" in gc:
			lvl = int(gc.current_level_number)
		lvl = clampi(lvl, 1, clampi(max_u, 1, preload("res://scripts/autoload/game_controller.gd").MAX_ACTIVE_LEVEL))

		# One transition owner: no overlapping water-wave animation and
		# scene wipe. Let the pressed button render before covering.
		if DisplayServer.get_name()!="headless":
			await get_tree().process_frame
			if not is_inside_tree() or not is_instance_valid(gc):
				return
		gc.start_level(lvl)


func recover_failed_transition()->void:
	_is_starting_gameplay=false
	if is_instance_valid(_play_btn):
		_play_btn.mouse_filter=Control.MOUSE_FILTER_STOP

func _on_settings_pressed() -> void:
	_show_settings_overlay()


func _on_shop_pressed() -> void:
	if _is_starting_gameplay or is_instance_valid(_loading_screen):
		return
	if is_instance_valid(_shop_overlay):
		return
	_trigger_haptic()
	_show_shop_overlay()


func _show_shop_overlay() -> void:
	if _settings_overlay != null and is_instance_valid(_settings_overlay):
		_settings_overlay.queue_free()
		_settings_overlay = null
	if _shop_overlay != null and is_instance_valid(_shop_overlay):
		_shop_overlay.queue_free()
		_shop_overlay = null
	var shop := ShopPopupClass.new()
	shop.shop_closed.connect(func():
		if _shop_overlay == shop:
			_shop_overlay = null
	)
	_shop_overlay = shop
	_home_screen.add_child(shop)


func _update_layout(override_vp_size: Vector2 = Vector2.ZERO) -> void:
	if _home_screen == null or not is_instance_valid(_home_screen):
		return
	var vp := get_viewport()
	var vp_size: Vector2 = override_vp_size if override_vp_size != Vector2.ZERO else (vp.get_visible_rect().size if vp != null else Vector2(390, 844))
	if vp_size.x <= 0 or vp_size.y <= 0:
		vp_size = Vector2(390, 844)

	if _coastal_buildings != null and is_instance_valid(_coastal_buildings):
		_coastal_buildings.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var scale_ui: float = clampf(minf(vp_size.x / 390.0, vp_size.y / 844.0), 0.80, 1.35)
	_current_scale_bg = scale_ui

	var safe_top: float = clampf(vp_size.y * 0.05, 38.0, 60.0)
	var safe_bottom_inset: float = 0.0
	var win_sz: Vector2i = DisplayServer.window_get_size()
	if win_sz.y > 0 and DisplayServer.has_method("get_display_safe_area"):
		var safe_r: Rect2i = DisplayServer.get_display_safe_area()
		if safe_r.position.y > 0:
			safe_top = maxf(safe_top, float(safe_r.position.y) / float(win_sz.y) * vp_size.y + 4.0)
		if safe_r.size.y > 0 and safe_r.end.y < win_sz.y:
			safe_bottom_inset = float(win_sz.y - safe_r.end.y) / float(win_sz.y) * vp_size.y
	var margin_x: float = clampf(16.0 * scale_ui, 14.0, 26.0)

	# 1. Coin Counter (Top-Left, native 3.36:1 aspect)
	var cb_h: float = 54.0 * scale_ui
	var cb_w: float = roundf(cb_h * (672.0 / 200.0))
	if _coin_bar != null and is_instance_valid(_coin_bar):
		_coin_bar.position = Vector2(margin_x, safe_top if _home_hud_revealed else (safe_top - 16.0))
		_coin_bar.set_meta("_base_y", safe_top)
		_coin_bar.custom_minimum_size = Vector2(cb_w, cb_h)
		_coin_bar.size = Vector2(cb_w, cb_h)
		if _coin_bar.has_method("_update_dimensions"):
			_coin_bar._update_dimensions()

	# 2. Shop & Settings Buttons (Top-Right, aligned horizontally with Coin Counter)
	var sb_sz: float = 54.0 * scale_ui
	var gap_top: float = 10.0 * scale_ui
	var cb_center_y: float = safe_top + cb_h * 0.5
	var sb_y: float = cb_center_y - sb_sz * 0.5
	if _settings_btn != null and is_instance_valid(_settings_btn):
		_settings_btn.custom_minimum_size = Vector2(sb_sz, sb_sz)
		_settings_btn.size = Vector2(sb_sz, sb_sz)
		_settings_btn.pivot_offset = Vector2(sb_sz * 0.5, sb_sz * 0.5)
		_settings_btn_normal_pos = Vector2(vp_size.x - margin_x - sb_sz, sb_y)
		_settings_btn.position = _settings_btn_normal_pos if _home_hud_revealed else (_settings_btn_normal_pos + Vector2(0.0, -16.0))
		_settings_btn.set_meta("_base_y", sb_y)
	if _shop_btn != null and is_instance_valid(_shop_btn):
		_shop_btn.custom_minimum_size = Vector2(sb_sz, sb_sz)
		_shop_btn.size = Vector2(sb_sz, sb_sz)
		_shop_btn.pivot_offset = Vector2(sb_sz * 0.5, sb_sz * 0.5)
		_shop_btn.position = Vector2(vp_size.x - margin_x - sb_sz * 2.0 - gap_top, sb_y if _home_hud_revealed else (sb_y - 16.0))
		_shop_btn.set_meta("_base_y", sb_y)

	# 3. Play Button (Vertically centered inside bottom ocean water, exact native aspect ratio)
	if _play_btn != null and is_instance_valid(_play_btn):
		var play_aspect: float = _play_btn.get_native_aspect_ratio() if _play_btn.has_method("get_native_aspect_ratio") else (917.0 / 399.0)
		var play_scale: float = clampf(minf(vp_size.x / 390.0, vp_size.y / 844.0), 0.78, 1.45)
		var pb_w: float = roundf(minf(vp_size.x - margin_x * 2.0, clampf(vp_size.x * 0.64, 242.0 * play_scale, 268.0 * play_scale)) * 0.90)
		var pb_h: float = roundf(pb_w / play_aspect)
		var max_pb_h: float = roundf(clampf(vp_size.y * 0.134, 74.0, 122.0) * 0.90)
		if pb_h > max_pb_h:
			pb_h = roundf(max_pb_h)
			pb_w = roundf(pb_h * play_aspect)
		var water_top_y: float = vp_size.y * 0.753
		if _coastal_buildings != null and is_instance_valid(_coastal_buildings) and _coastal_buildings.has_method("get_bottom_water_bounds"):
			water_top_y = _coastal_buildings.get_bottom_water_bounds(vp_size).x
		var water_center_y: float = (water_top_y + vp_size.y) * 0.5
		var min_pb_y: float = water_top_y + 8.0 * play_scale
		var max_pb_y: float = vp_size.y - pb_h - maxf(78.0 * play_scale, safe_bottom_inset + 58.0 * play_scale)
		var pb_x: float = roundf((vp_size.x - pb_w) * 0.5)
		var pb_y: float = roundf(water_center_y - pb_h * 0.5)
		if max_pb_y >= min_pb_y:
			pb_y = clampf(pb_y, min_pb_y, max_pb_y)
		else:
			pb_y = roundf(max_pb_y)
		_play_btn.custom_minimum_size = Vector2(pb_w, pb_h)
		_play_btn.size = Vector2(pb_w, pb_h)
		_play_btn.pivot_offset = Vector2(pb_w * 0.5, pb_h * 0.5)
		_play_btn_normal_pos = Vector2(pb_x, pb_y)
		_play_btn.position = _play_btn_normal_pos if _home_hud_revealed else (_play_btn_normal_pos + Vector2(0.0, 22.0))
		if _play_btn.has_method("configure_scale"):
			_play_btn.configure_scale(play_scale)


func _prepare_home_hud_for_reveal() -> void:
	_home_hud_revealed = false
	for ctrl in [_coin_bar, _shop_btn, _settings_btn, _play_btn]:
		if ctrl != null and is_instance_valid(ctrl):
			ctrl.modulate.a = 0.0
	for ctrl in [_coin_bar, _shop_btn, _settings_btn]:
		if ctrl != null and is_instance_valid(ctrl):
			var base_y := float(ctrl.get_meta("_base_y", ctrl.position.y))
			ctrl.position.y = base_y - 16.0
	if _play_btn != null and is_instance_valid(_play_btn):
		_play_btn.position = _play_btn_normal_pos + Vector2(0.0, 22.0)
		_play_btn.scale = Vector2(0.90, 0.90)


func _show_home_hud_immediate() -> void:
	_home_hud_revealed = true
	for ctrl in [_coin_bar, _shop_btn, _settings_btn]:
		if ctrl != null and is_instance_valid(ctrl):
			ctrl.modulate.a = 1.0
			ctrl.position.y = float(ctrl.get_meta("_base_y", ctrl.position.y))
	if _play_btn != null and is_instance_valid(_play_btn):
		_play_btn.modulate.a = 1.0
		_play_btn.position = _play_btn_normal_pos
		_play_btn.scale = Vector2.ONE


func _animate_home_hud_reveal() -> void:
	if _home_hud_revealed:
		return
	_home_hud_revealed = true
	var tw := create_tween().set_parallel(true)
	for ctrl in [_coin_bar, _shop_btn, _settings_btn]:
		if ctrl != null and is_instance_valid(ctrl):
			var target_y := float(ctrl.get_meta("_base_y", ctrl.position.y))
			tw.tween_property(ctrl, "modulate:a", 1.0, 0.42).set_delay(0.16).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			tw.tween_property(ctrl, "position:y", target_y, 0.45).set_delay(0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if _play_btn != null and is_instance_valid(_play_btn):
		tw.tween_property(_play_btn, "modulate:a", 1.0, 0.38).set_delay(0.26).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tw.tween_property(_play_btn, "position", _play_btn_normal_pos, 0.42).set_delay(0.26).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(_play_btn, "scale", Vector2.ONE, 0.42).set_delay(0.26).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


# ==============================================================================
# SETTINGS POPUP (Independent Matte 3D Components + Sound/Music/Vibration Only)
# ==============================================================================
func _show_settings_overlay() -> void:
	if _shop_overlay != null and is_instance_valid(_shop_overlay):
		_shop_overlay.queue_free()
		_shop_overlay = null
	if _settings_overlay != null and is_instance_valid(_settings_overlay):
		_settings_overlay.queue_free()
		_settings_overlay = null

	var handles_ref := {}
	var close_overlay := func():
		var h: Dictionary = handles_ref
		if h.is_empty():
			return
		var ov := _settings_overlay
		PremiumPopup.animate_close(h, func():
			if ov != null and is_instance_valid(ov):
				ov.queue_free()
			if _settings_overlay == ov:
				_settings_overlay = null
		)

	var handles := PremiumPopup.build_popup("SettingsOverlay", "Settings", close_overlay, {"panel_aspect": 0.78, "z_index": 100})
	for k in handles.keys():
		handles_ref[k] = handles[k]

	_settings_overlay = handles["root"] as Control
	_settings_overlay.set_meta("popup_handles", handles)
	_home_screen.add_child(_settings_overlay)

	var content := handles["content"] as Control
	var c_sz := handles["content_size"] as Vector2
	var row_w := minf(c_sz.x * 0.96, 296.0)
	var row_h := clampf(row_w * (216.0 / 1250.0), 46.0, 54.0)

	var toggles := VBoxContainer.new()
	toggles.name = "TogglesVBox"
	toggles.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	toggles.alignment = BoxContainer.ALIGNMENT_CENTER
	toggles.add_theme_constant_override("separation", 9)
	content.add_child(toggles)

	PremiumPopup.add_settings_rows(toggles, _get_settings_manager(), Vector2(row_w, row_h))

	# Required attribution for the supplied CC BY racing car asset.
	var credits := LinkButton.new()
	credits.name = "CarModelCredits"
	credits.text = "Car model: No Limits • CC BY 4.0"
	credits.add_theme_font_size_override("font_size", 11)
	credits.add_theme_color_override("font_color", Color("174574"))
	credits.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	credits.uri = "https://sketchfab.com/3d-models/2022-porche-911-gt3-rsr-6370209fd29e4752b53fea3dcceeea13"
	toggles.add_child(credits)

	PremiumPopup.animate_open(handles)
