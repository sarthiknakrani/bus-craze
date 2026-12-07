extends SceneTree

## Full-game screenshot capture.
##
## Writes a PNG per player-facing screen into a folder on the Desktop:
##
##     godot --path . --script res://scripts/capture_game_screens.gd -- <section> <start_index>
##
## Sections (each one runs in its own process so no scene leaves state behind):
##   home       -> loading screen, home screen, settings overlay, shop overlay
##   levels     -> gameplay for levels 1-6
##   popups     -> level complete, out of space, premium, unlock-slot
##   transition -> the curtain-wipe transition screen
##
## Run all four in order:
##     godot --path . --script res://scripts/capture_game_screens.gd -- home 1
##     godot --path . --script res://scripts/capture_game_screens.gd -- levels 5
##     godot --path . --script res://scripts/capture_game_screens.gd -- popups 11
##     godot --path . --script res://scripts/capture_game_screens.gd -- transition 15

const OUT_DIR := "/Users/nakranisarthikashokbhai/Desktop/gamess"
const VIEWPORT := Vector2i(390, 844)

var _index: int = 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var err := DirAccess.make_dir_recursive_absolute(OUT_DIR)
	if err != OK and err != ERR_ALREADY_EXISTS:
		push_error("[SHOTS] Cannot create %s (error %d)" % [OUT_DIR, err])
		quit(1)
		return

	DisplayServer.window_set_size(VIEWPORT)
	get_root().size = VIEWPORT

	var args := OS.get_cmdline_user_args()
	var section: String = args[0] if args.size() > 0 else "home"
	_index = int(args[1]) if args.size() > 1 else 1

	match section:
		"home":
			await _capture_home()
		"levels":
			await _capture_levels()
		"popups":
			await _capture_popups()
		"transition":
			await _capture_transition()
		_:
			push_error("[SHOTS] unknown section '%s'" % section)
			quit(1)
			return

	print("[SHOTS] section '%s' done, last index %d" % [section, _index])
	quit(0)


func _snap(label: String) -> void:
	# Wait for the frame to be actually drawn before grabbing the framebuffer.
	await RenderingServer.frame_post_draw
	var img := get_root().get_texture().get_image()
	if img == null:
		print("[SHOTS] !! no framebuffer for %s" % label)
		return
	var shot_no := _index
	_index += 1
	var path := "%s/%02d_%s.png" % [OUT_DIR, shot_no, label]
	var err := img.save_png(path)
	if err == OK:
		print("[SHOTS] %s" % path)
	else:
		print("[SHOTS] !! save failed (%d) for %s" % [err, label])


func _load_level(level_number: int) -> Node:
	var gc := root.get_node_or_null("GameController")
	if gc != null:
		gc.current_level_number = level_number
	change_scene_to_packed(load("res://scenes/gameplay/car_jam_level.tscn"))
	await create_timer(3.0).timeout
	return root.get_child(root.get_child_count() - 1)


func _capture_home() -> void:
	change_scene_to_packed(load("res://scenes/main.tscn"))
	await create_timer(0.9).timeout
	await _snap("loading_screen")
	await create_timer(4.6).timeout
	await _snap("home_screen")

	var main := root.get_child(root.get_child_count() - 1)
	if main == null:
		return
	if main.has_method("_show_settings_overlay"):
		main._show_settings_overlay()
		await create_timer(1.6).timeout
		await _snap("settings_overlay")
	if main.has_method("_show_shop_overlay"):
		main._show_shop_overlay()
		await create_timer(1.6).timeout
		await _snap("shop_overlay")


func _capture_levels() -> void:
	for lvl in range(1, 7):
		await _load_level(lvl)
		await _snap("level_%d" % lvl)


func _capture_popups() -> void:
	# Level complete: use the level's own victory flow so the popup is wired correctly.
	var lvl := await _load_level(1)
	if lvl != null and lvl.has_method("_on_level_completed"):
		lvl._on_level_completed()
		await create_timer(1.8).timeout
		await _snap("level_complete_popup")

	# Out of space: the level's own failure flow.
	lvl = await _load_level(1)
	if lvl != null and lvl.has_method("_on_puzzle_failed"):
		lvl._on_puzzle_failed()
		await create_timer(1.8).timeout
		await _snap("out_of_space_popup")

	# Premium popup.
	lvl = await _load_level(1)
	var PremiumPopupClass := load("res://scripts/ui/premium_popup.gd")
	var handles: Dictionary = PremiumPopupClass.build_popup("ShotPremium", "Premium", Callable(), {"panel_aspect": 0.78, "z_index": 100})
	var premium := handles.get("root") as Control
	if premium != null:
		root.add_child(premium)
		await create_timer(1.5).timeout
		await _snap("premium_popup")

	# Unlock parking slot dialog.
	lvl = await _load_level(1)
	var UnlockSlotDialogClass := load("res://scripts/ui/unlock_slot_dialog.gd")
	var unlock: Node = UnlockSlotDialogClass.new(0, 1, 100)
	root.add_child(unlock)
	await create_timer(1.5).timeout
	await _snap("unlock_slot_dialog")


func _capture_transition() -> void:
	var TransitionScreenClass := load("res://scripts/ui/transition_screen.gd")
	var tr: Node = TransitionScreenClass.new(0, 0)
	root.add_child(tr)
	tr.cover(Callable(), 0.05)
	# Wait long enough for the 3D coach to be on the painted road.
	await create_timer(1.5).timeout
	await _snap("transition_screen")
