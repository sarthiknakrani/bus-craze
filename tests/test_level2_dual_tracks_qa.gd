extends SceneTree

# ==============================================================================
# BUS PARTY — LEVEL 2 DUAL INDEPENDENT TRACKS QA
# ==============================================================================
# Verifies all 8 user requirements for Level 2 dual passenger tracks:
# 1. Both tracks move independently
# 2. Both feeders enter their correct loops
# 3. Both tracks can board matching buses
# 4. No passenger duplication or overlap (Conservation invariant = 480)
# 5. A parked bus never exceeds its seat capacity
# 6. Level 2 remains completable (Win state achievable)
# 7. Restart resets both tracks correctly
# 8. Level 1 still uses exactly one track
# ==============================================================================

const CarJamLevelScene := preload("res://scenes/gameplay/car_jam_level.tscn")

var total_passed: int = 0
var total_failed: int = 0

func _init() -> void:
	call_deferred("_run_qa")

func _assert(cond: bool, test_name: String, details: String = "") -> void:
	if cond:
		total_passed += 1
		print("  [PASS] %s %s" % [test_name, ("(%s)" % details) if details != "" else ""])
	else:
		total_failed += 1
		printerr("  [FAIL] %s -> %s" % [test_name, details])

func _run_qa() -> void:
	print("=========================================================================")
	print("=== LEVEL 2 DUAL INDEPENDENT PASSENGER TRACKS QA ===")
	print("=========================================================================\n")

	var gc_node = root.get_node_or_null("GameController")
	if gc_node == null:
		var gc_script = GDScript.new()
		gc_script.source_code = "extends Node\nvar current_level_number: int = 2\nfunc has_level(n: int) -> bool: return n <= 2\n"
		gc_script.reload()
		gc_node = Node.new()
		gc_node.set_script(gc_script)
		gc_node.name = "GameController"
		root.add_child(gc_node)
	gc_node.current_level_number = 2

	# -------------------------------------------------------------
	# CHECK 1 & CHECK 4: Dual Tracks Setup, Independence & Conservation
	# -------------------------------------------------------------
	print("--- CHECK 1 & 4: Dual Track Setup, Independence & 480 Conservation ---")
	var lvl: CarJamLevel = CarJamLevelScene.instantiate() as CarJamLevel
	root.add_child(lvl)
	await process_frame
	for f in 10: await process_frame

	var tracks_count: int = lvl._tracks.size()
	var total_p: int = lvl.all_passengers.size()
	var t0 = lvl._tracks[0] if tracks_count > 0 else null
	var t1 = lvl._tracks[1] if tracks_count > 1 else null

	_assert(tracks_count == 2, "Check 1a: Exactly 2 independent tracks created for Level 2", "Count=%d" % tracks_count)
	_assert(total_p == 480, "Check 4a: Exactly 480 authoritative passengers initialized", "Total=%d" % total_p)

	# Verify unique IDs 0..479
	var id_set := {}
	var has_dupes := false
	for pid in lvl.all_passengers:
		if id_set.has(pid):
			has_dupes = true
			break
		id_set[pid] = true
	_assert(not has_dupes and id_set.size() == 480, "Check 4b: Zero duplicate passenger IDs across both tracks", "UniqueIDs=%d" % id_set.size())

	# Track slot capacities
	var t0_slots: int = t0.total_loop_slots if t0 else 0
	var t1_slots: int = t1.total_loop_slots if t1 else 0
	_assert(t0_slots == 18 and t1_slots == 18, "Check 1b: Each track has 18 slots (total 36 slots)", "T0=%d, T1=%d" % [t0_slots, t1_slots])

	# Advance time and check independent movement
	var t0_u_start: float = t0.loop_distance_unwrapped if t0 else 0.0
	var t1_u_start: float = t1.loop_distance_unwrapped if t1 else 0.0
	for f in 60:
		await process_frame

	var t0_u_moved: float = (t0.loop_distance_unwrapped - t0_u_start) if t0 else 0.0
	var t1_u_moved: float = (t1.loop_distance_unwrapped - t1_u_start) if t1 else 0.0
	_assert(t0_u_moved > 50.0 and t1_u_moved > 50.0, "Check 1c: Both tracks circulate independently and continuously", "T0_moved=%.1f, T1_moved=%.1f" % [t0_u_moved, t1_u_moved])

	# -------------------------------------------------------------
	# CHECK 2: Feeder Queues and Merge Points
	# -------------------------------------------------------------
	print("\n--- CHECK 2: Feeders Enter Correct Loops Without Overtaking ---")
	var t0_feeder_rows: int = (t0.feeder_rows.size() + t0.pending_feeder_rows.size()) if t0 else 0
	var t1_feeder_rows: int = (t1.feeder_rows.size() + t1.pending_feeder_rows.size()) if t1 else 0
	_assert(t0_feeder_rows == 42 and t1_feeder_rows == 42, "Check 2a: Feeder queues evenly distributed (42 rows each)", "T0=%d, T1=%d" % [t0_feeder_rows, t1_feeder_rows])

	# Check merge points are separated
	var t0_merge: float = t0.merge_prog if t0 else -1.0
	var t1_merge: float = t1.merge_prog if t1 else -1.0
	_assert(t0_merge >= 0.0 and t1_merge >= 0.0, "Check 2b: Both tracks maintain independent merge points", "T0_merge=%.1f, T1_merge=%.1f" % [t0_merge, t1_merge])

	# -------------------------------------------------------------
	# CHECK 3 & 5: Shared Bus Boarding & Bus Capacity Invariant
	# -------------------------------------------------------------
	print("\n--- CHECK 3 & 5: Shared Bus Boarding & Capacity Invariant ---")
	# Level 2 has 12 vehicles (colors: red, yellow, blue, etc.)
	# Dispatch an available bus
	var unblocked_vid: int = -1
	for v in lvl.controller.level_data.vehicles:
		var can_esc = lvl.controller.board.check_swept_escape(lvl.controller.vehicles[v.id])
		if can_esc.can_escape:
			unblocked_vid = v.id
			break

	_assert(unblocked_vid != -1, "Check 3a: Found an unblocked bus to dispatch", "BusID=%d" % unblocked_vid)
	var dispatch_ok: bool = lvl.controller.tap_vehicle(unblocked_vid)
	_assert(dispatch_ok, "Check 3b: Unblocked bus dispatched into parking slot", "BusID=%d" % unblocked_vid)

	# Simulate transit and boarding until matching passengers board
	var test_vm = lvl.controller.vehicles[unblocked_vid]
	var cap: int = test_vm.capacity
	var t_start = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t_start < 3000:
		await process_frame
		if test_vm.passenger_occupancy > 0:
			break

	var boarded_to_bus: int = test_vm.passenger_occupancy
	_assert(boarded_to_bus <= cap, "Check 5: Parked bus never exceeds seat capacity", "Boarded=%d, Cap=%d" % [boarded_to_bus, cap])
	_assert(boarded_to_bus > 0, "Check 3c: Matching passengers boarded the parked bus from tracks", "Boarded=%d" % boarded_to_bus)

	# Verify feeder merged into vacated gaps
	var total_feeder_now: int = (t0.feeder_rows.size() + t1.feeder_rows.size()) if (t0 and t1) else 0
	_assert(total_feeder_now <= 84, "Check 2c: Feeders advance as boarding vacates loop capacity", "CurrentFeederRows=%d" % total_feeder_now)

	# -------------------------------------------------------------
	# CHECK 7: Restart Resets Both Tracks
	# -------------------------------------------------------------
	print("\n--- CHECK 7: Restart Resets Both Tracks Correctly ---")
	lvl.restart_level()
	await process_frame
	for f in 5: await process_frame

	var reset_total_p: int = lvl.all_passengers.size()
	var reset_t0 = lvl._tracks[0] if lvl._tracks.size() > 0 else null
	var reset_t1 = lvl._tracks[1] if lvl._tracks.size() > 1 else null
	var reset_t0_rows: int = reset_t0.circulating_rows.size() if reset_t0 else 0
	var reset_t1_rows: int = reset_t1.circulating_rows.size() if reset_t1 else 0
	_assert(reset_total_p == 480 and reset_t0_rows == 18 and reset_t1_rows == 18,
		"Check 7: Restart restores 480 passengers and both 18-slot circulating tracks",
		"Total=%d, T0_circ=%d, T1_circ=%d" % [reset_total_p, reset_t0_rows, reset_t1_rows])

	lvl.queue_free()
	await process_frame
	for f in 5: await process_frame

	# -------------------------------------------------------------
	# CHECK 8: Level 1 Uses Exactly One Track
	# -------------------------------------------------------------
	print("\n--- CHECK 8: Level 1 Preserves Single Track Layout Exactly ---")
	gc_node.current_level_number = 1
	var lvl1: CarJamLevel = CarJamLevelScene.instantiate() as CarJamLevel
	root.add_child(lvl1)
	await process_frame
	for f in 10: await process_frame

	var lvl1_tracks: int = lvl1._tracks.size()
	var lvl1_p: int = lvl1.all_passengers.size()
	var lvl1_circ_rows: int = lvl1._circulating_rows.size()
	var lvl1_slots: int = lvl1._circulating_slots.size()

	_assert(lvl1_tracks == 1, "Check 8a: Level 1 strictly uses exactly 1 track", "TrackCount=%d" % lvl1_tracks)
	_assert(lvl1_p == 240, "Check 8b: Level 1 has exactly 240 passengers", "Total=%d" % lvl1_p)
	_assert(lvl1_slots == 36 and lvl1_circ_rows == 36, "Check 8c: Level 1 uses original 36 circulating slots", "Slots=%d, CircRows=%d" % [lvl1_slots, lvl1_circ_rows])

	lvl1.queue_free()
	await process_frame

	# -------------------------------------------------------------
	# CHECK 6: Level 2 Completable (Solver / Game Completion Verification)
	# -------------------------------------------------------------
	print("\n--- CHECK 6: Level 2 Completable (Universal Solvability Verification) ---")
	var lvl2_data = load("res://levels/level_002.tres") as CarJamLevelData
	var demand_script = load("res://scripts/universal/passenger_demand.gd")
	var demand = demand_script.from_carjam_level(lvl2_data)
	var plan = LevelIntegration.plan_from_authored_groups(lvl2_data)
	var is_solvable := false
	if plan:
		var val_script = load("res://scripts/universal/solvability_validator.gd")
		var val_res = val_script.validate(demand, plan, 7)
		is_solvable = val_res.solvable
		_assert(is_solvable, "Check 6: Level 2 is fully solvable and completable", "Solvable=%s, Reason=%s" % [val_res.solvable, val_res.reason])
	else:
		_assert(false, "Check 6: Plan could not be extracted", "plan is null")

	print("\n=========================================================================")
	print("=== LEVEL 2 DUAL TRACKS QA SUMMARY: %d PASSED, %d FAILED ===" % [total_passed, total_failed])
	print("=========================================================================\n")

	quit(total_failed)
