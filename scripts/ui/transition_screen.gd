class_name TransitionScreen
extends CanvasLayer

## Fullscreen Loading-Screen-Inspired Transition (~1.00s).
## Sweeps across a bright sunny diorama with an animated progress dock
## (NO title banner text).

signal screen_covered
signal transition_completed

enum TransitionTheme { PLANE = 0, BOAT = 1, RANDOM = 2 }
enum TransitionDirection { UP = 0, DOWN = 1, RANDOM = 2 }

const THEME_PLANE: int = 0
const THEME_BOAT: int = 1
const THEME_RANDOM: int = 2
const DIRECTION_UP: int = 0
const DIRECTION_DOWN: int = 1
const DIRECTION_RANDOM: int = 2

const UiControls := preload("res://scripts/ui/matte_ui_controls.gd")
const TransitionCurtainScript := preload("res://scripts/ui/transition/transition_curtain.gd")

## The drawn boulevard runs off both screen edges. The coach is driven along the visible
## stretch only, so it stays fully on screen for the entire transition.
const JOURNEY_ROAD_U0 := 0.425
const JOURNEY_ROAD_U1 := 0.605
const COVER_DURATION := 0.38
const HOLD_DURATION := 0.30
const REVEAL_DURATION := 0.46
const ClayStyleClass := preload("res://scripts/ui/style_helpers.gd")

var chosen_theme: int = TransitionTheme.PLANE
var chosen_direction: int = TransitionDirection.UP

var _curtain: Control
var _banner_container: Control
var _banner_label: Label
var _progress_bar: Control
var _active_tween: Tween
var _journey_tween: Tween

var reusable := false
var _is_transitioning: bool = false
enum FlowPhase { IDLE, COVERING, COVER_PRESENTED, LOADING, READY_HOLD, REVEALING }
var _flow_phase := FlowPhase.IDLE
var _phase_elapsed := 0.0
var _destination := ""
var _covered_callback: Callable
var _settled_frames := 0
var _load_failed := false
var _load_started_ms := 0
var _pending_scene_path: String = ""
var _cruise_done := false
var _waiting_for_scene := false
var _reveal_started := false
var _dock_layout_size := Vector2.ZERO
var _journey_t: float = 0.0
var _target_journey_t: float = 0.0
var _visual_journey_t: float = 0.0
var _smooth_cruise_active: bool = false
var _load_fill: float = 0.0:
	set(v):
		_load_fill = clampf(v, 0.0, 1.0)
		if _progress_bar != null and is_instance_valid(_progress_bar):
			_progress_bar.queue_redraw()


func _init(theme: int = TransitionTheme.PLANE, direction: int = TransitionDirection.UP) -> void:
	layer = 125
	process_mode = Node.PROCESS_MODE_ALWAYS
	chosen_theme = TransitionTheme.PLANE
	if direction == TransitionDirection.RANDOM:
		chosen_direction = randi() % 2
	else:
		chosen_direction = direction


func _ready() -> void:
	_build_ui()
	_set_journey_t(0.0)


func _build_ui() -> void:
	# 1. Diorama Wipe Curtain
	_curtain = TransitionCurtainScript.new()
	_curtain.name = "Curtain"
	_curtain.current_theme = chosen_theme
	_curtain.current_direction = chosen_direction
	_curtain.coverage = 0.0
	_curtain.set_anchors_preset(Control.PRESET_FULL_RECT)
	_curtain.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_curtain)

	var world_host: Node = _curtain.call("get_world_canvas") if _curtain.has_method("get_world_canvas") else self
	if world_host == null:
		world_host = self

	# 3. Restored Matte-3D Loading Object (progress dock + "LOADING..." caption matching Loading Screen)
	_banner_container = Control.new()
	_banner_container.name = "LoadingStyleDock"
	_banner_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	world_host.add_child(_banner_container)

	_banner_label = Label.new()
	_banner_label.name = "LoadingCaption"
	_banner_label.text = "LOADING..."
	_banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_banner_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ClayStyleClass.apply_label_style(_banner_label, 18, Color.WHITE, Color("092344"), 4, Color(0.0, 0.08, 0.18, 0.45), Vector2(0, 2), true)
	_banner_container.add_child(_banner_label)

	_progress_bar = Control.new()
	_progress_bar.name = "LoadingProgressBar"
	_progress_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_progress_bar.draw.connect(_draw_loading_dock_bar)
	_banner_container.add_child(_progress_bar)

	_layout_loading_dock()


