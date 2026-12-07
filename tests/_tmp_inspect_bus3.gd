extends SceneTree

const GLB := "res://assets/models/transition_hero_bus.glb"

var tire_infos: Array = []
var marker_infos: Dictionary = {}

func _init() -> void:
	var packed := load(GLB) as PackedScene
	var root := packed.instantiate()
	get_root().add_child(root)
	await process_frame
	await process_frame

	_scan(root)
	root.queue_free()

	print("=== TIRES (world centers) ===")
	for t in tire_infos:
		print("  ", t)
	print("=== MARKERS (front/back indicators) ===")
	for k in marker_infos.keys():
		print("  ", k, " -> ", marker_infos[k])
	print("=== HIERARCHY (transform-bearing nodes) ===")
	_dump(root, 0)
	quit(0)


func _scan(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var m := mi.get_active_material(0)
		var mname := m.resource_name if m != null else "?"
		var xf := mi.global_transform
		var local_aabb := mi.mesh.get_aabb() if mi.mesh != null else AABB()
		# world aabb of the mesh geometry (assume uniform-ish scale 1)
		var world_center := xf * (local_aabb.get_center())
		if mname == "Soft charcoal tires":
			tire_infos.append("%s  world_center=(%.3f, %.3f, %.3f)  radius=%.3f" % [
				mi.name, world_center.x, world_center.y, world_center.z,
				maxf(local_aabb.size.y, local_aabb.size.z) * 0.5])
		elif mname in ["Warm illuminated headlights", "Tail lamps", "Curved tinted glazing with soft reflections", "Warm dark cabin glazing", "Deep grille and window seals", "Curved side glazing"]:
			marker_infos[mname] = "center=(%.3f, %.3f, %.3f) size=(%.3f, %.3f, %.3f)" % [
				world_center.x, world_center.y, world_center.z,
				local_aabb.size.x, local_aabb.size.y, local_aabb.size.z]
	for c in node.get_children():
		_scan(c)


func _dump(node: Node, depth: int) -> void:
	if node is Node3D and not (node is MeshInstance3D):
		var n3 := node as Node3D
		var pad := "  ".repeat(depth)
		print(pad, n3.name, " gpos=", str(n3.global_position), " grot=", str(n3.global_rotation_degrees), " gscale=", str(n3.global_transform.basis.get_scale()))
	for c in node.get_children():
		_dump(c, depth + 1)
