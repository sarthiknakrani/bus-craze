extends SceneTree

const LEVEL_SCENE := preload("res://scenes/gameplay/car_jam_level.tscn")

func _init() -> void:
	call_deferred("_run")

func _sample_distance(anim: Dictionary, distance: float) -> Vector2:
	var pts: PackedVector2Array = anim["pts"]
	var f := clampf(distance / float(anim["curve_len"]), 0.0, 1.0) * float(pts.size() - 1)
	var i := mini(pts.size() - 2, int(f))
	return pts[i].lerp(pts[i + 1], f - float(i))

func _run() -> void:
	var gc = root.get_node("GameController")
	var route_count := 0
	var widest_offset := 0.0
	var min_lane_spacing := INF
	var max_prefix_difference := 0.0
	for n in range(1, 21):
		gc.current_level_number = n
		var level := LEVEL_SCENE.instantiate() as CarJamLevel
		root.add_child(level)
		await process_frame
		level.set_process(false)
		var curve := level.passenger_track.curve
		var gate: float = level.current_track_shape_def.gate_prog
		var info := level._get_curve_point_and_normal(curve, gate, true)
		var xf := level.passenger_track_root.get_global_transform_with_canvas()
		var exit := level._bg_queue_exit_world
		var lane_spacing: float = level.current_track_shape_def.lane_spacing
		var tolerance: float = lane_spacing * 3.5
		assert(Vector2(info["pos"]).x > exit.x + lane_spacing, "Boarding still begins at center")
		var reference_routes: Array[Dictionary] = []
		for sid in range(1, level.slot_views.size()):
			var routes: Array[Dictionary] = []
			for lane in 4:
				var pv := PassengerView.new()
				pv.setup("red", -100 - lane, lane)
				level.passenger_visuals.add_child(pv)
				var p := {"id": -100-lane, "lane": lane, "color_id": "red", "view": pv, "state": "CIRCULATING"}
				level._place_boarding_passenger_at_gate(p, curve, gate)
				var expected := level.stage_3d.get_passenger_lane_canvas(xf * Vector2(info["pos"]), xf.basis_xform(info["tangent"]), lane)
				assert(pv.get_global_transform_with_canvas().origin.distance_to(expected) < 0.01, "3D handoff position")
				# No real seat reservations are created in this geometry-only test.
				level._animate_individual_boarding(p, -100, sid, gate, 0)
				var anim: Dictionary = level._active_boarding_anims.pop_back()
				var points: PackedVector2Array = anim["pts"]
				assert(anim["via_connector"] and anim["delay"] == 0.0)
				var release_pos := level.world_root.to_local(_sample_distance(anim, anim["connector_release_distance"]))
				assert(release_pos.y >= exit.y + lane_spacing * 1.65, "Turns too early")
				if sid == 1:
					reference_routes.append(anim)
				else:
					var ref: Dictionary = reference_routes[lane]
					for k in range(21):
						var d := minf(anim["connector_release_distance"], ref["connector_release_distance"]) * k / 20.0
						var diff := level.world_root.to_local(_sample_distance(anim,d)).distance_to(level.world_root.to_local(_sample_distance(ref,d)))
						max_prefix_difference = maxf(max_prefix_difference, diff)
						assert(diff < 0.75, "Destination affects pre-exit path")
				routes.append(anim)
				var prev := level.world_root.to_local(points[0])
				var reached_exit := false
				for k in range(1, points.size()):
					var cur := level.world_root.to_local(points[k])
					if prev.y <= exit.y and cur.y >= exit.y:
						var t := (exit.y - prev.y) / maxf(0.001, cur.y - prev.y)
						var cross_x := lerpf(prev.x, cur.x, t)
						widest_offset = maxf(widest_offset, absf(cross_x - exit.x))
						assert(absf(cross_x-exit.x) <= tolerance, "Route misses connector")
						reached_exit = true
						break
					if cur.y < exit.y:
						assert(absf(cur.x-exit.x) <= tolerance, "Route turns before connector")
					prev = cur
				assert(reached_exit, "Route does not reach connector")
				pv.free()
				route_count += 1
			# Compare all four runners at equal travelled distance (same pace).
			for a in range(4):
				for b in range(a + 1, 4):
					for k in range(31):
						var d := minf(routes[a]["connector_release_distance"], routes[b]["connector_release_distance"]) * k / 30.0
						var gap := level.world_root.to_local(_sample_distance(routes[a], d)).distance_to(level.world_root.to_local(_sample_distance(routes[b], d)))
						min_lane_spacing = minf(min_lane_spacing, gap)
						assert(gap >= lane_spacing * 0.80, "Runners collapse together before exit")
		level.queue_free()
		await process_frame
		print("[PASS] Level ", n, " all regular and paid bays, all four lanes")
	print("[PASS] ", route_count, " connector routes; max exit lateral offset=", widest_offset)
	print("[PASS] Minimum lane separation=", min_lane_spacing, "; maximum destination prefix deviation=", max_prefix_difference)
	quit(0)
