extends SceneTree

const GLB := "res://assets/models/transition_hero_bus.glb"

func _init() -> void:
	var packed := load(GLB) as PackedScene
	if packed == null:
		print("FAILED TO LOAD")
		quit(1)
		return
	var root := packed.instantiate()
	print("ROOT: ", root.name, " type=", root.get_class())
	var total_aabb := AABB()
	var first := true
	var mesh_count := 0
	var mat_names := []

	_walk(root, 0, func(node: Node) -> void:
		if node is MeshInstance3D:
			var mi := node as MeshInstance3D
			mesh_count += 1
			var aabb := mi.get_aabb()
			var xf := mi.global_transform
			var transformed := aabb * xf
			if first:
				total_aabb = transformed
				first = false
			else:
				total_aabb = total_aabb.merge(transformed)
			var m := mi.get_active_material(0)
			if m != null:
				var nm := m.resource_name
				if nm == "":
					nm = m.get_class()
				if not (nm in mat_names):
					mat_names.append(nm)
			print("  MESH: ", mi.name, " aabb=", aabb, " scale=", mi.scale, " surfaces=", mi.mesh.get_surface_count() if mi.mesh else -1)
	)

	print("MESH COUNT: ", mesh_count)
	print("TOTAL AABB: pos=", total_aabb.position, " size=", total_aabb.size, " end=", total_aabb.end)
	print("MATERIALS: ", mat_names)
	print("--- node tree ---")
	_dump(root, 0)
	quit(0)


func _walk(node: Node, depth: int, cb: Callable) -> void:
	cb.call(node)
	for c in node.get_children():
		_walk(c, depth + 1, cb)


func _dump(node: Node, depth: int) -> void:
	var pad := "  ".repeat(depth)
	var extra := ""
	if node is Node3D:
		var n3 := node as Node3D
		extra = " pos=%s rot=%s scale=%s" % [str(n3.position), str(n3.rotation_degrees), str(n3.scale)]
	if node is MeshInstance3D:
		extra += " aabb=%s" % str((node as MeshInstance3D).get_aabb())
	print(pad, node.name, " (", node.get_class(), ")", extra)
	for c in node.get_children():
		_dump(c, depth + 1)
