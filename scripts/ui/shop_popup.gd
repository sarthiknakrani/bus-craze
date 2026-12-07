class_name ShopPopup
extends CanvasLayer

## Home Shop Modal matched to Loading-Screen Frosted Porcelain & Cerulean 3D UI.
## Daily Claim only (+50 Coins).

signal shop_closed

const ClayStyle := preload("res://scripts/ui/style_helpers.gd")
const UiControls := preload("res://scripts/ui/matte_ui_controls.gd")

const KEY_FREE_COINS_DAY := "shop_free_coins_day_v2"

var _handles: Dictionary = {}
var _balance_label: Label = null
var _coin_icon: TextureRect = null
var _status_label: Label = null
var _free_btn: TextureButton = null
var _daily_row: Control = null
var _coins_anim_token: int = 0
var _hold_coins_display: bool = false


func _ready() -> void:
	name = "ShopPopup"
	layer = 110
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()


func _build_ui() -> void:
	_handles = PremiumPopup.build_popup(
		"ShopOverlay",
		"Shop",
		Callable(self, "dismiss"),
		{"panel_aspect": 0.60, "z_index": 110}
	)
	var popup_root := _handles["root"] as Control
	popup_root.set_meta("popup_handles", _handles)
	set_meta("popup_handles", _handles)
	add_child(popup_root)

	var content := _handles["content"] as Control
	var c_sz := _handles["content_size"] as Vector2
	var row_w := minf(c_sz.x * 0.96, 304.0)

	# Keep a clean inner top/bottom margin inside pure white panel area (strictly clear of bottom blue rim)
	var margin := MarginContainer.new()
	margin.name = "ShopSafeMargin"
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_top", 2)
	margin.add_theme_constant_override("margin_bottom", 8)
	content.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.name = "ShopVBox"
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 7)
	margin.add_child(vbox)

	# 1. Live Coin Balance Banner Row
	var bal_center := CenterContainer.new()
	bal_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(bal_center)

	var bal_pill := PanelContainer.new()
	bal_pill.name = "ShopBalancePill"
	bal_pill.custom_minimum_size = Vector2(minf(row_w, 160.0), 35)
	var sb_bal := StyleBoxFlat.new()
	sb_bal.bg_color = Color("0B45A4")
	sb_bal.set_corner_radius_all(18)
	sb_bal.border_width_left = 2
	sb_bal.border_width_right = 2
	sb_bal.border_width_top = 2
	sb_bal.border_width_bottom = 3
	sb_bal.border_color = Color("66D7FF")
	sb_bal.content_margin_left = 12
	sb_bal.content_margin_right = 14
	sb_bal.content_margin_top = 4
	sb_bal.content_margin_bottom = 5
	bal_pill.add_theme_stylebox_override("panel", sb_bal)
	bal_center.add_child(bal_pill)

	var bal_hbox := HBoxContainer.new()
	bal_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	bal_hbox.add_theme_constant_override("separation", 8)
	bal_pill.add_child(bal_hbox)

	var c_rect := PremiumPopup.make_tex_rect(PremiumPopup.TEX_COIN_ICON, Vector2(23, 23), "ShopCoinIcon")
	c_rect.pivot_offset = Vector2(11.5, 11.5)
	_coin_icon = c_rect
	bal_hbox.add_child(c_rect)

	_balance_label = Label.new()
	_balance_label.name = "ShopBalanceValue"
	_balance_label.text = _format_coins(_get_coins())
	ClayStyle.apply_label_style(_balance_label, 18, Color.WHITE, Color("072759"), 2, Color(0, 0, 0, 0.28), Vector2(0, 1), true)
	bal_hbox.add_child(_balance_label)

	# 2. Daily Free Coins Bonus Row
	vbox.add_child(_build_daily_gift_row(row_w))

	# 4. Crisp Footer Hint well inside white area above the blue frame border
	var footer_pad := MarginContainer.new()
	footer_pad.name = "ShopFooterMargin"
	footer_pad.add_theme_constant_override("margin_top", 2)
	footer_pad.add_theme_constant_override("margin_bottom", 4)
	vbox.add_child(footer_pad)

	_status_label = Label.new()
	_status_label.name = "ShopStatusLabel"
	_status_label.text = "Daily reward refreshes every day."
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ClayStyle.apply_label_style(_status_label, 13, Color("1A3C6E"), Color.TRANSPARENT, 0, Color(1, 1, 1, 0.45), Vector2(0, 1), true)
	footer_pad.add_child(_status_label)

	var sm := _get_save_manager()
	if sm != null and sm.has_signal("coins_changed"):
		sm.coins_changed.connect(_on_coins_changed)

	PremiumPopup.animate_open(_handles)


