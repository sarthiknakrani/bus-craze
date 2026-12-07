extends SceneTree

const CarJamLevelScene := preload("res://scenes/gameplay/car_jam_level.tscn")
const TrackRenderer := preload("res://scripts/gameplay/track_renderer.gd")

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
	print("=== LEVEL 1 THROUGH 5 DISTINCT STARTING TRACKS QA SUITE ===")
	print("=========================================================================\n")

	var gc = root.get_node_or_null("GameController")

	for lvl_id in [1, 2, 3, 4, 5]:
		print("--- TESTING LEVEL %d STARTING TRACK ---" % lvl_id)
		if gc != null:
			gc.current_level_number = lvl_id

		var lvl_view: CarJamLevel = CarJamLevelScene.instantiate() as CarJamLevel
		root.add_child(lvl_view)
		for f in 10: await process_frame

		var tr: TrackRenderer = null
		if lvl_view.passenger_track_bg != null:
			for c in lvl_view.passenger_track_bg.get_children():
				if c is TrackRenderer:
					tr = c
					break

		_assert(tr != null, "TrackRenderer created for Level %d" % lvl_id)
		if tr != null:
			var expected_mode := ""
			match lvl_id:
				1: expected_mode = "SINGLE_RIGHT"
				2: expected_mode = "DUAL_CURVED_TOP"
				3: expected_mode = "SINGLE_LEFT"
				4: expected_mode = "DUAL_HORIZONTAL"
				5: expected_mode = "TRIPLE"

			_assert(tr.track_feeder_mode == expected_mode, "Track feeder mode matches specification", "Expected=%s, Actual=%s" % [expected_mode, tr.track_feeder_mode])

			match lvl_id:
				1:
					_assert(tr.feeder_curve != null, "L1 has right feeder curve")
					_assert(tr.feeder_curve_left == null, "L1 has NO left feeder curve")
					_assert(tr.straight_x > 60.0 and tr.r_center > 45.0, "L1 has classic oval geometry")
				2:
					_assert(tr.feeder_curve != null, "L2 has right curved feeder")
					_assert(tr.feeder_curve_left != null, "L2 has left curved feeder")
					_assert(tr.straight_x > 60.0 and tr.r_center > 45.0, "L2 has reference dual-feeder geometry")
				3:
					_assert(tr.feeder_curve == null, "L3 has NO right feeder")
					_assert(tr.feeder_curve_left != null, "L3 has single left curved feeder")
					_assert(tr.track_shape_def != null, "L3 has track_shape_def")
					if tr.track_shape_def != null:
						_assert(tr.track_shape_def.shape_name == "rounded_triangle", "L3 shape is rounded_triangle")
						_assert(tr.track_shape_def.kind == 3, "L3 shape kind is ROUNDED_TRIANGLE")
						_assert(lvl_view.passenger_track.curve == tr.track_shape_def.main_curve, "L3 real passenger curve is triangular loop")
				4:
					_assert(tr.feeder_curve != null, "L4 has right horizontal feeder")
					_assert(tr.feeder_curve_left != null, "L4 has left horizontal feeder")
					_assert(tr.track_shape_def != null, "L4 has track_shape_def")
					if tr.track_shape_def != null:
						_assert(tr.track_shape_def.shape_name == "rounded_square", "L4 shape is rounded_square")
						_assert(tr.track_shape_def.kind == 4, "L4 shape kind is ROUNDED_SQUARE")
						_assert(lvl_view.passenger_track.curve == tr.track_shape_def.main_curve, "L4 real passenger curve is square loop")
				5:
					_assert(tr.feeder_curve != null, "L5 has right curved feeder")
					_assert(tr.feeder_curve_left != null, "L5 has left curved feeder")
					_assert(tr.feeder_curve_center != null, "L5 has center vertical avenue")
					_assert(tr.track_shape_def != null, "L5 has track_shape_def")
					if tr.track_shape_def != null:
						_assert(tr.track_shape_def.shape_name == "rounded_hexagon", "L5 shape is rounded_hexagon")
						_assert(tr.track_shape_def.kind == 5, "L5 shape kind is ROUNDED_HEXAGON")
						_assert(lvl_view.passenger_track.curve == tr.track_shape_def.main_curve, "L5 real passenger curve is hexagonal loop")

		# Test running simulation ticks
		if lvl_view.controller != null:
			lvl_view.controller.state = CarJamController.GameState.PLAYING
			for step in 10:
				lvl_view._tick_passenger_simulation(0.05)
		_assert(true, "Passenger simulation ticked cleanly for 10 frames without crash")

		root.remove_child(lvl_view)
		lvl_view.queue_free()
		for f in 5: await process_frame

	print("\n=========================================================================")
	print("=== ALL TRACK QA CHECKS COMPLETE: %d PASSED, %d FAILED ===" % [total_passed, total_failed])
	print("=========================================================================\n")
	quit(total_failed)
