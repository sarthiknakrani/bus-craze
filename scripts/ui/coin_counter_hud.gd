extends Control
class_name CoinCounterHUD

## Modular 4-component matte 3D Coin Counter HUD:
## 1. Blue counter background (coin_counter_base.png)
## 2. Golden bus coin icon (coin_icon.png)
## 3. Dynamic coin balance Label
## 4. Independent green plus TextureButton (btn_add_coins.png) -> opens Get Coins popup

signal earn_popup_opened
signal earn_popup_closed

const CoinEarnPopupPrefix := "EarnCoinsPopupLayer"

var counter_base: TextureRect
var coin_target_node: TextureRect
var balance_label: Label
var plus_button: TextureButton

var _custom_play_text := "PLAY NOW!"
var _custom_play_action: Callable
var _save_manager: Node = null
var _popup_handles: Dictionary = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	process_mode = Node.PROCESS_MODE_ALWAYS
	clip_contents = false
	_build_ui()
	_connect_save_manager()
	refresh()
	if not resized.is_connected(_update_dimensions):
		resized.connect(_update_dimensions)


func _enter_tree() -> void:
	_connect_save_manager()
	if balance_label != null:
		refresh()


func _exit_tree() -> void:
	_disconnect_save_manager()


func _get_save_manager() -> Node:
	if _save_manager != null and is_instance_valid(_save_manager):
		return _save_manager
	var st := get_tree() if is_inside_tree() else (Engine.get_main_loop() as SceneTree)
	if st != null and st.root != null:
		_save_manager = st.root.get_node_or_null("SaveManager")
	return _save_manager


func _connect_save_manager() -> void:
	var sm := _get_save_manager()
	if sm != null and sm.has_signal("coins_changed") and not sm.coins_changed.is_connected(_on_coins_changed):
		sm.coins_changed.connect(_on_coins_changed)


func _disconnect_save_manager() -> void:
	if _save_manager != null and is_instance_valid(_save_manager):
		if _save_manager.has_signal("coins_changed") and _save_manager.coins_changed.is_connected(_on_coins_changed):
			_save_manager.coins_changed.disconnect(_on_coins_changed)


func set_custom_action(btn_text: String, cb: Callable) -> void:
	_custom_play_text = btn_text
	_custom_play_action = cb


func _build_ui() -> void:
	# 1. Blue counter background (empty pill groove without baked "100")
	counter_base = TextureRect.new()
	counter_base.name = "CounterBase"
	counter_base.texture = PremiumPopup.load_tex(PremiumPopup.TEX_COIN_COUNTER_BASE)
	counter_base.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	counter_base.stretch_mode = TextureRect.STRETCH_SCALE
	counter_base.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	counter_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(counter_base)

	# 2. Golden bus coin icon overlapping the left shoulder
	coin_target_node = TextureRect.new()
	coin_target_node.name = "CoinIcon"
	coin_target_node.texture = PremiumPopup.load_tex(PremiumPopup.TEX_COIN_ICON)
	coin_target_node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	coin_target_node.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	coin_target_node.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	coin_target_node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(coin_target_node)

	# 3. Dynamic coin balance Label
	balance_label = Label.new()
	balance_label.name = "BalanceLabel"
	balance_label.text = "0"
	balance_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	balance_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	balance_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ClayStyle.apply_label_style(
		balance_label,
		24,
		Color.WHITE,
		Color("0D264A"),
		2,
		Color(0.02, 0.08, 0.22, 0.50),
		Vector2(0, 2.5),
		true
	)
	add_child(balance_label)

	# 4. Independent green plus TextureButton
	plus_button = PremiumPopup.create_texture_button(
		PremiumPopup.TEX_BTN_ADD_COINS,
		Vector2(34.0, 38.0),
		Callable(self, "_on_plus_pressed"),
		"PlusButton"
	)
	add_child(plus_button)

	_update_dimensions()


func _update_dimensions() -> void:
	var w := size.x if size.x > 10.0 else custom_minimum_size.x
	var h := size.y if size.y > 10.0 else custom_minimum_size.y
	if w <= 10.0:
		w = 176.0
	if h <= 10.0:
		h = 50.0

	var pill_h := clampf(minf(h, w / 3.36), 40.0, 62.0)
	var pill_w := clampf(w, pill_h * 3.05, pill_h * 3.52)
	var oy := (h - pill_h) * 0.5

	if is_instance_valid(counter_base):
		counter_base.position = Vector2(0.0, oy)
		counter_base.size = Vector2(pill_w, pill_h)

	var coin_sz := pill_h * 0.94
	if is_instance_valid(coin_target_node):
		coin_target_node.position = Vector2(1.0, oy + (pill_h - coin_sz) * 0.5 - 0.5)
		coin_target_node.size = Vector2(coin_sz, coin_sz)
		coin_target_node.pivot_offset = coin_target_node.size * 0.5

	var plus_h := pill_h * 0.66
	var plus_w := plus_h
	var plus_x := pill_w - plus_w - pill_h * 0.165
	var plus_y := oy + (pill_h - plus_h) * 0.5
	if is_instance_valid(plus_button):
		plus_button.custom_minimum_size = Vector2(plus_w, plus_h)
		plus_button.size = Vector2(plus_w, plus_h)
		plus_button.position = Vector2(plus_x, plus_y)
		plus_button.pivot_offset = plus_button.size * 0.5
		plus_button.set_meta("_base_y", plus_y)

	if is_instance_valid(balance_label):
		var lbl_left := coin_sz + 3.0
		var lbl_right := plus_x - 3.0
		var lbl_w := maxf(46.0, lbl_right - lbl_left)
		balance_label.position = Vector2(lbl_left, oy + pill_h * 0.08)
		balance_label.size = Vector2(lbl_w, pill_h * 0.80)
		var fs := clampi(int(roundf(pill_h * 0.46)), 18, 28)
		if balance_label.text.length() >= 6:
			fs = maxi(14, fs - 3)
		balance_label.add_theme_font_size_override("font_size", fs)


