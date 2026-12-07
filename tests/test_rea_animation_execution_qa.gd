extends SceneTree

const Passenger := preload("res://scripts/gameplay/passenger_visual_3d.gd")
const BusScene := preload("res://scenes/gameplay/bus_visual_3d.tscn")
var failures := 0
var checks := 0

func _init() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print("REA_ANIM_%s %s" % ["PASS" if ok else "FAIL", label])

func _run() -> void:
	for hz in [30, 60, 120]:
		var phase := 0.0
		for i in range(roundi(0.60 * hz)):
			phase += Passenger.stride_phase_delta(Passenger.NOMINAL_WALK_SPEED_3D / float(hz))
		check(absf(phase - 1.0) < 0.0001, "one 0.60-second nominal cycle at %d Hz" % hz)
	check(Passenger.stride_phase_delta(0.0) == 0.0, "stationary passenger phase does not advance")
	var base := Transform3D(Basis(Vector3.UP, 0.7).scaled(Vector3.ONE * 1.2), Vector3(1, 0, 2))
	var at_start := Passenger.idle_rigid_pose(base, 0.0, 0.37)
	var at_end := Passenger.idle_rigid_pose(base, 2.0, 0.37)
	check(at_start.is_equal_approx(at_end), "idle pose repeats every two seconds")
	for i in range(120):
		var pose := Passenger.idle_rigid_pose(base, float(i) / 60.0, 0.37)
		if not pose.basis.get_scale().is_equal_approx(Vector3.ONE * 1.2) or not pose.origin.is_equal_approx(base.origin):
			check(false, "idle preserves body proportions and ground anchor")
			break
		if i == 119:
			check(true, "idle preserves body proportions and ground anchor")
	var rest: Array[Transform3D] = []
	var light: Array[Transform3D] = []
	var full: Array[Transform3D] = []
	Passenger.write_part_transforms_for_pose(Transform3D.IDENTITY, 0.25, 0.0, rest)
	Passenger.write_part_transforms_for_pose(Transform3D.IDENTITY, 0.25, 0.0625, light)
	Passenger.write_part_transforms_for_pose(Transform3D.IDENTITY, 0.25, 1.0, full)
	check(Passenger._walk_xform_tiers.size() == 16, "16 blend tiers cached")
	check(rest.size() == 6 and light.size() == 6 and full.size() == 6, "six body transforms retained")
	check(not rest[2].is_equal_approx(full[2]), "walk limb motion exists")
	check(absf(angle_difference(rest[2].basis.get_euler().x, light[2].basis.get_euler().x)) <= absf(angle_difference(rest[2].basis.get_euler().x, full[2].basis.get_euler().x)) + 0.0001, "initial blend does not jump to full pose")
	var bus := BusScene.instantiate() as BusVisual3D
	root.add_child(bus)
	bus.play_boarding_bounce()
	bus._bounce_tween.pause()
	bus._bounce_tween.custom_step(3.0 / 60.0)
	check(bus.visual_root.position.y > 0.01, "boarding reaction actually visible above ground")
	var height := bus.visual_root.position.y
	bus.play_boarding_bounce()
	bus._bounce_tween.pause()
	check(is_equal_approx(bus.visual_root.position.y, height), "rapid boarding retrigger does not snap")
	bus._bounce_tween.custom_step(8.0 / 60.0 + 0.0001)
	check(absf(bus.visual_root.position.y) < 0.0001, "boarding reaction returns to rest at 8 frames")
	bus.play_blocked_reaction()
	bus._hit_tween.pause()
	bus._hit_tween.custom_step(5.0 / 60.0)
	check(absf(bus._blocked_pitch) > 0.01, "blocked bus visibly reacts")
	bus._hit_tween.custom_step(10.0 / 60.0 + 0.0001)
	check(absf(bus._blocked_pitch) < 0.0001, "blocked bus returns to rest at 15 frames")
	bus.play_blocked_reaction()
	bus._hit_tween.pause()
	bus._hit_tween.custom_step(0.05)
	bus.cancel_blocked_reaction()
	check(absf(bus._blocked_pitch) < 0.0001, "dispatch cancels blocked reaction")
	bus.free()
	print("REA_ANIM_RESULT checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)
