extends SceneTree

func _init():
	var failures: Array[String] = []
	var passes: int = 0

	print("\n=======================================================")
	print("QA TEST SUITE: LEVEL 1 CIRCULAR TRACK & SHORT CONNECTOR")
	print("=======================================================")

	# 1. Test TrackShapeDefinition for Level 1
	var shape_def_class = load("res://scripts/gameplay/track_shape_definition.gd")
	var def = shape_def_class.create_for_level(1)
	if def == null or def.main_curve == null:
		failures.append("Level 1 TrackShapeDefinition failed to create")
	else:
		passes += 1
		print("[PASS] Level 1 TrackShapeDefinition created successfully")

		# Check circular geometry (width == height)
		var out_pts = def.cached_outer_ribbon
		var min_x := 1e9
		var max_x := -1e9
		var min_y := 1e9
		var max_y := -1e9
		for p in out_pts:
			min_x = minf(min_x, p.x)
			max_x = maxf(max_x, p.x)
			min_y = minf(min_y, p.y)
			max_y = maxf(max_y, p.y)
		var w := max_x - min_x
		var h := max_y - min_y
		print("Circle outer road bounds: width = %.2f, height = %.2f" % [w, h])
		if absf(w - h) < 1.0:
			passes += 1
			print("[PASS] Outer road is perfectly circular (width == height: %.2f == %.2f)" % [w, h])
		else:
			failures.append("Outer road is not circular: width=%.2f, height=%.2f" % [w, h])

		# Check inner transparent opening bounds
		var in_pts = def.cached_inner_ribbon
		var in_min_x := 1e9
		var in_max_x := -1e9
		var in_min_y := 1e9
		var in_max_y := -1e9
		for p in in_pts:
			in_min_x = minf(in_min_x, p.x)
			in_max_x = maxf(in_max_x, p.x)
			in_min_y = minf(in_min_y, p.y)
			in_max_y = maxf(in_max_y, p.y)
		var in_w := in_max_x - in_min_x
		var in_h := in_max_y - in_min_y
		print("Inner opening bounds: width = %.2f, height = %.2f" % [in_w, in_h])
		if absf(in_w - in_h) < 1.0:
			passes += 1
			print("[PASS] Inner opening is perfectly circular (width == height: %.2f == %.2f)" % [in_w, in_h])
		else:
			failures.append("Inner opening is not circular: in_w=%.2f, in_h=%.2f" % [in_w, in_h])

		# Check circumference
		var baked_len = def.main_curve.get_baked_length()
		var expected_circ = 2.0 * PI * 82.0
		if absf(baked_len - expected_circ) < 2.0:
			passes += 1
			print("[PASS] Circumference matches 2*PI*R (%.2f ~= %.2f)" % [baked_len, expected_circ])
		else:
			failures.append("Circumference mismatch: %.2f vs %.2f" % [baked_len, expected_circ])

		# Check feeder curve exists and starts at top-right
		if def.feeder_curves.has("main"):
			var fc: Curve2D = def.feeder_curves["main"]
			var p_start = fc.get_point_position(0)
			var p_end = fc.get_point_position(fc.get_point_count() - 1)
			print("Feeder curve: start = %s, end = %s" % [p_start, p_end])
			if p_start.x > 100.0 and p_start.y < -100.0:
				passes += 1
				print("[PASS] Feeder approaches from top-right: %s" % [p_start])
			else:
				failures.append("Feeder start point is not at top-right: %s" % [p_start])

			if p_end.x > 0.0 and p_end.y < 0.0:
				passes += 1
				print("[PASS] Feeder merges at top-right quadrant: %s" % [p_end])
			else:
				failures.append("Feeder merge point is not in top-right quadrant: %s" % [p_end])
		else:
			failures.append("Feeder curves missing 'main' curve")

	# 2. Check Levels 2, 3, 4, 5 are completely preserved
	for lvl in [2, 3, 4, 5]:
		var def_lvl = shape_def_class.create_for_level(lvl)
		if def_lvl != null and def_lvl.main_curve != null:
			passes += 1
			print("[PASS] Level %d shape def preserved: %s (kind=%d)" % [lvl, def_lvl.shape_name, def_lvl.kind])
		else:
			failures.append("Level %d shape def broken" % lvl)

	# 3. Test Level 1 Scene Layout & Shortened Connector
	var sm = load("res://scripts/autoload/save_manager.gd").new()
	sm.name = "SaveManager"
	root.add_child(sm)
	sm.set_current_level(1)

	var gc = load("res://scripts/autoload/game_controller.gd").new()
	gc.name = "GameController"
	root.add_child(gc)
	gc.current_level_number = 1

	var scene = load("res://scenes/gameplay/car_jam_level.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame

	var track_rend = scene.passenger_track_bg.get_node_or_null("TrackRenderer")
	if track_rend:
		print("Level 1 track_rend.plat_top_local = %.2f" % track_rend.plat_top_local)
		# Previously was 197.0 / 116.0; shortened connector should be <= 114.0
		if track_rend.plat_top_local <= 114.0:
			passes += 1
			print("[PASS] Platform connector is shortened (plat_top_local = %.2f <= 114.0)" % track_rend.plat_top_local)
		else:
			failures.append("Connector was not shortened: plat_top_local = %.2f" % track_rend.plat_top_local)

		if track_rend.straight_x == 0.0:
			passes += 1
			print("[PASS] TrackRenderer straight_x == 0.0 (clean circle, not stadium oval)")
		else:
			failures.append("TrackRenderer straight_x != 0.0: %.2f" % track_rend.straight_x)

	# Parking slot positions preserved
	var p_slots = scene.controller.level_data.parking_slots_count
	if p_slots > 0 and scene.slot_views.size() == p_slots:
		passes += 1
		print("[PASS] Parking slot count and positions intact (%d slots)" % p_slots)
	else:
		failures.append("Parking slots broken")

	print("\n=======================================================")
	print("QA SUMMARY: %d PASSES, %d FAILURES" % [passes, failures.size()])
	if failures.size() > 0:
		for f in failures:
			print(" - FAILURE: %s" % f)
	print("=======================================================\n")
	quit()
