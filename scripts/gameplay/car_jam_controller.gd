extends Node
class_name CarJamController

## Authoritative gameplay coordinator for the Car Jam puzzle level.
## Owns puzzle state, enforces turn-based determinism, coordinates
## the board, parking manager, passenger queue, and boarding scheduler.

signal vehicle_selected(vehicle_id: int)
signal vehicle_dispatch_started(vehicle_id: int, slot_id: int, swept_corridor: Array[Vector2i])
signal vehicle_parked(vehicle_id: int, slot_id: int)
signal boarding_started(vehicle_id: int, color_id: String, count: int, slot_id: int)
signal vehicle_filled(vehicle_id: int, slot_id: int)
signal vehicle_departed(vehicle_id: int, slot_id: int)
signal vehicle_blocked(vehicle_id: int, blocker_id: int)
signal level_completed()
signal puzzle_failed()
signal level_failed()
signal board_updated()
signal parking_updated()
signal parking_full_warning()
signal queue_updated()
## Feature B: emitted when the player taps a "?" mystery bus. The state stays
## ON_BOARD (no dispatch); the listening view animates the reveal from "?" to color.
signal mystery_revealed(vehicle_id: int)
## Feature C: VIP Slot booster. vip_available_changed(true) marks the booster
## as ready to consume; vip_available_changed(false) means it's been used this level.
## vip_extracted fires when the player activates it on a stuck bus.
signal vip_available_changed(available: bool)
signal vip_extracted(vehicle_id: int, slot_id: int)
signal vip_flight_started(vehicle_id: int, slot_id: int)
## Emitted when the level is completed successfully. Args: stars (1..3), move_count, ideal_moves.
## Stars are computed from move_count vs ideal_moves authored on the level resource.
signal level_scored(stars: int, move_count: int, ideal_moves: int)
## Power-up availability signals (mirror Feature C's pattern). True = ready to use,
## false = consumed this level or unavailable. Arrange swaps two buses' positions;
## Jumble random-permutes all bus positions on the board.
signal arrange_available_changed(available: bool)
signal jumble_available_changed(available: bool)
signal vehicles_jumbled()
## Fires when the player activates the Arrange or Jumble booster. Args: kind ("arrange"|"jumble")
signal powerup_used(kind: String)

enum GameState {
	PLAYING,
	PAUSED,
	WIN,
	FAIL
}

var level_data: CarJamLevelData
var board: CarJamBoardModel
var parking: CarJamParkingManager
var queue: CarJamPassengerQueue
var vehicles: Dictionary = {} # int id -> VehicleModel

# NOTE ON BOARDING
# The live boarding path is gate-driven and lives in CarJamLevel
# (_board_matching_from_slot / _process_boarding_gate_two_rows): a passenger
# boards any parked bus whose colour matches, and two rows board per gate
# crossing. It is deliberately NOT strict-FIFO - refusing to skip a
# non-matching queue head would stall the whole level whenever one colour
# arrives out of order.
#
# CarJamBoardingController (scripts/gameplay/boarding_controller.gd) is a
# reusable library component that DOES enforce strict FIFO ("never skip the
# head group"). It is covered by tests/test_boarding.gd, but the shipped game
# does not use it, so it is not allocated here.

class BoardingReservation extends RefCounted:
	var passenger_id: int = -1
	var color_id: String = ""
	var group_id: int = -1
	var vehicle_id: int = -1
	var source_state: String = "CIRCULATING"
	var reservation_status: String = "ACTIVE" # "ACTIVE", "COMMITTED", "CANCELLED"
	var session_token: int = 0

var state: int = GameState.PLAYING
var session_token: int = 0

# Successful-tap counter for the per-level scoring (3/2/1 stars). Mystery reveals,
# blocked taps, and parking-full toasts do NOT increment.
var move_count: int = 0

var authoritative_passengers: Dictionary = {} # pid (int) -> Dictionary
var boarding_reservations: Dictionary = {} # pid (int) -> BoardingReservation
var pending_boarders: Dictionary = {} # vehicle_id -> int
var track_snapshot_provider: Callable = Callable()

## Central registry of vehicle movement reservations. A vehicle that is allowed to
## leave the board owns one reservation here, carrying its complete escape-and-park
## route, so a later dispatch can be validated against it before anything moves.
var route_reservations: VehicleRouteReservation = VehicleRouteReservation.new()

## Set by the level. Prepares the complete escape-and-park route for a vehicle and
## reports the swept footprint of that route plus every static obstacle around it.
## Returns { "ok": bool, "plan": BusMotionPlan, "hulls": Array, "blockers": Array,
## "route_length": float, "duration": float }.
var route_prepare_provider: Callable = Callable()

# Plus-bay unlock progress tracking. PLUS bays are gated rewards that open as the
# player sustains dispatch progress. Each successful tap increments the counter;
# every PLUS_BAY_UNLOCK_INTERVAL successful dispatches unlocks one more PLUS bay.
const PLUS_BAY_UNLOCK_INTERVAL: int = 2
var _plus_bays_unlocked_this_level: int = 0
var _dispatch_count_this_level: int = 0

# Feature C: VIP Slot Booster state. Single-use per level; resets on load_level / restart_level.
var _vip_used_this_level: bool = false
# Arrange / Jumble power-ups: single-use per level, reset on load_level/restart_level.
var _arrange_used_this_level: bool = false
var _jumble_used_this_level: bool = false
# Set to true while the arrange animation is playing to block double-activation.
var _arrange_animating: bool = false
## When enabled (or automatically during live visual gameplay via track_snapshot_provider),
## reserves the moving bus's physical board corridor until Stage A exit clears the board.
var in_flight_corridor_reservation_enabled: bool = false

func load_level(lvl: CarJamLevelData) -> void:
	# Feature C: reset VIP booster availability BEFORE the rest of load_level runs so any
	# early listeners see the right state when board/parking signals emit.
	_vip_used_this_level = false
	vip_available_changed.emit(true)
	# Reset Arrange + Jumble availability on level load
	_arrange_used_this_level = false
	_arrange_animating = false
	_jumble_used_this_level = false
	arrange_available_changed.emit(true)
	jumble_available_changed.emit(true)
	move_count = 0

	session_token += 1
	_rea_jam_since = -1
	_rea_jam_epoch += 1
	level_data = lvl
	# Drop any route reservation left over from the previous session.
	route_reservations.clear()
	pending_boarders.clear()
	authoritative_passengers.clear()
	boarding_reservations.clear()

	# Populate initial authoritative passenger registry from lvl.passenger_groups
	var p_id := 0
	if lvl != null and lvl.passenger_groups != null:
		for g_idx in lvl.passenger_groups.size():
			var g = lvl.passenger_groups[g_idx]
			for j in g.initial_count:
				authoritative_passengers[p_id] = {
					"id": p_id,
					"color_id": String(g.color_id),
					"group_id": g_idx,
					"state": "PENDING"
				}
				p_id += 1

	board = CarJamBoardModel.new()
	board.setup(lvl.board_size)

	parking = CarJamParkingManager.new()
	var custom_unlocked: Array[int] = []
	if "unlocked_slot_ids" in lvl and not lvl.unlocked_slot_ids.is_empty():
		custom_unlocked = lvl.unlocked_slot_ids
	var plus_slot_ids: Array[int] = []
	if "plus_slot_ids" in lvl and not lvl.plus_slot_ids.is_empty():
		plus_slot_ids = lvl.plus_slot_ids
	var purchased_plus: Array[int] = []
	var sm = null
	if Engine.has_singleton("SaveManager"):
		sm = Engine.get_singleton("SaveManager")
	elif Engine.get_main_loop() != null and "root" in Engine.get_main_loop() and Engine.get_main_loop().root != null:
		sm = Engine.get_main_loop().root.get_node_or_null("SaveManager")
	if sm != null and sm.has_method("get_purchased_plus_slots"):
		purchased_plus = sm.get_purchased_plus_slots(lvl.level_id)

	parking.setup(lvl.parking_slots_count, custom_unlocked, plus_slot_ids, purchased_plus)

	_plus_bays_unlocked_this_level = 0
	_dispatch_count_this_level = 0

	queue = CarJamPassengerQueue.new()
	queue.setup(lvl.passenger_groups)

	# 0. Pre-validate level data
	var val_res := CarJamLevelValidator.validate(lvl)
	if not val_res["ok"]:
		var val_err = "[CarJamController] FATAL: Level validation failed for '%s': %s" % [lvl.title, val_res["errors"]]
		push_error(val_err)

	vehicles.clear()
	for vd in lvl.vehicles:
		var vm := VehicleModel.new()
		vm.setup_from_data(vd)
		vehicles[vm.id] = vm
		var placed := board.place_vehicle(vm)
		if not placed:
			var conflicting_id: int = -1
			var conflicting_cells: Array[Vector2i] = []
			for c in vm.get_occupied_cells():
				var occ := board.get_vehicle_at(c)
				if occ != -1 and occ != vm.id:
					conflicting_id = occ
					conflicting_cells.append(c)
			var diag := "[CarJamController] CRITICAL ERROR: Failed to place vehicle %d ('%s') on board! Overlaps vehicle ID %d at cell(s) %s" % [
				vm.id, vm.code, conflicting_id, str(conflicting_cells)
			]
			push_error(diag)
			assert(placed, diag)

	state = GameState.PLAYING

	board_updated.emit()
	parking_updated.emit()
	queue_updated.emit()

