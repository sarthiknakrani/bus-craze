extends SceneTree

func _init() -> void:
	call_deferred("_run")

func _branches(level: CarJamLevel) -> Array:
	if not level._triple_feeders.is_empty():
		return level._triple_feeders
	if level.is_l2_dual_feeder_mode:
		return [
			{"path":level.feeder_track_left,"rows":level._feeder_rows_left,"pending":level._pending_feeder_rows_left},
			{"path":level.feeder_track_right,"rows":level._feeder_rows_right,"pending":level._pending_feeder_rows_right}]
	return [{"path":level.feeder_track,"rows":level._feeder_rows,"pending":level._pending_feeder_rows}]

func _run() -> void:
	var gc = root.get_node("GameController")
	for n in range(1,21):
		gc.current_level_number = n
		var level := CarJamLevel.new()
		level.force_entrance_parade = true
		root.add_child(level)
		await process_frame
		level.set_process(false)
		var frame_rect := level.safe_area_root.get_global_rect()
		var xf := level.passenger_track_root.get_global_transform_with_canvas()
		var initial_ids: Dictionary = {}
		var spawned := 0
		for f in 1200:
			for branch in _branches(level):
				var curve: Curve2D = branch.path.curve
				var entry := level._feeder_entry(curve)
				var previous := INF
				for row in branch.rows:
					assert(row.progress >= entry - 0.01,"Active row outside visible entry")
					assert(previous-row.progress >= level.ROW_SPACING-0.30,"Feeder rows compressed onto entry")
					previous=row.progress
					if not initial_ids.has(row):
						initial_ids[row]=true
						if f>0:spawned+=1
						# Real pending rows are materialized in a short hidden
						# staging section rather than appearing within the road.
						assert(row.progress<=curve.get_baked_length()+0.01)
				if not branch.pending.is_empty() and not branch.rows.is_empty():
					var tail:float=branch.rows.back().progress
					# The last row must remain at the edge or in staging.
					# Allow one simulation step beyond the refill threshold.
					var spawn:=level._feeder_spawn_point(curve)
					assert(tail<=spawn+level.ROW_SPACING*2.0+0.1,"Incoming queue left an empty strip")

				for row in branch.pending:
					for person in row.passengers:
						assert(person.state=="PENDING" and not is_instance_valid(person.get("view")),"Pending row has active visual")
			level._process(1.0/60.0)
			if not level._entrance_active:
				break
		assert(not level._entrance_active and level._circulating_rows.size()==level.total_loop_slots,"Entrance stalled")
		assert(level.controller.verify_passenger_conservation().ok)
		print("[PASS] L",n," visible entrance, spaced rows, ",spawned," new rows, full loop")
		level.free()
		await process_frame
	quit()
