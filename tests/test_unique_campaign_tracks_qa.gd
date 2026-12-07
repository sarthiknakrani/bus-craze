extends SceneTree
func _init(): call_deferred("_run")
func _intersections(poly: PackedVector2Array)->int:
	var hits:=0
	for i in poly.size():
		for j in range(i+2,poly.size()):
			if (j+1)%poly.size()==i: continue
			if Geometry2D.segment_intersects_segment(poly[i],poly[(i+1)%poly.size()],poly[j],poly[(j+1)%poly.size()])!=null:hits+=1
	return hits
func _run():
	var names:Dictionary={}
	var gc=root.get_node("GameController")
	for n in range(1,21):
		var def:TrackShapeDefinition=TrackShapeDefinition.create_for_level(n)
		assert(not names.has(def.shape_name))
		names[def.shape_name]=true
		assert(def.kind==n)
		if n>=7:
			var i:=_intersections(def.cached_inner_ribbon)
			var o:=_intersections(def.cached_outer_ribbon)
			print("RIBBONS ",n," ",def.shape_name," ",i," ",o)
			assert(i==0 and o==0)
			var data:=CarJamStage3D._get_or_build_level_track_3d(n,def)
			var loop:Array[Vector3]=data.loop_3d
			var inner:=PackedVector2Array()
			var outer:=PackedVector2Array()
			for k in loop.size():
				var t:Vector3=(loop[(k+1)%loop.size()]-loop[posmod(k-1,loop.size())]).normalized()
				var norm:=Vector2(-t.z,t.x)
				var center:=Vector2(loop[k].x,loop[k].z)
				inner.append(center+norm*CarJamStage3D.PROC_ROAD_HW)
				outer.append(center-norm*CarJamStage3D.PROC_ROAD_HW)
			assert(_intersections(inner)==0 and _intersections(outer)==0)
			assert(data.asphalt_mesh.get_surface_count()>0)
			var keys: Array[String]=["left"]
			var count:=TrackShapeDefinition.feeder_count_for_level(n)
			if count>=2:keys.append("right")
			if count==3:keys.append("center")
			for side in keys:
				var feeder:Array[Vector3]=data["feeder_"+side+"_3d"]
				assert(feeder.size()>10)
				assert(def.feeder_curves.has(side))
				var mind:=INF
				for p in loop:mind=minf(mind,p.distance_to(feeder.back()))
				assert(mind<0.15)
				# Feeder centerline must approach the outer rim, not cut across grass.
				for j in feeder.size()-1:
					assert(not Geometry2D.is_point_in_polygon(Vector2(feeder[j].x,feeder[j].z),inner))
			print("[PASS] L",n," ",def.shape_name," distinct 3D road, clean ribbons and feeders")
		if n>=7:
			gc.current_level_number=n
			var level:=CarJamLevel.new()
			level.force_entrance_parade=true
			root.add_child(level)
			await process_frame
			level.set_process(false)
			for frame in 900:
				level._process(1.0/60.0)
				if not level._entrance_active:break
			assert(not level._entrance_active and level._circulating_rows.size()==level.total_loop_slots)
			if TrackShapeDefinition.feeder_count_for_level(n)==3:
				assert(level._triple_feeders.size()==3)
				var branches:Dictionary={}
				for row in level._circulating_rows:branches[row.feeder_branch]=true
				assert(branches.size()==3,"Every feeder must actually merge passengers")
			assert(level._circulating_slots.size()==level.total_loop_slots)
			assert(level.controller.verify_passenger_conservation().ok)
			level.free()
			await process_frame
			print("[PASS] L",n," entrance and passenger accounting")
	quit()
