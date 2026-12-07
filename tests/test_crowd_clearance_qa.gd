extends SceneTree
func _init():call_deferred("_run")
func _radius(b:Basis,d:Vector3)->float:
	return 0.5*Vector2(d.dot(b.x)*CarJamStage3D.PASSENGER_HEAD_DIAMETER,d.dot(b.z)*CarJamStage3D.PASSENGER_HEAD_DEPTH).length()
func _run():
	var gc=root.get_node("GameController")
	for n in range(1,21):
		gc.current_level_number=n
		var l:=CarJamLevel.new()
		l.force_entrance_parade=true
		root.add_child(l)
		await process_frame
		l.set_process(false)
		var min_cross:=INF
		var min_loop:=INF
		var min_feed:=INF
		var cross_frames:=0
		var loop_frames:=0
		var feed_frames:=0
		for f in 900:
			l._process(1.0/60.0)
			var cells:Dictionary={}
			var hits:=[false,false,false]
			for p in l._active_visual_passengers:
				var pv:PassengerView=p.get("view")
				if not is_instance_valid(pv) or pv._3d_culled or not pv._3d_init:continue
				if p.state not in ["CIRCULATING","FEEDER"]:continue
				var pos:Vector3=pv._3d_cached_xf.origin
				var key:=Vector2i(floori(pos.x/0.4),floori(pos.z/0.4))
				for x in range(-2,3):
					for y in range(-2,3):
						for prev in cells.get(key+Vector2i(x,y),[]):
							var gap:=pos.distance_to(prev[0])
							var kind:=0 if p.state!=prev[1] else (1 if p.state=="CIRCULATING" else 2)
							if kind==0:min_cross=minf(min_cross,gap)
							elif kind==1:min_loop=minf(min_loop,gap)
							else:min_feed=minf(min_feed,gap)
							if gap<0.00001:
								hits[kind]=true
								continue
							var direction:Vector3=(pos-prev[0])/gap
							var clearance:=_radius(pv._3d_cached_xf.basis,direction)+_radius(prev[2],direction)
							if gap<clearance-0.001:hits[kind]=true
				if not cells.has(key):cells[key]=[]
				cells[key].append([pos,p.state,pv._3d_cached_xf.basis])
			if hits[0]:cross_frames+=1
			if hits[1]:loop_frames+=1
			if hits[2]:feed_frames+=1
			if f>=539 and not l._entrance_active and l._circulating_rows.size()==l.total_loop_slots:
				break
		print("SPACING ",n," cross=",cross_frames," loop=",loop_frames," feed=",feed_frames," min=",min_cross,",",min_loop,",",min_feed," full=",l._circulating_rows.size(),"/",l.total_loop_slots)
		assert(cross_frames==0 and loop_frames==0 and feed_frames==0,"Rendered passenger clearance violation on L%d"%n)
		assert(not l._entrance_active and l._circulating_rows.size()==l.total_loop_slots)
		assert(l.controller.verify_passenger_conservation().ok)
		assert(l._circulating_slots.size()==l.total_loop_slots)
		l.free()
		await process_frame
	print("[PASS] All 20 entrance formations and passenger counts verified")
	quit()
