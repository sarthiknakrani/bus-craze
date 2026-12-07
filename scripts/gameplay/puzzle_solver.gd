extends RefCounted
class_name CarJamPuzzleSolver

## Deterministic state-space solver (BFS) for Car Jam puzzle levels.
## Operates purely on authoritative models independently of graphics/tweens.
## Accurately models real gameplay rules:
##  1. Board swept-escape collision corridors.
##  2. Authoritative unlocked parking slots (defaulting to slots 1, 2, 3 via CarJamParkingManager).
##  3. Active circular oval passenger capacity (144 = 36 slots * 4 lanes) and separate waiting feeder queue.
##  4. Continuous oval circulation boarding with capacity-driven feeder admission.
##  5. Atomic slot transitions (FREE -> RESERVED -> OCCUPIED -> DEPARTING -> FREE).
##  6. Win & deadlock terminal states without false failures.

const OVAL_CAPACITY: int = 144

class SimVehicle:
	var id: int
	var code: String
	var color_id: String
	var capacity: int
	var occupancy: int
	var anchor: Vector2i
	var footprint: Array[Vector2i]
	var direction: int
	var state: int # 0: ON_BOARD, 1: PARKED, 2: COMPLETED
	var slot_id: int = -1

	func clone() -> SimVehicle:
		var v := SimVehicle.new()
		v.id = id
		v.code = code
		v.color_id = color_id
		v.capacity = capacity
		v.occupancy = occupancy
		v.anchor = anchor
		v.footprint = footprint.duplicate()
		v.direction = direction
		v.state = state
		v.slot_id = slot_id
		return v

	func remaining_capacity() -> int:
		return maxi(0, capacity - occupancy)

class SimState:
	var size: Vector2i
	var grid: Array = [] # [y][x] -> vehicle_id
	var vehicles: Dictionary = {} # id -> SimVehicle
	var slots: Array = [] # slot_idx -> vehicle_id (-1 for empty)
	var unlocked_slots: Array[int] = [] # list of usable slot indices
	var passenger_seq: Array[String] = [] # full ordered passenger sequence
	var feeder_index: int = 0 # index in passenger_seq of next waiting feeder passenger
	var oval_counts: Dictionary = {} # color_id -> count currently circulating on oval
	var oval_capacity: int = OVAL_CAPACITY
	var history: Array[int] = []

	var is_dual_track: bool = false
	var track_seqs: Array = [[], []]
	var track_feeder_indices: Array[int] = [0, 0]
	var track_oval_counts: Array[Dictionary] = [{}, {}]

	func clone() -> SimState:
		var s := SimState.new()
		s.size = size
		s.grid = []
		for row in grid:
			s.grid.append(row.duplicate())
		for vid in vehicles:
			s.vehicles[vid] = vehicles[vid].clone()
		s.slots = slots.duplicate()
		s.unlocked_slots = unlocked_slots.duplicate()
		s.passenger_seq = passenger_seq
		s.feeder_index = feeder_index
		s.oval_counts = oval_counts.duplicate()
		s.oval_capacity = oval_capacity
		s.history = history.duplicate()
		s.is_dual_track = is_dual_track
		s.track_seqs = track_seqs
		s.track_feeder_indices = track_feeder_indices.duplicate()
		s.track_oval_counts = [track_oval_counts[0].duplicate(), track_oval_counts[1].duplicate()]
		return s

	func get_hash_key() -> String:
		var parts: Array[String] = []
		# 1. On-board vehicles
		var board_v: Array[int] = []
		for vid in vehicles:
			if vehicles[vid].state == 0:
				board_v.append(vid)
		board_v.sort()
		parts.append("B:" + ",".join(board_v))

		# 2. Unlocked Parking slots
		var p_str := "P:"
		for slot_idx in unlocked_slots:
			var vid: int = slots[slot_idx]
			if vid != -1:
				var v: SimVehicle = vehicles[vid]
				p_str += "%d(%s,%d)/" % [slot_idx, v.color_id, v.occupancy]
			else:
				p_str += "%d(.)/" % slot_idx
		parts.append(p_str)

		# 3. Oval counts & feeder index
		var o_parts: Array[String] = []
		var sorted_colors = oval_counts.keys()
		sorted_colors.sort()
		for c in sorted_colors:
			if oval_counts[c] > 0:
				o_parts.append("%s:%d" % [c, oval_counts[c]])
		parts.append("O:" + ",".join(o_parts) + "#F:%d" % feeder_index)
		if is_dual_track:
			parts.append("F0:%d#F1:%d" % [track_feeder_indices[0], track_feeder_indices[1]])
		return "|".join(parts)

	func is_goal() -> bool:
		for vid in vehicles:
			if vehicles[vid].state != 2: # COMPLETED
				return false
		return true

	func find_free_slot() -> int:
		for slot_idx in unlocked_slots:
			if slots[slot_idx] == -1:
				return slot_idx
		return -1

	func can_vehicle_escape(v: SimVehicle) -> bool:
		if v.state != 0:
			return false
		var d := CarJamVehicleData.dir_to_vector(v.direction)
		var step := 1
		var max_steps: int = maxi(size.x, size.y) + 4
		while step <= max_steps:
			var any_in_bounds := false
			for offset in v.footprint:
				var c := v.anchor + offset + (d * step)
				if c.x >= 0 and c.y >= 0 and c.x < size.x and c.y < size.y:
					any_in_bounds = true
					var occ: int = grid[c.y][c.x]
					if occ != -1 and occ != v.id:
						return false
			if not any_in_bounds:
				return true
			step += 1
		return false

	## Real continuous circulation boarding + capacity-driven feeder admission
	func run_boarding() -> void:
		var progress := true
		while progress:
			progress = false
			for slot_idx in unlocked_slots:
				var vid: int = slots[slot_idx]
				if vid == -1:
					continue
				var v: SimVehicle = vehicles[vid]
				if is_dual_track:
					var total_avail: int = int(track_oval_counts[0].get(v.color_id, 0)) + int(track_oval_counts[1].get(v.color_id, 0))
					if v.remaining_capacity() > 0 and total_avail > 0:
						var needed: int = v.remaining_capacity()
						var take: int = mini(total_avail, needed)
						v.occupancy += take
						progress = true
						var rem_take = take
						for t_idx in 2:
							var on_t: int = int(track_oval_counts[t_idx].get(v.color_id, 0))
							var from_t: int = mini(on_t, rem_take)
							if from_t > 0:
								track_oval_counts[t_idx][v.color_id] -= from_t
								rem_take -= from_t
								for k in from_t:
									if track_feeder_indices[t_idx] < track_seqs[t_idx].size():
										var in_col: String = track_seqs[t_idx][track_feeder_indices[t_idx]]
										track_feeder_indices[t_idx] += 1
										track_oval_counts[t_idx][in_col] = track_oval_counts[t_idx].get(in_col, 0) + 1
							if rem_take <= 0:
								break
						oval_counts.clear()
						for c in track_oval_counts[0]: oval_counts[c] = oval_counts.get(c, 0) + track_oval_counts[0][c]
						for c in track_oval_counts[1]: oval_counts[c] = oval_counts.get(c, 0) + track_oval_counts[1][c]
						if v.occupancy >= v.capacity:
							v.state = 2 # COMPLETED
							slots[slot_idx] = -1
						break
				else:
					if v.remaining_capacity() > 0 and oval_counts.get(v.color_id, 0) > 0:
						var available_on_oval: int = oval_counts[v.color_id]
						var needed: int = v.remaining_capacity()
						var count: int = mini(available_on_oval, needed)

						v.occupancy += count
						oval_counts[v.color_id] -= count
						progress = true

						# For each boarded passenger, one enters from feeder to oval
						for k in count:
							if feeder_index < passenger_seq.size():
								var incoming_col: String = passenger_seq[feeder_index]
								feeder_index += 1
								oval_counts[incoming_col] = oval_counts.get(incoming_col, 0) + 1

						# If full, the bus completes and departs off-screen, freeing the slot!
						if v.occupancy >= v.capacity:
							v.state = 2 # COMPLETED
							slots[slot_idx] = -1

						break # Scan from beginning to enforce deterministic slot priority

