extends SceneTree

const CarJamLevelScene := preload("res://scenes/gameplay/car_jam_level.tscn")
const VIPFlyingRigClass := preload("res://scripts/gameplay/vip_flying_rig.gd")
const VehicleViewClass := preload("res://scripts/gameplay/vehicle_view.gd")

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
	print("=== VIP DUAL-ROTOR FLYING BUS TRANSFORMATION QA SUITE ===")
	print("=========================================================================\n")

	# --------------------------------------------------------------------------
	# TEST 1: ALL 7 COLORS & 4 DIRECTIONS RIG GEOMETRY & ROTOR SYMMETRY
	# --------------------------------------------------------------------------
	print("--- TEST 1: Dual-Rotor Symmetrical Placement across 7 Colors & 4 Directions ---")
	var colors := ["red", "blue", "yellow", "green", "purple", "orange", "pink"]
	var directions := [
		CarJamVehicleData.Direction.UP,
		CarJamVehicleData.Direction.DOWN,
		CarJamVehicleData.Direction.LEFT,
		CarJamVehicleData.Direction.RIGHT
	]

	for col_name in colors:
		for dir_val in directions:
			var vv = VehicleViewClass.new()
			var rgb: Color = CarJamVehicleData.color_to_rgb(col_name)
			vv.setup(100, "X", col_name, dir_val, 4)

			var rotor_node = VIPFlyingRig.DualRotorNode.new()
			rotor_node.setup_orientation(dir_val, rgb)
			vv.add_child(rotor_node)

			# Verify outward normals are perpendicular to heading (along long sides)
			var fwd = rotor_node.forward_dir
			var l_norm = rotor_node.left_norm
			var r_norm = rotor_node.right_norm

			_assert(fwd.dot(l_norm) == 0.0, "%s / dir %d: left normal is perpendicular to forward" % [col_name, dir_val])
			_assert(fwd.dot(r_norm) == 0.0, "%s / dir %d: right normal is perpendicular to forward" % [col_name, dir_val])
			_assert(l_norm.is_equal_approx(-r_norm), "%s / dir %d: rotors are symmetrically opposed" % [col_name, dir_val])

			# Verify arm deployment clearance (blades clear bus roof)
			rotor_node.arm_extension = 1.0
			var pod_dist = rotor_node.SIDE_DIST + rotor_node.EXT_MAX # 23 + 22 = 45 px
			var inner_blade_dist = pod_dist - rotor_node.ROTOR_RADIUS # 45 - 17 = 28 px
			_assert(inner_blade_dist > rotor_node.SIDE_DIST, "%s / dir %d: blades clear roof by %.1f px (never intersect)" % [col_name, dir_val, inner_blade_dist - rotor_node.SIDE_DIST])

			rotor_node.queue_free()
			vv.queue_free()

	# --------------------------------------------------------------------------
	# TEST 2: COUNTER-ROTATING DUAL PROPELLERS & SPEED ACCELERATION
	# --------------------------------------------------------------------------
	print("\n--- TEST 2: Counter-Rotating Blades & Motion Blur ---")
	var test_rotor = VIPFlyingRig.DualRotorNode.new()
	test_rotor.setup_orientation(CarJamVehicleData.Direction.UP, Color("ef4444"))
	test_rotor.rotor_speed = 50.0

	test_rotor.update_rotors(0.1)
	_assert(test_rotor.rotor_angle_l > 0.0, "Left rotor rotates Clockwise (angle=%.2f)" % test_rotor.rotor_angle_l)
	_assert(test_rotor.rotor_angle_r < 0.0, "Right rotor rotates Counter-Clockwise (angle=%.2f)" % test_rotor.rotor_angle_r)
	_assert(test_rotor.blur_alpha > 0.0, "Motion blur active at high speed (alpha=%.2f)" % test_rotor.blur_alpha)

	test_rotor.rotor_speed = 0.0
	test_rotor.update_rotors(0.5)
	_assert(test_rotor.blur_alpha == 0.0, "Motion blur fades to 0 when stopped (alpha=%.2f)" % test_rotor.blur_alpha)
	test_rotor.queue_free()

	# --------------------------------------------------------------------------
	# TEST 3: LEVEL 1 VIP AVAILABILITY
	# --------------------------------------------------------------------------
	print("\n--- TEST 3: Level 1 VIP Availability ---")
	var root = get_root()
	var gc = root.get_node_or_null("GameController")
	if gc == null:
		# The autoload lives in scripts/autoload/, not scripts/core/ (that path was
		# the pre-rewrite architecture and no longer exists).
		var gc_script = load("res://scripts/autoload/game_controller.gd")
		if gc_script != null:
			gc = Node.new()
			gc.set_script(gc_script)
			gc.name = "GameController"
			root.add_child(gc)

	gc.current_level_number = 1
	var lvl1 = CarJamLevelScene.instantiate()
	root.add_child(lvl1)
	for f in 5: await process_frame

	_assert(lvl1._is_vip_locked() == false, "VIP booster is available in Level 1")
	var l1_dispatch = lvl1.controller.try_dispatch_vip(1)
	_assert(l1_dispatch == true, "try_dispatch_vip is allowed in Level 1")

	root.remove_child(lvl1)
	lvl1.queue_free()
	for f in 3: await process_frame

	# --------------------------------------------------------------------------
	# TEST 4: COMPLETE VIP DUAL-ROTOR TRANSFORMATION & FLIGHT IN LEVEL 2
	# --------------------------------------------------------------------------
	print("\n--- TEST 4: Full Dual-Rotor Flying Sequence on Trapped Bus ---")
	gc.current_level_number = 2
	var lvl2 = CarJamLevelScene.instantiate()
	root.add_child(lvl2)
	for f in 5: await process_frame

	_assert(lvl2._is_vip_locked() == false, "VIP booster is unlocked in Level 2")
	_assert(lvl2.controller.is_vip_available() == true, "VIP booster is available at start of Level 2")

	# Select trapped bus (bus 1)
	var target_bus_id: int = 1
	var vv: VehicleView = lvl2.vehicle_views.get(target_bus_id, null)
	_assert(vv != null, "Target blocked vehicle exists on board")

	var initial_pos: Vector2 = vv.position

	# Activate VIP mode
	lvl2._on_vip_button_pressed()
	_assert(lvl2._vip_pending == true, "VIP selection mode activated on tap")

	# Tap the trapped bus
	lvl2._handle_vip_bus_pick(target_bus_id)
	_assert(lvl2._vip_pending == false, "VIP selection mode cleared on selection")
	_assert(lvl2.controller.is_vip_available() == false, "VIP marked consumed (no double-use)")

	# Verify VIPFlyingRig spawned
	var rig: VIPFlyingRig = null
	if lvl2.transit_layer != null:
		for c in lvl2.transit_layer.get_children():
			if c is VIPFlyingRig:
				rig = c
				break
	_assert(rig != null, "VIPFlyingRig spawned on TransitLayer")
	_assert(rig._is_active == true, "VIPFlyingRig actively executing transformation")

	# Wait for deployment and propeller startup (Phase B & C: ~0.50s)
	await create_timer(0.40).timeout
	var rotor_child = vv.get_node_or_null("VIPDualRotorRig")
	_assert(rotor_child != null, "Dual-rotor mechanism attached directly to vehicle")
	if rotor_child != null:
		_assert(rotor_child.arm_extension > 0.5, "Rotor arms visibly deployed outward (arm_ext=%.2f)" % rotor_child.arm_extension)
		_assert(rotor_child.rotor_speed > 10.0, "Propellers accelerating into flying speed (speed=%.1f rad/s)" % rotor_child.rotor_speed)
		
		# Verify modular rotator node hierarchy and dynamic color matching
		var r_left = rotor_child.get_node_or_null("RotorLeft")
		var r_right = rotor_child.get_node_or_null("RotorRight")
		_assert(r_left != null, "RotorLeft node exists in dual rotor rig")
		_assert(r_right != null, "RotorRight node exists in dual rotor rig")
		if r_left != null and r_right != null:
			var left_cover = r_left.get_node_or_null("RotorCover")
			var left_blade = r_left.get_node_or_null("RotorBlade")
			var right_cover = r_right.get_node_or_null("RotorCover")
			var right_blade = r_right.get_node_or_null("RotorBlade")
			_assert(left_cover != null, "RotorLeft contains RotorCover node")
			_assert(left_blade != null, "RotorLeft contains RotorBlade node")
			_assert(right_cover != null, "RotorRight contains RotorCover node")
			_assert(right_blade != null, "RotorRight contains RotorBlade node")
			if left_cover != null:
				_assert(left_cover.cover_color.is_equal_approx(vv.vehicle_color), "RotorCover matches active bus color (%s vs %s)" % [str(left_cover.cover_color), str(vv.vehicle_color)])

	# Wait for liftoff and mid-flight (Phase D & E: +0.60s)
	await create_timer(0.60).timeout
	_assert(vv.position != initial_pos, "Bus physically lifted and traveling along aerial path")
	_assert(rig._altitude > 10.0 or abs(vv.position.y - initial_pos.y) > 10.0, "Bus altitude separation from board road")
	_assert(abs(rig._bank_tilt) > 0.0 or abs(rig._pitch_tilt) > 0.0, "Bus dynamically banking / tilting in flight")

	# Wait for landing, squash & stretch bounce, and rotor retraction (Phase F & G: +1.30s)
	await create_timer(1.30).timeout

	# Check VIP slot 0
	var vip_slot = lvl2.controller.parking.get_slot(0)
	_assert(vip_slot != null, "VIP slot 0 exists")
	if vip_slot != null:
		var slot_ok: bool = (vip_slot.state == CarJamParkingManager.SlotState.OCCUPIED and vip_slot.vehicle_id == target_bus_id) or (lvl2._total_boarded_count >= 1)
		_assert(slot_ok, "Bus landed in VIP slot 0 and initiated boarding", "Slot occupant=%d, Boarded=%d" % [vip_slot.vehicle_id, lvl2._total_boarded_count])

	# Check rotors are cleanly retracted and freed from bus
	var lingering_rotors = vv.get_node_or_null("VIPDualRotorRig")
	_assert(lingering_rotors == null, "Rotor rig retracted and removed from parked bus")
	_assert(vv.is_in_parking == true, "Bus is set to standard parking mode")

	# Check double use blocked
	var second_use = lvl2.controller.try_dispatch_vip(2)
	_assert(second_use == false, "Second VIP activation blocked (strictly single-use per level)")

	root.remove_child(lvl2)
	lvl2.queue_free()
	for f in 3: await process_frame

	# --------------------------------------------------------------------------
	# TEST 5: CLEAN TEARDOWN ON RESTART MID-TRANSFORMATION
	# --------------------------------------------------------------------------
	print("\n--- TEST 5: Clean Teardown on Level Restart Mid-Flight ---")
	gc.current_level_number = 2
	var lvl_restart = CarJamLevelScene.instantiate()
	root.add_child(lvl_restart)
	for f in 5: await process_frame

	lvl_restart._on_vip_button_pressed()
	lvl_restart._handle_vip_bus_pick(1)

	# Trigger restart cleanup immediately while in flight
	lvl_restart._cleanup_level_tweens()
	var active_rigs := 0
	if lvl_restart.transit_layer != null:
		for c in lvl_restart.transit_layer.get_children():
			if c is VIPFlyingRig and c._is_active:
				active_rigs += 1
	_assert(active_rigs == 0, "All VIP flying rigs safely canceled on level reset (lingering=0)")

	root.remove_child(lvl_restart)
	lvl_restart.queue_free()
	for f in 3: await process_frame

	print("\n=========================================================================")
	print("=== QA COMPLETE: %d PASSED, %d FAILED ===" % [total_passed, total_failed])
	print("=========================================================================")

	if total_failed == 0:
		quit(0)
	else:
		quit(1)
