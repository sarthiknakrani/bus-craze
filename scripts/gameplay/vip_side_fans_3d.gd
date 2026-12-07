extends Node3D
## The selected fan cosmetic is snapshotted at the start of each VIP flight.
## Geometry stays shared across both sides, with separate rotor pivots.
const Catalog := preload("res://scripts/gameplay/vip_fan_catalog.gd")
const FAN_ASSET := "res://assets/models/vip_fans/side_fans_all20.glb"
static var _cache: Dictionary = {}
# Kept for the existing default-fan QA.
static var _housing_mesh: ArrayMesh
static var _rotor_mesh: ArrayMesh
var fan_id: int = Catalog.DEFAULT_ID
var _entry: Dictionary = {}
var _pods: Array[Node3D] = []
var _rotors: Array[Node3D] = []
var _secondary_rotors: Array[Node3D] = []
var _body_half_width := 1.645
var _mount_height := 2.4

static func _relative(node: Node3D, root: Node) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var current: Node = node
	while current != null and current != root:
		if current is Node3D:
			xf = (current as Node3D).transform * xf
		current = current.get_parent()
	return xf

static func _motion_group(id: int, nm: String) -> int:
	if id == 9:
		if nm.contains("BotBlade"): return 2
		if nm.contains("TopBlade") or nm.ends_with("TopCap"): return 1
	if id == 18:
		if nm.contains("Blade_1_") or nm.ends_with("Hub_1"): return 2
		if nm.contains("Blade_0_") or nm.ends_with("Hub_0"): return 1
	if id == 5 and nm.contains("RimVane"): return 1
	if id == 8 and nm.contains("Petal"): return 1
	if nm.contains("Blade"): return 1
	return 0

static func get_variant(id: int) -> Dictionary:
	if not Catalog.valid(id): return {}
	if _cache.has(id): return _cache[id]
	# Each production fan has its own pre-batched resource, so activating VIP
	# never instantiates all 508 nodes of the source showcase.
	var baked_path := Catalog.baked_path(id)
	if ResourceLoader.exists(baked_path):
		var baked := load(baked_path)
		if baked != null:
			var payload: Dictionary = baked.payload
			if payload.get("id", -1) == id and payload.has("meshes") and payload.has("pivots") and payload.has("bounds"):
				_cache[id] = payload
				return payload
	var packed := load(FAN_ASSET) as PackedScene
	if packed == null: return {}
	var source := packed.instantiate()
	var fan := source.find_child(Catalog.ROOTS[id - 1], true, false) as Node3D
	if fan == null:
		source.free()
		return {}
	# Strip the showcase translation/tilt: the local rotor axis is +Y.
	var pivots: Array[Transform3D] = [Transform3D.IDENTITY, Transform3D.IDENTITY, Transform3D.IDENTITY]
	if id == 18:
		pivots[1].origin.z = 0.44
		pivots[2].origin.z = -0.44
	if id == 19:
		var inner := fan.find_child("F19_InnerNode", true, false) as Node3D
		if inner != null: pivots[1] = _relative(inner, fan)
	var groups: Array[Dictionary] = [{}, {}, {}]
	var bounds := AABB()
	var first := true
	for node in fan.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null: continue
		var xf := _relative(mi, fan)
		var nm := String(mi.name)
		var box := xf * mi.mesh.get_aabb()
		bounds = box if first else bounds.merge(box)
		first = false
		var index := _motion_group(id, nm)
		var group: Dictionary = groups[index]
		for si in mi.mesh.get_surface_count():
			var material := mi.mesh.surface_get_material(si)
			if not group.has(material):
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				st.set_material(_mobile_finish(material))
				group[material] = st
			(group[material] as SurfaceTool).append_from(mi.mesh, si, pivots[index].affine_inverse() * xf)
	source.free()
	if first: return {}
	var meshes: Array[ArrayMesh] = []
	for group in groups:
		var mesh := ArrayMesh.new()
		for st: SurfaceTool in group.values():
			st.commit(mesh)
		meshes.append(mesh)
	if meshes[0].get_surface_count() == 0 or meshes[1].get_surface_count() == 0:
		return {}
	var entry := {"id":id, "meshes":meshes, "pivots":pivots, "bounds":bounds}
	_cache[id] = entry
	return entry

