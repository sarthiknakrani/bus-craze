extends ScrollContainer
## One local gesture owner for touch/mouse dragging. No native/custom inertia conflict.
## Taps are dispatched only after a stationary release over the original button.
var _pointer_down := false
var _pointer_origin := Vector2.ZERO
var _last_pos := Vector2.ZERO
var _dragged := false
var _wheel_tween: Tween
var _wheel_target := 0.0
var _velocity := 0.0
var _last_move_ms := 0
var _touch_index := -1
var _mouse_capture := false
var _candidate: BaseButton
var _actions: Array[BaseButton] = []
var _offset := 0.0
var _block_emulated_until := 0
const TAP_SLOP := 7.0
const MAX_SPEED := 2400.0
const FRICTION := 7.2

func _ready() -> void:
	scroll_deadzone = int(TAP_SLOP)
	follow_focus = false
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
	set_process(false)
	var bar := get_v_scroll_bar()
	bar.custom_minimum_size.x = 5.0
	var rail := StyleBoxFlat.new()
	rail.bg_color = Color("D9E9FA")
	rail.set_corner_radius_all(4)
	rail.content_margin_left = 2
	rail.content_margin_right = 2
	var thumb := rail.duplicate() as StyleBoxFlat
	thumb.bg_color = Color("78B5E7")
	bar.add_theme_stylebox_override("scroll",rail)
	bar.add_theme_stylebox_override("grabber",thumb)
	bar.add_theme_stylebox_override("grabber_highlight",thumb)
	bar.add_theme_stylebox_override("grabber_pressed",thumb)
	bar.add_theme_stylebox_override("scroll_focus",rail)

func register_action(button: BaseButton) -> void:
	_actions.append(button)

func _stop_wheel() -> void:
	if _wheel_tween != null and _wheel_tween.is_valid():
		_wheel_tween.kill()
	_wheel_target = float(scroll_vertical)

func _contains(control: Control,pos: Vector2) -> bool:
	var local: Vector2 = control.get_global_transform_with_canvas().affine_inverse() * pos
	return Rect2(Vector2.ZERO,control.size).has_point(local)

func _find_action(pos: Vector2) -> BaseButton:
	if not _contains(self,pos): return null
	for button in _actions:
		if is_instance_valid(button) and button.is_visible_in_tree() and not button.disabled and _contains(button,pos):
			return button
	return null

func _begin_pointer(pos: Vector2) -> void:
	var moving := absf(_velocity) > 25.0 or (_wheel_tween != null and _wheel_tween.is_valid() and _wheel_tween.is_running())
	_stop_wheel()
	_velocity = 0
	set_process(false)
	_dragged = moving
	_pointer_down = true
	_pointer_origin = pos
	_last_pos = pos
	_last_move_ms = Time.get_ticks_msec()
	_offset = get_v_scroll_bar().value
	_candidate = null if moving else _find_action(pos)
	if is_instance_valid(_candidate): _candidate.button_down.emit()

func _set_offset(value: float) -> void:
	var bar := get_v_scroll_bar()
	var limit := maxf(0.0,bar.max_value-bar.page)
	_offset = clampf(value,0.0,limit)
	bar.value = _offset
	if _offset <= 0.0 and _velocity < 0.0: _velocity = 0
	if _offset >= limit and _velocity > 0.0: _velocity = 0

func _update_pointer(pos: Vector2, event_velocity: float = 0.0) -> void:
	if not _pointer_down: return
	var delta := pos - _last_pos
	var now := Time.get_ticks_msec()
	if not _dragged and pos.distance_to(_pointer_origin) >= TAP_SLOP:
		_dragged = true
		if is_instance_valid(_candidate): _candidate.button_up.emit()
		_candidate = null
	if _dragged:
		_set_offset(_offset - delta.y)
		var dt := clampf((now-_last_move_ms)*0.001,0.008,0.06)
		var sample := -event_velocity if absf(event_velocity) > 1.0 else -delta.y/dt
		_velocity = lerpf(_velocity,clampf(sample,-MAX_SPEED,MAX_SPEED),0.55)
	_last_move_ms = now
	_last_pos = pos

