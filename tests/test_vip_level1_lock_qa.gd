extends SceneTree

const LEVEL_SCENE := preload("res://scenes/gameplay/car_jam_level.tscn")
const KEYS := ["extra_bay", "undo", "hint"]
const BADGES := ["VIPCountLabel", "ArrangeCountLabel", "ShuffleCountLabel"]

func _init() -> void:
	call_deferred("_run")

func _check_counts(level: CarJamLevel, expected: Array) -> void:
	for i in KEYS.size():
		assert(level._get_available_booster_count(KEYS[i]) == expected[i], "Available count " + KEYS[i])
		var label := level.booster_bar.find_child(BADGES[i], true, false) as Label
		assert(label == null, "No visible booster count badge " + KEYS[i])

func _run() -> void:
	var sm = root.get_node("SaveManager")
	var gc = root.get_node("GameController")
	for key in KEYS:
		assert(sm.get_booster_count(key) == 0, "Fresh stock must be zero")
	for n in range(1, 7):
		gc.current_level_number = n
		var level := LEVEL_SCENE.instantiate() as CarJamLevel
		root.add_child(level)
		await process_frame
		assert(not level._is_vip_locked())
		assert(not level._vip_lock_overlay.visible)
		_check_counts(level, [1, 1, 1])
		level.queue_free()
		await process_frame
		print("[PASS] Level ", n, " one complimentary use of every booster")
	gc.current_level_number = 1
	var level := LEVEL_SCENE.instantiate() as CarJamLevel
	root.add_child(level)
	await process_frame
	for key in KEYS:
		sm.add_booster(key, 2)
	_check_counts(level, [3, 3, 3])
	# Two actual Shuffle actions consume a free use and then a paid use.
	level._on_jumble_button_pressed()
	_check_counts(level, [3, 3, 2])
	assert(sm.get_booster_count("hint") == 2)
	level._on_jumble_button_pressed()
	_check_counts(level, [3, 3, 1])
	assert(sm.get_booster_count("hint") == 1)
	level._on_jumble_button_pressed()
	_check_counts(level, [3, 3, 0])
	level._on_jumble_button_pressed()
	_check_counts(level, [3, 3, 0])
	# Arrange: an unsuccessful attempt must not consume a charge.
	var previous := level._get_available_booster_count("undo")
	level.controller._arrange_animating = true
	level._on_arrange_button_pressed()
	assert(level._get_available_booster_count("undo") == previous)
	level.controller._arrange_animating = false
	# VIP: Level 1 free flight, no paid stock consumed; occupied bay blocks reuse.
	var ids: Array = level.controller.vehicles.keys()
	level._on_vip_button_pressed()
	assert(level._vip_pending)
	level._handle_vip_bus_pick(ids[0])
	assert(not level._has_free_booster("extra_bay"))
	assert(sm.get_booster_count("extra_bay") == 2)
	_check_counts(level, [2, 3, 0])
	level._fly_bus_to_vip_slot(ids[1])
	_check_counts(level, [2, 3, 0])
	# Simulate completion of the first trip via the parking lifecycle, without
	# waiting on rendering/tween timings. The second flight must consume stock.
	level.controller.parking.release_slot(0, ids[0])
	level._fly_bus_to_vip_slot(ids[1])
	_check_counts(level, [1, 3, 0])
	assert(sm.get_booster_count("extra_bay") == 1)
	level.queue_free()
	await process_frame
	# New attempt re-grants free uses but does not refund paid inventory.
	gc.current_level_number = 2
	level = LEVEL_SCENE.instantiate() as CarJamLevel
	root.add_child(level)
	await process_frame
	_check_counts(level, [2, 3, 1])
	level.queue_free()
	await process_frame
	print("[PASS] Purchased inventory, consumption, zero-count block, VIP reuse, and new-level refill")
	quit(0)
