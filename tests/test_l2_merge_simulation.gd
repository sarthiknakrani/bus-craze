extends SceneTree

func _init() -> void:
	var l2_straight_x := 75.0
	var l2_r_center := 95.0
	var l2_h := 52.47

	var oval_curve := Curve2D.new()
	oval_curve.bake_interval = 1.0
	oval_curve.add_point(Vector2(l2_straight_x + l2_r_center, 0), Vector2(0, -l2_h), Vector2(0, l2_h))
	oval_curve.add_point(Vector2(l2_straight_x, l2_r_center), Vector2(l2_h, 0), Vector2.ZERO)
	oval_curve.add_point(Vector2(-l2_straight_x, l2_r_center), Vector2.ZERO, Vector2(-l2_h, 0))
	oval_curve.add_point(Vector2(-(l2_straight_x + l2_r_center), 0), Vector2(0, l2_h), Vector2(0, -l2_h))
	oval_curve.add_point(Vector2(-l2_straight_x, -l2_r_center), Vector2(-l2_h, 0), Vector2.ZERO)
	oval_curve.add_point(Vector2(l2_straight_x, -l2_r_center), Vector2.ZERO, Vector2(l2_h, 0))
	oval_curve.add_point(Vector2(l2_straight_x + l2_r_center, 0), Vector2(0, -l2_h), Vector2(0, l2_h))

	var track_len = oval_curve.get_baked_length()
	var total_loop_slots: int = int(round(track_len / 32.0))
	var loop_sp: float = track_len / float(total_loop_slots)

	var merge_pt_r := Vector2(147.0, -62.0)
	var merge_pt_l := Vector2(-147.0, -62.0)
	var merge_prog_r = oval_curve.get_closest_offset(merge_pt_r)
	var merge_prog_l = oval_curve.get_closest_offset(merge_pt_l)

	print("Oval curve total len: %.2f" % track_len)
	print("merge_prog_r: %.2f, pos: %s" % [merge_prog_r, oval_curve.sample_baked(merge_prog_r)])
	print("merge_prog_l: %.2f, pos: %s" % [merge_prog_l, oval_curve.sample_baked(merge_prog_l)])
	print("bottom straight start (75, 95): %.2f" % oval_curve.get_closest_offset(Vector2(75, 95)))
	print("bottom straight end (-75, 95): %.2f" % oval_curve.get_closest_offset(Vector2(-75, 95)))
	print("top straight start (-75, -95): %.2f" % oval_curve.get_closest_offset(Vector2(-75, -95)))
	print("top straight end (75, -95): %.2f" % oval_curve.get_closest_offset(Vector2(75, -95)))

	var pt_r = oval_curve.sample_baked(merge_prog_r)
	var t_r = (oval_curve.sample_baked(merge_prog_r + 1.0) - pt_r).normalized()
	var curve_r := Curve2D.new()
	curve_r.bake_interval = 1.0
	curve_r.add_point(Vector2(1050.0, -160.0), Vector2.ZERO, Vector2(-150, 0))
	curve_r.add_point(pt_r, -t_r * 100.0, Vector2.ZERO)

	var pt_l = oval_curve.sample_baked(merge_prog_l)
	var t_l = (oval_curve.sample_baked(merge_prog_l + 1.0) - pt_l).normalized()
	var curve_l := Curve2D.new()
	curve_l.bake_interval = 1.0
	curve_l.add_point(Vector2(-1050.0, -10.0), Vector2.ZERO, Vector2(150, 0))
	curve_l.add_point(pt_l, -t_l * 80.0, Vector2.ZERO)

	var f_len_r = curve_r.get_baked_length()
	var f_len_l = curve_l.get_baked_length()

	var feeder_stop_pos_r = f_len_r - 90.0
	var feeder_stop_pos_l = f_len_l - 90.0

	# Setup 28 initial circulating slots
	var slots := []
	for i in total_loop_slots:
		slots.append({"index": i, "row": null})

	# Pre-populate 28 rows on loop
	var circulating_rows := []
	for i in total_loop_slots:
		circulating_rows.append({"row_id": i, "progress": float(i) * loop_sp, "is_feeder": false})
		slots[i]["row"] = circulating_rows[-1]

	# Left and Right feeder rows
	var feeder_l := []
	for i in range(46):
		feeder_l.append({"row_id": 100 + i, "progress": maxf(0.0, feeder_stop_pos_l - float(i) * 32.0), "is_feeder": true})
	var feeder_r := []
	for i in range(46):
		feeder_r.append({"row_id": 200 + i, "progress": maxf(0.0, feeder_stop_pos_r - float(i) * 32.0), "is_feeder": true})

	print("Setup complete: Circulating=%d, FeederL=%d, FeederR=%d" % [circulating_rows.size(), feeder_l.size(), feeder_r.size()])

	var u: float = 0.0
	var speed: float = 190.0
	var dt: float = 1.0 / 60.0
	var min_distance: float = 999.0
	var overlap_count: int = 0

	# Boarding simulation: every 60 frames, vacate a circulating row if full
	var freed_cap: int = 0

	for frame in range(1200):
		var prev_u = u
		u += speed * dt

		if frame % 100 == 50 and circulating_rows.size() > 20:
			# Vacate a row to simulate bus boarding
			var vacate_row = circulating_rows[0]
			circulating_rows.erase(vacate_row)
			for s in slots:
				if s["row"] == vacate_row:
					s["row"] = null
					break
			freed_cap += 4

		# Check approaching empty slot for Left feeder
		var l_approaching: float = -1.0
		if freed_cap >= 4 and not feeder_l.is_empty():
			for s in slots:
				if s["row"] == null:
					var slot_b = u + float(s["index"]) * loop_sp
					var d_merge = fposmod(merge_prog_l - slot_b, track_len)
					if d_merge <= 90.0:
						l_approaching = d_merge
						break

		# Advance feeder L
		var lead_target_l = (f_len_l - l_approaching) if l_approaching >= 0.0 else feeder_stop_pos_l
		for j in range(feeder_l.size()):
			var r = feeder_l[j]
			var max_tgt = lead_target_l if j == 0 else (feeder_l[j - 1]["progress"] - 32.0)
			if j > 0:
				max_tgt = minf(max_tgt, feeder_stop_pos_l - float(j) * 32.0)
			if r["progress"] < max_tgt:
				r["progress"] = minf(r["progress"] + speed * dt, max_tgt)

		# Slot circulation and merge
		for s in slots:
			var slot_a = prev_u + float(s["index"]) * loop_sp
			var slot_b = u + float(s["index"]) * loop_sp
			var slot_prog = fposmod(slot_b, track_len)

			# Merge check Left
			var passed_l = floorf((slot_b - merge_prog_l) / track_len) > floorf((slot_a - merge_prog_l) / track_len)
			if passed_l and s["row"] == null and freed_cap >= 4 and not feeder_l.is_empty():
				var lead = feeder_l.pop_front()
				lead["progress"] = slot_prog
				lead["is_feeder"] = false
				s["row"] = lead
				circulating_rows.append(lead)
				freed_cap -= 4

			if s["row"] != null:
				s["row"]["progress"] = slot_prog

		# Measure distances between all passenger positions
		var pts := []
		for r in circulating_rows:
			var p_pt = oval_curve.sample_baked(r["progress"])
			var n = (oval_curve.sample_baked(r["progress"] + 1.0) - p_pt).normalized()
			var norm = Vector2(-n.y, n.x)
			for lane in 4:
				var l_off = (float(lane) - 1.5) * 22.0
				pts.append({"row": r["row_id"], "lane": lane, "pos": p_pt + norm * l_off})

		for r in feeder_l:
			if r["progress"] > f_len_l - 250.0: # Only check rows within visible range
				var p_pt = curve_l.sample_baked(r["progress"])
				var n = (curve_l.sample_baked(r["progress"] + 1.0) - p_pt).normalized()
				var norm = Vector2(-n.y, n.x)
				for lane in 4:
					var l_off = (float(lane) - 1.5) * 22.0
					pts.append({"row": r["row_id"], "lane": lane, "pos": p_pt + norm * l_off})

		for i in range(pts.size()):
			for j in range(i + 1, pts.size()):
				if pts[i]["row"] == pts[j]["row"]: continue
				var d = pts[i]["pos"].distance_to(pts[j]["pos"])
				if d < min_distance:
					min_distance = d
				if d < 18.0:
					overlap_count += 1
					if overlap_count <= 5:
						print("OVERLAP at frame %d: row %d (lane %d) vs row %d (lane %d) at d=%.2f pos1=%s pos2=%s" % [
							frame, pts[i]["row"], pts[i].get("lane", -1), pts[j]["row"], pts[j].get("lane", -1), d, pts[i]["pos"], pts[j]["pos"]
						])

	print("Simulation finished over 1200 frames!")
	print("Min distance between different rows: %.2f px" % min_distance)
	print("Overlap count (< 18.0 px): %d" % overlap_count)
	quit(0 if overlap_count == 0 else 1)