func _end_pointer(pos: Vector2 = Vector2.INF, cancelled: bool = false) -> void:
	if not _pointer_down: return
	if pos == Vector2.INF: pos = _last_pos
	if pos.distance_to(_pointer_origin) >= TAP_SLOP and not _dragged:
		_dragged = true
	_pointer_down = false
	if is_instance_valid(_candidate):
		var button := _candidate
		_candidate = null
		button.button_up.emit()
		if not cancelled and not _dragged and _find_action(pos) == button:
			button.pressed.emit()
	if cancelled or not _dragged or Time.get_ticks_msec()-_last_move_ms > 100:
		_velocity = 0
	if absf(_velocity) > 20.0: set_process(true)
	else: _velocity = 0
	_block_emulated_until = Time.get_ticks_msec() + 100

func allows_action() -> bool:
	return not _dragged and not _pointer_down and absf(_velocity) < 20.0

func _process(delta: float) -> void:
	if _pointer_down:
		set_process(false)
		return
	_set_offset(_offset + _velocity * delta)
	_velocity *= exp(-FRICTION * delta)
	if absf(_velocity) < 18.0:
		_velocity = 0
		set_process(false)

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree(): return
	if event is InputEventScreenTouch or event is InputEventScreenDrag or event is InputEventMouseButton or event is InputEventMouseMotion:
		var pos: Vector2 = event.position
		var inside := _contains(self,pos)
		var over_bar := _contains(get_v_scroll_bar(),pos)
		# Swallow the paired emulated event, not other UI outside the list.
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			if _pointer_down or inside or Time.get_ticks_msec() < _block_emulated_until:
				get_viewport().set_input_as_handled()
			return
		if event is InputEventScreenTouch:
			if event.pressed and inside and not over_bar and _touch_index == -1 and not _mouse_capture:
				_touch_index = event.index
				_begin_pointer(pos)
				get_viewport().set_input_as_handled()
			elif not event.pressed and event.index == _touch_index:
				_end_pointer(pos,event.canceled)
				_touch_index = -1
				get_viewport().set_input_as_handled()
			elif inside and _touch_index != -1:
				get_viewport().set_input_as_handled()
		elif event is InputEventScreenDrag and event.index == _touch_index:
			_update_pointer(pos,event.velocity.y)
			get_viewport().set_input_as_handled()
		elif event is InputEventMouseButton:
			if event.button_index == MOUSE_BUTTON_LEFT:
				if event.pressed and inside and not over_bar and _touch_index == -1:
					_mouse_capture = true
					_begin_pointer(pos)
					get_viewport().set_input_as_handled()
				elif not event.pressed and _mouse_capture:
					_end_pointer(pos,event.canceled)
					_mouse_capture = false
					get_viewport().set_input_as_handled()
			elif event.pressed and inside and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
				var direction := 1.0 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1.0
				_scroll_wheel(direction*maxf(0.25,event.factor))
				get_viewport().set_input_as_handled()
		elif event is InputEventMouseMotion and _mouse_capture:
			_update_pointer(pos,event.velocity.y)
			get_viewport().set_input_as_handled()

func _scroll_wheel(amount: float) -> void:
	_velocity = 0
	set_process(false)
	var bar := get_v_scroll_bar()
	var moving := _wheel_tween != null and _wheel_tween.is_valid() and _wheel_tween.is_running()
	var base := _wheel_target if moving else bar.value
	if moving: _wheel_tween.kill()
	_wheel_target = clampf(base+amount*112.0,0.0,maxf(0.0,bar.max_value-bar.page))
	_wheel_tween = create_tween()
	_wheel_tween.tween_property(bar,"value",_wheel_target,0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func cancel_interaction() -> void:
	_stop_wheel()
	if is_instance_valid(_candidate): _candidate.button_up.emit()
	_candidate = null
	_pointer_down = false
	_touch_index = -1
	_mouse_capture = false
	_dragged = false
	_velocity = 0
	set_process(false)
