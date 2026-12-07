extends SceneTree
func _init(): call_deferred("_run")
func _run():
	var gc=root.get_node("GameController")
	var rng:=RandomNumberGenerator.new()
	rng.seed=1223
	for n in [1,2,3,4,5,6]:
		var worst:=0.0
		var accepted:=0
		var stalls:=0
		var delays:=[]
		for trial in 12:
			gc.current_level_number=n
			var l:=CarJamLevel.new()
			root.add_child(l)
			await process_frame
			l.set_process(false)
			var seq:= []
			for f in 420:
				if f<100 and f% (3+trial*2)==0:
					var ids: Array=[]
					for v in l.controller.vehicles.values():
						if v.can_dispatch() and l.controller.board.check_swept_escape(v).get("can_escape",false):
							ids.append(v.id)
					if not ids.is_empty() and l.controller.parking.get_available_slot_count()>0:
						var id=ids[rng.randi_range(0,ids.size()-1)]
						if l.controller.tap_vehicle(id):
							seq.append([f,id])
							var d:Dictionary=l._active_dispatches.back()
							d["test_tap_frame"]=f
							accepted+=1
				l._tick_bus_transit_simulation(1.0/60)
				for d in l._active_dispatches:
					if not d.get("test_first_motion",false) and d.view.position.distance_to(d.plan.start_pos)>0.1:
						d["test_first_motion"]=true
						var delay:int=f-int(d.get("test_tap_frame",f))
						delays.append(delay)
						if delay>1: print("DELAY L",n," id=",d.vehicle_id," frames=",delay)
					worst=maxf(worst,d.elapsed_time)
					assert(not d.get("settling",false), "Transit must not need watchdog recovery")
					if d.wait_time>=0.8 and not d.get("reported",false):
						d["reported"]=true
						stalls+=1
						print("STALL L",n," trial=",trial," seq=",seq," id=",d.vehicle_id," p=",d.progress," pos=",d.view.position," wait=",d.wait_time," active=",l._active_dispatches.size())
			assert(l._active_dispatches.is_empty(), "All accepted vehicles must finish transit")
			for tap in seq:
				var vm: VehicleModel = l.controller.vehicles[tap[1]]
				assert(vm.state == VehicleModel.VehicleState.PARKED, "Accepted vehicle did not park")
				assert(l.controller.parking.get_slot(vm.reserved_slot).vehicle_id == vm.id)
			l.free()
			await process_frame
		assert(stalls == 0, "Moving vehicle stalled")
		assert(delays.size()==accepted,"Every accepted vehicle starts moving")
		assert(float(delays.count(0))/maxf(1.0,delays.size())>=0.95,"Avoid artificial launch delays")
		assert(delays.max()<=30,"A clear route must not wait for a full parking cycle")
		print("LATENCY L",n," first frame=",delays.count(0),"/",delays.size()," max_frames=",delays.max())
		print("[PASS] L",n," 12 rapid-release scenarios; ",accepted," accepted arrivals; max active transit=",worst)
	quit()