func restart_level() -> void:
	if level_data != null:
		load_level(level_data)

## Feature C: VIP booster API. The booster is single-use per level and resets on
## load_level / restart_level. UI hooks vip_available_changed(true|false) to show
## or hide the VIP button; try_extract_vip consumes the booster on a chosen bus.
func is_vip_available() -> bool:
	return not _vip_used_this_level

## Consume the VIP booster to bypass a stuck bus out of its parked bay.
## Returns true if the bus was extracted (slot released as DEPARTING, bus state set
## to DEPARTING, booster marked consumed). Returns false if VIP already used or bus
## is not currently PARKED in a known slot.
func try_extract_vip(vehicle_id: int) -> bool:
	if _vip_used_this_level:
		return false
	var v: VehicleModel = vehicles.get(vehicle_id, null)
	if v == null:
		return false
	if v.state != VehicleModel.VehicleState.PARKED:
		return false
	var slot_id: int = parking.get_slot_for_vehicle(vehicle_id)
	if slot_id == -1:
		return false
	# Force-bypass: directly transition to DEPARTING and mark slot DEPARTING.
	v.state = VehicleModel.VehicleState.DEPARTING
	parking.mark_departing(slot_id, vehicle_id)
	_vip_used_this_level = true
	parking_updated.emit()
	vip_extracted.emit(vehicle_id, slot_id)
	vip_available_changed.emit(false)
	print("[CarJamController] VIP booster used: bus %d extracted from slot %d" % [vehicle_id, slot_id])
	# Release the slot immediately so it counts as free for further parking.
	parking.release_slot(slot_id, vehicle_id)
	# Mark vehicle as fully departed since this is a "free" exit.
	v.state = VehicleModel.VehicleState.COMPLETED
	v.reserved_slot = -1
	vehicle_departed.emit(vehicle_id, slot_id)
	_check_terminal_states()
	return true

## Feature C: VIP flight dispatch.
## Allows the player to select ANY bus on the board (even physically blocked ones)
## and fly it directly into VIP parking Slot 0.
## Frees the board grid cells immediately so surrounding vehicles are unblocked.
func try_dispatch_vip(vehicle_id: int, allow_paid_use: bool = false, authorize: Callable = Callable()) -> bool:
	if route_reservations.size() > 0 or _arrange_animating:
		return false
	if (_vip_used_this_level and not allow_paid_use) or state != GameState.PLAYING:
		return false
	var v: VehicleModel = vehicles.get(vehicle_id, null)
	if v == null or v.state != VehicleModel.VehicleState.ON_BOARD:
		return false

	var slot: CarJamParkingManager.ParkingSlot = parking.get_slot(0)
	if slot == null or slot.state != CarJamParkingManager.SlotState.FREE:
		return false

	var slot_id: int = parking.reserve_vip_slot(vehicle_id)
	if slot_id == -1:
		return false

	if authorize.is_valid() and not bool(authorize.call()):
		parking.release_slot(slot_id, vehicle_id)
		return false

	if v.is_mystery:
		v.is_mystery = false
		mystery_revealed.emit(vehicle_id)

	# Remove from authoritative board grid immediately so grid cells are cleared
	board.remove_vehicle(vehicle_id)

	v.state = VehicleModel.VehicleState.EXITING
	v.reserved_slot = 0
	_vip_used_this_level = true
	move_count += 1

	board_updated.emit()
	parking_updated.emit()
	vip_available_changed.emit(false)
	vip_extracted.emit(vehicle_id, 0)
	vip_flight_started.emit(vehicle_id, 0)
	powerup_used.emit("vip")
	print("[CarJamController] VIP booster used: bus %d taking flight to VIP slot 0" % vehicle_id)
	return true

## Arrange / Jumble booster API.
func is_arrange_available() -> bool:
	return not _arrange_used_this_level

func is_jumble_available() -> bool:
	return not _jumble_used_this_level

## Swap two vehicles' positions on the board so the player can rearrange their
## parking layout. Both vehicles must currently be ON_BOARD (not already in
## motion or parked). Returns true on success, false otherwise (also false if
## Arrange has already been used this level).
## NOTE: This function correctly rebuilds the board occupancy grid after the swap.
func try_arrange_swap(vehicle_id_a: int, vehicle_id_b: int) -> bool:
	if route_reservations.size() > 0:
		return false
	if _arrange_used_this_level:
		return false
	if vehicle_id_a == vehicle_id_b:
		return false
	var va: VehicleModel = vehicles.get(vehicle_id_a, null)
	var vb: VehicleModel = vehicles.get(vehicle_id_b, null)
	if va == null or vb == null:
		return false
	if va.state != VehicleModel.VehicleState.ON_BOARD:
		return false
	if vb.state != VehicleModel.VehicleState.ON_BOARD:
		return false
	# Snapshot grid so we can roll back if placement fails.
	var grid_snap: Array = board.snapshot()
	var old_a: Vector2i = va.anchor
	var old_b: Vector2i = vb.anchor
	# Remove both from grid, then place at swapped anchors.
	board.remove_vehicle(vehicle_id_a)
	board.remove_vehicle(vehicle_id_b)
	va.anchor = old_b
	vb.anchor = old_a
	var ok_a: bool = board.place_vehicle(va)
	var ok_b: bool = board.place_vehicle(vb)
	if not ok_a or not ok_b:
		# Roll back.
		board.restore(grid_snap)
		va.anchor = old_a
		vb.anchor = old_b
		return false
	_arrange_used_this_level = true
	arrange_available_changed.emit(false)
	powerup_used.emit("arrange")
	board_updated.emit()
	print("[CarJamController] Arrange used: swapped bus %d (new anchor %s) with bus %d (new anchor %s)" %
		[vehicle_id_a, str(va.anchor), vehicle_id_b, str(vb.anchor)])
	return true

## Intelligent Automatic Arrange Booster.
## Searches for the best single-bus relocation or 2-bus swap that maximises
## the number of escapable buses. Commits atomically and emits signals.
## Returns { "ok": true, "moves": [{ "vehicle_id": int, "old_anchor": Vector2i,
##           "new_anchor": Vector2i }, ...] }
## or      { "ok": false } if no valid move was found or booster unavailable.
const HARD_MAX_CANDIDATES: int = 200