func _build_row_panel(row_w: float, row_h: float, _fill_col: Color, _border_col: Color) -> Control:
	# Match Settings screen Sound / Music / Vibration container art (settings_row.png) identically
	var row := Control.new()
	row.custom_minimum_size = Vector2(row_w, row_h)
	row.size = Vector2(row_w, row_h)
	row.mouse_filter = Control.MOUSE_FILTER_PASS

	var row_bg := PremiumPopup.make_tex_rect(PremiumPopup.TEX_SETTINGS_ROW, Vector2(row_w, row_h), "RowBg")
	row_bg.stretch_mode = TextureRect.STRETCH_SCALE
	row_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.add_child(row_bg)

	var pad := MarginContainer.new()
	pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pad.add_theme_constant_override("margin_left", 14)
	pad.add_theme_constant_override("margin_right", 10)
	pad.add_theme_constant_override("margin_top", 4)
	pad.add_theme_constant_override("margin_bottom", 6)
	pad.mouse_filter = Control.MOUSE_FILTER_PASS
	row.set_meta("content_pad", pad)
	row.add_child(pad)
	return row


func _build_daily_gift_row(row_w: float) -> Control:
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel := _build_row_panel(row_w, 52.0, Color.WHITE, Color.TRANSPARENT)
	var pad := panel.get_meta("content_pad") as Control
	center.add_child(panel)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 10)
	pad.add_child(hbox)

	var ico := PremiumPopup.make_tex_rect(PremiumPopup.TEX_COIN_STACK, Vector2(36, 36), "DailyCoinArt")
	hbox.add_child(ico)

	var txt_col := VBoxContainer.new()
	txt_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	txt_col.alignment = BoxContainer.ALIGNMENT_CENTER
	txt_col.add_theme_constant_override("separation", 1)
	hbox.add_child(txt_col)

	var t_lbl := Label.new()
	t_lbl.text = "Daily Claim"
	ClayStyle.apply_label_style(t_lbl, 15, Color("0F284E"), Color.TRANSPARENT, 0, Color.TRANSPARENT, Vector2.ZERO, true)
	txt_col.add_child(t_lbl)

	var sub_lbl := Label.new()
	sub_lbl.text = "+50 Coins Free!"
	ClayStyle.apply_label_style(sub_lbl, 12, Color("B45309"), Color.TRANSPARENT, 0, Color.TRANSPARENT, Vector2.ZERO, true)
	txt_col.add_child(sub_lbl)

	var claimed_today := _is_daily_claimed()
	var btn := _make_pill_action_button(
		"Claim",
		Color("30C722"),
		Vector2(90, 36),
		Callable(self, "_on_claim_daily_bonus"),
		"ClaimDailyButton",
		claimed_today
	)
	btn.disabled = false
	btn.visible = true
	_free_btn = btn
	_daily_row = center
	center.visible = true
	hbox.add_child(btn)
	return center


func _apply_pill_style(btn: TextureButton, caption: String, fill_col: Color, is_muted: bool) -> void:
	if not is_instance_valid(btn):
		return
	var wrap := btn.get_node_or_null("VisualWrap") as Control
	var bg_tex_rect := btn.find_child("PillBg", true, false) as TextureRect
	var lbl := btn.find_child("Caption", true, false) as Label
	btn.set_meta("_pill_fill", fill_col)
	btn.set_meta("_pill_muted", is_muted)
	if is_instance_valid(bg_tex_rect):
		var tex_path: String = PremiumPopup.TEX_BTN_PILL_BLUE_BLANK
		if is_muted:
			tex_path = PremiumPopup.TEX_BTN_PILL_MUTED_BLANK
		elif fill_col.g > fill_col.b and fill_col.g > 0.6:
			tex_path = PremiumPopup.TEX_BTN_PILL_GREEN_BLANK
		bg_tex_rect.texture = PremiumPopup.load_tex(tex_path)
	if is_instance_valid(wrap):
		wrap.queue_redraw()
	if is_instance_valid(lbl):
		lbl.text = caption
		if is_muted:
			ClayStyle.apply_label_style(lbl, 13, Color("4B6384"), Color.TRANSPARENT, 0, Color(1, 1, 1, 0.72), Vector2(0, 1), true)
		else:
			ClayStyle.apply_label_style(lbl, 13, Color.WHITE, Color("07265A"), 3, Color(0, 0, 0, 0.30), Vector2(0, 1.5), true)