func _layout_loading_dock() -> void:
	if _banner_container == null or not is_instance_valid(_banner_container):
		return
	var vp_size := _get_vp_size()
	if vp_size == _dock_layout_size:
		return
	_dock_layout_size = vp_size
	var s := clampf(minf(vp_size.x / 390.0, vp_size.y / 844.0), 0.78, 1.35)
	var safe_bot := clampf(vp_size.y * 0.048, 34.0, 64.0)
	var dock_w := minf(vp_size.x * 0.72, 286.0 * s)
	var lbl_h := 24.0 * s
	var bar_h := 26.0 * s
	var gap := 6.0 * s
	var dock_h := lbl_h + gap + bar_h
	_banner_container.position = Vector2((vp_size.x - dock_w) * 0.5, vp_size.y - safe_bot - dock_h)
	_banner_container.size = Vector2(dock_w, dock_h)
	if is_instance_valid(_banner_label):
		_banner_label.position = Vector2.ZERO
		_banner_label.size = Vector2(dock_w, lbl_h)
	if is_instance_valid(_progress_bar):
		_progress_bar.position = Vector2(0.0, lbl_h + gap)
		_progress_bar.size = Vector2(dock_w, bar_h)


func _draw_loading_dock_bar() -> void:
	if _progress_bar == null:
		return
	var w := _progress_bar.size.x
	var h := _progress_bar.size.y
	if w <= 6.0 or h <= 6.0:
		return
	var lip := 4.5
	var outer_h := h - lip
	var r := outer_h * 0.5
	UiControls._draw_rrect(_progress_bar, Rect2(0.0, lip + 2.0, w, outer_h), Color(0.02, 0.10, 0.24, 0.26), r)
	UiControls._draw_rrect(_progress_bar, Rect2(0.0, lip, w, outer_h), Color("145094"), r)
	UiControls._draw_rrect(_progress_bar, Rect2(0.0, 0.0, w, outer_h), Color("E6F3FF"), r)

	var groove_pad := 3.5
	var g_h := maxf(8.0, outer_h - groove_pad * 2.0)
	var g_w := maxf(16.0, w - groove_pad * 2.0)
	UiControls._draw_rrect(_progress_bar, Rect2(groove_pad, groove_pad, g_w, g_h), Color("0B2F59"), g_h * 0.5)

	var pct := clampf(_load_fill, 0.0, 1.0)
	if pct <= 0.01:
		return
	var fill_pad := 2.0
	var inner_h := maxf(6.0, g_h - fill_pad * 2.0)
	var inner_r := inner_h * 0.5
	var max_fill_w := maxf(inner_h, g_w - fill_pad * 2.0)
	var fill_w := clampf(max_fill_w * pct, inner_h * 0.9, max_fill_w)
	var fx := groove_pad + fill_pad
	var fy := groove_pad + fill_pad
	UiControls._draw_rrect(_progress_bar, Rect2(fx, fy + 1.0, fill_w, inner_h - 1.0), Color("167CD4"), inner_r)
	UiControls._draw_rrect(_progress_bar, Rect2(fx, fy, fill_w, maxf(4.0, inner_h - 2.0)), Color("2BB8FF"), inner_r)
	UiControls._draw_rrect(_progress_bar, Rect2(fx + inner_r * 0.45, fy + 1.5, maxf(6.0, fill_w - inner_r * 0.9), maxf(2.0, inner_h * 0.26)), Color("8EE9FF"), maxf(1.0, inner_r * 0.24))
	var tip_x := clampf(fx + fill_w - inner_r * 0.65, fx + inner_r, fx + max_fill_w - inner_r * 0.5)
	var tip_y := fy + inner_h * 0.48
	_progress_bar.draw_circle(Vector2(tip_x, tip_y), inner_r * 0.78, Color(0.58, 0.93, 1.0, 0.42))
	_progress_bar.draw_circle(Vector2(tip_x, tip_y), inner_r * 0.44, Color(0.95, 0.99, 1.0, 0.92))