func try_arrange_intelligent(ignore_level_limit: bool = false, authorize: Callable = Callable()) -> Dictionary:
	if route_reservations.size() > 0:
		return {"ok": false}
	if not ignore_level_limit and _arrange_used_this_level:
		return {"ok": false}
	if state != GameState.PLAYING:
		return {"ok": false}
	if _arrange_animating:
		return {"ok": false}

	var b_size: Vector2i = board.get_size()

	# Collect all ON_BOARD vehicles.
	var on_board: Array[VehicleModel] = []
	for vid in vehicles:
		var v: VehicleModel = vehicles[vid]
		if v != null and v.state == VehicleModel.VehicleState.ON_BOARD:
			on_board.append(v)

	if on_board.is_empty():
		return {"ok": false}

	# Measure baseline dispatchability and passenger priority color.
	var baseline_escapable: Dictionary = {}
	var baseline_escapable_count: int = 0
	for v in on_board:
		var can_esc: bool = board.check_swept_escape(v).get("can_escape", false)
		baseline_escapable[v.id] = can_esc
		if can_esc:
			baseline_escapable_count += 1

	var head_color: String = ""
	if queue != null:
		head_color = queue.get_head_color()

	var best_result: Dictionary = {"ok": false}
	var best_score: int = 0
	var best_dist: float = INF

	var candidates_checked: int = 0

	# ---- Phase 1: Single-bus relocations ----
	for va_r in on_board:
		if candidates_checked >= HARD_MAX_CANDIDATES:
			break
		var grid_snap: Array = board.snapshot()
		var old_anchor: Vector2i = va_r.anchor

		# Temporarily vacate va_r from the grid.
		board.remove_vehicle(va_r.id)

		for ty in b_size.y:
			for tx in b_size.x:
				if candidates_checked >= HARD_MAX_CANDIDATES:
					break
				var new_anchor := Vector2i(tx, ty)
				if new_anchor == old_anchor:
					continue
				# Check that va_r footprint at new_anchor is fully in-bounds and empty.
				var valid := true
				for offset in va_r.footprint:
					var cell := new_anchor + offset
					if not board.in_bounds(cell) or board.get_vehicle_at(cell) != -1:
						valid = false
						break
				if not valid:
					continue

				candidates_checked += 1
				# Tentatively place va_r at new_anchor.
				va_r.anchor = new_anchor
				board.place_vehicle(va_r)

				# Score this arrangement against baseline.
				var escapable: int = 0
				var newly_unblocked: int = 0
				var priority_unblocked: int = 0
				for v2 in on_board:
					if board.check_swept_escape(v2).get("can_escape", false):
						escapable += 1
						if not baseline_escapable.get(v2.id, false):
							newly_unblocked += 1
							if head_color != "" and v2.color_id == head_color:
								priority_unblocked += 1

				# Must not degrade overall escapability, and must provide genuine improvement.
				if escapable >= baseline_escapable_count and (escapable > baseline_escapable_count or newly_unblocked > 0):
					var score: int = (priority_unblocked * 100) + (newly_unblocked * 20) + (escapable * 5)
					var dist: float = float((new_anchor - old_anchor).length())
					if score > best_score or (score == best_score and dist < best_dist):
						best_score = score
						best_dist = dist
						best_result = {
							"ok": true,
							"moves": [{"vehicle_id": va_r.id, "old_anchor": old_anchor, "new_anchor": new_anchor}]
						}

				# Undo tentative placement.
				board.remove_vehicle(va_r.id)
				va_r.anchor = old_anchor

		# Restore grid (va_r was removed for the inner loop).
		board.restore(grid_snap)

	# ---- Phase 2: 2-bus swaps (identical footprint shape only) ----
	for i in on_board.size():
		if candidates_checked >= HARD_MAX_CANDIDATES:
			break
		var va2: VehicleModel = on_board[i]
		for j in range(i + 1, on_board.size()):
			if candidates_checked >= HARD_MAX_CANDIDATES:
				break
			var vb2: VehicleModel = on_board[j]
			if va2.footprint.size() != vb2.footprint.size():
				continue
			var shapes_match: bool = true
			for fp_off in va2.footprint:
				if not vb2.footprint.has(fp_off):
					shapes_match = false
					break
			if not shapes_match:
				continue

			candidates_checked += 1
			var grid_snap2: Array = board.snapshot()
			var old_a2: Vector2i = va2.anchor
			var old_b2: Vector2i = vb2.anchor

			board.remove_vehicle(va2.id)
			board.remove_vehicle(vb2.id)
			va2.anchor = old_b2
			vb2.anchor = old_a2
			var ok_a2: bool = board.place_vehicle(va2)
			var ok_b2: bool = board.place_vehicle(vb2)

			if ok_a2 and ok_b2:
				var escapable2: int = 0
				var newly_unblocked2: int = 0
				var priority_unblocked2: int = 0
				for v2 in on_board:
					if board.check_swept_escape(v2).get("can_escape", false):
						escapable2 += 1
						if not baseline_escapable.get(v2.id, false):
							newly_unblocked2 += 1
							if head_color != "" and v2.color_id == head_color:
								priority_unblocked2 += 1

				if escapable2 >= baseline_escapable_count and (escapable2 > baseline_escapable_count or newly_unblocked2 > 0):
					# Slight penalty vs 1-bus moves for moving 2 buses when tie-breaking
					var score2: int = (priority_unblocked2 * 100) + (newly_unblocked2 * 20) + (escapable2 * 5) - 2
					var dist2: float = float((old_b2 - old_a2).length()) * 2.0
					if score2 > best_score or (score2 == best_score and dist2 < best_dist):
						best_score = score2
						best_dist = dist2
						best_result = {
							"ok": true,
							"moves": [
								{"vehicle_id": va2.id, "old_anchor": old_a2, "new_anchor": old_b2},
								{"vehicle_id": vb2.id, "old_anchor": old_b2, "new_anchor": old_a2}
							]
						}

			# Always restore.
			board.restore(grid_snap2)
			va2.anchor = old_a2
			vb2.anchor = old_b2

	if not best_result.get("ok", false):
		return {"ok": false}

	# Commit the best move atomically.
	var moves: Array = best_result["moves"]
	var commit_snap: Array = board.snapshot()
	var anchor_snaps: Dictionary = {}
	for m in moves:
		anchor_snaps[m["vehicle_id"]] = vehicles[m["vehicle_id"]].anchor

	# Remove all moved vehicles first, then place at new positions.
	for m in moves:
		board.remove_vehicle(m["vehicle_id"])
	for m in moves:
		var vm: VehicleModel = vehicles[m["vehicle_id"]]
		vm.anchor = m["new_anchor"]
		var placed: bool = board.place_vehicle(vm)
		if not placed:
			# Verification failed — roll back everything.
			board.restore(commit_snap)
			for m2 in moves:
				vehicles[m2["vehicle_id"]].anchor = anchor_snaps[m2["vehicle_id"]]
			return {"ok": false}

	# Verify placements.
	for m in moves:
		var vm: VehicleModel = vehicles[m["vehicle_id"]]
		for offset in vm.footprint:
			var cell := vm.anchor + offset
			if board.get_vehicle_at(cell) != vm.id:
				# Verification failed — roll back.
				board.restore(commit_snap)
				for m2 in moves:
					vehicles[m2["vehicle_id"]].anchor = anchor_snaps[m2["vehicle_id"]]
				return {"ok": false}

	if authorize.is_valid() and not bool(authorize.call()):
		board.restore(commit_snap)
		for m in moves:
			vehicles[m["vehicle_id"]].anchor = anchor_snaps[m["vehicle_id"]]
		return {"ok": false, "reason": "save_failed"}

	_arrange_used_this_level = true
	arrange_available_changed.emit(false)
	powerup_used.emit("arrange")
	board_updated.emit()
	print("[CarJamController] Intelligent Arrange used: %d move(s), escapable after=%d" % [moves.size(), best_score])
	return best_result

## Jumble booster: Permutes all ON_BOARD bus colors so that each bus changes to an
## alternative color (different from its current color), strictly preserving the multiset
## of existing colors and adding NO new colors. Single-use per level.
func try_jumble_buses(ignore_level_limit: bool = false, authorize: Callable = Callable()) -> bool:
	if state != GameState.PLAYING or _arrange_animating or route_reservations.size()>0:
		return false
	if not ignore_level_limit and _jumble_used_this_level:
		return false

	var groups: Dictionary = {}
	for vid in vehicles:
		var v: VehicleModel = vehicles[vid]
		if v != null and v.state == VehicleModel.VehicleState.ON_BOARD:
			if not groups.has(v.capacity):
				groups[v.capacity] = []
			groups[v.capacity].append(v)

	var changed: Dictionary = {}
	for group in groups.values():
		if group.size()<2:
			continue
		# Sort by color, then rotate by the largest color multiplicity.
		# This maximizes changed vehicles while exactly conserving seat demand.
		var counts: Dictionary = {}
		for v in group:
			counts[v.color_id]=int(counts.get(v.color_id,0))+1
		if counts.size()<2:
			continue
		var color_order: Array = counts.keys()
		color_order.shuffle()
		group.shuffle()
		group.sort_custom(func(a,b): return color_order.find(a.color_id)<color_order.find(b.color_id))
		var max_count := 0
		for count in counts.values():
			max_count=maxi(max_count,int(count))
		var colors: Array[String]=[]
		for v in group:
			colors.append(v.color_id)
		for i in group.size():
			var color := colors[(i+max_count)%group.size()]
			if color!=group[i].color_id:
				changed[group[i].id]=color

	if changed.is_empty():
		return false
	if authorize.is_valid() and not bool(authorize.call()):
		return false
	for vid in changed:
		vehicles[vid].color_id = changed[vid]

	_jumble_used_this_level = true
	jumble_available_changed.emit(false)
	powerup_used.emit("jumble")
	vehicles_jumbled.emit()
	board_updated.emit()
	print("[CarJamController] Jumble changed %d ON_BOARD vehicle colors, preserving seat demand" % changed.size())
	return true

