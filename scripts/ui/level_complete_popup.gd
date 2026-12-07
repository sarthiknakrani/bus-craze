class_name LevelCompletePopup
extends Control

## Victory-only presentation using the existing matte 3D art and button system.
## Reward accounting and navigation remain owned by CarJamLevel.

signal next_pressed

var title_label: Label
var subtitle_label: Label
var reward_card: Control
var reward_coin_icon: Control
var reward_amount_label: Label
var reward_caption_label: Label
var action_button: BaseButton
var action_button_label: Label
var close_button: TextureButton

var _popup_handles: Dictionary = {}
var _acted := false
var _button_slot: Control
var _confetti: VictoryConfetti
var _layout_host: Control
var _collection_pending := false
var _reveal_done := false
var _title_group: Control
var _open_tween: Tween
const DESIGN_WIDTH := 352.0


# A small deterministic burst, rendered in a single CanvasItem. No particles
# or extra resources are allocated during the animation.
class VictoryConfetti extends Control:
	var progress := 1.0:
		set(value):
			progress = value
			queue_redraw()

	func _draw() -> void:
		if progress >= 1.0:
			return
		var palette := [Color("FFCD43"), Color("51C9F7"), Color("66DC8B"), Color("FF7A8C"), Color("FFFFFF")]
		var radius := minf(size.x, size.y * 0.65)
		for i in 96:
			var group := i / 32
			var t := (progress - float(group) * 0.12) / 0.76
			if t < 0.0 or t >= 1.0:
				continue
			var center := size * Vector2(0.50, 0.38) if group == 0 else size * Vector2(0.22 if group == 1 else 0.78, 0.48)
			var a := TAU * float(i % 32) / 32.0 + sin(float(i) * 6.2) * 0.14
			var speed := radius * (0.27 + float((i * 37) % 11) * 0.028)
			var travel := 1.0 - pow(1.0 - t, 1.65)
			var pos := center + Vector2(cos(a), sin(a)) * speed * (0.15 + 1.58 * travel)
			pos.y += radius * 0.45 * t * t
			var w := 2.0 + float(i % 3)
			var h := 4.0 + float(i % 4)
			var rot := a + t * (4.0 + float(i % 5))
			var col: Color = palette[i % palette.size()]
			col.a = 1.0 - smoothstep(0.72, 1.0, t)
			var poly := PackedVector2Array()
			for v in [Vector2(-w,-h), Vector2(w,-h), Vector2(w,h), Vector2(-w,h)]:
				poly.append(pos + v.rotated(rot))
			draw_colored_polygon(poly, col)

func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()


