extends SceneTree

const GLB := "res://assets/models/transition_hero_bus.glb"

var mesh_count := 0
var total_aabb := AABB()
var have_aabb := false
var verts := 0
var tris := 0
var tire_meshes: Array = []
var body_meshes: Array = []
var group_counts: Dictionary = {}

func _init() -> void:
	var packed := load(GLB) as PackedScene
	if packed == null:
		print("FAILED TO LOAD")
		quit(1)
		return
	var root := packed.instantiate()
	_walk(root)

	print("MESH COUNT: ", mesh_count)
	print("TOTAL VERTS: ", verts, " TRIS: ", tris)
	print("TOTAL AABB pos=", total_aabb.position, " size=", total_aabb.size)
	print("SIZE X(len?)=", total_aabb.size.x, " Y(up)=", total_aabb.size.y, " Z(width?)=", total_aabb.size.z)
	print("--- GROUP COUNTS (by material) ---")
	var keys := group_counts.keys()
	keys.sort()
	for k in keys:
		print("  ", k, " x", group_counts[k])
	print("--- TIRE MESHES ---")
	for t in tire_meshes:
		print("  ", t)
	print("--- CHILD NODE TYPES (non-mesh) ---")
	_dump_nonmesh(root, 0)
	quit(0)


func _walk(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mesh_count += 1
		var m := mi.get_active_material(0)
		var mname := m.resource_name if m != null else "?"
		group_counts[mname] = int(group_counts.get(mname, 0)) + 1
		var xf := mi.global_transform
		var t := mi.get_aabb() * xf
		if not have_aabb:
			total_aabb = t
			have_aabb = true
		else:
			total_aabb = total_aabb.merge(t)
		if mi.mesh != null:
			for s in mi.mesh.get_surface_count():
				var arr := mi.mesh.surface_get_arrays(s)
				if arr[Mesh.ARRAY_VERTEX] != null:
					verts += (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
				if arr[Mesh.ARRAY_INDEX] != null:
					tris += (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		if mname.findn("tire") >= 0 or mname.findn("charcoal") >= 0:
			tire_meshes.append("%s  aabb=%s  gxf_pos=%s" % [mi.name, str(mi.get_aabb()), str(xf.origin)])
	for c in node.get_children():
		_walk(c)


func _dump_nonmesh(node: Node, depth: int) -> void:
	var interesting := node is Node3D and not (node is MeshInstance3D)
	if interesting:
		var pad := "  ".repeat(depth)
		var n3 := node as Node3D
		print(pad, n3.name, " (", n3.get_class(), ") pos=", str(n3.position), " rot=", str(n3.rotation_degrees), " scale=", str(n3.scale))
	for c in node.get_children():
		_dump_nonmesh(c, depth + 1)