## Legacy hook kept for API compatibility. Automatic dispatch-based plus-bay unlock is
## removed in favor of manual 100-coin purchase via green "+" confirmation popup.
func _maybe_unlock_plus_bay() -> void:
	pass

func tap_vehicle(vehicle_id: int) -> bool:
	var t0 = Time.get_ticks_msec()
	if _arrange_animating:
		print("[QA %d] Tap Bus %d | REJECTED: Arrange animating" % [t0, vehicle_id])
		return false
	var v_log = vehicles.get(vehicle_id, null)
	var state_str = "NULL" if v_log == null else str(v_log.state)
	var can_disp = false if v_log == null else v_log.can_dispatch()
	var slots_str = "["
	for s in parking._slots: slots_str += "U" if s.is_unlocked else "L" ; slots_str += str(s.state) + ":" + str(s.vehicle_id) + ", "
	slots_str += "]"
	
	if state != GameState.PLAYING:
		print("[QA %d] Tap Bus %d | State: %s | Legal: %s | Slots: %s | REJECTED: Game not playing" % [t0, vehicle_id, state_str, str(can_disp), slots_str])
		return false

	var v: VehicleModel = vehicles.get(vehicle_id, null)
	if v == null or not v.can_dispatch():
		print("[QA %d] Tap Bus %d | State: %s | Legal: %s | Slots: %s | REJECTED: Invalid state" % [t0, vehicle_id, state_str, str(can_disp), slots_str])
		return false

	# Feature B: Mystery "?" bus reveal. First tap ONLY reveals the color (no dispatch),
	# second tap dispatches normally. The bus stays ON_BOARD and no slot is reserved.
	if v.is_mystery:
		print("[QA %d] Tap Bus %d | State: %s | Legal: %s | Slots: %s | MYSTERY REVEAL (color=%s)" % [
			Time.get_ticks_msec(), vehicle_id, state_str, str(can_disp), slots_str, v.color_id
		])
		v.is_mystery = false
		mystery_revealed.emit(vehicle_id)
		return true

	# If parking is full, evaluate terminal states first
	if parking.is_full():
		_check_terminal_states()
		if state == GameState.FAIL:
			print("[QA %d] Tap Bus %d | REJECTED: Deadlock detected -> OUT OF SPACE" % [Time.get_ticks_msec(), vehicle_id])
			return false

	# 1. Swept corridor collision check
	var escape_res: Dictionary = board.check_swept_escape(v)

	if not escape_res["can_escape"]:
		print("[QA %d] Tap Bus %d | State: %s | Legal: %s | Slots: %s | REJECTED: Physically Blocked by %d" % [Time.get_ticks_msec(), vehicle_id, state_str, str(can_disp), slots_str, escape_res["blocker_id"]])
		vehicle_blocked.emit(vehicle_id, escape_res["blocker_id"])
		return false

	# 2. Full-path clearance + traffic reservation.
	# The complete escape-and-park trajectory is validated BEFORE the vehicle leaves
	# the board, so a blocked vehicle stays where it is instead of driving off and
	# jamming half way down the roadway.
	var target_slot := parking.find_available_slot()
	if target_slot != -1:
		var route_check := _check_route_clearance(vehicle_id, target_slot, escape_res["swept_corridor"])
		if not route_check["clear"]:
			print("[QA %d] Tap Bus %d | State: %s | Legal: %s | Slots: %s | REJECTED: Route blocked by %d" % [
				Time.get_ticks_msec(), vehicle_id, state_str, str(can_disp), slots_str, int(route_check["blocker_id"])
			])
			vehicle_blocked.emit(vehicle_id, int(route_check["blocker_id"]))
			return false

	# 3. Atomic parking slot reservation
	var slot_id := parking.reserve_slot(vehicle_id, target_slot)
	if slot_id == -1:
		route_reservations.release(vehicle_id)
		_check_terminal_states()
		if state == GameState.FAIL:
			print("[QA %d] Tap Bus %d | REJECTED: Deadlock detected -> OUT OF SPACE" % [Time.get_ticks_msec(), vehicle_id])
			return false
		print("[QA %d] Tap Bus %d | State: %s | Legal: %s | Slots: %s | REJECTED: No Spot Available (Toast Triggered)" % [Time.get_ticks_msec(), vehicle_id, state_str, str(can_disp), slots_str])
		parking_full_warning.emit()
		return false

	_dispatch_count_this_level += 1

	# 4. Commit atomic dispatch
	print("[QA %d] Tap Bus %d | State: %s | Legal: %s | Slots: %s | ACCEPTED: Reserved Slot %d" % [Time.get_ticks_msec(), vehicle_id, state_str, str(can_disp), slots_str, slot_id])
	v.state = VehicleModel.VehicleState.EXITING
	v.reserved_slot = slot_id

	var corridor: Array[Vector2i] = escape_res["swept_corridor"]
	# Register in-flight corridor reservation during visual gameplay or when explicitly enabled
	if track_snapshot_provider.is_valid() or in_flight_corridor_reservation_enabled:
		board.reserve_in_flight(vehicle_id, v.get_occupied_cells(), corridor)

	# Clear from authoritative board grid
	board.remove_vehicle(vehicle_id)

	move_count += 1
	board_updated.emit()
	parking_updated.emit()
	vehicle_selected.emit(vehicle_id)
	vehicle_dispatch_started.emit(vehicle_id, slot_id, corridor)
	return v.state != VehicleModel.VehicleState.ON_BOARD

## Validates the complete escape-and-park trajectory of a vehicle BEFORE it is
## allowed to move.
##
## The route is checked as a swept footprint: every oriented hull sampled along the
## whole trajectory - straight sections, turns, the rotation into the bay and the
## final parking approach - is tested against every static obstacle (vehicles
## still on the board, vehicles already parked in a bay, the bay being vacated)
## and against every route that is already reserved by a vehicle on the move.
##
## Only a completely clear route is accepted. An accepted route is reserved here so
## a second tap cannot claim the same roadway, and the destination bay is only
## reserved once the route is known to be free.
func _check_route_clearance(vehicle_id: int, target_slot: int, corridor: Array[Vector2i]) -> Dictionary:
	if not route_prepare_provider.is_valid():
		return {"clear": true, "blocker_id": -1}
	var prepared: Dictionary = route_prepare_provider.call(vehicle_id, target_slot, corridor)
	if not bool(prepared.get("ok", false)):
		return {"clear": false, "blocker_id": int(prepared.get("blocker_id", -1))}
	var hulls: Array = prepared.get("hulls", [])
	if hulls.is_empty():
		return {"clear": false, "blocker_id": -1}
	if not route_reservations.reserve(vehicle_id, target_slot, hulls,
			float(prepared.get("route_length", 0.0)), float(prepared.get("duration", 0.8)), bool(prepared.get("ordered_arrival",false))):
		var conflict := route_reservations.find_conflict(hulls, float(prepared.get("route_length", 0.0)), float(prepared.get("duration", 0.8)), vehicle_id)
		return {"clear": false, "blocker_id": int(conflict["blocker_id"])}
	return {"clear": true, "blocker_id": -1}


## Undo a trip only once the visual vehicle has returned along its reserved
## route (or its view was lost). Original grid cells remain reserved until dock.
func cancel_vehicle_dispatch(vehicle_id: int, token: int) -> bool:
	if token != session_token:
		return false
	var v: VehicleModel = vehicles.get(vehicle_id, null)
	if v == null or v.state != VehicleModel.VehicleState.EXITING or not route_reservations.has(vehicle_id):
		return false
	var slot := parking.get_slot(v.reserved_slot)
	if slot == null or slot.vehicle_id != vehicle_id or slot.state != CarJamParkingManager.SlotState.RESERVED:
		return false
	if not board.place_vehicle(v):
		return false
	parking.release_slot(v.reserved_slot, vehicle_id)
	board.clear_in_flight(vehicle_id)
	route_reservations.release(vehicle_id)
	v.reserved_slot = -1
	v.state = VehicleModel.VehicleState.ON_BOARD
	move_count = maxi(0, move_count - 1)
	_dispatch_count_this_level = maxi(0, _dispatch_count_this_level - 1)
	board_updated.emit()
	parking_updated.emit()
	return true


