class_name OutOfSpacePopup
extends Control

## Modular "No Space" failure popup constructed from independent matte 3D
## components: background panel, header, yellow bus & clouds, red close button,
## red warning icon, three-bus parking illustration, and independent Home + Retry
## TextureButtons.

signal retry_pressed
signal home_pressed

var title_label: Label
var subtitle_label: Label
var reward_stub: Control
var result_btn_stub: Button
var retry_button: BaseButton
var home_button: BaseButton
var close_button: BaseButton

var _popup_handles: Dictionary = {}
var _warning_rect: TextureRect
var _buses_rect: TextureRect
var _acted: bool = false
var _ui_built: bool = false


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	ensure_built()


func ensure_built() -> void:
	if _ui_built:
		return
	_ui_built = true
	_build_ui()


func _build_ui() -> void:
	var handles := PremiumPopup.build_popup(
		"NoSpacePopupRoot",
		"No Space",
		Callable(self, "_on_close_pressed"),
		{"panel_aspect": 0.88, "z_index": 20}
	)
	_popup_handles = handles
	# DimOverlay is managed both here and by CarJamLevel ResultOverlay; keep inner dim subtle
	var inner_dim := handles["dim"] as ColorRect
	if is_instance_valid(inner_dim):
		inner_dim.color = Color(0.03, 0.07, 0.16, 0.25)

	var root_ctrl := handles["root"] as Control
	var content := handles["content"] as Control
	var c_sz := handles["content_size"] as Vector2
	close_button = handles["close_button"] as TextureButton
	title_label = handles["title_label"] as Label
	add_child(root_ctrl)

	var vbox := VBoxContainer.new()
	vbox.name = "BodyVBox"
	vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 10)
	content.add_child(vbox)

	# 1. Red warning triangle illustration
	var warn_center := CenterContainer.new()
	warn_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(warn_center)
	var warn_w := minf(136.0, c_sz.x * 0.45)
	var warn_h := warn_w * (96.0 / 293.0)
	_warning_rect = PremiumPopup.make_tex_rect(
		PremiumPopup.TEX_WARNING_ICON,
		Vector2(warn_w, warn_h),
		"WarningIcon"
	)
	_warning_rect.pivot_offset = _warning_rect.size * 0.5
	warn_center.add_child(_warning_rect)

	# 2. Three-bus full parking lot illustration
	var buses_center := CenterContainer.new()
	buses_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(buses_center)
	var buses_w := minf(264.0, c_sz.x * 0.88)
	var buses_h := buses_w * (214.0 / 598.0)
	_buses_rect = PremiumPopup.make_tex_rect(
		PremiumPopup.TEX_NO_SPACE_BUSES,
		Vector2(buses_w, buses_h),
		"NoSpaceBuses"
	)
	buses_center.add_child(_buses_rect)

	# Compatibility stubs expected by CarJamLevel inspection handles
	subtitle_label = Label.new()
	subtitle_label.visible = false
	add_child(subtitle_label)

	reward_stub = Control.new()
	reward_stub.visible = false
	var rl := Label.new()
	reward_stub.add_child(rl)
	add_child(reward_stub)

	result_btn_stub = Button.new()
	result_btn_stub.visible = false
	var bl := Label.new()
	bl.name = "ButtonLabel"
	result_btn_stub.add_child(bl)
	add_child(result_btn_stub)

	# 3. Independent Home (blue) & Retry (green, single-arrow) TextureButtons strictly inside container
	var btn_sz := PremiumPopup.compute_pair_button_size(c_sz.x, 10.0, 132.0 / 313.0)
	var btn_w := btn_sz.x
	var btn_h := btn_sz.y
	var btn_hbox := HBoxContainer.new()
	btn_hbox.name = "ActionsHBox"
	btn_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_hbox.add_theme_constant_override("separation", 10)
	vbox.add_child(btn_hbox)

	var home_slot := PremiumPopup.create_slotted_button(
		PremiumPopup.TEX_BTN_HOME,
		Vector2(btn_w, btn_h),
		Callable(self, "_on_home_pressed"),
		"HomeButton"
	)
	home_button = home_slot["button"] as TextureButton
	btn_hbox.add_child(home_slot["slot"])

	var retry_slot := PremiumPopup.create_slotted_button(
		PremiumPopup.TEX_BTN_RETRY,
		Vector2(btn_w, btn_h),
		Callable(self, "_on_retry_pressed"),
		"RetryButton"
	)
	retry_button = retry_slot["button"] as TextureButton
	btn_hbox.add_child(retry_slot["slot"])


func _on_retry_pressed() -> void:
	if _acted:
		return
	_acted = true
	if retry_button is TextureButton:
		PremiumPopup.set_button_disabled(retry_button as TextureButton, true)
	if home_button is TextureButton:
		PremiumPopup.set_button_disabled(home_button as TextureButton, true)
	retry_pressed.emit()


func _on_home_pressed() -> void:
	if _acted:
		return
	_acted = true
	if retry_button is TextureButton:
		PremiumPopup.set_button_disabled(retry_button as TextureButton, true)
	if home_button is TextureButton:
		PremiumPopup.set_button_disabled(home_button as TextureButton, true)
	home_pressed.emit()


func _on_close_pressed() -> void:
	# Safe failure-state exit without allowing invalid gameplay to resume
	_on_home_pressed()


func show_warning(_tweens: Array) -> void:
	_acted = false
	if is_instance_valid(retry_button):
		retry_button.visible = true
		if retry_button is TextureButton:
			PremiumPopup.set_button_disabled(retry_button as TextureButton, false)
	if is_instance_valid(home_button):
		home_button.visible = true
		if home_button is TextureButton:
			PremiumPopup.set_button_disabled(home_button as TextureButton, false)
	if is_instance_valid(title_label):
		title_label.text = "No Space"

	visible = true
	PremiumPopup.animate_open(_popup_handles)


func stop_effects() -> void:
	if is_instance_valid(_warning_rect):
		_warning_rect.scale = Vector2.ONE
	var box := _popup_handles.get("popup_container") as Control
	if is_instance_valid(box):
		box.scale = Vector2.ONE
		box.modulate.a = 1.0