## Solve the actual initialized runtime queue. Use after entrance fill and
## before dispatch, since the mobile dual-feeder fill can differ from the
## resource's nominal colour sequence. This is a logical search, not a
## substitute for physical route validation.
static func solve_runtime(lvl: CarJamLevelData, snapshot: Dictionary, max_iterations: int = 50000, unlocked: Array[int] = []) -> Dictionary:
	if lvl == null or snapshot.get("entrance_active", false):
		return {"solvable": false, "moves": [], "reason": "Wait for initial entrance fill"}
	var copy := lvl.clone()
	copy.passenger_groups.clear()
	var rows: Array = snapshot.get("circulating_rows", [])
	var waiting: Array = snapshot.get("feeder_rows", []) + snapshot.get("pending_rows", [])
	var all_rows := rows + waiting
	var initial_count := 0
	var last_color := ""
	var count := 0
	var gid := 0
	for i in all_rows.size():
		for person in all_rows[i].get("passengers", []):
			var color := String(person.get("color_id", ""))
			if color.is_empty():
				continue
			if i < rows.size():
				initial_count += 1
			if color != last_color and count > 0:
				copy.passenger_groups.append(PassengerGroupData.new(gid, last_color, count))
				gid += 1
				count = 0
			last_color = color
			count += 1
	if count > 0:
		copy.passenger_groups.append(PassengerGroupData.new(gid,last_color,count))
	if initial_count <= 0 or copy.get_total_demand_by_color() != copy.get_total_capacity_by_color():
		return {"solvable": false, "moves": [], "reason": "Snapshot is not an untouched, fully populated starting state"}
	copy.oval_capacity = initial_count
	return solve(copy,max_iterations,unlocked)


