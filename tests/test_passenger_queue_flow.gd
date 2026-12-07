extends SceneTree

const CarJamLevelScene := preload("res://scenes/gameplay/car_jam_level.tscn")

## Expected passenger split for a level, derived from its own configuration.
## The oval starts completely full (total_loop_slots rows of 4 lanes) and the
## feeder holds the remainder of the level's demand. Hard-coded numbers went
## stale every time a track shape changed.
static func _expected_split(lvl: CarJamLevel) -> Dictionary:
	var oval: int = lvl.total_loop_slots * 4
	var demand: int = 0
	var ld = lvl.controller.level_data
	if ld != null:
		for count in ld.get_total_demand_by_color().values():
			demand += int(count)
	return {"oval": oval, "feeder": maxi(0, demand - oval), "total": demand}


func _init() -> void:
	_run_queue_flow_tests()

func _run_queue_flow_tests() -> void:
	await create_timer(0.3).timeout
	print("\n==========================================")
	print("=== PASSENGER QUEUE FLOW & BACKPRESSURE QA ===")
	print("==========================================")

	var failures := 0

	# ----------------------------------------------------
	# TEST 1: Level 1 (240 Total Demand) Distribution
	# ----------------------------------------------------
	print("\n--- TEST 1: Level 1 Dense Oval & Feeder Distribution ---")
	var l1: CarJamLevel = CarJamLevelScene.instantiate() as CarJamLevel
	root.add_child(l1)
	if not l1.is_node_ready():
		l1._ready()
	await create_timer(0.15).timeout

	var l1_oval := l1.circulating_ids.size()
	var l1_feeder := l1._feeder_passengers.size() + l1._pending_feeder_passengers.size()
	var l1_total := l1_oval + l1_feeder

	print("  [MEASURED] Level 1 Oval circulating: %d" % l1_oval)
	print("  [MEASURED] Level 1 Feeder waiting: %d" % l1_feeder)
	print("  [MEASURED] Level 1 Total: %d" % l1_total)

	var exp_l1 := _expected_split(l1)
	if l1_oval == int(exp_l1["oval"]):
		print("  [PASS] Oval starts densely packed with exactly %d passengers (%d slots x 4 lanes)" % [l1_oval, l1.total_loop_slots])
	else:
		print("  [FAIL] Expected %d passengers on oval, got %d" % [int(exp_l1["oval"]), l1_oval])
		failures += 1

	if l1_feeder == int(exp_l1["feeder"]):
		print("  [PASS] Feeder queue starts with remaining %d passengers waiting" % l1_feeder)
	else:
		print("  [FAIL] Expected %d feeder passengers, got %d" % [int(exp_l1["feeder"]), l1_feeder])
		failures += 1

	if l1_total == int(exp_l1["total"]):
		print("  [PASS] Total demand strictly conserved (%d passengers)" % l1_total)
	else:
		print("  [FAIL] Total demand mismatch: expected %d, got %d" % [int(exp_l1["total"]), l1_total])
		failures += 1

	# ----------------------------------------------------
	# TEST 2: Backpressure Invariant — Zero Merge Without Boarding
	# ----------------------------------------------------
	print("\n--- TEST 2: Zero Feeder Merge Without Boarding (Backpressure Gate) ---")
	# Simulate 1.5 seconds of queue circulation without tapping any bus
	await create_timer(1.5).timeout

	var l1_oval_after := l1.circulating_ids.size()
	var l1_feeder_after := l1._feeder_passengers.size() + l1._pending_feeder_passengers.size()

	print("  [MEASURED] After 1.5s unboarded circulation: Oval=%d, Feeder=%d" % [l1_oval_after, l1_feeder_after])

	if l1_oval_after == int(exp_l1["oval"]) and l1_feeder_after == int(exp_l1["feeder"]):
		print("  [PASS] Zero feeder passengers merged into oval while unboarded (Backpressure strictly enforced)")
	else:
		print("  [FAIL] Premature feeder merge detected: Oval=%d, Feeder=%d" % [l1_oval_after, l1_feeder_after])
		failures += 1

	# ----------------------------------------------------
	# TEST 3: Boarding-Driven Capacity Release
	# ----------------------------------------------------
	print("\n--- TEST 3: Boarding-Driven Feeder Merge Release ---")
	# Tap vehicle 3 (Red bus, capacity 40)
	var tapped := l1.controller.tap_vehicle(3)
	if not tapped:
		print("  [FAIL] Could not tap vehicle 3")
		failures += 1
	else:
		print("  [PASS] Bus 3 tapped. Waiting for arrival, full boarding, and feeder merge...")
		# Wait for bus arrival (0.8s) + full boarding (3.5s) + train tail to pass entrance and feeder merge (5.0s)
		await create_timer(9.5).timeout

		var v3 = l1.controller.vehicles[3]
		var boarded = v3.passenger_occupancy
		var in_flight = l1.controller.pending_boarders.get(3, 0)
		var total_boarded_or_boarding = boarded + in_flight

		var current_oval = l1.circulating_ids.size()
		var current_feeder = l1._feeder_passengers.size() + l1._pending_feeder_passengers.size()
		var total_active_and_served = current_oval + current_feeder + total_boarded_or_boarding

		print("  [MEASURED] Boarded/Boarding: %d | Oval: %d | Feeder: %d | Sum: %d" % [
			total_boarded_or_boarding, current_oval, current_feeder, total_active_and_served
		])

		if total_boarded_or_boarding > 0:
			print("  [PASS] Boarding active: %d passengers departed oval into bus" % total_boarded_or_boarding)
		else:
			print("  [FAIL] No passengers boarded bus 3")
			failures += 1

		# Invariant: total sum must equal 240
		if total_active_and_served == 240:
			print("  [PASS] Authoritative Conservation Invariant holds: Total demand strictly preserved at 240")
		else:
			print("  [FAIL] Demand leak! Total was %d, expected %d" % [total_active_and_served, int(exp_l1["total"])])
			failures += 1

		# Feeder must have released at least some passengers to replace departed oval passengers
		if current_feeder < int(exp_l1["feeder"]):
			print("  [PASS] Feeder released passengers (%d remaining < %d) driven by oval boarding" % [current_feeder, int(exp_l1["feeder"])])
		else:
			print("  [FAIL] Feeder did not release any passengers despite boarding occurring")
			failures += 1

	l1.queue_free()

	# ----------------------------------------------------
	# TEST 4: Level 2 (48 Total Demand) Distribution
	# ----------------------------------------------------
	print("\n--- TEST 4: Level 2 Low-Demand Oval Distribution ---")
	var gc = root.get_node_or_null("GameController")
	if gc:
		gc.current_level_number = 2

	var l2: CarJamLevel = CarJamLevelScene.instantiate() as CarJamLevel
	root.add_child(l2)
	if not l2.is_node_ready():
		l2._ready()
	await create_timer(0.15).timeout

	var l2_oval := l2.circulating_ids.size()
	var l2_feeder := l2._feeder_passengers.size() + l2._pending_feeder_passengers.size()
	var l2_total := l2_oval + l2_feeder

	print("  [MEASURED] Level 2 Oval circulating: %d" % l2_oval)
	print("  [MEASURED] Level 2 Feeder waiting: %d" % l2_feeder)
	print("  [MEASURED] Level 2 Total: %d" % l2_total)

	var exp_l2 := _expected_split(l2)
	if l2_oval == int(exp_l2["oval"]) and l2_feeder == int(exp_l2["feeder"]) and l2_total == int(exp_l2["total"]):
		print("  [PASS] Level 2 (%d demand): Oval starts with %d, Feeder starts with %d, Total %d strictly conserved" % [int(exp_l2["total"]), int(exp_l2["oval"]), int(exp_l2["feeder"]), int(exp_l2["total"])])
	else:
		print("  [FAIL] Level 2 distribution unexpected: Oval=%d (expected %d), Feeder=%d (expected %d), Total=%d (expected %d)" % [l2_oval, int(exp_l2["oval"]), l2_feeder, int(exp_l2["feeder"]), l2_total, int(exp_l2["total"])])
		failures += 1

	l2.queue_free()
	if gc:
		gc.current_level_number = 1

	print("\n==========================================")
	if failures == 0:
		print("=== ALL QUEUE FLOW & BACKPRESSURE TESTS PASSED (0 FAILURES) ===")
	else:
		print("=== %d QUEUE FLOW TESTS FAILED ===" % failures)
	print("==========================================\n")

	quit(failures)
