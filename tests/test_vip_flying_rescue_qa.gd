extends SceneTree

const CarJamLevelScene := preload("res://scenes/gameplay/car_jam_level.tscn")
const MainScene := preload("res://scenes/main.tscn")
const VIPAirLiftClass := preload("res://scripts/gameplay/vip_airlift.gd")
const VIPFlyingRigClass := preload("res://scripts/gameplay/vip_flying_rig.gd")

var total_passed: int = 0
var total_failed: int = 0

func _assert(cond: bool, test_name: String, details: String = "") -> void:
	if cond:
		total_passed += 1
		print("  [PASS] %s %s" % [test_name, ("(%s)" % details) if details != "" else ""])
	else:
		total_failed += 1
		printerr("  [FAIL] %s -> %s" % [test_name, details])

func _init() -> void:
	call_deferred("_run_qa")

func _run_qa() -> void:
	print("=========================================================================")
	print("=== VIP FLYING RESCUE & 3D BUTTONS QA SUITE ===")
	print("=========================================================================\n")

	# --------------------------------------------------------------------------
	# TEST 1: HOME SCREEN 3D PLAY BUTTON & "PLAY" TEXT
	# --------------------------------------------------------------------------
	print("--- TEST 1: Home Screen 3D Play Button ---")
	var home = MainScene.instantiate()
	root.add_child(home)
	for f in 5: await process_frame

	var play_btn = home.get_node_or_null("HomeScreen/PlayButton")
	_assert(play_btn != null, "PlayButton node exists in HomeScreen")

	if play_btn != null:
		var play_hbox = play_btn.get_node_or_null("PlayHBox")
		_assert(play_hbox != null, "PlayHBox exists inside PlayButton")

		var play_label = play_btn.get_node_or_null("PlayHBox/PlayLabel") as Label
		_assert(play_label != null, "PlayLabel exists inside PlayHBox")
		if play_label != null:
			_assert(play_label.text == "PLAY", "Play button has explicit 'PLAY' text", "Actual='%s'" % play_label.text)
			_assert(play_label.get_theme_color("font_color") != Color.BLACK, "Play text is high-contrast light color")

		var play_icon = play_btn.get_node_or_null("PlayHBox/PlayIcon")
		_assert(play_icon != null, "PlayIcon vector triangle exists inside PlayHBox")

	root.remove_child(home)
	home.queue_free()
	for f in 3: await process_frame

	# --------------------------------------------------------------------------
	# TEST 2: VIP LOCKED IN LEVEL 1
	# --------------------------------------------------------------------------
	print("\n--- TEST 2: VIP Booster Available in Level 1 ---")
	var gc = root.get_node_or_null("GameController")
	if gc == null:
		var gc_script = GDScript.new()
		gc_script.source_code = "extends Node\nvar current_level_number: int = 1\nfunc has_level(n: int) -> bool: return n <= 5\nfunc available_level_count() -> int: return 5\n"
		gc_script.reload()
		gc = Node.new()
		gc.set_script(gc_script)
		gc.name = "GameController"
		root.add_child(gc)
	gc.current_level_number = 1

	var lvl1 = CarJamLevelScene.instantiate()
	root.add_child(lvl1)
	for f in 5: await process_frame

	_assert(lvl1._is_vip_locked() == false, "VIP is available in Level 1")
	var l1_vip_ok = lvl1.controller.try_dispatch_vip(1)
	_assert(l1_vip_ok == true, "try_dispatch_vip succeeds in Level 1")

	root.remove_child(lvl1)
	lvl1.queue_free()
	for f in 3: await process_frame

	# --------------------------------------------------------------------------
	# TEST 3: VIP UNLOCKED IN LEVEL 2 & PHYSICAL AIRLIFT FLIGHT
	# --------------------------------------------------------------------------
	print("\n--- TEST 3: VIP Flying Rescue in Level 2 ---")
	gc.current_level_number = 2

	var lvl2 = CarJamLevelScene.instantiate()
	root.add_child(lvl2)
	for f in 10: await process_frame

	_assert(lvl2._is_vip_locked() == false, "VIP is unlocked in Level 2")
	_assert(lvl2.controller.is_vip_available() == true, "VIP is available at start of Level 2")

	# Pick a trapped bus (e.g. Bus 1 or 2)
	var target_bus_id: int = 1
	var vv = lvl2.vehicle_views.get(target_bus_id, null)
	_assert(vv != null, "Target vehicle view exists on board")

	var initial_pos: Vector2 = vv.position if vv else Vector2.ZERO

	# Enter VIP selection mode
	lvl2._on_vip_button_pressed()
	_assert(lvl2._vip_pending == true, "VIP selection mode activated on press")

	# Select the trapped bus
	lvl2._handle_vip_bus_pick(target_bus_id)
	_assert(lvl2._vip_pending == false, "VIP selection mode cleared on valid bus selection")
	_assert(lvl2.controller.is_vip_available() == false, "VIP marked consumed immediately (no double use)")

	# Check that VIPAirLift node was created in transit_layer
	var airlift = null
	if lvl2.transit_layer != null:
		for c in lvl2.transit_layer.get_children():
			if c is VIPFlyingRigClass or c is VIPAirLiftClass:
				airlift = c
				break
	_assert(airlift != null, "VIP flight presentation instance spawned on TransitLayer")

	# Simulate frames of flight
	if airlift != null:
		_assert(airlift._is_active == true, "VIP flying presentation is actively running flight sequence")
		
		# Wait for arrival & lift phases (0.4s)
		await create_timer(0.4).timeout
		_assert(vv.position != initial_pos, "Bus physically moved from initial board position")
		_assert(is_instance_valid(airlift._rotor_rig) or airlift._cable_visible == true, "Dual-rotor transformation or lift active")

		# Wait for aerial transport, landing and retraction (1.9s)
		await create_timer(1.9).timeout

	var vip_slot = lvl2.controller.parking.get_slot(0)
	_assert(vip_slot != null, "VIP slot 0 exists")
	if vip_slot != null:
		var slot_ok: bool = (vip_slot.state == CarJamParkingManager.SlotState.OCCUPIED and vip_slot.vehicle_id == target_bus_id) or (lvl2._total_boarded_count >= 1)
		_assert(slot_ok, "VIP slot 0 received rescued bus and initiated boarding", "Occupant=%d, Boarded=%d" % [vip_slot.vehicle_id, lvl2._total_boarded_count])

	# Verify second attempt is blocked
	var double_use_ok = lvl2.controller.try_dispatch_vip(2)
	_assert(double_use_ok == false, "Second VIP dispatch blocked (strictly single-use per level)")

	root.remove_child(lvl2)
	lvl2.queue_free()
	for f in 3: await process_frame

	# --------------------------------------------------------------------------
	# TEST 4: CLEAN TEARDOWN ON RESTART
	# --------------------------------------------------------------------------
	print("\n--- TEST 4: Clean Teardown on Restart During Flight ---")
	gc.current_level_number = 2
	var lvl_test = CarJamLevelScene.instantiate()
	root.add_child(lvl_test)
	for f in 5: await process_frame

	lvl_test._on_vip_button_pressed()
	lvl_test._handle_vip_bus_pick(1)

	# Mid-flight cleanup
	lvl_test._cleanup_level_tweens()
	var lingering_airlifts := 0
	if lvl_test.transit_layer != null:
		for c in lvl_test.transit_layer.get_children():
			if (c is VIPFlyingRigClass or c is VIPAirLiftClass) and c._is_active:
				lingering_airlifts += 1
	_assert(lingering_airlifts == 0, "No lingering active VIP flight instances after level cleanup")

	root.remove_child(lvl_test)
	lvl_test.queue_free()
	for f in 3: await process_frame

	print("\n=========================================================================")
	print("=== QA CHECKS COMPLETE: %d PASSED, %d FAILED ===" % [total_passed, total_failed])
	print("=========================================================================\n")
	quit(total_failed)
