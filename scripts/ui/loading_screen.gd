class_name LoadingScreen
extends Control

## Direct loading world with one live coach continuing into Home.

signal loading_completed
signal dismiss_started

const ClayStyle := preload("res://scripts/ui/style_helpers.gd")
const UiControls := preload("res://scripts/ui/matte_ui_controls.gd")
const CoastalSceneArtClass := preload("res://scripts/ui/coastal_scene_art.gd")
const HeroRoadBusRigClass := preload("res://scripts/ui/hero_road_bus_rig.gd")

const BG_ART_PATH := "res://assets/loading/globe_loading_bg.png"
const HERO_BUS_CUTOUT_PATH := CoastalSceneArtClass.HERO_BUS_CUTOUT_PATH
const HERO_PASSENGERS_PATH := "res://assets/loading/hero_passengers_deck.png"
const HERO_BUS_SHADOW_PATH := CoastalSceneArtClass.HERO_BUS_SHADOW_PATH
const HERO_WHEEL_DISC_PATH := CoastalSceneArtClass.HERO_WHEEL_DISC_PATH
const HERO_ROAD_DASH_PATH := HeroRoadBusRigClass.HERO_ROAD_DASH_PATH
const HERO_ROAD_OCCLUDER_PATH := HeroRoadBusRigClass.HERO_ROAD_OCCLUDER_PATH

const HERO_3D_WHEEL_SHADER_CODE := CoastalSceneArtClass.HERO_3D_WHEEL_SHADER_CODE

const BG_SOURCE_SIZE := Vector2(768.0, 1376.0)

const HERO_CUTOUT_HALF := Vector2(270.0, 230.0)
const LOADING_BUS_CENTER := Vector2(390.0, 720.0)
const LOADING_BUS_SCALE := 0.88
const HERO_OCCLUDER_POS := Vector2(200.0, 855.0)
const FRONT_WHEEL_POS := Vector2(54.8, 164.5)
const FRONT_WHEEL_SCALE := Vector2((21.4 * 2.0) / 124.0, (35.4 * 2.0) / 124.0)
const FRONT_WHEEL_TILT := 0.15
const REAR_WHEEL_POS := Vector2(161.2, 105.2)
const REAR_WHEEL_SCALE := Vector2((17.6 * 2.0) / 124.0, (28.2 * 2.0) / 124.0)
const REAR_WHEEL_TILT := 0.14
const BUS_LANE_DIR := Vector2(-0.80, 0.60)
const ROAD_T_START := 0.0
const ROAD_T_END := 1.0
const FRONT_WHEEL_EFF_RADIUS := 28.0
const WHEEL_OMEGA := 4.4

var _loading_bar: Range

var _sky_fade: TextureRect
var _bg_art: TextureRect
var _scene_fx_root: HeroRoadBusRigClass
var _startup_world: Node2D
var _dock_root: Control
var _dock_base_pos: Vector2 = Vector2.ZERO
var _dock_bar_canvas: Control
var _percent_label: Label
var _font: Font = null
var handoff_to_home: bool = false
const TextSplash := preload("res://scripts/ui/text_crack_splash.gd")
var show_text_splash := false
var _text_splash: Control

const BusVisual3DClass := preload("res://scripts/gameplay/bus_visual_3d.gd")
const PassengerVisual3DClass := preload("res://scripts/gameplay/passenger_visual_3d.gd")
const CarJamStage3DClass := preload("res://scripts/gameplay/car_jam_stage_3d.gd")