func _make_pill_action_button(
	caption: String,
	fill_col: Color,
	sz: Vector2,
	on_pressed: Callable,
	node_name: String,
	is_muted: bool = false
) -> TextureButton:
	var btn := TextureButton.new()
	btn.name = node_name
	btn.custom_minimum_size = sz
	btn.size = sz
	btn.pivot_offset = sz * 0.5
	btn.focus_mode = Control.FOCUS_NONE
	btn.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	btn.self_modulate = Color(1, 1, 1, 0)
	btn.set_meta("_pill_fill", fill_col)
	btn.set_meta("_pill_muted", is_muted)

	var wrap := Control.new()
	wrap.name = "VisualWrap"
	wrap.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	wrap.pivot_offset = sz * 0.5
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(wrap)

	var bg_tex_rect := TextureRect.new()
	bg_tex_rect.name = "PillBg"
	bg_tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg_tex_rect.stretch_mode = TextureRect.STRETCH_SCALE
	bg_tex_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	bg_tex_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg_tex_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(bg_tex_rect)

	var lbl := Label.new()
	lbl.name = "Caption"
	lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	lbl.offset_bottom = -3.0
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(lbl)

	_apply_pill_style(btn, caption, fill_col, is_muted)

	btn.button_down.connect(func():
		if not btn.disabled:
			wrap.pivot_offset = wrap.size * 0.5
			var tw := btn.create_tween()
			tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
			tw.tween_property(wrap, "scale", Vector2(0.93, 0.93), 0.045).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	)
	var release_fn := func():
		wrap.pivot_offset = wrap.size * 0.5
		var tw := btn.create_tween()
		tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		tw.tween_property(wrap, "scale", Vector2.ONE, 0.065).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	btn.button_up.connect(release_fn)
	btn.mouse_exited.connect(func():
		if not btn.button_pressed and wrap.scale != Vector2.ONE:
			release_fn.call()
	)
	btn.pressed.connect(func():
		if btn.disabled:
			return
		var sm := get_tree().root.get_node_or_null("SettingsManager") if get_tree() and get_tree().root else null
		if sm != null and sm.has_method("play_ui_click"):
			sm.play_ui_click()
		if on_pressed.is_valid():
			on_pressed.call()
	)
	return btn


func _today_key() -> int:
	var dt := Time.get_date_dict_from_system()
	return int(dt.get("year", 2026)) * 10000 + int(dt.get("month", 1)) * 100 + int(dt.get("day", 1))


func _is_daily_claimed() -> bool:
	var sm := _get_save_manager()
	if sm == null or not sm.has_method("get_int"):
		return false
	return sm.get_int(KEY_FREE_COINS_DAY, 0) >= _today_key()


func _on_claim_daily_bonus() -> void:
	if _is_daily_claimed():
		_play_reward_feedback(false)
		if is_instance_valid(_status_label):
			_status_label.text = "Daily Bonus already claimed today!"
		return
	var old_coins := _get_coins()
	var sm := _get_save_manager()
	var use_fx := DisplayServer.get_name() != "headless" and is_inside_tree() and get_tree() != null and get_tree().root != null
	if use_fx:
		_coins_anim_token += 1
		_hold_coins_display = true
	if sm == null or not sm.claim_daily_bonus(_today_key(), 50):
		_hold_coins_display = false
		_play_reward_feedback(false)
		if is_instance_valid(_status_label):
			_status_label.text = "Could not save reward. Try again."
		return
	var new_coins := _get_coins()
	_play_reward_feedback(true)
	if is_instance_valid(_free_btn):
		_apply_pill_style(_free_btn, "Claim", Color("30C722"), true)
	if is_instance_valid(_status_label):
		_status_label.text = "+50 Coins added to wallet!"
	if use_fx:
		if is_instance_valid(_balance_label):
			_balance_label.text = _format_coins(old_coins)
		var coin_bar := _find_home_coin_bar()
		if coin_bar != null and coin_bar.has_method("set_displayed_balance"):
			coin_bar.call("set_displayed_balance", old_coins)
		_launch_daily_claim_coin_flight(old_coins, new_coins, _coins_anim_token)


