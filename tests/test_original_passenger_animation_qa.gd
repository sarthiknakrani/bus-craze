extends SceneTree
func _init():call_deferred("_run")
func _run():
	var gc=root.get_node("GameController")
	var scale_expected:=CarJamStage3D.PASSENGER_3D_SCALE
	var samples:=0
	var walking:=0
	var boarding:=0
	var turning:=0
	for n in [1,2,3,6,8,12,20]:
		gc.current_level_number=n
		var l:=CarJamLevel.new()
		l.force_entrance_parade=true
		root.add_child(l)
		await process_frame
		l.set_process(false)
		var dispatched:=false
		var last_poses:Dictionary={}
		for frame in range(1350):
			l._process(1.0/60.0)
			if not dispatched and not l._entrance_active:
				for v in l.controller.vehicles.values():
					if v.can_dispatch() and l.controller.board.check_swept_escape(v).can_escape and l.controller.tap_vehicle(v.id):
						dispatched=true
						break
			for p in l._active_visual_passengers:
				var pv:PassengerView=p.get("view")
				if not is_instance_valid(pv) or not pv._3d_init or pv._3d_culled:continue
				if p.state not in ["FEEDER","CIRCULATING","BOARDING"]:continue
				var basis:=pv._3d_cached_xf.basis
				var actual:=basis.get_scale()
				var expected:=scale_expected*(pv._board_scale if pv._is_boarding else 1.0)
				assert(absf(actual.x-expected)<0.001 and absf(actual.y-expected)<0.001 and absf(actual.z-expected)<0.001,"Passenger shape distorted")
				assert(absf(basis.x.normalized().dot(basis.z.normalized()))<0.001,"Sheared passenger")
				if pv._3d_walk_weight>0.08:walking+=1
				if p.state=="BOARDING":boarding+=1
				var pid:int=p.id
				if last_poses.has(pid) and absf(angle_difference(last_poses[pid],pv._3d_yaw))>0.01:turning+=1
				last_poses[pid]=pv._3d_yaw
				samples+=1
			if dispatched and l.controller.verify_passenger_conservation().ok and l._active_boarding_anims.is_empty() and frame>600:
				break
		assert(not l._entrance_active)
		assert(l.controller.verify_passenger_conservation().ok)
		print("[PASS] L",n," original proportions and live walk/boarding transforms")
		l.free()
		await process_frame
	assert(walking>0 and boarding>0 and turning>0)
	print("[PASS] Uniform-scale samples=",samples," walking=",walking," boarding=",boarding," turning=",turning)
	quit()