## Called when vehicle completes Stage A exit and fully clears the board area.
func on_vehicle_cleared_board(vehicle_id: int, token: int) -> void:
	if token != session_token:
		return
	# Release board cells once the body clears them. Ordered routes then
	# protect the remaining roadway; rollback is only allowed before clearance.
	if board != null:
		board.clear_in_flight(vehicle_id)
	board_updated.emit()

## Called by vehicle movement view when arrival at parking slot completes.
func on_vehicle_arrived_at_slot(vehicle_id: int, slot_id: int, token: int) -> void:
	if token != session_token:
		return # Obsolete callback from previous session / restart

	var v: VehicleModel = vehicles.get(vehicle_id, null)
	if v == null:
		return

	if v.state != VehicleModel.VehicleState.EXITING or v.reserved_slot != slot_id:
		return
	# Strictly validate slot ownership
	if not parking.confirm_arrival(slot_id, vehicle_id):
		push_error("Parking arrival confirmation failed for Bus %d at Slot %d" % [vehicle_id, slot_id])
		return

	if board != null:
		board.clear_in_flight(vehicle_id)

	v.state = VehicleModel.VehicleState.PARKED
	v.reserved_slot = slot_id

	# The coach is now a static obstacle in its bay, so its route reservation is
	# complete and must not block anybody else any more.
	route_reservations.mark_finished(vehicle_id)

	vehicle_parked.emit(vehicle_id, slot_id)
	parking_updated.emit()

	_check_terminal_states()

func on_vehicle_cleared_slot(vehicle_id: int, slot_id: int, token: int) -> void:
	if token != session_token:
		return
	var v: VehicleModel = vehicles.get(vehicle_id, null)
	var slot := parking.get_slot(slot_id)
	if v == null or slot == null or slot.vehicle_id != vehicle_id or v.reserved_slot != slot_id:
		return
	if route_prepare_provider.is_valid() and not v.is_full():
		return
	if v.state not in [VehicleModel.VehicleState.FULL, VehicleModel.VehicleState.PARKED, VehicleModel.VehicleState.DEPARTING]:
		return
	v.state = VehicleModel.VehicleState.DEPARTING
		
	# Mark slot as DEPARTING - it is NOT available to other buses yet!
	parking.mark_departing(slot_id, vehicle_id)
	parking_updated.emit()

func on_vehicle_departed_from_slot(vehicle_id: int, slot_id: int, token: int) -> void:
	if token != session_token:
		return
	var v: VehicleModel = vehicles.get(vehicle_id, null)
	var slot := parking.get_slot(slot_id)
	if v == null or slot == null or slot.vehicle_id != vehicle_id or v.reserved_slot != slot_id:
		return
	if route_prepare_provider.is_valid() and not v.is_full():
		return
	if v.state != VehicleModel.VehicleState.FULL and v.state != VehicleModel.VehicleState.DEPARTING and v.state != VehicleModel.VehicleState.PARKED:
		return
	if not parking.release_slot(slot_id, vehicle_id):
		return
	v.state = VehicleModel.VehicleState.COMPLETED
	v.reserved_slot = -1
	route_reservations.release(vehicle_id)
	parking_updated.emit()
	vehicle_departed.emit(vehicle_id, slot_id)
	_check_terminal_states()

func unlock_parking_slot(slot_id: int) -> bool:
	if parking == null or slot_id < 0 or slot_id >= parking.get_slot_count():
		return false
	if parking.is_slot_unlocked(slot_id):
		return false
	parking.unlock_slot(slot_id)
	parking_updated.emit()
	return true


# -----------------------------------------------------------------

# -----------------------------------------------------------------
# AUTHORITATIVE PASSENGER & BOARDING LOGIC
# -----------------------------------------------------------------

func register_passengers(p_list: Array) -> void:
	authoritative_passengers.clear()
	boarding_reservations.clear()
	pending_boarders.clear()
	for i in p_list.size():
		var p_info = p_list[i]
		var pid: int = int(p_info.get("id", i))
		var col: String = String(p_info.get("color_id", p_info.get("color", "")))
		authoritative_passengers[pid] = {
			"id": pid,
			"color_id": col,
			"group_id": int(p_info.get("group_id", 0)),
			"state": String(p_info.get("state", "PENDING"))
		}

func set_passenger_state(passenger_id: int, new_state: String) -> bool:
	if not authoritative_passengers.has(passenger_id):
		push_error("[CarJamController] Cannot set state for unknown passenger ID %d" % passenger_id)
		return false
	var p = authoritative_passengers[passenger_id]
	var cur_state: String = String(p.get("state", "PENDING"))
	if cur_state == new_state:
		return true

	# Terminal state protection: BOARDED cannot transition to anything during live gameplay
	if cur_state == "BOARDED":
		push_error("[CarJamController] Illegal transition: Passenger %d is already BOARDED; cannot transition to %s" % [passenger_id, new_state])
		return false

	# Public unrestricted mutation cannot mark a passenger BOARDED (only commit_boarding can)
	if new_state == "BOARDED":
		push_error("[CarJamController] Illegal transition: Cannot directly set state BOARDED for passenger %d outside commit_boarding()" % passenger_id)
		return false

	# Public unrestricted mutation cannot mark a passenger BOARDING_RESERVED (only try_reserve_boarding can)
	if new_state == "BOARDING_RESERVED":
		push_error("[CarJamController] Illegal transition: Cannot directly set state BOARDING_RESERVED for passenger %d outside try_reserve_boarding()" % passenger_id)
		return false

	# Allowed standard transitions:
	# PENDING -> FEEDER (emerging onto feeder track)
	# PENDING -> CIRCULATING (legitimate initial oval placement)
	# FEEDER -> CIRCULATING (merging from feeder into loop)
	# Controlled rollback:
	# BOARDING_RESERVED -> CIRCULATING (cancellation/rollback)
	var is_valid := false
	if cur_state == "PENDING" and (new_state == "FEEDER" or new_state == "CIRCULATING"):
		is_valid = true
	elif cur_state == "FEEDER" and new_state == "CIRCULATING":
		is_valid = true
	elif cur_state == "BOARDING_RESERVED" and new_state == "CIRCULATING":
		if boarding_reservations.has(passenger_id):
			cancel_boarding_reservation(passenger_id)
		is_valid = true

	if not is_valid:
		push_error("[CarJamController] Illegal state transition for passenger %d: %s -> %s" % [passenger_id, cur_state, new_state])
		return false

	p["state"] = new_state
	return true

## A feeder row which no longer fits the visible entrance after layout
## calibration may return to the unspawned queue. Never undo boarding.
func requeue_unboarded_feeder_passenger(passenger_id: int) -> bool:
	var person: Dictionary = authoritative_passengers.get(passenger_id, {})
	if person.get("state") != "FEEDER" or boarding_reservations.has(passenger_id):
		return false
	person["state"] = "PENDING"
	return true


func get_passenger(passenger_id: int) -> Dictionary:
	return authoritative_passengers.get(passenger_id, {})

func get_all_passengers() -> Dictionary:
	return authoritative_passengers

func get_active_reservations_for_vehicle(vehicle_id: int) -> int:
	var count := 0
	for res in boarding_reservations.values():
		if res.vehicle_id == vehicle_id and res.reservation_status == "ACTIVE":
			count += 1
	return count

func _sync_pending_boarders() -> void:
	pending_boarders.clear()
	for res in boarding_reservations.values():
		if res.reservation_status == "ACTIVE":
			pending_boarders[res.vehicle_id] = pending_boarders.get(res.vehicle_id, 0) + 1

## Deprecated legacy compatibility helpers (isolated; strictly validate candidate passenger).
func try_reserve_boarding_legacy(vehicle_id: int, color_id: String) -> bool:
	for pid in authoritative_passengers.keys():
		var cand = authoritative_passengers[pid]
		if cand.get("color_id", "") == color_id and cand.get("state", "") == "CIRCULATING":
			if not boarding_reservations.has(pid):
				return try_reserve_boarding(pid, vehicle_id, color_id, cand.get("group_id", -1))
	return false

func commit_boarding_legacy(vehicle_id: int, color_id: String, token: int) -> bool:
	for pid in boarding_reservations.keys():
		var r: BoardingReservation = boarding_reservations[pid]
		if r.reservation_status == "ACTIVE" and r.vehicle_id == vehicle_id and r.color_id == color_id and r.session_token == token:
			return commit_boarding(pid, vehicle_id, color_id, token)
	return false