func _find_home_coin_bar() -> Node:
	if not is_inside_tree() or get_tree() == null or get_tree().root == null:
		return null
	return get_tree().root.find_child("CoinBar", true, false)


func _launch_daily_claim_coin_flight(old_coins: int, new_coins: int, token: int) -> void:
	var tree := get_tree()
	if tree == null or tree.root == null:
		_hold_coins_display = false
		return
	var start_pos := _free_btn.get_global_rect().get_center() if is_instance_valid(_free_btn) else Vector2(270, 360)
	var coin_bar := _find_home_coin_bar()
	var target_pos := Vector2(44, 48)
	if is_instance_valid(coin_bar) and coin_bar.has_method("get_coin_target_global_pos"):
		target_pos = coin_bar.call("get_coin_target_global_pos")
	elif is_instance_valid(_coin_icon):
		target_pos = _coin_icon.get_global_rect().get_center()
	var shop_ref: WeakRef = weakref(self)
	var bar_ref: WeakRef = weakref(coin_bar) if is_instance_valid(coin_bar) else null
	var save_ref: WeakRef = weakref(_get_save_manager()) if is_instance_valid(_get_save_manager()) else null
	var target_getter := func() -> Vector2:
		var bar = bar_ref.get_ref() if bar_ref != null else null
		return bar.call("get_coin_target_global_pos") if is_instance_valid(bar) else target_pos
	var on_arrival := func(arrived: int, total: int):
		var popup = shop_ref.get_ref()
		var bar = bar_ref.get_ref() if bar_ref != null else null
		var roll := int(round(lerpf(old_coins, new_coins, float(arrived) / total)))
		if is_instance_valid(popup) and popup._coins_anim_token != token:
			return
		if is_instance_valid(bar):
			bar.pulse_coin_icon()
			bar.set_displayed_balance(roll)
		if is_instance_valid(popup):
			if is_instance_valid(popup._coin_icon):
				popup._coin_icon.scale = Vector2(1.24, 1.24)
				var tw = popup._coin_icon.create_tween()
				tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
				tw.tween_property(popup._coin_icon, "scale", Vector2.ONE, 0.12)
			if is_instance_valid(popup._balance_label):
				popup._balance_label.text = popup._format_coins(roll)
	var on_finished := func():
		var popup = shop_ref.get_ref()
		var bar = bar_ref.get_ref() if bar_ref != null else null
		var sm = save_ref.get_ref() if save_ref != null else null
		var final_coins: int = sm.get_coins() if is_instance_valid(sm) else new_coins
		if is_instance_valid(popup) and popup._coins_anim_token == token:
			popup._hold_coins_display = false
			if is_instance_valid(popup._balance_label):
				popup._balance_label.text = popup._format_coins(final_coins)
		if is_instance_valid(bar):
			bar.set_displayed_balance(final_coins)
	PremiumPopup.play_coin_collection(tree.root, start_pos, target_pos, new_coins - old_coins, target_getter, on_arrival, on_finished)


func _play_reward_feedback(success: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var tree := get_tree()
	if tree == null or tree.root == null:
		return
	var set_mgr := tree.root.get_node_or_null("SettingsManager")
	if set_mgr != null and set_mgr.has_method("play_sfx"):
		set_mgr.play_sfx("booster_magic" if success else "bus_blocked")
	var gc := tree.root.get_node_or_null("GameController")
	if gc != null:
		if success and gc.has_method("haptic_medium"):
			gc.haptic_medium()
		elif not success and gc.has_method("haptic_blocked"):
			gc.haptic_blocked()


func _on_coins_changed(new_bal: int) -> void:
	if _hold_coins_display:
		return
	if is_instance_valid(_balance_label):
		_balance_label.text = _format_coins(new_bal)


func _get_save_manager() -> Node:
	if is_inside_tree() and get_tree() and get_tree().root:
		return get_tree().root.get_node_or_null("SaveManager")
	return null


func _get_coins() -> int:
	var sm := _get_save_manager()
	return sm.get_coins() if (sm != null and sm.has_method("get_coins")) else 0


func _format_coins(num: int) -> String:
	var s := str(maxi(0, num))
	var res := ""
	var cnt := 0
	for i in range(s.length() - 1, -1, -1):
		res = s[i] + res
		cnt += 1
		if cnt % 3 == 0 and i > 0:
			res = "," + res
	return res


func dismiss() -> void:
	PremiumPopup.animate_close(_handles, func():
		shop_closed.emit()
		queue_free()
	)