func _build_ui() -> void:
	# Reuse the identical card, raised blue header, typography and button
	# components as Pause, Settings, Shop and No Space.
	_popup_handles = PremiumPopup.build_popup(
		"RewardPopupRoot", "LEVEL COMPLETE", Callable(),
		{"panel_width": DESIGN_WIDTH, "panel_aspect": 0.69, "z_index": 20, "title_font_size": 25}
	)
	var root_ctrl := _popup_handles["root"] as Control
	var dim := _popup_handles["dim"] as ColorRect
	dim.color = Color(0.03, 0.07, 0.16, 0.25)
	add_child(root_ctrl)
	var box := _popup_handles["popup_container"] as Control
	var content := _popup_handles["content"] as Control
	var c_sz := _popup_handles["content_size"] as Vector2
	title_label = _popup_handles["title_label"] as Label
	close_button = _popup_handles["close_button"] as TextureButton
	close_button.hide()
	close_button.disabled = true
	close_button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_group = title_label.get_parent() as Control

	_confetti = VictoryConfetti.new()
	_confetti.name = "VictoryConfetti"
	_confetti.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_confetti.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_ctrl.add_child(_confetti)
	root_ctrl.move_child(_confetti, 1)

	# Responsive host scales the shared popup as one unit on smaller screens.
	_layout_host = Control.new()
	_layout_host.name = "ResponsiveVictoryLayout"
	_layout_host.size = Vector2(box.offset_right - box.offset_left, box.offset_bottom - box.offset_top)
	_layout_host.pivot_offset = _layout_host.size * 0.5
	_layout_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_ctrl.add_child(_layout_host)
	box.reparent(_layout_host, false)
	box.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	box.position = Vector2.ZERO
	box.size = _layout_host.size
	box.pivot_offset = box.size * 0.5
	root_ctrl.resized.connect(_layout_popup)

	var vbox := VBoxContainer.new()
	vbox.name = "BodyVBox"
	vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 7)
	vbox.mouse_filter = Control.MOUSE_FILTER_PASS
	content.add_child(vbox)

	subtitle_label = Label.new()
	subtitle_label.name = "LevelClearLabel"
	subtitle_label.text = "Level 1 cleared!"
	subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ClayStyle.apply_label_style(subtitle_label, 18, PremiumPopup.COL_NAVY_TEXT, Color.TRANSPARENT, 0, Color.TRANSPARENT, Vector2.ZERO, true)
	vbox.add_child(subtitle_label)

	# Reuse the ice-blue row art from settings/shop, rather than a gold card
	# from a separate visual language.
	reward_card = Control.new()
	reward_card.name = "RewardCard"
	reward_card.custom_minimum_size = Vector2(c_sz.x, 57)
	reward_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(reward_card)
	var row_art := PremiumPopup.make_tex_rect(PremiumPopup.TEX_SETTINGS_ROW, Vector2(c_sz.x,57), "RewardBackground")
	row_art.stretch_mode = TextureRect.STRETCH_SCALE
	reward_card.add_child(row_art)
	var amount_row := HBoxContainer.new()
	amount_row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	amount_row.alignment = BoxContainer.ALIGNMENT_CENTER
	amount_row.add_theme_constant_override("separation", 10)
	amount_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	reward_card.add_child(amount_row)
	reward_coin_icon = PremiumPopup.make_tex_rect(PremiumPopup.TEX_COIN_STACK, Vector2(81, 47), "RewardCoinsCluster")
	amount_row.add_child(reward_coin_icon)
	var amount_col := VBoxContainer.new()
	amount_col.alignment = BoxContainer.ALIGNMENT_CENTER
	amount_col.add_theme_constant_override("separation", -4)
	amount_row.add_child(amount_col)
	reward_amount_label = Label.new()
	reward_amount_label.name = "RewardAmountLabel"
	reward_amount_label.text = "+50"
	reward_amount_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ClayStyle.apply_label_style(reward_amount_label, 29, PremiumPopup.COL_GOLD_REWARD, Color("75431A"), 3, Color(0.22,0.10,0.02,0.20), Vector2(0,2), true)
	amount_col.add_child(reward_amount_label)
	reward_caption_label = Label.new()
	reward_caption_label.name = "RewardCaptionLabel"
	reward_caption_label.text = "COINS EARNED"
	reward_caption_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ClayStyle.apply_label_style(reward_caption_label, 11, PremiumPopup.COL_NAVY_TEXT, Color.TRANSPARENT, 0, Color.TRANSPARENT, Vector2.ZERO, true)
	amount_col.add_child(reward_caption_label)

	var button_center := CenterContainer.new()
	button_center.mouse_filter = Control.MOUSE_FILTER_PASS
	vbox.add_child(button_center)
	var btn_w := minf(270.0, c_sz.x * 0.93)
	var next_slot := PremiumPopup.create_slotted_button(PremiumPopup.TEX_BTN_NEXT_LEVEL, Vector2(btn_w, 64), Callable(self, "_emit_next"), "NextLevelButton")
	action_button = next_slot["button"] as TextureButton
	_button_slot = next_slot["slot"] as Control
	button_center.add_child(_button_slot)
	# The actual button asset already contains its typography.
	action_button_label = Label.new()
	action_button_label.name = "ActionButtonCompatLabel"
	action_button_label.text = "NEXT LEVEL"
	action_button_label.hide()
	add_child(action_button_label)
	_layout_popup()


func _layout_popup() -> void:
	if not is_instance_valid(_layout_host):
		return
	var available := size
	if available.x < 1.0 or available.y < 1.0:
		available = get_viewport_rect().size
	var natural := _layout_host.size
	var fit := minf(1.10, minf(available.x * 0.905 / natural.x, available.y * 0.84 / natural.y))
	_layout_host.scale = Vector2.ONE * fit
	_layout_host.position = (available - natural) * 0.5