func _get_vp_size() -> Vector2:
	var vp := get_viewport()
	var sz := vp.get_visible_rect().size if vp != null else Vector2(390, 844)
	if sz.x <= 0 or sz.y <= 0:
		sz = Vector2(390, 844)
	return sz


func _set_journey_t(t_norm: float, snap_smooth: bool = true) -> void:
	_journey_t = clampf(t_norm, 0.0, 1.0)
	if snap_smooth:
		_target_journey_t = _journey_t
		_visual_journey_t = _journey_t
	_apply_journey_pose(_journey_t)


func _on_journey_tween_step(t_norm: float) -> void:
	_target_journey_t = clampf(t_norm, 0.0, 1.0)
	_smooth_cruise_active = true


## Applies the cruise journey to the transition: the diorama wipe drives the progress fill.
func _apply_journey_pose(pose_t: float) -> void:
	_layout_loading_dock()
	_load_fill = clampf((pose_t - 0.04) / 0.90, 0.0, 1.0)


## One frame-paced clock for every production scene transition.
## Cover and reveal never advance on a heavy initialization frame.
func _process(delta: float) -> void:
	if not _is_transitioning:
		return
	var dt:=minf(delta,1.0/30.0)
	_phase_elapsed+=dt
	match _flow_phase:
		FlowPhase.COVERING:
			var t:=clampf(_phase_elapsed/COVER_DURATION,0,1)
			_curtain.progress=t*t*(3.0-2.0*t)
			_load_fill=move_toward(_load_fill,0.22,dt*0.8)
			if t>=1.0:
				_flow_phase=FlowPhase.COVER_PRESENTED
				_phase_elapsed=0.0
				_settled_frames=0
		FlowPhase.COVER_PRESENTED:
			# Render a fully opaque curtain before constructing the destination.
			_settled_frames+=1
			if _settled_frames<2:
				return
			_flow_phase=FlowPhase.LOADING
			_phase_elapsed=0.0
			_load_started_ms=Time.get_ticks_msec()
			screen_covered.emit()
			if _covered_callback.is_valid():
				_covered_callback.call()
			if _destination.is_empty():
				_flow_phase=FlowPhase.READY_HOLD
				_settled_frames=0
		FlowPhase.LOADING:
			if _waiting_for_scene:
				return
			var progress_data:Array=[]
			var status:=ResourceLoader.load_threaded_get_status(_destination,progress_data)
			var actual:=float(progress_data[0]) if not progress_data.is_empty() else 0.0
			_load_fill=move_toward(_load_fill,maxf(_load_fill,0.22+0.60*actual),dt*1.8)
			if status==ResourceLoader.THREAD_LOAD_LOADED:
				var packed:=ResourceLoader.load_threaded_get(_destination) as PackedScene
				_waiting_for_scene=true
				var tree:=get_tree()
				var err:=tree.change_scene_to_packed(packed) if packed!=null else ERR_CANT_OPEN
				if err==OK:
					await tree.scene_changed
					if not is_inside_tree():return
				else:
					_load_failed=true
					push_warning("Transition scene change failed: %s"%err)
				_waiting_for_scene=false
				_flow_phase=FlowPhase.READY_HOLD
				_phase_elapsed=0.0
				_settled_frames=0
			elif status!=ResourceLoader.THREAD_LOAD_IN_PROGRESS or Time.get_ticks_msec()-_load_started_ms>20000:
				_load_failed=true
				push_warning("Transition destination not ready: "+_destination)
				_flow_phase=FlowPhase.READY_HOLD
				_phase_elapsed=0.0
				_settled_frames=0
		FlowPhase.READY_HOLD:
			# Destination has entered the tree: give its viewport and meshes
			# three rendered frames to settle behind the fully covered scene.
			_settled_frames+=1
			_load_fill=move_toward(_load_fill,1.0,dt*2.5)
			if _settled_frames>=3 and _phase_elapsed>=HOLD_DURATION and _load_fill>=0.999:
				_curtain.current_phase=TransitionCurtainScript.CurtainPhase.REVEAL
				_curtain.progress=0.0
				_flow_phase=FlowPhase.REVEALING
				_phase_elapsed=0.0
		FlowPhase.REVEALING:
			var t:=clampf(_phase_elapsed/REVEAL_DURATION,0,1)
			_curtain.progress=t*t*(3.0-2.0*t)
			if t>=1.0:
				_is_transitioning=false
				_flow_phase=FlowPhase.IDLE
				_curtain.set_hero_driving(false)
				if _load_failed:
					var scene:=get_tree().current_scene
					if is_instance_valid(scene) and scene.has_method("recover_failed_transition"):
						scene.recover_failed_transition()
				transition_completed.emit()
				if reusable:
					hide()
					_curtain.set_coach_rendering(false)
				else:
					queue_free()

