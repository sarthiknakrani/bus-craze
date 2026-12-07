extends SceneTree

const CarJamLevelScene := preload("res://scenes/level1.tscn")
const MainScene := preload("res://scenes/main.tscn")
const RESOLUTIONS := [
	Vector2(320, 568), Vector2(390, 844), Vector2(810, 1746),
	Vector2(720, 1880), Vector2(1080, 2400), Vector2(720, 1280),
	Vector2(1080, 1920), Vector2(720, 1440), Vector2(1536, 2048), Vector2(1080, 1080)
]

var failures := 0

func _init() -> void:
	call_deferred("_run")

func _check(ok: bool, description: String) -> void:
	if not ok:
		failures += 1
		printerr("  [FAIL] " + description)

func _within(control: Control, bounds: Rect2) -> bool:
	var r := control.get_global_rect()
	return r.size.x > 0.0 and r.size.y > 0.0 and bounds.grow(1.0).encloses(r)

func _run() -> void:
	var main := MainScene.instantiate()
	root.add_child(main)
	await process_frame
	for size in RESOLUTIONS:
		main._update_layout(size)
		var viewport_bounds := Rect2(Vector2.ZERO, size)
		for control in [main._coin_bar, main._shop_btn, main._settings_btn, main._play_btn]:
			_check(_within(control, viewport_bounds), "Home %s: %s outside screen" % [size, control.name])
		_check(not main._coin_bar.get_global_rect().intersects(main._shop_btn.get_global_rect()), "Home %s: coin and shop overlap" % size)
		_check(not main._shop_btn.get_global_rect().intersects(main._settings_btn.get_global_rect()), "Home %s: shop and settings overlap" % size)
	main.free()
	var gc := root.get_node_or_null("GameController")
	for level_id in range(1, 7):
		gc.current_level_number = level_id
		var level: CarJamLevel = CarJamLevelScene.instantiate()
		root.add_child(level)
		await process_frame
		for size in RESOLUTIONS:
			level._update_layout(size)
			var viewport_bounds := Rect2(Vector2.ZERO, size)
			_check(_within(level.top_bar, viewport_bounds), "Level %d %s: top HUD outside screen" % [level_id, size])
			_check(_within(level.booster_bar, viewport_bounds), "Level %d %s: boosters outside screen" % [level_id, size])
			_check(not level.top_bar.get_global_rect().intersects(level.booster_bar.get_global_rect()), "Level %d %s: HUD overlaps" % [level_id, size])
			_check(level.world_root.scale.x > 0.0 and level.world_root.scale.y > 0.0, "Level %d %s: invalid world scale" % [level_id, size])
		level.free()
		print("  Checked live layout for level %d across %d resolutions" % [level_id, RESOLUTIONS.size()])
	print("=== Responsive HUD QA: %d failures ===" % failures)
	quit(1 if failures else 0)