var _resources_to_load: Array[String] = [
	"res://scenes/gameplay/car_jam_level.tscn",
	"res://assets/models/screenshot_3d_background.glb",
	"res://assets/models/busjam_pack/buses/bus_blue.glb",
	"res://assets/prebaked/busjam_passenger_vat.res",
	"res://assets/models/passengers/passenger_blue.glb",
	"res://assets/fonts/Fredoka-Bold.ttf",
	"res://assets/ui/premium_3d/transition_diorama_bg.png",
	"res://assets/ui/premium_3d/transition_buses/bus_blue_flag.png",
	"res://assets/ui/premium_3d/transition_buses/bus_green_flag.png",
	"res://assets/ui/premium_3d/transition_buses/bus_red_party.png",
	"res://assets/ui/premium_3d/transition_buses/bus_purple_flag.png"
]
const BAKED_CACHE_PATH := "res://assets/prebaked/"
const StartupBake := preload("res://scripts/gameplay/startup_baked_cache.gd")
var _prewarm_step: int = 0
var _cache_installed := false
var _baked_current_level := 1
var _loaded_resources: Dictionary = {}
var _loading_prepared := false
var _prepare_frames := 0
var _transition_prepared:=false
var _level_geometry_prepared:=false
var _prewarm_cooldown: int = 0
var _loads_started: bool = false
var _last_drawn_progress: float = -1.0

var _active_loads: Array[String] = []
var _target_progress: float = 0.0
var _display_progress: float = 0.0
var _is_completed: bool = false
var _is_dismissing: bool = false
var min_display_time: float = 3.0
var _elapsed_time: float = 0.0


func _init() -> void:
	name = "LoadingScreen"
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	z_index = 25
	if ResourceLoader.exists("res://assets/fonts/Fredoka-Bold.ttf"):
		_font = load("res://assets/fonts/Fredoka-Bold.ttf")


func _ready() -> void:
	_build_ui()
	_update_layout()
	var vp := get_viewport()
	if vp != null and not vp.size_changed.is_connected(_on_viewport_size_changed):
		vp.size_changed.connect(_on_viewport_size_changed)
	if not resized.is_connected(_on_viewport_size_changed):
		resized.connect(_on_viewport_size_changed)
	_start_genuine_loading()
	if show_text_splash and DisplayServer.get_name() != "headless":
		_text_splash = TextSplash.new()
		add_child(_text_splash)
		_text_splash.finished.connect(func():
			_text_splash = null
			_prepare_transition_when_ready.call_deferred())
	elif DisplayServer.get_name()!="headless":
		_prepare_transition_when_ready.call_deferred()

func _prepare_transition_when_ready() -> void:
	if not is_inside_tree() or is_queued_for_deletion():
		return
	var tm:=get_tree().root.get_node_or_null("TransitionManager")
	_transition_prepared=tm==null or tm.prepare_transition()


func _on_viewport_size_changed() -> void:
	_update_layout()


func _build_ui() -> void:
	for c in get_children():
		c.queue_free()

	_sky_fade = TextureRect.new()
	_sky_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_sky_fade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_sky_fade.stretch_mode = TextureRect.STRETCH_SCALE
	_sky_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l_grad := Gradient.new()
	l_grad.offsets = PackedFloat32Array([0.0, 0.25, 0.50, 0.72, 0.85, 1.0])
	l_grad.colors = PackedColorArray([
		Color("139EFF"), Color("42C7FF"), Color("DABFE5"),
		Color("F3E3CB"), Color("16A4C4"), Color("006FBD")
	])
	var l_gtex := GradientTexture2D.new()
	l_gtex.width = 4
	l_gtex.height = 128
	l_gtex.fill_from = Vector2(0.0, 0.0)
	l_gtex.fill_to = Vector2(0.0, 1.0)
	l_gtex.gradient = l_grad
	_sky_fade.texture = l_gtex
	add_child(_sky_fade)

	_bg_art = TextureRect.new()
	_bg_art.name = "StaticLoadingArt"
	_bg_art.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg_art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_bg_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(BG_ART_PATH):
		_bg_art.texture = load(BG_ART_PATH) as Texture2D
	add_child(_bg_art)

	# Show the loading world immediately, with no separate splash overlay.
	_startup_world=Node2D.new()
	_startup_world.name="ContinuousStartupWorld"
	add_child(_startup_world)
	_bg_art.reparent(_startup_world,false)
	_bg_art.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_build_hero_bus_rig()
	_scene_fx_root.reparent(_startup_world,false)

	# Bottom Clean 3D Pill Progress Dock
	_dock_root = Control.new()
	_dock_root.name = "LoadingDock"
	_dock_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dock_root)

	_percent_label = Label.new()
	_percent_label.name = "LoadingLabel"
	_percent_label.text = "0%"
	_percent_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_percent_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_percent_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ClayStyle.apply_label_style(_percent_label, 18, Color.WHITE, Color("092344"), 4, Color(0.0, 0.08, 0.18, 0.45), Vector2(0, 2), true)
	_dock_root.add_child(_percent_label)

	_dock_bar_canvas = Control.new()
	_dock_bar_canvas.name = "Clean3DProgressBar"
	_dock_bar_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dock_bar_canvas.draw.connect(_draw_clean_3d_bar)
	_dock_root.add_child(_dock_bar_canvas)

	var pb := ProgressBar.new()
	pb.name = "LoadingProgressBar"
	pb.visible = false
	pb.min_value = 0.0
	pb.max_value = 100.0
	pb.value = 0.0
	add_child(pb)
	_loading_bar = pb