func try_reserve_boarding(arg1: int, arg2: Variant, arg3: Variant = "", arg4: Variant = -1) -> bool:
	if state != GameState.PLAYING:
		return false

	if typeof(arg2) == TYPE_STRING:
		return try_reserve_boarding_legacy(arg1, String(arg2))

	var passenger_id: int = arg1
	var vehicle_id: int = int(arg2)
	var req_color: String = String(arg3)
	var req_group: int = int(arg4)

	var p = authoritative_passengers.get(passenger_id, null)
	if p == null:
		return false

	# Only the VIP bay may directly collect from a spawned feeder row.
	# Pending/unspawned passengers must first enter the visible queue.
	var source_state: String = p.get("state", "")
	var vip_destination := parking != null and parking.get_slot_for_vehicle(vehicle_id) == 0
	if source_state != "CIRCULATING" and not (vip_destination and source_state == "FEEDER"):
		return false

	# Cannot double-reserve an actively reserved passenger
	if boarding_reservations.has(passenger_id):
		var existing_res: BoardingReservation = boarding_reservations[passenger_id]
		if existing_res.reservation_status == "ACTIVE":
			return false

	var v: VehicleModel = vehicles.get(vehicle_id, null)
	if v == null or v.state != VehicleModel.VehicleState.PARKED:
		return false

	# Color eligibility check
	if v.color_id != p.get("color_id", ""):
		return false
	if req_color != "" and req_color != p.get("color_id", ""):
		return false

	# Capacity check: occupancy + active reservations must be strictly less than capacity
	var active_res := get_active_reservations_for_vehicle(vehicle_id)
	if v.passenger_occupancy + active_res >= v.capacity:
		return false

	# Authoritative Group Verification
	var gid: int = int(p.get("group_id", req_group))
	var all_groups = queue.get_all_groups()
	if gid < 0 or gid >= all_groups.size():
		push_error("[CarJamController] try_reserve_boarding rejected: passenger %d has invalid group_id %d" % [passenger_id, gid])
		return false

	var target_group: PassengerGroupData = all_groups[gid]
	if target_group.color_id != p.get("color_id", ""):
		push_error("[CarJamController] try_reserve_boarding rejected: group %d color '%s' != passenger %d color '%s'" % [gid, target_group.color_id, passenger_id, p.get("color_id", "")])
		return false

	var active_res_for_group := 0
	for r in boarding_reservations.values():
		if r.reservation_status == "ACTIVE" and r.group_id == gid:
			active_res_for_group += 1
	if active_res_for_group >= target_group.remaining_count:
		return false

	# Register reservation
	var res := BoardingReservation.new()
	res.passenger_id = passenger_id
	res.color_id = p["color_id"]
	res.group_id = gid
	res.vehicle_id = vehicle_id
	res.reservation_status = "ACTIVE"
	res.source_state = source_state
	res.session_token = session_token
	boarding_reservations[passenger_id] = res

	p["state"] = "BOARDING_RESERVED"
	_sync_pending_boarders()
	return true

func cancel_boarding_reservation(passenger_id: int) -> bool:
	if not boarding_reservations.has(passenger_id):
		return false
	var res: BoardingReservation = boarding_reservations[passenger_id]
	if res.reservation_status != "ACTIVE":
		return false
	res.reservation_status = "CANCELLED"
	boarding_reservations.erase(passenger_id)

	var p = authoritative_passengers.get(passenger_id, null)
	if p != null and p.get("state", "") == "BOARDING_RESERVED":
		p["state"] = res.source_state

	_sync_pending_boarders()
	return true

func commit_boarding(arg1: int, arg2: Variant, arg3: Variant = "", arg4: Variant = null) -> bool:
	if state != GameState.PLAYING:
		return false

	if arg4 == null:
		return commit_boarding_legacy(arg1, String(arg2), int(arg3))

	var passenger_id: int = arg1
	var vehicle_id: int = int(arg2)
	var color_id: String = String(arg3)
	var token: int = int(arg4)

	# 1. Stale token rejection
	if token != session_token:
		return false

	# 2. Passenger existence verification
	var p = authoritative_passengers.get(passenger_id, null)
	if p == null:
		push_error("[CarJamController] commit_boarding rejected: passenger ID %d not found" % passenger_id)
		return false

	# 3. Idempotency: verify passenger has not already boarded
	if p.get("state", "") == "BOARDED":
		return false

	# 4. Verify ID matches a live active reservation
	if not boarding_reservations.has(passenger_id):
		push_warning("[CarJamController] commit_boarding rejected: passenger %d has no active reservation" % passenger_id)
		return false
	var res: BoardingReservation = boarding_reservations[passenger_id]
	if res.reservation_status != "ACTIVE":
		push_warning("[CarJamController] commit_boarding rejected: reservation for %d is %s" % [passenger_id, res.reservation_status])
		return false

	# 5. Verify reservation belongs to destination bus
	if res.vehicle_id != vehicle_id:
		push_error("[CarJamController] commit_boarding rejected: destination bus mismatch (res=%d, call=%d)" % [res.vehicle_id, vehicle_id])
		return false

	# 6. Verify reservation session token
	if res.session_token != token:
		push_warning("[CarJamController] commit_boarding rejected: reservation token mismatch")
		return false

	# 7. Destination vehicle exists and state verification
	var v: VehicleModel = vehicles.get(vehicle_id, null)
	if v == null or v.state != VehicleModel.VehicleState.PARKED:
		push_error("[CarJamController] commit_boarding rejected: destination bus %d invalid or not parked" % vehicle_id)
		return false

	# 8. Color eligibility verification
	if v.color_id != p.get("color_id", "") or res.color_id != p.get("color_id", ""):
		push_error("[CarJamController] commit_boarding rejected: color mismatch (bus=%s, res=%s, p=%s)" % [v.color_id, res.color_id, p.get("color_id", "")])
		return false
	if color_id != "" and color_id != p.get("color_id", ""):
		push_error("[CarJamController] commit_boarding rejected: requested color %s != passenger color %s" % [color_id, p.get("color_id", "")])
		return false

	# 9. Verify vehicle capacity not exceeded
	if v.passenger_occupancy >= v.capacity:
		push_error("[CarJamController] commit_boarding rejected: bus %d is already full (%d/%d)" % [vehicle_id, v.passenger_occupancy, v.capacity])
		return false

	# 10. STRICT AUTHORITATIVE GROUP VALIDATION (BEFORE ANY MUTATION)
	# Verify group exists, color matches, and has remaining demand.
	# Reject inconsistent reservations rather than silently decrementing another group.
	var group_id: int = int(p.get("group_id", res.group_id))
	var all_groups = queue.get_all_groups()
	if group_id < 0 or group_id >= all_groups.size():
		push_error("[CarJamController] commit_boarding rejected: invalid group_id %d (queue has %d groups) for passenger %d" % [group_id, all_groups.size(), passenger_id])
		return false

	var target_group: PassengerGroupData = all_groups[group_id]
	if target_group.color_id != p.get("color_id", ""):
		push_error("[CarJamController] commit_boarding rejected: group %d color '%s' != passenger %d color '%s'" % [group_id, target_group.color_id, passenger_id, p.get("color_id", "")])
		return false

	if target_group.remaining_count <= 0:
		push_error("[CarJamController] commit_boarding rejected: group %d color '%s' has zero remaining demand for passenger %d" % [group_id, target_group.color_id, passenger_id])
		return false

	# 11. ATOMIC COMMIT (All-or-nothing decrement)
	var dec := queue.board_group(group_id, 1)
	if dec <= 0:
		push_error("[CarJamController] commit_boarding rejected: queue.board_group(%d, 1) returned %d" % [group_id, dec])
		return false

	# --- COMMIT ACTIONS ---
	# Commit exactly one seat
	v.board(1)

	# Update reservation status and remove from active map
	res.reservation_status = "COMMITTED"
	boarding_reservations.erase(passenger_id)
	_sync_pending_boarders()

	# Transition passenger to BOARDED exactly once
	p["state"] = "BOARDED"

	# Emit signals
	var slot_id = parking.get_slot_for_vehicle(v.id)
	boarding_started.emit(vehicle_id, p["color_id"], 1, slot_id)

	if v.is_full():
		v.state = VehicleModel.VehicleState.FULL
		parking.mark_departing(slot_id, v.id)
		parking_updated.emit()
		vehicle_filled.emit(v.id, slot_id)

	_check_terminal_states()
	return true