static func solve(lvl: CarJamLevelData, max_iterations: int = 50000, override_unlocked_slots: Array[int] = []) -> Dictionary:
	if lvl == null:
		return {"solvable": false, "moves": [], "iterations": 0, "reason": "Null level"}

	var init_state := SimState.new()
	init_state.size = lvl.board_size

	init_state.grid = []
	init_state.grid.resize(lvl.board_size.y)
	for y in lvl.board_size.y:
		var row: Array = []
		row.resize(lvl.board_size.x)
		row.fill(-1)
		init_state.grid[y] = row

	for vd in lvl.vehicles:
		var sv := SimVehicle.new()
		sv.id = vd.id
		sv.code = vd.code
		sv.color_id = vd.color_id
		sv.capacity = vd.capacity
		sv.occupancy = 0
		sv.anchor = vd.anchor
		sv.footprint = vd.footprint.duplicate()
		sv.direction = vd.direction
		sv.state = 0
		init_state.vehicles[sv.id] = sv
		for offset in sv.footprint:
			var c := sv.anchor + offset
			init_state.grid[c.y][c.x] = sv.id

	# Authoritative unlocked parking slots
	init_state.slots = []
	init_state.unlocked_slots = []
	var total_slot_count: int = maxi(lvl.parking_slots_count, 7)
	for i in total_slot_count:
		init_state.slots.append(-1)

	if not override_unlocked_slots.is_empty():
		init_state.unlocked_slots = override_unlocked_slots.duplicate()
	elif "unlocked_slot_ids" in lvl and not lvl.unlocked_slot_ids.is_empty():
		init_state.unlocked_slots = lvl.unlocked_slot_ids.duplicate()
	else:
		var pm := CarJamParkingManager.new()
		pm.setup(total_slot_count)
		for i in total_slot_count:
			var slot = pm.get_slot(i)
			if slot != null and slot.is_unlocked:
				init_state.unlocked_slots.append(i)

	# Flatten authoritative passenger sequence
	init_state.passenger_seq = []
	for g in lvl.passenger_groups:
		for k in g.initial_count:
			init_state.passenger_seq.append(String(g.color_id))

	# Initial oval population
	init_state.oval_capacity = lvl.oval_capacity if ("oval_capacity" in lvl and lvl.oval_capacity > 0) else OVAL_CAPACITY
	var init_oval_count = mini(init_state.passenger_seq.size(), init_state.oval_capacity)
	init_state.feeder_index = init_oval_count
	init_state.oval_counts = {}
	for i in init_oval_count:
		var c = init_state.passenger_seq[i]
		init_state.oval_counts[c] = init_state.oval_counts.get(c, 0) + 1

	# Initial boarding check
	init_state.run_boarding()

	if init_state.is_goal():
		return {
			"solvable": true,
			"moves": [],
			"iterations": 0,
			"unlocked_slots": init_state.unlocked_slots,
			"reason": "Initial goal"
		}

	# BFS Queue
	var queue: Array[SimState] = [init_state]
	var visited: Dictionary = {}
	visited[init_state.get_hash_key()] = true

	var iters := 0

	while not queue.is_empty() and iters < max_iterations:
		iters += 1
		var current: SimState = queue.pop_front()

		if current.is_goal():
			return {
				"solvable": true,
				"moves": current.history,
				"iterations": iters,
				"unlocked_slots": current.unlocked_slots,
				"reason": "Solved"
			}

		var free_slot := current.find_free_slot()
		if free_slot == -1:
			# Parking is full, cannot dispatch any vehicle from board
			continue

		# Explore each vehicle on board that can legally escape
		var escapable: Array[int] = []
		for vid in current.vehicles:
			var v: SimVehicle = current.vehicles[vid]
			if v.state == 0 and current.can_vehicle_escape(v):
				escapable.append(vid)

		# Prioritize vehicles matching circulating passengers on the oval
		escapable.sort_custom(func(a_id: int, b_id: int) -> bool:
			var a_v: SimVehicle = current.vehicles[a_id]
			var b_v: SimVehicle = current.vehicles[b_id]
			var a_match: int = int(current.oval_counts.get(a_v.color_id, 0))
			var b_match: int = int(current.oval_counts.get(b_v.color_id, 0))
			return a_match > b_match
		)

		for vid in escapable:
			var next_state := current.clone()
			var next_v: SimVehicle = next_state.vehicles[vid]

			# 1. Clear from grid
			for offset in next_v.footprint:
				var c := next_v.anchor + offset
				next_state.grid[c.y][c.x] = -1

			# 2. Park in free slot
			var slot_idx := next_state.find_free_slot()
			next_state.slots[slot_idx] = vid
			next_v.state = 1 # PARKED
			next_v.slot_id = slot_idx

			# 3. Process real circulation boarding
			next_state.run_boarding()

			# 4. Record move
			next_state.history.append(vid)

			var key := next_state.get_hash_key()
			if not visited.has(key):
				visited[key] = true
				if next_v.state == 2:
					queue.push_front(next_state)
				else:
					queue.push_back(next_state)

	return {
		"solvable": false,
		"moves": [],
		"iterations": iters,
		"unlocked_slots": init_state.unlocked_slots,
		"reason": "Exhausted search or iterations limit (%d)" % iters
	}