func _update_layout() -> void:
	var vp := get_viewport()
	var vp_size := vp.get_visible_rect().size if vp != null else Vector2(390, 844)
	if vp_size.x <= 0.0 or vp_size.y <= 0.0:
		vp_size = Vector2(390, 844)

	var s := clampf(minf(vp_size.x / 390.0, vp_size.y / 844.0), 0.78, 1.35)
	var host_size := size if (size.x > 0.0 and size.y > 0.0) else vp_size
	var is_landscape := host_size.x > host_size.y * 1.05 and host_size.y > 0.0
	if _bg_art != null and is_instance_valid(_bg_art):
		_bg_art.position=Vector2.ZERO
		_bg_art.size=host_size
		_bg_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED if is_landscape else TextureRect.STRETCH_KEEP_ASPECT_COVERED
	if _scene_fx_root != null and is_instance_valid(_scene_fx_root):
		_scene_fx_root.fit_to_host(host_size)

	var safe_bot := clampf(vp_size.y * 0.075, 48.0, 96.0)
	var dock_w := minf(vp_size.x * 0.76, 304.0 * s)
	var label_h := 26.0 * s
	var bar_h := 28.0 * s
	var gap := 6.0 * s
	var dock_h := label_h + gap + bar_h
	var dock_x := (vp_size.x - dock_w) * 0.5
	var dock_y := vp_size.y - safe_bot - dock_h

	_dock_base_pos = Vector2(dock_x, dock_y)
	if _dock_root != null and is_instance_valid(_dock_root):
		_dock_root.position = _dock_base_pos
		_dock_root.size = Vector2(dock_w, dock_h)

	if _percent_label != null and is_instance_valid(_percent_label):
		_percent_label.position = Vector2(0.0, 0.0)
		_percent_label.size = Vector2(dock_w, label_h)
		if _percent_label.label_settings != null:
			_percent_label.label_settings.font_size = maxi(15, int(round(18.0 * s)))

	if _dock_bar_canvas != null and is_instance_valid(_dock_bar_canvas):
		_dock_bar_canvas.position = Vector2(0.0, label_h + gap)
		_dock_bar_canvas.size = Vector2(dock_w, bar_h)

	if is_instance_valid(_scene_fx_root):
		_scene_fx_root.align_live_bus()


