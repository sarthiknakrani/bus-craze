extends SceneTree

const CarJamLevelScene := preload("res://scenes/gameplay/car_jam_level.tscn")
const BusMotionPlan := preload("res://scripts/gameplay/bus_motion_plan.gd")

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var gc_node := Node.new()
	var gc_script := GDScript.new()
	gc_script.source_code = "extends Node\nvar current_level_number: int = 1\nfunc has_level(n: int) -> bool: return n <= 2\n"
	gc_script.reload()
	gc_node.set_script(gc_script)
	gc_node.name = "GameController"
	root.add_child(gc_node)

	var lvl: Node2D = CarJamLevelScene.instantiate()
	root.add_child(lvl)
	await create_timer(0.5).timeout
	var ctrl = lvl.get("controller")

	var dispatchable: Array[int] = []
	for vid in ctrl.vehicles:
		var v = ctrl.vehicles[vid]
		if v.can_dispatch() and ctrl.board.check_swept_escape(v)["can_escape"]:
			dispatchable.append(vid)
	print("[OV] dispatchable=", dispatchable)
	for vid in dispatchable:
		ctrl.tap_vehicle(vid)
		await create_timer(0.08).timeout

	for step in range(30):
		await create_timer(0.06).timeout
		var dispatches = lvl.get("_active_dispatches")
		if dispatches == null: continue
		for i in range(dispatches.size()):
			for j in range(i + 1, dispatches.size()):
				var v1 = dispatches[i]["view"]
				var v2 = dispatches[j]["view"]
				if is_instance_valid(v1) and is_instance_valid(v2):
					var obb1 = BusMotionPlan.BusOBB.from_view_in_world(v1, lvl.get("world_root"), 6.0)
					var obb2 = BusMotionPlan.BusOBB.from_view_in_world(v2, lvl.get("world_root"), 6.0)
					if obb1.intersects(obb2):
						var d1 = dispatches[i]
						var d2 = dispatches[j]
						print("[OV] OVERLAP bus ", d1["vehicle_id"], " (prog=%.2f started=%s wait=%.2f slot=%s)" % [d1["progress"], d1.get("road_started", false), d1.get("wait_time", 0.0), d1.get("slot_id")],
							" vs bus ", d2["vehicle_id"], " (prog=%.2f started=%s wait=%.2f slot=%s)" % [d2["progress"], d2.get("road_started", false), d2.get("wait_time", 0.0), d2.get("slot_id")],
							" dist=%.1f" % v1.global_position.distance_to(v2.global_position))
	quit(0)
