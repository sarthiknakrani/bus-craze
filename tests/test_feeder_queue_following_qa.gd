extends SceneTree

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var level := CarJamLevel.new()
	var curve := Curve2D.new()
	curve.add_point(Vector2.ZERO)
	curve.add_point(Vector2(1000,0))
	var stop := 600.0
	var pitch := level.ROW_SPACING
	var rows: Array[CarJamLevel.PassengerRow] = []
	for i in 6:
		var row := CarJamLevel.PassengerRow.new()
		row.progress = stop-90.0-float(i)*pitch
		rows.append(row)
	# A reserved head accelerates toward the junction while followers
	# are still waiting. Every follower must keep the normal row pitch.
	rows[0].reserved_slot = {"index":0}
	for frame in 20:
		level._loop_distance_unwrapped=400.0+float(frame)*2.0
		level._advance_feeder_queue_batch(rows,curve,1000.0,stop,800.0,2000.0,20.0,120.0,1.0/60.0,true,true)
		for i in range(1,rows.size()):
			var gap := rows[i-1].progress-rows[i].progress
			assert(gap>=pitch-0.01,"Rows overlap")
			if rows[i-1].progress<=stop+pitch:
				assert(gap<=pitch+0.05,"Following row left a gap")
			assert(rows[i].progress<=stop+0.01,"Unreserved row crossed the stop")
	# A frame crossing the spawn threshold must use the residual distance,
	# not leave a full extra gap between the newly spawned color rows.
	var tail: Array[CarJamLevel.PassengerRow] = []
	var last := CarJamLevel.PassengerRow.new()
	last.progress = pitch + 3.75
	tail.append(last)
	assert(level._feeder_can_spawn(tail,curve))
	var spawn := level._next_feeder_spawn_progress(tail,curve)
	assert(absf(last.progress - spawn - pitch)<0.001)
	assert(spawn>=level._feeder_entry(curve))
	# Removing a middle row leaves a vacancy. The following crowd must
	# close it without teleporting or changing row order.
	rows[0].reserved_slot=null
	for i in rows.size():
		rows[i].progress=stop-float(i)*pitch
	rows.remove_at(2)
	for frame in 30:
		level._advance_feeder_queue_batch(rows,curve,1000.0,stop,800.0,2000.0,20.0,120.0,1.0/60.0)
	for i in range(1,rows.size()):
		assert(absf(rows[i-1].progress-rows[i].progress-pitch)<0.05,"Vacancy not compacted")
	level.free()
	print("[PASS] Accelerated leader following, safe stop, and vacancy compaction")
	quit()
