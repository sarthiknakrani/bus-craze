extends BaseButton
class_name MatteBluePlayButton

## Exact Approved 3D Play Button Control (`res://assets/ui/supplied/play_button.png`).
## Displays the original 3D clay Play button still at rest, with simple push-back animation on click.

const UiControls := preload("res://scripts/ui/matte_ui_controls.gd")

const PRESS_SCALE := 0.94

var _art_rect: TextureRect = null
var _press_tween: Tween = null


func _init() -> void:
	focus_mode = Control.FOCUS_NONE
	mouse_filter = Control.MOUSE_FILTER_STOP
	action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	button_down.connect(_on_btn_down)
	button_up.connect(_on_btn_up)
	mouse_exited.connect(_on_mouse_exited)
	pressed.connect(_on_btn_pressed)
	_build_children()
	set_process(false)


func _ready() -> void:
	_update_pivot()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_update_pivot()


func _build_children() -> void:
	if _art_rect != null:
		return
	_art_rect = TextureRect.new()
	_art_rect.name = "SuppliedPlayArt"
	_art_rect.texture = UiControls.load_ui_texture(UiControls.TEX_PLAY_BTN)
	_art_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_art_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_art_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_art_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_art_rect)


func get_native_aspect_ratio() -> float:
	if _art_rect != null and _art_rect.texture != null:
		var sz := _art_rect.texture.get_size()
		if sz.y > 0.0:
			return sz.x / sz.y
	return 917.0 / 399.0


func configure_scale(_ui_scale: float) -> void:
	_update_pivot()


func _update_pivot() -> void:
	if size.x > 0.0 and size.y > 0.0:
		pivot_offset = size * 0.5
		if is_instance_valid(_art_rect):
			_art_rect.pivot_offset = _art_rect.size * 0.5


func _tween_scale(target: float, dur: float) -> void:
	_update_pivot()
	if _press_tween != null and _press_tween.is_valid():
		_press_tween.kill()
	var vis: Control = _art_rect if is_instance_valid(_art_rect) else (self as Control)
	if not is_inside_tree():
		vis.scale = Vector2(target, target)
		return
	_press_tween = create_tween()
	_press_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_press_tween.tween_property(vis, "scale", Vector2(target, target), dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _on_btn_down() -> void:
	_tween_scale(PRESS_SCALE, 0.05)


func _on_btn_up() -> void:
	_tween_scale(1.0, 0.07)


func _on_mouse_exited() -> void:
	var vis: Control = _art_rect if is_instance_valid(_art_rect) else (self as Control)
	if not is_pressed() and vis.scale != Vector2.ONE:
		_tween_scale(1.0, 0.07)


func _on_btn_pressed() -> void:
	var st := get_tree() if is_inside_tree() else null
	var sm := st.root.get_node_or_null("SettingsManager") if (st != null and st.root != null) else null
	if sm != null and sm.has_method("play_ui_click"):
		sm.play_ui_click()