func _on_coins_changed(new_balance: int) -> void:
	set_displayed_balance(new_balance)


func refresh() -> void:
	var sm := _get_save_manager()
	var bal := int(sm.get_coins()) if (sm != null and sm.has_method("get_coins")) else 0
	set_displayed_balance(bal)


func set_displayed_balance(amount: int) -> void:
	if is_instance_valid(balance_label):
		balance_label.text = format_coins(amount)
		_update_dimensions()


static func format_coins(amount: int) -> String:
	var s := str(maxi(0, amount))
	var out := ""
	var n := s.length()
	for i in range(n):
		if i > 0 and ((n - i) % 3) == 0:
			out += ","
		out += s[i]
	return out


func get_coin_target_global_pos() -> Vector2:
	if is_instance_valid(coin_target_node):
		return coin_target_node.global_position + coin_target_node.size * 0.5
	return global_position + size * 0.25


var _pulse_tween: Tween = null

func pulse_coin_icon() -> void:
	if not is_instance_valid(coin_target_node):
		return
	coin_target_node.pivot_offset = coin_target_node.size * 0.5
	if _pulse_tween != null and _pulse_tween.is_valid():
		_pulse_tween.kill()
	coin_target_node.scale = Vector2(1.28, 1.28)
	_pulse_tween = create_tween()
	_pulse_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_pulse_tween.tween_property(coin_target_node, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _on_plus_pressed() -> void:
	show_earn_coins_popup()


func show_earn_coins_popup() -> void:
	var st := get_tree() if is_inside_tree() else null
	if st == null or st.root == null:
		return
	var existing := st.root.get_node_or_null(CoinEarnPopupPrefix)
	if is_instance_valid(existing):
		return

	var handles := PremiumPopup.build_popup(
		CoinEarnPopupPrefix,
		"Get Coins",
		func(): _close_popup(st.root.get_node_or_null(CoinEarnPopupPrefix)),
		{"panel_aspect": 0.84}
	)
	_popup_handles = handles
	var layer := handles["root"] as Control
	var content := handles["content"] as Control
	var c_sz := handles["content_size"] as Vector2

	var vbox := VBoxContainer.new()
	vbox.name = "BodyVBox"
	vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 10)
	content.add_child(vbox)

	var coins_wrap := CenterContainer.new()
	coins_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(coins_wrap)
	var coins_w := minf(192.0, c_sz.x * 0.62)
	var coins_h := coins_w * (222.0 / 388.0)
	var coins_art := PremiumPopup.make_tex_rect(
		PremiumPopup.TEX_COIN_STACK,
		Vector2(coins_w, coins_h),
		"CoinStack"
	)
	coins_wrap.add_child(coins_art)

	var desc := Label.new()
	desc.name = "RewardExplanation"
	desc.text = "Win levels to earn +50 Coins!"
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size = Vector2(c_sz.x, 0.0)
	ClayStyle.apply_label_style(desc, 18, PremiumPopup.COL_NAVY_TEXT, Color.TRANSPARENT, 0, Color(1, 1, 1, 0.4), Vector2(0, 1), true)
	vbox.add_child(desc)

	var play_w := minf(274.0, c_sz.x * 0.88)
	var play_h := play_w * (159.0 / 635.0)
	var play_wrap := CenterContainer.new()
	play_wrap.mouse_filter = Control.MOUSE_FILTER_PASS
	vbox.add_child(play_wrap)

	var acted := {"done": false}
	var play_slot_ref := {}
	var play_cb := func() -> void:
		if bool(acted["done"]):
			return
		acted["done"] = true
		var b := play_slot_ref.get("btn") as TextureButton
		if b != null:
			PremiumPopup.set_button_disabled(b, true)
		_close_popup(layer)
		if _custom_play_action.is_valid():
			_custom_play_action.call()
		else:
			var gc := st.root.get_node_or_null("GameController")
			if gc != null and gc.has_method("start_level"):
				var lvl_num: int = int(gc.current_level_number) if "current_level_number" in gc else 1
				gc.start_level(maxi(1, lvl_num))

	var play_slot := PremiumPopup.create_slotted_button(
		PremiumPopup.TEX_BTN_PLAY_NOW,
		Vector2(play_w, play_h),
		play_cb,
		"PlayNowButton"
	)
	play_slot_ref["btn"] = play_slot["button"]
	play_wrap.add_child(play_slot["slot"])

	layer.set_meta("popup_handles", handles)
	layer.set_meta("play_now_button", play_slot["button"])
	layer.set_meta("close_button", handles["close_button"])
	st.root.add_child(layer)
	PremiumPopup.animate_open(handles)
	earn_popup_opened.emit()


func _close_popup(layer: Node) -> void:
	if not is_instance_valid(layer):
		return
	if layer.has_meta("popup_handles"):
		var handles: Dictionary = layer.get_meta("popup_handles")
		PremiumPopup.animate_close(handles, func():
			if is_instance_valid(layer):
				layer.queue_free()
			earn_popup_closed.emit()
		)
	else:
		layer.queue_free()
		earn_popup_closed.emit()
