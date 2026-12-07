extends SceneTree

## Validates that the live gameplay scene builds its full node tree and that a
## level can be loaded into it.
##
## The previous version of this test instantiated `scripts/level1.gd`, the
## pre-rewrite 2D scene, and looked for a "GameWorld" node. That script is
## gone; the shipping scene is `scenes/gameplay/car_jam_level.tscn`.

const CarJamLevelScene := preload("res://scenes/gameplay/car_jam_level.tscn")

## The node tree the gameplay scene is expected to build.
const REQUIRED_NODES: Array[String] = [
	"WorldRoot",
	"BoardRoot",
	"VehicleLayer",
	"ParkingRoot",
	"ParkingSlots",
	"ParkedVehicles",
	"PassengerTrack",
	"PassengerVisuals",
	"BoardingEffects",
	"TransitLayer",
	"Stage3D",
]

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	print("=== Validating the live gameplay scene ===")
	var scene := CarJamLevelScene.instantiate()
	root.add_child(scene)
	print("  [PASS] Gameplay scene instantiated")
	if not scene.is_node_ready():
		scene._ready()
	await process_frame
	await process_frame

	for node_name in REQUIRED_NODES:
		var n := _find_by_name(scene, node_name)
		if n != null:
			print("  [PASS] %s node built" % node_name)
		else:
			print("  [FAIL] %s node missing" % node_name)
			quit(1)
			return

	# The controller is the authoritative rules layer and must be present.
	var ctrl = _find_by_name(scene, "CarJamController")
	if ctrl == null:
		print("  [FAIL] CarJamController missing")
		quit(1)
		return
	print("  [PASS] CarJamController present (state=%s)" % str(ctrl.state))

	# A level must load into the scene and build its vehicles.
	var res := ResourceLoader.load("res://levels/level_001.tres") as CarJamLevelData
	if res == null:
		print("  [FAIL] level_001.tres failed to load")
		quit(1)
		return
	ctrl.load_level(res)
	scene._setup_visuals(res)
	await process_frame

	var vehicle_layer := _find_by_name(scene, "VehicleLayer")
	if vehicle_layer != null and vehicle_layer.get_child_count() > 0:
		print("  [PASS] Vehicle nodes built: %d vehicles" % vehicle_layer.get_child_count())
	else:
		print("  [FAIL] Vehicle nodes missing")
		quit(1)
		return

	var slot_node := _find_by_name(scene, "ParkingSlots")
	if slot_node != null and slot_node.get_child_count() > 0:
		print("  [PASS] Parking slot views built: %d slots" % slot_node.get_child_count())
	else:
		print("  [FAIL] Parking slot views missing")
		quit(1)
		return

	print("=== ALL SCENE CHECKS PASSED ===")
	quit(0)


## Depth-first search for a node by name.
static func _find_by_name(node: Node, node_name: String) -> Node:
	if node.name == node_name:
		return node
	for c in node.get_children():
		var found := _find_by_name(c, node_name)
		if found != null:
			return found
	return null