func start_transition(target_scene_path: String = "", on_covered: Callable = Callable(), custom_banner: String = "") -> void:
	if _is_transitioning:
		return
	_is_transitioning=true
	_destination=target_scene_path
	_covered_callback=on_covered
	_flow_phase=FlowPhase.COVERING
	_phase_elapsed=0.0
	_load_failed=false
	_waiting_for_scene=false
	_load_fill=0.0
	show()
	_curtain.set_coach_rendering(true)
	if not _destination.is_empty() and ResourceLoader.exists(_destination):
		var status:=ResourceLoader.load_threaded_get_status(_destination)
		if status!=ResourceLoader.THREAD_LOAD_IN_PROGRESS and status!=ResourceLoader.THREAD_LOAD_LOADED:
			ResourceLoader.load_threaded_request(_destination,"",false)
	if is_instance_valid(_banner_label):
		_banner_label.text=custom_banner if custom_banner!="" else "LOADING..."
	_play_transit_haptic()
	_curtain.set_hero_driving(true)
	_curtain.current_phase=TransitionCurtainScript.CurtainPhase.COVER
	_curtain.progress=0.0


func _run_curtain_cover(on_done: Callable, duration: float) -> void:
	_curtain.current_phase = TransitionCurtainScript.CurtainPhase.COVER
	_curtain.progress = 0.0

	if _active_tween != null and _active_tween.is_valid():
		_active_tween.kill()

	_active_tween = create_tween().set_parallel(true)
	_active_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_active_tween.tween_property(_curtain, "progress", 1.0, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	_active_tween.chain().tween_callback(func():
		if on_done.is_valid():
			on_done.call()
	)


func _run_curtain_reveal(on_done: Callable, duration: float) -> void:
	_curtain.current_phase = TransitionCurtainScript.CurtainPhase.REVEAL
	_curtain.progress = 0.0

	if _active_tween != null and _active_tween.is_valid():
		_active_tween.kill()

	_active_tween = create_tween().set_parallel(true)
	_active_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_active_tween.tween_property(_curtain, "progress", 1.0, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	_active_tween.chain().tween_callback(func():
		if on_done.is_valid():
			on_done.call()
	)


## Compatibility entrypoints for standalone QA scripts (drives the curtain and journey smoothly).
func cover(on_done: Callable = Callable(), duration: float = COVER_DURATION) -> void:
	if _journey_tween != null and _journey_tween.is_valid():
		_journey_tween.kill()
	_journey_tween = create_tween()
	_journey_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_journey_tween.tween_method(Callable(self, "_set_journey_t"), 0.0, 0.46, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	if _curtain.has_method("set_hero_driving"):
		_curtain.call("set_hero_driving", true)
	_run_curtain_cover(on_done, duration)


func reveal(on_done: Callable = Callable(), duration: float = REVEAL_DURATION) -> void:
	if _journey_tween != null and _journey_tween.is_valid():
		_journey_tween.kill()
	_journey_tween = create_tween()
	_journey_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_journey_tween.tween_method(Callable(self, "_set_journey_t"), _journey_t, 1.0, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	if _curtain.has_method("set_hero_driving"):
		_curtain.call("set_hero_driving", false)
	_run_curtain_reveal(on_done, duration)


func _play_transit_haptic() -> void:
	var gc = Engine.get_main_loop().root.get_node_or_null("GameController")
	if gc != null and gc.has_method("haptic_light"):
		gc.haptic_light()
