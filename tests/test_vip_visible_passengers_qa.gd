extends SceneTree

const LEVEL_SCENE := preload("res://scenes/gameplay/car_jam_level.tscn")

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var gc = root.get_node("GameController")
	for n in range(1,7):
		gc.current_level_number = n
		var level := LEVEL_SCENE.instantiate() as CarJamLevel
		root.add_child(level)
		await process_frame
		await process_frame
		level.set_process(false)
		var screen := level.get_viewport().get_visible_rect()
		var visible_by_color: Dictionary = {}
		var pending_ids: Array[int] = []
		for p in level.all_passengers.values():
			if p["state"] == "PENDING":
				pending_ids.append(p["id"])
		for p in level._active_visual_passengers:
			if p["state"] not in ["CIRCULATING","FEEDER"]:
				continue
			var pv: PassengerView = p.get("view")
			if is_instance_valid(pv) and pv.is_visible_in_tree() and level.stage_3d.get_visible_vip_passenger_origin(pv,screen).is_finite():
				if not visible_by_color.has(p["color_id"]):
					visible_by_color[p["color_id"]] = []
				visible_by_color[p["color_id"]].append(p)
		var chosen: VehicleModel
		for v in level.controller.vehicles.values():
			if visible_by_color.get(v.color_id,[]).size() >= 5:
				chosen = v
				break
		assert(chosen != null,"Need visible matching passengers")
		var eligible: Array = visible_by_color[chosen.color_id]
		# Simulate a clipped rendered person and a hidden person. Neither is
		# eligible despite having the correct color and a spawned view.
		var clipped: Dictionary = eligible.pop_front()
		var hidden: Dictionary = eligible.pop_front()
		var newly_visible: Dictionary = eligible.pop_front()
		var left_screen: Dictionary = eligible.pop_front()
		var clipped_view: PassengerView = clipped["view"]
		var xf := clipped_view._3d_cached_xf
		xf.origin.x += 1000.0
		clipped_view._3d_cached_xf = xf
		hidden["view"].hide()
		newly_visible["view"].hide()
		var clip_state: String = clipped["state"]
		var hidden_state: String = hidden["state"]
		assert(not level.stage_3d.get_visible_vip_passenger_origin(clipped_view,screen).is_finite())
		assert(level.controller.try_dispatch_vip(chosen.id))
		assert(not level._vip_visible_selection["ids"].has(newly_visible["id"]))
		assert(level._vip_visible_selection["ids"].has(left_screen["id"]))
		newly_visible["view"].show()
		var left_view: PassengerView = left_screen["view"]
		var left_pose := left_view._3d_cached_xf
		left_pose.origin.x -= 1000.0
		left_view._3d_cached_xf = left_pose
		var new_state: String = newly_visible["state"]
		var left_state: String = left_screen["state"]
		level.controller.on_vehicle_arrived_at_slot(chosen.id,0,level.controller.session_token)
		var count := level.controller.get_active_reservations_for_vehicle(chosen.id)
		assert(count == mini(chosen.capacity,eligible.size()),"VIP must reserve only visible matching passengers")
		assert(clipped["state"] == clip_state and hidden["state"] == hidden_state)
		assert(newly_visible["state"] == new_state and left_screen["state"] == left_state)
		assert(level._vip_visible_selection.is_empty())
		level._fill_vip_vehicle(chosen.id)
		assert(level.controller.get_active_reservations_for_vehicle(chosen.id) == count, "VIP must not sweep again")
		for pid in pending_ids:
			assert(level.all_passengers[pid]["state"]=="PENDING")
			assert(level.controller.authoritative_passengers[pid]["state"]=="PENDING")
		for anim in level._active_boarding_anims:
			var p: Dictionary = anim["p_dict"]
			assert(eligible.has(p) and p["color_id"] == chosen.color_id)
		assert(level.controller.verify_passenger_conservation()["ok"])
		print("[PASS] L",n,": ",count," visible passengers selected; ",pending_ids.size()," pending untouched; hidden/clipped/new arrivals/left screen excluded")
		level.queue_free()
		await process_frame
	quit(0)