func _draw_clean_3d_bar() -> void:
	if _dock_bar_canvas == null:
		return
	var w := _dock_bar_canvas.size.x
	var h := _dock_bar_canvas.size.y
	if w <= 6.0 or h <= 6.0:
		return

	var lip := 4.5
	var outer_h := h - lip
	var r := outer_h * 0.5
	# Clean 3D frosted cream & cerulean capsule frame matching Home Screen buttons
	UiControls._draw_rrect(_dock_bar_canvas, Rect2(0.0, lip + 2.0, w, outer_h), Color(0.02, 0.10, 0.24, 0.26), r)
	UiControls._draw_rrect(_dock_bar_canvas, Rect2(0.0, lip, w, outer_h), Color("145094"), r)
	UiControls._draw_rrect(_dock_bar_canvas, Rect2(0.0, 0.0, w, outer_h), Color("E6F3FF"), r)

	# Recessed marine groove
	var groove_pad := 3.5
	var g_h := maxf(8.0, outer_h - groove_pad * 2.0)
	var g_w := maxf(16.0, w - groove_pad * 2.0)
	var g_r := g_h * 0.5
	UiControls._draw_rrect(_dock_bar_canvas, Rect2(groove_pad, groove_pad, g_w, g_h), Color("0B2F59"), g_r)

	var pct := clampf(_display_progress, 0.0, 1.0)
	if pct <= 0.01:
		return
	var fill_pad := 2.0
	var inner_h := maxf(6.0, g_h - fill_pad * 2.0)
	var inner_r := inner_h * 0.5
	var max_fill_w := maxf(inner_h, g_w - fill_pad * 2.0)
	var fill_w := clampf(max_fill_w * pct, inner_h * 0.9, max_fill_w)
	var fx := groove_pad + fill_pad
	var fy := groove_pad + fill_pad

	# Vibrant 3D sky-blue progress fill with crisp top dome rim + active glowing orb
	UiControls._draw_rrect(_dock_bar_canvas, Rect2(fx, fy + 1.0, fill_w, inner_h - 1.0), Color("167CD4"), inner_r)
	UiControls._draw_rrect(_dock_bar_canvas, Rect2(fx, fy, fill_w, maxf(4.0, inner_h - 2.0)), Color("2BB8FF"), inner_r)
	UiControls._draw_rrect(_dock_bar_canvas, Rect2(fx + inner_r * 0.45, fy + 1.5, maxf(6.0, fill_w - inner_r * 0.9), maxf(2.0, inner_h * 0.26)), Color("8EE9FF"), maxf(1.0, inner_r * 0.24))

	var tip_x := clampf(fx + fill_w - inner_r * 0.65, fx + inner_r, fx + max_fill_w - inner_r * 0.5)
	var tip_y := fy + inner_h * 0.48
	_dock_bar_canvas.draw_circle(Vector2(tip_x, tip_y), inner_r * 0.78, Color(0.58, 0.93, 1.0, 0.42))
	_dock_bar_canvas.draw_circle(Vector2(tip_x, tip_y), inner_r * 0.44, Color(0.95, 0.99, 1.0, 0.92))


func _start_genuine_loading() -> void:
	if DisplayServer.get_name() == "headless":
		_target_progress = 1.0
		_display_progress = 1.0
		_finish_loading()
		return

	_active_loads.clear()
	_loaded_resources.clear()
	var gc := get_tree().root.get_node_or_null("GameController")
	_baked_current_level = clampi(int(gc.current_level_number),1,250) if gc != null else 1
	_resources_to_load.append("res://levels/level_%03d.tres" % _baked_current_level)
	for name in ["vehicles","passengers","stage","level_%03d"%_baked_current_level]:
		var path: String = BAKED_CACHE_PATH + name + ".res"
		if ResourceLoader.exists(path) and not _resources_to_load.has(path):
			_resources_to_load.append(path)
	_loads_started = false
	_prewarm_step = 0
	_prewarm_cooldown = 0
	_target_progress = 0.36


func _begin_deferred_loads() -> void:
	if _loads_started:
		return
	_loads_started = true
	_active_loads.clear()
	for path in _resources_to_load:
		if ResourceLoader.exists(path):
			var err := ResourceLoader.load_threaded_request(path, "", false)
			if err == OK:
				_active_loads.append(path)
	if _active_loads.is_empty():
		_target_progress = 1.0


