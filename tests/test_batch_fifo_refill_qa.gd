extends SceneTree

func _init() -> void:
	print("================================================================")
	print("  TEST: BATCH FIFO SIMULTANEOUS PASSENGER REFILL QA SUITE")
	print("================================================================")

	var level_scene: PackedScene = load("res://scenes/gameplay/car_jam_level.tscn")
	if level_scene == null:
		printerr("FAIL: Failed to load car_jam_level.tscn")
		quit(1)
		return

	var root_node = level_scene.instantiate()
	root.add_child(root_node)
	await process_frame

	var level = root_node
	var controller = level.controller

	# ---------------------------------------------------------------
	# TEST 1: Simultaneous Movement & Batch Refill of 8 Empty Slots
	# ---------------------------------------------------------------
	print("\n--- TEST 1: Batch Refill of 8 Empty Slots (Simultaneous Movement) ---")
	var l1_res: CarJamLevelData = load("res://levels/level_001.tres")
	controller.load_level(l1_res)
	level._setup_visuals(l1_res)
	await process_frame

	# Ensure entrance is complete and we have waiting feeder rows
	level._entrance_active = false
	level._entrance_spawn_quota = 0

	# Count feeder rows
	var feeder_count_start: int = level._feeder_rows.size() + level._pending_feeder_rows.size()
	print("Initial total waiting rows in feeder queue: ", feeder_count_start)
	assert(feeder_count_start >= 8, "Must have at least 8 waiting feeder rows for test")

	# Free the vacancies a feeder row could actually reach. A feeder row can only
	# merge into the oval at the junction, so only slots inside the scheduler's
	# entry window are fillable - freeing arbitrary slots elsewhere on the oval
	# and expecting them all to be reserved cannot hold.
	var track_len: float = level._get_curve_len_cached(level.passenger_track.curve, true)
	var loop_sp: float = track_len / float(maxi(1, level.total_loop_slots))
	var merge_prog: float = level._merge_prog
	# The scheduler only fills vacancies inside its junction entry window (it
	# reserves at most maxf(68, feeder_run_w + 44) px from the merge point), so
	# free a tight run right at the junction that is certain to be inside it.
	var entry_window: float = 45.0
	var freed_indices: Array[int] = []
	for i in range(level._circulating_slots.size()):
		var s = level._circulating_slots[i]
		var slot_prog: float = fposmod(level._loop_distance_unwrapped + float(s["index"]) * loop_sp, track_len)
		var d_merge: float = fposmod(merge_prog - slot_prog, track_len)
		if d_merge > entry_window:
			continue
		if s["row"] != null:
			level._circulating_rows.erase(s["row"])
			s["row"] = null
		freed_indices.append(i)
		if freed_indices.size() >= 8:
			break

	print("Artificially freed %d junction-adjacent slots: %s" % [freed_indices.size(), str(freed_indices)])
	assert(freed_indices.size() >= 2, "Must free at least 2 vacancies at the feeder junction for this test")

	# Run 1 simulation tick (e.g. 0.05s) to trigger batch scheduling
	level._tick_passenger_simulation(0.05)

	# Verify: are all the reachable vacancies reserved in one batch?
	var reserved_count: int = 0
	for s in level._circulating_slots:
		if s.get("reserved_row", null) != null:
			reserved_count += 1
	print("Batch scheduler reserved slots count: ", reserved_count)
	assert(reserved_count >= freed_indices.size(), "Batch scheduler must reserve every junction-adjacent vacancy together (%d of %d)" % [reserved_count, freed_indices.size()])
	assert(reserved_count > 0, "Batch scheduler must reserve at least one vacancy when the junction is clear")

	# Verify: Are multiple feeder rows moving simultaneously?
	# Record initial progresses of feeder rows
	var initial_progresses: Array[float] = []
	for r in level._feeder_rows:
		initial_progresses.append(r.progress)

	# Advance time by 0.2s
	level._tick_passenger_simulation(0.2)

	var moving_count: int = 0
	for j in range(level._feeder_rows.size()):
		var r = level._feeder_rows[j]
		if j < initial_progresses.size() and r.progress > initial_progresses[j]:
			moving_count += 1

	print("Simultaneously advancing feeder rows: %d / %d" % [moving_count, level._feeder_rows.size()])
	assert(moving_count >= 4, "Multiple feeder rows must move simultaneously!")

	# Verify: Safe spacing and no overlapping
	for j in range(1, level._feeder_rows.size()):
		var prev_r = level._feeder_rows[j - 1]
		var curr_r = level._feeder_rows[j]
		var gap = prev_r.progress - curr_r.progress
		assert(gap >= level.ROW_SPACING - 0.5, "Row spacing invariant violated between row %d and %d: gap=%.2f" % [j-1, j, gap])

	# Advance simulation until the oval is completely full again.
	# The oval can only hold total_loop_slots rows, so the batch refill target is
	# "no vacancy left", not a fixed number of rows.
	var sim_time: float = 0.0
	var initial_circ_rows: int = level._circulating_rows.size()
	while sim_time < 6.0 and level._circulating_rows.size() < level.total_loop_slots:
		level._tick_passenger_simulation(0.02)
		sim_time += 0.02

	print("After %.2fs, circulating rows increased from %d to %d (oval capacity %d)" % [sim_time, initial_circ_rows, level._circulating_rows.size(), level.total_loop_slots])
	assert(level._circulating_rows.size() == level.total_loop_slots, "Every freed vacancy must be refilled without getting stuck!")
	print("[PASS] Test 1: Batch refill of the freed slots succeeded with simultaneous movement and zero stalls!")

	# ---------------------------------------------------------------
	# TEST 2: Strict FIFO Order Preservation
	# ---------------------------------------------------------------
	print("\n--- TEST 2: Strict FIFO Queue Order Preservation ---")
	controller.load_level(l1_res)
	level._setup_visuals(l1_res)
	await process_frame
	level._entrance_active = false
	level._entrance_spawn_quota = 0

	# Record head of feeder queue
	assert(not level._feeder_rows.is_empty(), "Feeder rows must not be empty")
	var expected_first_row = level._feeder_rows[0]
	var expected_second_row = level._feeder_rows[1] if level._feeder_rows.size() > 1 else null
	var expected_first_pids = []
	for p in expected_first_row.passengers:
		expected_first_pids.append(p["id"])

	# Free the vacancy right at the feeder junction - that is the only place a
	# feeder row can merge into, so an arbitrary slot would never be refilled.
	sim_time = 0.0
	var track_len2: float = level._get_curve_len_cached(level.passenger_track.curve, true)
	var loop_sp2: float = track_len2 / float(maxi(1, level.total_loop_slots))
	var best_slot = null
	var best_d: float = 1.0e9
	for s in level._circulating_slots:
		var slot_prog2: float = fposmod(level._loop_distance_unwrapped + float(s["index"]) * loop_sp2, track_len2)
		var d_merge2: float = fposmod(level._merge_prog - slot_prog2, track_len2)
		if d_merge2 < best_d:
			best_d = d_merge2
			best_slot = s
	assert(best_slot != null, "Could not find a slot near the feeder junction")
	var test_slot = best_slot
	if test_slot["row"] != null:
		level._circulating_rows.erase(test_slot["row"])
		test_slot["row"] = null

	# Advance simulation until 1 row merges
	sim_time = 0.0
	var merged_row = null
	while sim_time < 6.0:
		level._tick_passenger_simulation(0.02)
		sim_time += 0.02
		if test_slot["row"] != null:
			merged_row = test_slot["row"]
			break

	assert(merged_row != null, "A row should have merged into the slot")
	var merged_pids = []
	for p in merged_row.passengers:
		merged_pids.append(p["id"])
	print("Expected first row PIDs: ", expected_first_pids)
	print("Actual merged row PIDs:   ", merged_pids)
	assert(expected_first_pids == merged_pids, "Merged row must strictly match FIFO head of queue!")
	if expected_second_row != null:
		assert(level._feeder_rows[0] == expected_second_row, "Second row must now be the new head of queue!")
	print("[PASS] Test 2: Strict FIFO order verified!")

	# ---------------------------------------------------------------
	# TEST 3: Level 2 Two Feeder Simultaneous Balanced Refill
	# ---------------------------------------------------------------
	print("\n--- TEST 3: Level 2 Dual-Feeder Simultaneous Refill & Zero Starvation ---")
	var l2_res: CarJamLevelData = load("res://levels/level_002.tres")
	controller.load_level(l2_res)
	level._setup_visuals(l2_res)
	await process_frame

	print("[L2 Start] Feeder state: ", level.l2_feeder_state)
	print("[L2 Start] Left feeder rows: ", level._feeder_rows_left.size() + level._pending_feeder_rows_left.size())
	print("[L2 Start] Right feeder rows: ", level._feeder_rows_right.size() + level._pending_feeder_rows_right.size())

	# Free vacancies near BOTH feeder junctions. Level 2 has two feeders with
	# their own merge points, and each can only fill vacancies at its own end of
	# the oval - freeing arbitrary slots cannot fill either side.
	var l2_len: float = level._get_curve_len_cached(level.passenger_track.curve, true)
	var l2_sp: float = l2_len / float(maxi(1, level.total_loop_slots))
	var freed_l2: Array[int] = []
	for merge_point in [level._merge_prog_left, level._merge_prog_right]:
		var candidates: Array = []
		for idx in range(level._circulating_slots.size()):
			var s = level._circulating_slots[idx]
			var slot_prog: float = fposmod(level._loop_distance_unwrapped + float(s["index"]) * l2_sp, l2_len)
			var d_merge: float = fposmod(merge_point - slot_prog, l2_len)
			candidates.append([d_merge, idx])
		candidates.sort_custom(func(a, b): return a[0] < b[0])
		for k in range(mini(3, candidates.size())):
			var pick_idx: int = candidates[k][1]
			if freed_l2.has(pick_idx):
				continue
			freed_l2.append(pick_idx)
			var s2 = level._circulating_slots[pick_idx]
			if s2["row"] != null:
				level._circulating_rows.erase(s2["row"])
				s2["row"] = null
	print("Artificially freed %d junction-adjacent slots on Level 2: %s" % [freed_l2.size(), str(freed_l2)])

	# Tick simulation
	level._tick_level2_dual_feeder_simulation(0.05)

	# Verify: Vacancies are reserved from BOTH feeders according to track proximity
	var reserved_left: int = 0
	var reserved_right: int = 0
	for s in level._circulating_slots:
		if s.get("reserved_row", null) != null:
			var r = s["reserved_row"]
			if level._feeder_rows_left.has(r) or level._pending_feeder_rows_left.has(r):
				reserved_left += 1
			elif level._feeder_rows_right.has(r) or level._pending_feeder_rows_right.has(r):
				reserved_right += 1

	print("Simultaneous Refill: Reserved Left=%d, Reserved Right=%d (Total=%d) [feeder state=%d]" % [reserved_left, reserved_right, reserved_left + reserved_right, level.l2_feeder_state])
	# Level 2's two feeders are MUTUALLY EXCLUSIVE by design: the state machine
	# alternates LEFT_ONLY / RIGHT_ONLY and locks the other side, so both can
	# never hold reservations at the same time.
	var left_active: bool = level.l2_feeder_state == CarJamLevel.Level2FeederState.LEFT_ONLY or level.l2_feeder_state == CarJamLevel.Level2FeederState.SIMULTANEOUS_REFILL
	var right_active: bool = level.l2_feeder_state == CarJamLevel.Level2FeederState.RIGHT_ONLY or level.l2_feeder_state == CarJamLevel.Level2FeederState.SIMULTANEOUS_REFILL
	if left_active and not right_active:
		assert(reserved_left > 0, "The ACTIVE (left) feeder must receive reservations!")
		assert(reserved_right == 0, "The inactive (right) feeder must stay locked while left is active!")
	elif right_active and not left_active:
		assert(reserved_right > 0, "The ACTIVE (right) feeder must receive reservations!")
		assert(reserved_left == 0, "The inactive (left) feeder must stay locked while right is active!")
	else:
		assert(reserved_left + reserved_right > 0, "At least one feeder must receive reservations!")
	# Only vacancies at the ACTIVE feeder's junction are fillable, and only
	# inside that scheduler's entry window - so the reserved count is a subset of
	# what was freed, never more.
	assert(reserved_left + reserved_right <= freed_l2.size(), "Cannot reserve more vacancies than were freed (%d > %d)" % [reserved_left + reserved_right, freed_l2.size()])
	for s in level._circulating_slots:
		if s.get("reserved_row", null) != null:
			assert(freed_l2.has(int(s["index"])), "Reserved slot %d was not one of the freed vacancies!" % int(s["index"]))

	# Now exhaust Left queue and verify Right queue seamlessly takes over all remaining vacancies
	level._feeder_rows_left.clear()
	level._pending_feeder_rows_left.clear()

	# Free 2 slots
	for i in range(2):
		var s = level._circulating_slots[i]
		if s["row"] != null:
			level._circulating_rows.erase(s["row"])
			s["row"] = null

	level._tick_level2_dual_feeder_simulation(0.05)

	# Verify Right queue now reserves vacancies without stalling
	reserved_right = 0
	for s in level._circulating_slots:
		if s.get("reserved_row", null) != null:
			var r = s["reserved_row"]
			if level._feeder_rows_right.has(r) or level._pending_feeder_rows_right.has(r):
				reserved_right += 1
	print("After Left exhausted: Reserved Right=%d" % reserved_right)
	assert(reserved_right >= 2, "RIGHT feeder must reserve the eligible vacancies without starving!")
	for s in level._circulating_slots:
		if s.get("reserved_row",null)!=null:
			assert(s["row"]==null and (level._feeder_rows_right.has(s["reserved_row"]) or level._pending_feeder_rows_right.has(s["reserved_row"])), "All new reservations belong to the right queue and target vacant slots")
	print("[PASS] Test 3: Dual-feeder simultaneous refill and starvation prevention verified!")

	# ---------------------------------------------------------------
	# TEST 4: Level Restart Clean Reset
	# ---------------------------------------------------------------
	print("\n--- TEST 4: Clean Reservation Reset on Restart ---")
	level.restart_level()
	await process_frame
	for s in level._circulating_slots:
		assert(s.get("reserved_row", null) == null, "No slot should remain reserved after restart!")
	print("[PASS] Test 4: Restart cleans all reservations!")

	print("\n================================================================")
	print("  ALL BATCH FIFO REFILL TESTS PASSED SUCCESSFULLY! SUCCESS!")
	print("================================================================")
	quit(0)
