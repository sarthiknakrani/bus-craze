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
	print("New Level 2 oval track length: %.2f px" % track_len)
	var slots_28 = 28
	var sp_28 = track_len / float(slots_28)
	print("28 slots spacing: %.2f px" % sp_28)

	var merge_pt_r := Vector2(147.0, -62.0)
	var merge_prog_r = oval_curve.get_closest_offset(merge_pt_r)
	var pt_r = oval_curve.sample_baked(merge_prog_r)
	var t_r = (oval_curve.sample_baked(merge_prog_r + 1.0) - pt_r).normalized()

	var curve_r := Curve2D.new()
	curve_r.bake_interval = 1.0
	curve_r.add_point(Vector2(1050.0, -160.0), Vector2.ZERO, Vector2(-150, 0))
	curve_r.add_point(pt_r, -t_r * 100.0, Vector2.ZERO)

	var f_len_r = curve_r.get_baked_length()
	print("Feeder R length: %.2f px" % f_len_r)

	print("\nDistance from feeder curve to closest point on oval:")
	for dist_back in [0.0, 10.0, 20.0, 30.0, 40.0, 50.0, 60.0, 80.0, 100.0]:
		var f_p = curve_r.sample_baked(f_len_r - dist_back)
		var closest_off = oval_curve.get_closest_offset(f_p)
		var o_p = oval_curve.sample_baked(closest_off)
		print("  Back %.1f px: dist to oval = %.2f px" % [dist_back, f_p.distance_to(o_p)])

	quit()