# Acquire already-loaded data only; do not build meshes here. If a cache
# is absent, the existing staged procedural builders remain the fallback.
func _install_baked_resources() -> void:
	for path in _active_loads:
		if ResourceLoader.load_threaded_get_status(path)==ResourceLoader.THREAD_LOAD_LOADED:
			var res:=ResourceLoader.load_threaded_get(path)
			_loaded_resources[path]=res
			var bake:=res as StartupBake
			if bake==null or bake.version!=1:
				continue
			var ok:=false
			match path.get_file():
				"busjam_passenger_vat.res": ok=preload("res://scripts/gameplay/busjam_passenger_pack.gd").install_cache(bake)
				"vehicles.res": ok=BusVisual3DClass.install_startup_bake(bake.payload)
				"passengers.res": ok=PassengerVisual3DClass.install_startup_bake(bake.payload)
				"stage.res": ok=CarJamStage3DClass.install_startup_bake(bake.payload)
				_: ok=CarJamStage3DClass.install_level_startup_bake(_baked_current_level,bake.payload)
			if not ok:
				push_warning("Startup cache fallback: "+path)
			else:
				print("STARTUP_BAKE_RESTORED ",path)

func _process(delta: float) -> void:
	# Keep synchronous cache/mesh preparation out of the one-second animation.
	# Threaded resource requests can still start under the splash.
	if is_instance_valid(_text_splash):
		if not _loads_started and _text_splash._elapsed >= 0.12:
			_begin_deferred_loads()
		return
	var dt := minf(delta, 1.0/30.0)
	# Present the loading view before doing staged resource preparation.
	_elapsed_time+=dt
	if not _is_completed and not _is_dismissing and not _loading_prepared:
		if not _loads_started and _elapsed_time>=0.10:
			_begin_deferred_loads()
		var resources_ready:=_loads_started
		for path in _active_loads:
			if ResourceLoader.load_threaded_get_status(path)==ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				resources_ready=false
				break
		if resources_ready:
			if not _cache_installed:
				_install_baked_resources()
				_cache_installed=true
				_prewarm_step=-1
			elif _prewarm_step==0:
				BusVisual3DClass.prewarm_meshes()
			elif _prewarm_step==1:
				PassengerVisual3DClass.prewarm_meshes()
			elif _prewarm_step==2:
				CarJamStage3DClass.prewarm_static_assets()
			elif _prewarm_step<3+PassengerView.EMOJI_MOODS.size():
				PassengerView.prewarm_emoji_texture(_prewarm_step-3)
			elif not _level_geometry_prepared:
				var gc:=get_tree().root.get_node_or_null("GameController")
				if gc!=null:
					var id:=int(gc.current_level_number)
					if id>=2:
						CarJamStage3DClass.prewarm_static_assets(id,TrackShapeDefinition.create_for_level(id))
				_level_geometry_prepared=true
			elif not _transition_prepared:
				_prepare_transition_when_ready()
			else:
				_prepare_frames+=1
				if _prepare_frames>=3:
					_loading_prepared=true
			_prewarm_step=mini(_prewarm_step+1,3+PassengerView.EMOJI_MOODS.size())
	_update_hero_bus_animation(dt)

	if _is_completed or _is_dismissing:
		return

	if not _loads_started:
		_target_progress = 0.36
	elif not _active_loads.is_empty():
		var total_p: float = 0.0
		var progress_arr: Array = []
		for path in _active_loads:
			progress_arr.clear()
			var status := ResourceLoader.THREAD_LOAD_LOADED if _loaded_resources.has(path) else ResourceLoader.load_threaded_get_status(path, progress_arr)
			if _loaded_resources.has(path) or status == ResourceLoader.THREAD_LOAD_LOADED:
				total_p += 1.0
			elif status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				total_p += float(progress_arr[0]) if progress_arr.size() > 0 else 0.1
			else:
				total_p += 1.0
		_target_progress = lerpf(0.36, 1.0, clampf(total_p / float(_active_loads.size()), 0.0, 1.0))
	else:
		_target_progress = 1.0

	var active_load_elapsed := maxf(0.0, _elapsed_time - 0.35)
	var min_time_cap: float = clampf(active_load_elapsed / maxf(0.1, min_display_time - 0.35), 0.0, 1.0)
	var effective_target: float = minf(_target_progress, min_time_cap)
	if not _loading_prepared:
		effective_target=minf(effective_target,0.95)
	_display_progress = move_toward(_display_progress, effective_target, dt * 1.45)

	if absf(_display_progress - _last_drawn_progress) > 0.002:
		_last_drawn_progress = _display_progress
		if _loading_bar != null and is_instance_valid(_loading_bar):
			_loading_bar.value = _display_progress * 100.0
		if _dock_bar_canvas != null and is_instance_valid(_dock_bar_canvas) and _dock_root != null and _dock_root.modulate.a > 0.01:
			_dock_bar_canvas.queue_redraw()
		if _percent_label != null and is_instance_valid(_percent_label):
			_percent_label.text = "LOADING... %d%%" % int(round(_display_progress * 100.0))

	if _loading_prepared and _loads_started and _prewarm_step >= 3 + PassengerView.EMOJI_MOODS.size() and _target_progress >= 0.999 and _elapsed_time >= min_display_time and _display_progress >= 0.995:
		_display_progress = 1.0
		if _loading_bar != null and is_instance_valid(_loading_bar):
			_loading_bar.value = 100.0
		if _percent_label != null and is_instance_valid(_percent_label):
			_percent_label.text = "LOADING... 100%"
		if _dock_bar_canvas != null and is_instance_valid(_dock_bar_canvas):
			_dock_bar_canvas.queue_redraw()
		_finish_loading()


