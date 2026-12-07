extends SceneTree

const CarJamLevelScene := preload("res://scenes/level1.tscn")

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var gc := root.get_node_or_null("GameController")
	var total_overlaps := 0
	var total_misses := 0
	var sampled := 0
	for level_id in range(1, 7):
		gc.current_level_number = level_id
		var level: CarJamLevel = CarJamLevelScene.instantiate()
		root.add_child(level)
		await process_frame
		await physics_frame
		await physics_frame
		var polygons: Array[PackedVector2Array] = []
		var ids: Array[int] = []
		var space := level.get_world_2d().direct_space_state
		for vid in level.vehicle_views:
			var vv: VehicleView = level.vehicle_views[vid]
			var cs := vv._touch_area.get_child(0) as CollisionShape2D
			var shape := cs.shape as RectangleShape2D
			var half := shape.size * 0.5
			var poly := PackedVector2Array()
			for corner in [Vector2(-half.x, -half.y), Vector2(half.x, -half.y), Vector2(half.x, half.y), Vector2(-half.x, half.y)]:
				poly.append(cs.global_transform * corner)
			polygons.append(poly)
			ids.append(vid)
			for local in [Vector2.ZERO, Vector2(half.x * 0.8, 0), Vector2(-half.x * 0.8, 0), Vector2(0, half.y * 0.8), Vector2(0, -half.y * 0.8)]:
				var query := PhysicsPointQueryParameters2D.new()
				query.position = cs.global_transform * local
				query.collide_with_areas = true
				query.collide_with_bodies = false
				var found: Array[int] = []
				for hit in space.intersect_point(query):
					var owner = hit.collider.get_parent()
					if owner is VehicleView:
						found.append(owner.vehicle_id)
				sampled += 1
				if found.size() != 1 or found[0] != vid:
					total_misses += 1
					printerr("  [FAIL] Level %d bus %d sample picked %s" % [level_id, vid, found])
		var overlaps := 0
		for i in polygons.size():
			for j in range(i + 1, polygons.size()):
				if not Geometry2D.intersect_polygons(polygons[i], polygons[j]).is_empty():
					overlaps += 1
					printerr("  [FAIL] Level %d bus %d overlaps bus %d" % [level_id, ids[i], ids[j]])
		total_overlaps += overlaps
		print("  Level %d: %d buses, %d overlapping pairs" % [level_id, ids.size(), overlaps])
		level.queue_free()
		await process_frame
	print("=== Hitbox QA: %d samples, %d mis-hits, %d overlapping pairs ===" % [sampled, total_misses, total_overlaps])
	quit(1 if total_overlaps > 0 or total_misses > 0 else 0)