func _emit_next() -> void:
	if _acted or action_button.disabled:
		return
	_acted = true
	PremiumPopup.set_button_disabled(action_button as TextureButton, true)
	next_pressed.emit()


func allow_retry() -> void:
	_acted=false
	if is_instance_valid(action_button):
		PremiumPopup.set_button_disabled(action_button as TextureButton,false)
		action_button.disabled=false


func configure_and_show(completed_lvl: int, has_next: bool, award_amount: int, _firework_nodes: Array, tweens: Array, hold_for_collection: bool = false) -> void:
	if _open_tween != null and _open_tween.is_valid():
		_open_tween.kill()
	_acted = false
	_collection_pending = hold_for_collection
	_reveal_done = false
	PremiumPopup.set_button_disabled(action_button as TextureButton, false)
	action_button.disabled = true
	title_label.text = "LEVEL COMPLETE"
	subtitle_label.text = "Level %d cleared!" % maxi(1, completed_lvl)
	if not has_next:
		subtitle_label.text = "All levels completed!"
	reward_amount_label.text = "+%d" % maxi(0, award_amount)
	action_button_label.text = "NEXT LEVEL" if has_next else "HOME"
	var button_tex := PremiumPopup.load_tex(PremiumPopup.TEX_BTN_NEXT_LEVEL if has_next else PremiumPopup.TEX_BTN_HOME)
	(action_button as TextureButton).texture_normal = button_tex
	var button_art := action_button.get_node_or_null("VisualWrap/ButtonArt") as TextureRect
	if is_instance_valid(button_art):
		button_art.texture = button_tex
	visible = true

	# Distinct victory choreography: spring-in card, reward reveal,
	# and a brief surrounding confetti burst. All tweens pause-safe and tracked.
	var box := _popup_handles["popup_container"] as Control
	var dim := _popup_handles["dim"] as Control
	box.scale = Vector2(0.58, 0.58)
	box.modulate.a = 0.0
	dim.modulate.a = 0.0
	reward_card.pivot_offset = reward_card.size * 0.5
	reward_card.scale = Vector2(0.78, 0.78)
	reward_card.modulate.a = 0.0
	_button_slot.modulate.a = 0.0
	_confetti.progress = 0.0

	var tw := create_tween()
	_open_tween = tw
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.set_parallel(true)
	tw.tween_property(box, "scale", Vector2.ONE, 0.44).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(box, "modulate:a", 1.0, 0.20)
	tw.tween_property(dim, "modulate:a", 1.0, 0.20)
	tw.tween_property(reward_card, "scale", Vector2.ONE, 0.32).set_delay(0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(reward_card, "modulate:a", 1.0, 0.20).set_delay(0.20)
	tw.tween_property(_button_slot, "modulate:a", 1.0, 0.20).set_delay(0.36)
	tw.tween_property(_confetti, "progress", 1.0, 1.95).set_trans(Tween.TRANS_LINEAR)
	tw.parallel().tween_callback(func():
		_reveal_done = true
		_update_action_ready()
	).set_delay(0.56)
	tweens.append(tw)


func finish_collection() -> void:
	_collection_pending = false
	_update_action_ready()

func _update_action_ready() -> void:
	if is_instance_valid(action_button) and not _acted and _reveal_done and not _collection_pending:
		PremiumPopup.set_button_disabled(action_button as TextureButton, false)
		var punch := _button_slot.create_tween()
		punch.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_button_slot.pivot_offset = _button_slot.size * 0.5
		punch.tween_property(_button_slot, "scale", Vector2(1.06, 1.06), 0.10)
		punch.tween_property(_button_slot, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func stop_effects() -> void:
	if _open_tween != null and _open_tween.is_valid():
		_open_tween.kill()
	if is_instance_valid(_confetti):
		_confetti.progress = 1.0
	if is_instance_valid(reward_card):
		reward_card.scale = Vector2.ONE
		reward_card.modulate.a = 1.0
	if is_instance_valid(_button_slot):
		_button_slot.modulate.a = 1.0
	var dim := _popup_handles.get("dim") as Control
	if is_instance_valid(dim):
		dim.modulate.a = 1.0
	var box := _popup_handles.get("popup_container") as Control
	if is_instance_valid(box):
		box.scale = Vector2.ONE
		box.modulate.a = 1.0
