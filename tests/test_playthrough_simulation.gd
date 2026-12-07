extends SceneTree

const CarJamLevelScene := preload("res://scenes/gameplay/car_jam_level.tscn")

func _init() -> void:
	_run()

func _run() -> void:
	var gc_node = root.get_node_or_null("GameController")
	if gc_node == null:
		var gc_script = GDScript.new()
		gc_script.source_code = "extends Node\nvar current_level_number: int = 1\nfunc has_level(n: int) -> bool: return n <= 2\n"
		gc_script.reload()
		gc_node = Node.new()
		gc_node.set_script(gc_script)
		gc_node.name = "GameController"
		root.add_child(gc_node)

	var levels := range(1, gc_node.available_level_count()+1) if OS.get_environment("BUSPARTY_FULL_CAMPAIGN")=="1" else [1,2]
	for lvl_num in levels:
		print("\n==================================================")
		print("=== RUNNING FULL LEVEL %d PLAYTHROUGH SIMULATION ===" % lvl_num)
		print("==================================================")
		
		gc_node.current_level_number = lvl_num
		
		var lvl = CarJamLevelScene.instantiate()
		lvl.force_entrance_parade = true
		root.add_child(lvl)
		await process_frame
		for entrance_frame in 900:
			if not lvl._entrance_active: break
			await process_frame
		assert(not lvl._entrance_active)
		
		var ld = lvl.controller.level_data
		var solver = CarJamPuzzleSolver.new()
		var solve_res = solver.solve_runtime(ld, lvl.get_runtime_track_snapshot(), 50000, lvl.controller.parking.get_unlocked_slot_ids())
		print("Solver result: solvable=", solve_res["solvable"], " moves count=", solve_res["moves"].size())
		if not solve_res["solvable"]:
			printerr("Level %d is not solvable!" % lvl_num)
			quit(1)
			return
			
		var moves: Array = solve_res["moves"]
		print("Solving Level %d with moves: %s" % [lvl_num, str(moves)])
		
		var move_idx := 0
		var sim_frames := 0
		var max_frames := 16000
		
		while sim_frames < max_frames:
			await process_frame
			sim_frames += 1
			
			var free_unlocked = lvl.controller.parking.get_available_slot_count()
					
			# Check colors on oval
			var oval_colors = {}
			for r in lvl._circulating_rows:
				for p in r.passengers:
					if p["state"] == "CIRCULATING":
						oval_colors[p["color_id"]] = true
						
			if free_unlocked > 0 and move_idx < moves.size() and sim_frames % 12 == 1 and lvl._active_dispatches.is_empty() and not lvl._is_bus_departing:
				var next_vid = moves[move_idx]
				var v = lvl.controller.vehicles.get(next_vid)
				if v != null and v.state == VehicleModel.VehicleState.ON_BOARD:
					# In Level 1, all 7 normal slots are unlocked and match all 7 buses, so we can dispatch freely.
					# In Level 2, 4 slots are unlocked and 2 locked. We preserve 1 free slot unless color matches oval.
					var safe_to_dispatch: bool = (lvl_num == 1) or (free_unlocked >= 2) or oval_colors.has(v.color_id)
					if safe_to_dispatch:
						var ok = lvl.controller.tap_vehicle(next_vid)
						if ok:
							print("Frame %d: Dispatched vehicle %d (color=%s, free_after=%d)" % [sim_frames, next_vid, v.color_id, free_unlocked - 1])
							move_idx += 1
							
			if lvl.controller.state == CarJamController.GameState.WIN:
				print(">>> SUCCESS! Level %d reached WIN in frame %d <<<" % [lvl_num, sim_frames])
				break
			elif lvl.controller.state == CarJamController.GameState.FAIL:
				printerr(">>> Level %d failed prematurely at frame %d <<<" % [lvl_num, sim_frames])
				quit(1)
				return
				
		if lvl.controller.state == CarJamController.GameState.WIN:
			assert(lvl.controller.verify_passenger_conservation().ok)
			assert(lvl.controller.route_reservations.size()==0)
			assert(lvl.controller.parking.get_available_slot_count()==lvl.controller.parking.get_unlocked_slot_count())
			print("Level %d Playthrough Test: PASSED! (State: WIN reached in frame %d)" % [lvl_num, sim_frames])
		else:
			printerr("Level %d Timed out after %d frames. State = %d" % [lvl_num, sim_frames, lvl.controller.state])
			quit(1)
			return
			
		lvl.queue_free()
		await process_frame
		
	print("\n==================================================")
	print("=== ALL SELECTED LEVELS PASSED TO WIN ===")
	print("==================================================")
	quit(0)
