extends CanvasLayer
class_name UnlockSlotDialog

## Extra Parking Slot Unlock confirmation popup built from independent
## matte 3D components (no baked combined popup images or hotspots).

signal slot_unlocked(slot_id: int)
signal cancelled

var target_slot_id: int = 0
var target_level_id: int = 1
var coin_cost: int = 100

var _popup_handles: Dictionary = {}
var _close_btn: TextureButton
var _cancel_btn: TextureButton
var _unlock_btn: TextureButton
var _status_label: Label
var _unlock_consumed: bool = false
var _closing: bool = false


func _init(p_slot_id: int = 0, p_level_id: int = 1, p_cost: int = 100) -> void:
	target_slot_id = p_slot_id
	target_level_id = p_level_id
	coin_cost = maxi(0, p_cost)
	layer = 60
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_build_ui()
	PremiumPopup.animate_open(_popup_handles)


func _build_ui() -> void:
	var handles := PremiumPopup.build_popup(
		"UnlockSlotPopupLayer",
		"Use %d Coins?" % coin_cost,
		Callable(self, "_on_close_pressed"),
		{
			"panel_aspect": 0.78,
			"min_header_width": 252.0,
			"title_font_size": 25,
		}
	)
	_popup_handles = handles
	var root_ctrl := handles["root"] as Control
	var content := handles["content"] as Control
	var c_sz := handles["content_size"] as Vector2
	_close_btn = handles["close_button"] as TextureButton
	add_child(root_ctrl)

	var vbox := VBoxContainer.new()
	vbox.name = "BodyVBox"
	vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 10)
	content.add_child(vbox)

	# Central golden coin stack illustration
	var art_center := CenterContainer.new()
	art_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(art_center)
	var coins_w := minf(184.0, c_sz.x * 0.60)
	var coins_h := coins_w * (222.0 / 388.0)
	var coins_art := PremiumPopup.make_tex_rect(
		PremiumPopup.TEX_COIN_STACK,
		Vector2(coins_w, coins_h),
		"CoinStack"
	)
	art_center.add_child(coins_art)

	# Dynamic validation status banner (hidden unless balance is insufficient)
	_status_label = Label.new()
	_status_label.name = "StatusLabel"
	_status_label.visible = false
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.custom_minimum_size = Vector2(c_sz.x, 0.0)
	ClayStyle.apply_label_style(
		_status_label,
		15,
		PremiumPopup.COL_RED_WARN,
		Color.WHITE,
		2,
		Color.TRANSPARENT,
		Vector2.ZERO,
		true
	)
	vbox.add_child(_status_label)

	# Independent Cancel + Unlock buttons strictly inside container
	var avail_pair_w := maxf(210.0, c_sz.x - 10.0)
	var btn_w := clampf(floorf(avail_pair_w * 0.475), 104.0, 140.0)
	var unlock_w := clampf(floorf(avail_pair_w * 0.525), 116.0, 154.0)
	var btn_h := clampf(roundf(btn_w * (133.0 / 322.0)), 46.0, 58.0)
	var btn_hbox := HBoxContainer.new()
	btn_hbox.name = "ActionsHBox"
	btn_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_hbox.add_theme_constant_override("separation", 8)
	vbox.add_child(btn_hbox)

	var cancel_slot := PremiumPopup.create_slotted_button(
		PremiumPopup.TEX_BTN_CANCEL,
		Vector2(btn_w, btn_h),
		Callable(self, "_on_cancel_pressed"),
		"CancelButton"
	)
	_cancel_btn = cancel_slot["button"] as TextureButton
	btn_hbox.add_child(cancel_slot["slot"])

	var unlock_slot := PremiumPopup.create_slotted_button(
		PremiumPopup.TEX_BTN_UNLOCK,
		Vector2(unlock_w, btn_h),
		Callable(self, "_on_unlock_pressed"),
		"UnlockButton"
	)
	_unlock_btn = unlock_slot["button"] as TextureButton
	btn_hbox.add_child(unlock_slot["slot"])


func _on_unlock_pressed() -> void:
	if _unlock_consumed or _closing:
		return

	var st := get_tree()
	var sm := st.root.get_node_or_null("SaveManager") if (st and st.root) else null
	var current_coins := int(sm.get_coins()) if (sm != null and sm.has_method("get_coins")) else 0

	if current_coins < coin_cost:
		_show_insufficient_coins(current_coins)
		return

	_unlock_consumed = true
	if is_instance_valid(_unlock_btn):
		PremiumPopup.set_button_disabled(_unlock_btn, true)
	if is_instance_valid(_cancel_btn):
		PremiumPopup.set_button_disabled(_cancel_btn, true)

	var purchased := false
	if sm != null and sm.has_method("purchase_plus_slot"):
		purchased = bool(sm.purchase_plus_slot(target_level_id, target_slot_id, coin_cost))

	if purchased:
		var set_mgr := st.root.get_node_or_null("SettingsManager") if (st and st.root) else null
		if set_mgr != null and set_mgr.has_method("play_sfx"):
			set_mgr.play_sfx("booster_magic")
		var gc := st.root.get_node_or_null("GameController") if (st and st.root) else null
		if gc != null and gc.has_method("haptic_medium"):
			gc.haptic_medium()
		slot_unlocked.emit(target_slot_id)
		_dismiss_dialog()
	else:
		_unlock_consumed = false
		if is_instance_valid(_unlock_btn):
			PremiumPopup.set_button_disabled(_unlock_btn, false)
		if is_instance_valid(_cancel_btn):
			PremiumPopup.set_button_disabled(_cancel_btn, false)
		_show_insufficient_coins(current_coins)


func _show_insufficient_coins(have_coins: int) -> void:
	var st := get_tree()
	var set_mgr := st.root.get_node_or_null("SettingsManager") if (st and st.root) else null
	if set_mgr != null and set_mgr.has_method("play_sfx"):
		set_mgr.play_sfx("level_fail")

	if is_instance_valid(_status_label):
		_status_label.text = "Not enough coins! (%d / %d)" % [have_coins, coin_cost]
		_status_label.visible = true

	var popup_box := _popup_handles.get("popup_container") as Control
	if is_instance_valid(popup_box):
		var origin_x := popup_box.offset_left
		var tw := create_tween()
		tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		tw.tween_property(popup_box, "offset_left", origin_x - 8.0, 0.04)
		tw.tween_property(popup_box, "offset_left", origin_x + 8.0, 0.04)
		tw.tween_property(popup_box, "offset_left", origin_x - 5.0, 0.04)
		tw.tween_property(popup_box, "offset_left", origin_x, 0.04)


func _on_cancel_pressed() -> void:
	if _closing:
		return
	cancelled.emit()
	_dismiss_dialog()


func _on_close_pressed() -> void:
	_on_cancel_pressed()


func _dismiss_dialog() -> void:
	if _closing:
		return
	_closing = true
	PremiumPopup.animate_close(_popup_handles, func():
		if is_instance_valid(self):
			queue_free()
	)