static func prepare(id: int = Catalog.DEFAULT_ID) -> bool:
	var entry := get_variant(id)
	if entry.is_empty(): return false
	if id == Catalog.DEFAULT_ID:
		_housing_mesh = entry.meshes[0]
		_rotor_mesh = entry.meshes[1]
	return true

static func _mobile_finish(original: Material) -> Material:
	if not original is StandardMaterial3D: return original
	var mat := original.duplicate() as StandardMaterial3D
	var nm := String(original.resource_name)
	# Preserve original hues, transparency, emissive details and geometry.
	# Avoid black-looking pure metal in the game's lightweight lighting.
	mat.metallic = minf(mat.metallic, 0.40)
	if nm.contains("Brass") or nm.contains("Copper") or nm.contains("Gold"):
		mat.metallic = 0.30
		mat.roughness = 0.32
		mat.metallic_specular = 0.65
		mat.albedo_color = Color("D88D42") if nm.contains("Copper") else Color("F6C651")
		mat.emission_enabled = true
		mat.emission = mat.albedo_color
		mat.emission_energy_multiplier = 0.12
	return mat

static func make_pod(entry: Dictionary) -> Dictionary:
	var pod := Node3D.new()
	var spins: Array[Node3D] = [null, null]
	for i in 3:
		var mesh: ArrayMesh = entry.meshes[i]
		if mesh.get_surface_count() == 0: continue
		var instance := MeshInstance3D.new()
		instance.mesh = mesh
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if i == 0:
			pod.add_child(instance)
		else:
			var pivot := Node3D.new()
			pivot.transform = entry.pivots[i]
			pod.add_child(pivot)
			var spin := Node3D.new()
			spin.name = "SpinningBlades" if i == 1 else "SecondaryBlades"
			pivot.add_child(spin)
			spin.add_child(instance)
			spins[i-1] = spin
	return {"node":pod,"primary":spins[0],"secondary":spins[1]}

func attach_to(vehicle: Node3D, selected_id: int = Catalog.DEFAULT_ID) -> bool:
	if not is_instance_valid(vehicle): return false
	var anchor := vehicle.get_node_or_null("VisualRoot") as Node3D
	if anchor == null: return false
	fan_id = selected_id if Catalog.valid(selected_id) else Catalog.DEFAULT_ID
	_entry = get_variant(fan_id)
	if _entry.is_empty():
		fan_id = Catalog.DEFAULT_ID
		_entry = get_variant(fan_id)
	if _entry.is_empty(): return false
	_mount_height = 2.2 if vehicle.get("variant_name") == "car" else 2.55
	anchor.add_child(self)
	name = "VIPGoldenSideFans"
	for i in 2:
		var result := make_pod(_entry)
		var pod: Node3D = result.node
		pod.name = "LeftFan" if i == 0 else "RightFan"
		pod.rotation.y = PI if i == 0 else 0.0
		add_child(pod)
		_pods.append(pod)
		_rotors.append(result.primary)
		_secondary_rotors.append(result.secondary)
	update_pose(0.0, 0.0, 0.0)
	return true

func update_pose(extension: float, left_angle: float, right_angle: float) -> void:
	var e := clampf(extension, 0.0, 1.0)
	visible = e > 0.01
	if _pods.size() != 2: return
	var box: AABB = _entry.bounds
	var fit := 2.65 / maxf(0.01, maxf(box.size.x, box.size.z))
	var model_scale := fit * lerpf(0.10, 1.0, smoothstep(0.0, 1.0, e))
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var mount_offset := maxf(0.0, -box.position.x) * model_scale
		_pods[i].position = Vector3(side * (_body_half_width + mount_offset - 0.12), _mount_height, 0.0)
		_pods[i].scale = Vector3.ONE * model_scale
		var angle := left_angle if i == 0 else right_angle
		_rotors[i].rotation.y = angle
		if is_instance_valid(_secondary_rotors[i]):
			_secondary_rotors[i].rotation.y = -angle
	var vp := get_viewport()
	if vp is SubViewport: vp.render_target_update_mode = SubViewport.UPDATE_ONCE

func retire() -> void:
	hide()
	var vp := get_viewport()
	if vp is SubViewport: vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	queue_free()
