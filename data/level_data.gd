extends Resource
class_name CarJamLevelData

## Complete authored puzzle level configuration for Car Jam.
## Contains board dimensions, parking slots (regular / plus / VIP), vehicle layout,
## and ordered passenger groups.

@export var level_id: int = 1
@export var title: String = "Level 1"
@export var board_size: Vector2i = Vector2i(7, 7)
@export var parking_slots_count: int = 4
@export var unlocked_slot_ids: Array[int] = []
## Authoring target for the perfect-solve move count. Used by the 3-star rating:
## 3 stars when move_count <= ideal_moves, 2 stars when <= 1.5x, 1 star otherwise.
@export var ideal_moves: int = 0
## Slot IDs that should be configured as Plus bays (start locked, unlockable in-level).
## Plus bays show a green "+" affordance and visually stand apart from regular bays.
@export var plus_slot_ids: Array[int] = []
## Passenger capacity of the oval track, used by the jam check to decide whether
## a waiting feeder row could still merge into the oval. Every shipped level
## authors 80 (see scripts/gameplay/level_factory.gd); the previous default of
## 144 never applied because all six .tres files set the field explicitly, but
## it did not match anything the game actually computes either.
@export var oval_capacity: int = 39
@export var rea_reconstructed: bool = false
@export var vehicles: Array[CarJamVehicleData] = []
@export var passenger_groups: Array[PassengerGroupData] = []

func clone() -> CarJamLevelData:
	var copy := CarJamLevelData.new()
	copy.level_id = level_id
	copy.title = title
	copy.board_size = board_size
	copy.parking_slots_count = parking_slots_count
	copy.unlocked_slot_ids = unlocked_slot_ids.duplicate()
	copy.plus_slot_ids = plus_slot_ids.duplicate()
	copy.ideal_moves = ideal_moves
	copy.oval_capacity = oval_capacity
	copy.rea_reconstructed = rea_reconstructed
	for v in vehicles:
		copy.vehicles.append(v.clone())
	for g in passenger_groups:
		copy.passenger_groups.append(g.clone())
	return copy

func get_total_capacity_by_color() -> Dictionary:
	var caps: Dictionary = {}
	for v in vehicles:
		caps[v.color_id] = caps.get(v.color_id, 0) + v.capacity
	return caps

func get_total_demand_by_color() -> Dictionary:
	var demands: Dictionary = {}
	for g in passenger_groups:
		demands[g.color_id] = demands.get(g.color_id, 0) + g.initial_count
	return demands