# REA's configured car-jam judgment delay is applied only in live gameplay.
# Headless solver calls remain synchronous. Every callback rechecks conditions.
const REA_JAM_JUDGE_DELAY := 2.5
var _rea_jam_since: int = -1
var _rea_jam_epoch: int = 0
var _rea_jam_seen: bool = false

func check_terminal_states() -> void:
	_check_terminal_states()

func _check_terminal_states() -> void:
	_rea_jam_seen = false
	_evaluate_terminal_states()
	if not _rea_jam_seen and _rea_jam_since >= 0:
		_rea_jam_since = -1
		_rea_jam_epoch += 1

func _evaluate_terminal_states() -> void:
	_debug_passenger_accounting()
	if state != GameState.PLAYING:
		return

	# 1. Win Check: Emit/trigger level_completed only when all vehicles have departed and zero passengers remain on the track.
	var all_v_done := true
	for vid in vehicles:
		if vehicles[vid].state != VehicleModel.VehicleState.COMPLETED:
			all_v_done = false
			break

	var zero_passengers_remain := true
	for pid in authoritative_passengers:
		var st: String = String(authoritative_passengers[pid].get("state", ""))
		if st != "BOARDED":
			zero_passengers_remain = false
			break

	if all_v_done and zero_passengers_remain and track_snapshot_provider.is_valid():
		var snapshot: Dictionary = track_snapshot_provider.call()
		var circ_rows: Array = snapshot.get("circulating_rows", [])
		var feeder_rows: Array = snapshot.get("feeder_rows", [])
		var pending_rows: Array = snapshot.get("pending_rows", [])
		var has_circ: bool = not circ_rows.is_empty()
		var has_feeder: bool = not feeder_rows.is_empty()
		var has_pending: bool = not pending_rows.is_empty()
		var has_flight: bool = bool(snapshot.get("has_boarding_in_flight", false))
		var has_transit: bool = bool(snapshot.get("is_any_vehicle_in_transit", false))
		if has_circ or has_feeder or has_pending or has_flight:
			zero_passengers_remain = false
		if not all_v_done and has_transit:
			zero_passengers_remain = false

	if all_v_done and zero_passengers_remain and queue.is_empty():
		state = GameState.WIN
		# Compute 3-tier stars from move_count vs the level's authored ideal_moves.
		var ideal: int = level_data.ideal_moves if level_data != null else 0
		var _stars: int = 1
		if ideal > 0:
			if move_count <= ideal:
				_stars = 3
			elif move_count <= int(ceil(float(ideal) * 1.5)):
				_stars = 2
		level_scored.emit(_stars, move_count, ideal)
		level_completed.emit()
		return

	if _arrange_animating:
		return

	# 2. Accurate Lose/Jam Check: Trigger level_failed (puzzle_failed) ONLY when:
	#    - All parking slots are occupied by fully DOCKED vehicles (no vehicle is still driving to a slot), AND
	#    - Zero passengers are currently in RESERVED or BOARDING states, AND
	#    - None of the currently accessible front passengers on the oval track match the color of any docked vehicle.
	if not parking.is_full():
		return

	# Condition A: Verify every unlocked parking slot is occupied by a fully DOCKED vehicle
	var parked_color_needs: Dictionary = {} # color_id -> bool
	for i in parking.get_slot_count():
		var slot = parking.get_slot(i)
		if slot and slot.is_unlocked:
			if slot.state != CarJamParkingManager.SlotState.OCCUPIED:
				# Vehicle is still arriving (RESERVED) or departing (RELEASING)
				return
			if slot.vehicle_id == -1:
				return
			var v = vehicles.get(slot.vehicle_id, null)
			if v == null:
				return
			# Vehicle must be fully docked in slot (not exiting board or departing)
			if v.state == VehicleModel.VehicleState.EXITING:
				return
			if v.state == VehicleModel.VehicleState.FULL or v.state == VehicleModel.VehicleState.DEPARTING or v.state == VehicleModel.VehicleState.COMPLETED:
				return
			if v.remaining_capacity() > 0:
				parked_color_needs[v.color_id] = true

	# Condition B: Zero passengers are currently in RESERVED or BOARDING states
	if not boarding_reservations.is_empty():
		for r in boarding_reservations.values():
			if r.reservation_status == "ACTIVE":
				return

	for pid in authoritative_passengers:
		var st: String = String(authoritative_passengers[pid].get("state", ""))
		if st == "RESERVED" or st == "BOARDING":
			return

	if track_snapshot_provider.is_valid():
		var snapshot: Dictionary = track_snapshot_provider.call()
		if snapshot.get("entrance_active", false) or snapshot.get("is_any_vehicle_in_transit", false):
			return
		if snapshot.get("has_boarding_in_flight", false):
			return
		if snapshot.get("partial_refill_possible", false):
			return

		# Condition C: Check currently accessible front passengers on the oval track
		var has_circulating_match := false
		var circ_rows: Array = snapshot.get("circulating_rows", [])
		for row in circ_rows:
			for p in row.get("passengers", []):
				if parked_color_needs.has(p.get("color_id", "")):
					has_circulating_match = true
					break
			if has_circulating_match:
				break

		if has_circulating_match:
			return

		# Check if feeder rows can enter the oval using earned capacity credits
		var has_feeder_match := false
		var credits: int = int(snapshot.get("oval_freed_capacity", 0))
		var vacant_rows: int = int(snapshot.get("vacant_loop_slots", -1))
		var queue_to_check: Array = []
		queue_to_check.append_array(snapshot.get("feeder_rows", []))
		queue_to_check.append_array(snapshot.get("pending_rows", []))

		for row in queue_to_check:
			var r_pass: Array = row.get("passengers", [])
			var cost: int = r_pass.size()
			if cost == 0:
				continue
			if (vacant_rows > 0) if vacant_rows >= 0 else (credits >= cost):
				if vacant_rows >= 0:
					vacant_rows -= 1
				else:
					credits -= cost
				for p in r_pass:
					if parked_color_needs.has(p.get("color_id", "")):
						has_feeder_match = true
						break
				if has_feeder_match:
					break
			else:
				break

		if has_feeder_match:
			return

	else:
		# Fallback for headless tests / solver without CarJamLevel
		var has_circulating_match := false
		for p in authoritative_passengers.values():
			var st: String = String(p.get("state", ""))
			var col: String = String(p.get("color_id", ""))
			if st == "CIRCULATING" and parked_color_needs.has(col):
				has_circulating_match = true
				break

		if has_circulating_match:
			return

		var circulating_count := 0
		for p in authoritative_passengers.values():
			if p.get("state", "") == "CIRCULATING":
				circulating_count += 1

		var max_cap: int = level_data.oval_capacity if (level_data != null and "oval_capacity" in level_data and level_data.oval_capacity > 0) else 144
		var credits: int = maxi(max_cap - circulating_count, 0)
		var has_feeder_match := false
		var p_keys: Array = authoritative_passengers.keys()
		p_keys.sort()
		for pid in p_keys:
			var p = authoritative_passengers[pid]
			var st: String = String(p.get("state", ""))
			var col: String = String(p.get("color_id", ""))
			if st == "FEEDER" or st == "PENDING":
				if credits >= 1:
					credits -= 1
					if parked_color_needs.has(col):
						has_feeder_match = true
						break
				else:
					break

		if has_feeder_match:
			return

	# ALL conditions met: Parking full with docked buses, zero in-flight, zero matching front passengers -> LOSE
	_rea_jam_seen = true
	if track_snapshot_provider.is_valid() and is_inside_tree():
		if _rea_jam_since < 0:
			_rea_jam_since = Time.get_ticks_msec()
			_rea_jam_epoch += 1
			var epoch := _rea_jam_epoch
			var token := session_token
			get_tree().create_timer(REA_JAM_JUDGE_DELAY, false).timeout.connect(func():
				if epoch == _rea_jam_epoch and token == session_token and state == GameState.PLAYING:
					_check_terminal_states()
			)
			return
		if Time.get_ticks_msec() - _rea_jam_since < int(REA_JAM_JUDGE_DELAY * 1000.0) - 2:
			return
	_rea_jam_since = -1
	state = GameState.FAIL
	puzzle_failed.emit()
	level_failed.emit()
	return