func _finish_loading() -> void:
	if _is_completed:
		return
	_is_completed = true
	_is_dismissing = true

	for path in _active_loads:
		if _loaded_resources.has(path):
			var loaded: Resource = _loaded_resources[path]
			var tm := get_tree().root.get_node_or_null("TransitionManager")
			if tm != null and path.begins_with("res://assets/ui/premium_3d/transition"):
				tm.cache_transition_resource(path, loaded)

	if DisplayServer.get_name() == "headless":
		dismiss_started.emit()
		loading_completed.emit()
		queue_free()
		return

	dismiss_started.emit()
	if handoff_to_home:
		if _sky_fade != null and is_instance_valid(_sky_fade):
			_sky_fade.visible = false
		if _bg_art != null and is_instance_valid(_bg_art):
			_bg_art.visible = false
		if _scene_fx_root != null and is_instance_valid(_scene_fx_root) and _scene_fx_root.get_parent()==self:
			_scene_fx_root.visible = false
		var tw := create_tween().set_parallel(true)
		tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		if _dock_root != null and is_instance_valid(_dock_root):
			tw.tween_property(_dock_root, "modulate:a", 0.0, 0.44)
			tw.tween_property(_dock_root, "position:y", _dock_base_pos.y + 22.0, 0.44)
		else:
			tw.tween_property(self, "modulate:a", 0.0, 0.36)
		tw.tween_interval(0.70)
		tw.chain().tween_callback(func():
			loading_completed.emit()
			queue_free()
		)
	else:
		var tw := create_tween()
		tw.tween_property(self, "modulate:a", 0.0, 0.32).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tw.tween_callback(func():
			loading_completed.emit()
			queue_free()
		)


func get_hero_bus_rig() -> HeroRoadBusRigClass:
	return _scene_fx_root


func take_loading_background()->TextureRect:
	var art:=_bg_art
	_bg_art=null
	return art

func take_hero_bus_rig() -> HeroRoadBusRigClass:
	var rig:=_scene_fx_root
	if is_instance_valid(rig) and is_instance_valid(rig.hero_bus_rig):
		rig.hero_bus_rig.z_index=0
	_scene_fx_root=null
	return rig

func _build_hero_bus_rig() -> void:
	_scene_fx_root = HeroRoadBusRigClass.new()
	add_child(_scene_fx_root)
	_scene_fx_root.build()
	_update_hero_bus_animation(0.0)


func _update_hero_bus_animation(dt: float) -> void:
	if _scene_fx_root == null or not is_instance_valid(_scene_fx_root):
		return
	var motion_mix := clampf(_elapsed_time / 0.65, 0.0, 1.0)
	_scene_fx_root.advance(dt, _elapsed_time, 1.0, motion_mix, true)

func set_preview_time(t_sec: float) -> void:
	_elapsed_time = maxf(0.0, t_sec)
	if is_instance_valid(_scene_fx_root):
		_scene_fx_root.set_preview_state(_elapsed_time, true)
	_update_hero_bus_animation(0.0)