func verify_passenger_conservation() -> Dictionary:
	var state_counts := {
		"PENDING": 0,
		"FEEDER": 0,
		"CIRCULATING": 0,
		"BOARDING_RESERVED": 0,
		"BOARDED": 0
	}
	var by_color_state := {}
	var seen_ids := {}
	var duplicate_ids := []
	var missing_ids := []
	var group_errors := []
	var reservation_errors := []
	var vehicle_errors := []
	var occupancy_errors := []

	var expected_total := 0
	if queue != null:
		for g in queue.get_all_groups():
			expected_total += g.initial_count

	for pid in authoritative_passengers.keys():
		var p = authoritative_passengers[pid]
		if seen_ids.has(pid):
			duplicate_ids.append(pid)
		seen_ids[pid] = true

		var st: String = String(p.get("state", "UNKNOWN"))
		if state_counts.has(st):
			state_counts[st] += 1
		else:
			state_counts[st] = 1

		var c: String = String(p.get("color_id", ""))
		if not by_color_state.has(c):
			by_color_state[c] = {"PENDING": 0, "FEEDER": 0, "CIRCULATING": 0, "BOARDING_RESERVED": 0, "BOARDED": 0}
		if by_color_state[c].has(st):
			by_color_state[c][st] += 1

		# Invariant: No passenger may be represented as boarded in one system and circulating/reserved in another
		if st == "BOARDED" and boarding_reservations.has(pid):
			reservation_errors.append("Passenger %d is marked BOARDED but still has an active reservation!" % pid)
		elif st == "BOARDING_RESERVED" and not boarding_reservations.has(pid):
			reservation_errors.append("Passenger %d is marked BOARDING_RESERVED but has no reservation record!" % pid)
		elif (st == "CIRCULATING" or st == "FEEDER" or st == "PENDING") and boarding_reservations.has(pid):
			reservation_errors.append("Passenger %d is in state '%s' but has an active reservation record!" % [pid, st])

	for expected_id in expected_total:
		if not seen_ids.has(expected_id):
			missing_ids.append(expected_id)

	var total_accounted := 0
	for st in ["PENDING", "FEEDER", "CIRCULATING", "BOARDING_RESERVED", "BOARDED"]:
		total_accounted += state_counts.get(st, 0)

	var color_errors := []
	var group_accounting := []
	if queue != null:
		var initial_by_color := {}
		for g in queue.get_all_groups():
			initial_by_color[g.color_id] = initial_by_color.get(g.color_id, 0) + g.initial_count

		for c in initial_by_color.keys():
			var exp_c = initial_by_color[c]
			var act_c = 0
			if by_color_state.has(c):
				for st in by_color_state[c]:
					act_c += by_color_state[c][st]
			if exp_c != act_c:
				color_errors.append("Color '%s' demand mismatch: expected %d, got %d" % [c, exp_c, act_c])

		# Exact per-group initial, remaining and boarded counts
		var all_groups = queue.get_all_groups()
		for g_idx in all_groups.size():
			var g: PassengerGroupData = all_groups[g_idx]
			var auth_group_total := 0
			var auth_group_boarded := 0
			var auth_group_unboarded := 0
			for pid in authoritative_passengers.keys():
				var p = authoritative_passengers[pid]
				if int(p.get("group_id", -1)) == g_idx:
					auth_group_total += 1
					if p.get("color_id", "") != g.color_id:
						group_errors.append("Group %d passenger %d has color '%s' != group color '%s'" % [g_idx, pid, p.get("color_id", ""), g.color_id])
					if p.get("state", "") == "BOARDED":
						auth_group_boarded += 1
					else:
						auth_group_unboarded += 1

			var expected_boarded := g.initial_count - g.remaining_count
			if auth_group_total != g.initial_count:
				group_errors.append("Group %d total mismatch: authored initial %d != authoritative registered %d" % [g_idx, g.initial_count, auth_group_total])
			if auth_group_boarded != expected_boarded:
				group_errors.append("Group %d boarded mismatch: queue decrements %d != authoritative boarded %d" % [g_idx, expected_boarded, auth_group_boarded])
			if auth_group_unboarded != g.remaining_count:
				group_errors.append("Group %d remaining mismatch: queue remaining %d != authoritative unboarded %d" % [g_idx, g.remaining_count, auth_group_unboarded])

			group_accounting.append({
				"group_id": g_idx,
				"color_id": g.color_id,
				"initial_count": g.initial_count,
				"remaining_count": g.remaining_count,
				"queue_boarded": expected_boarded,
				"auth_boarded": auth_group_boarded,
				"auth_unboarded": auth_group_unboarded
			})

	# Active reservation ownership and vehicle pending seat counts
	for pid in boarding_reservations.keys():
		var res: BoardingReservation = boarding_reservations[pid]
		if not authoritative_passengers.has(pid):
			reservation_errors.append("Reservation references nonexistent passenger %d" % pid)
		elif authoritative_passengers[pid]["state"] != "BOARDING_RESERVED":
			reservation_errors.append("Passenger %d state is '%s', expected BOARDING_RESERVED" % [pid, authoritative_passengers[pid]["state"]])
		if not vehicles.has(res.vehicle_id):
			reservation_errors.append("Reservation references nonexistent vehicle %d" % res.vehicle_id)

	var total_bus_occupancy := 0
	for vid in vehicles.keys():
		var v: VehicleModel = vehicles[vid]
		total_bus_occupancy += v.passenger_occupancy
		var active_res_count := get_active_reservations_for_vehicle(vid)
		var sync_pending: int = int(pending_boarders.get(vid, 0))
		if active_res_count != sync_pending:
			vehicle_errors.append("Bus %d pending boarders mismatch: active_res=%d, sync_pending=%d" % [vid, active_res_count, sync_pending])
		if v.passenger_occupancy + active_res_count > v.capacity:
			vehicle_errors.append("Bus %d over capacity: occupancy %d + active %d > capacity %d" % [vid, v.passenger_occupancy, active_res_count, v.capacity])

	var total_boarded: int = int(state_counts.get("BOARDED", 0))
	if total_bus_occupancy != total_boarded:
		occupancy_errors.append("Aggregate bus occupancy (%d) != total boarded passengers (%d)" % [total_bus_occupancy, total_boarded])

	var ok := (total_accounted == expected_total) and duplicate_ids.is_empty() and missing_ids.is_empty() and color_errors.is_empty() and group_errors.is_empty() and reservation_errors.is_empty() and vehicle_errors.is_empty() and occupancy_errors.is_empty()
	return {
		"ok": ok,
		"total": total_accounted,
		"expected_total": expected_total,
		"state_counts": state_counts,
		"duplicate_ids": duplicate_ids,
		"missing_ids": missing_ids,
		"color_errors": color_errors,
		"group_errors": group_errors,
		"group_accounting": group_accounting,
		"reservation_errors": reservation_errors,
		"vehicle_errors": vehicle_errors,
		"occupancy_errors": occupancy_errors
	}

var _last_accounting_audit_ms: int = -1000
func _debug_passenger_accounting() -> void:
	if not OS.is_debug_build():
		return
	var now:=Time.get_ticks_msec()
	if now-_last_accounting_audit_ms<250:return
	_last_accounting_audit_ms=now

	var cons := verify_passenger_conservation()
	assert(cons["ok"], "QA FAIL: Strict passenger conservation violated! " + str(cons))
		
	var initial_by_color := {}
	var remaining_by_color := {}
	var boarded_by_color := {}
	var capacity_by_color := {}
	
	for g in queue.get_all_groups():
		initial_by_color[g.color_id] = initial_by_color.get(g.color_id, 0) + g.initial_count
		remaining_by_color[g.color_id] = remaining_by_color.get(g.color_id, 0) + g.remaining_count
		
	for vid in vehicles:
		var v = vehicles[vid]
		capacity_by_color[v.color_id] = capacity_by_color.get(v.color_id, 0) + v.capacity
		boarded_by_color[v.color_id] = boarded_by_color.get(v.color_id, 0) + v.passenger_occupancy
		# Assertion: Vehicle never exceeds capacity
		assert(v.passenger_occupancy <= v.capacity, "QA FAIL: Vehicle %d exceeded capacity!" % v.id)
		
	# print("\n[QA] --- PASSENGER ACCOUNTING REPORT ---")
	for c in initial_by_color.keys():
		var init = initial_by_color[c]
		var rem = remaining_by_color[c]
		var board = boarded_by_color.get(c, 0)
		var cap = capacity_by_color.get(c, 0)
		# print("[QA] %s: Initial=%d | Boarded=%d | Remaining=%d | BusCapacity=%d" % [c, init, board, rem, cap])
		# Assertion: Conservation of passengers
		assert(init == board + rem, "QA FAIL: Passenger conservation violated for %s! Init(%d) != Boarded(%d) + Rem(%d)" % [c, init, board, rem])
	# print("[QA] -----------------------------------\n")
