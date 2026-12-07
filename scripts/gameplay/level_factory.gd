extends RefCounted
class_name CarJamLevelFactory

## Factory to create and save the production-quality configurations for Levels 1 to 6.
## Strict color progression across the 6 playable levels:
##   Level 1: Red, Blue, Yellow (3 colors)
##   Level 2: + Green (4 colors)
##   Level 3: + Orange (5 colors)
##   Level 4: + Purple (6 colors)
##   Level 5: + Pink (7 colors)
##   Level 6: + Brown (8 colors - all 8 colors!)

## Randomly shuffle bus anchor positions, orientations, and escape directions
## within the board grid while preserving each bus's id, code, color_id,
## capacity, and mystery flag.
## Guarantees:
##   1. Zero out-of-bounds or overlapping footprints (even on 100%-full 6x6 grids).
##   2. 100% board peelability (zero blocking cycles; constructed via reverse peeling).
##   3. Full gameplay solvability under the level's unlocked parking bays and
##      passenger queue order (checked via fast search before committing).
static func randomize_bus_positions(lvl: CarJamLevelData, seed_val: int = -1) -> bool:
	if lvl == null or lvl.vehicles.is_empty():
		return false

	# Only shuffle standard 2-cell bus levels; leave non-2-cell layouts untouched
	for v in lvl.vehicles:
		if v.footprint.size() != 2:
			return false

	var rng := RandomNumberGenerator.new()
	if seed_val >= 0:
		rng.seed = seed_val
	else:
		rng.randomize()

	var bw: int = lvl.board_size.x
	var bh: int = lvl.board_size.y
	var n: int = lvl.vehicles.size()
	if n * 2 > bw * bh:
		return false

	var unlocked_bays: int = maxi(1, lvl.unlocked_slot_ids.size())
	var target_colors: Array[String] = []
	for v in lvl.vehicles:
		target_colors.append(v.color_id)

	var p_order: Array[Dictionary] = _build_effective_passenger_waves(lvl)

	for _layout_try in range(25):
		var dominoes: Array = _generate_random_dominoes(bw, bh, n, rng)
		if dominoes.size() != n:
			continue
		var peel: Array = _assign_peelable_directions(bw, bh, dominoes, rng)
		if peel.size() != n:
			continue

		# Skip trivial layout where everything escapes immediately on turn 0 if we can mix blocking lightly
		# (Still totally valid either way, peel has all N buses.)
		var loop_slots_cap := _get_level_loop_slots(lvl.level_id)
		var assigned_colors: Array[String] = _find_solvable_color_assignment(
			bw, bh, peel, target_colors, p_order, unlocked_bays, loop_slots_cap, rng
		)
		if assigned_colors.is_empty():
			continue

		# Match each level vehicle cleanly to a slot of its exact color_id (preserving id/code/capacity/is_mystery)
		var slot_used: Array[bool] = []
		slot_used.resize(n)
		slot_used.fill(false)

		var matched := true
		var planned: Array[Dictionary] = []
		for v in lvl.vehicles:
			var found_idx := -1
			for si in range(n):
				if not slot_used[si] and assigned_colors[si] == v.color_id:
					found_idx = si
					slot_used[si] = true
					break
			if found_idx == -1:
				matched = false
				break
			planned.append({"v": v, "slot": peel[found_idx]})

		if not matched:
			continue

		for item in planned:
			var veh: CarJamVehicleData = item["v"]
			var sl: Dictionary = item["slot"]
			var pos: Vector2i = sl["anchor"]
			var dir: int = sl["dir"]
			var fp: Array[Vector2i] = sl["fp"]
			veh.anchor = pos
			veh.initial_anchor = pos
			veh.direction = dir
			veh.footprint = fp.duplicate()
		return true

	return false

static func _randomize_bus_positions(lvl: CarJamLevelData) -> void:
	randomize_bus_positions(lvl, -1)

static func _generate_random_dominoes(bw: int, bh: int, n: int, rng: RandomNumberGenerator) -> Array:
	var grid: Array = []
	grid.resize(bh)
	for y in range(bh):
		var row: Array = []
		row.resize(bw)
		row.fill(-1)
		grid[y] = row

	var result: Array = []
	if n * 2 == bw * bh:
		# Exact full tiling (e.g., 18 dominoes in 6x6 for Levels 5 & 6):
		# Warnsdorff backtracking guarantees fast success without dead-end 1x1 islands.
		if _tile_full_backtrack(grid, bw, bh, 0, n, result, rng):
			return result
		return []

	# Sparse/medium grids (L1-L4): random positions with balanced H/V orientation mix
	for _attempt in range(80):
		for y in range(bh):
			grid[y].fill(-1)
		result.clear()
		var ok := true
		for idx in range(n):
			var h_cands: Array[Vector2i] = []
			var v_cands: Array[Vector2i] = []
			for y in range(bh):
				for x in range(bw):
					if grid[y][x] != -1:
						continue
					if x + 1 < bw and grid[y][x + 1] == -1:
						h_cands.append(Vector2i(x, y))
					if y + 1 < bh and grid[y + 1][x] == -1:
						v_cands.append(Vector2i(x, y))
			if h_cands.is_empty() and v_cands.is_empty():
				ok = false
				break
			var use_horiz := false
			if not h_cands.is_empty() and not v_cands.is_empty():
				use_horiz = (rng.randf() < 0.5)
			else:
				use_horiz = not h_cands.is_empty()

			var pos: Vector2i
			var cell2: Vector2i
			var horiz := use_horiz
			if horiz:
				pos = h_cands[rng.randi() % h_cands.size()]
				cell2 = Vector2i(pos.x + 1, pos.y)
			else:
				pos = v_cands[rng.randi() % v_cands.size()]
				cell2 = Vector2i(pos.x, pos.y + 1)

			grid[pos.y][pos.x] = idx
			grid[cell2.y][cell2.x] = idx
			result.append({"id": idx, "anchor": pos, "horiz": horiz})
		if ok:
			return result
	return []

static func _tile_full_backtrack(grid: Array, bw: int, bh: int, idx: int, total_n: int, out: Array, rng: RandomNumberGenerator, budget: Array = [400]) -> bool:
	if idx >= total_n:
		return true
	if budget[0] <= 0:
		return false
	budget[0] -= 1

	# Pick an unoccupied cell with fewest free orthogonal neighbors (Warnsdorff heuristic)
	var best_cell := Vector2i(-1, -1)
	var best_deg := 99
	var ties: Array[Vector2i] = []
	for y in range(bh):
		for x in range(bw):
			if grid[y][x] != -1:
				continue
			var deg := 0
			if x > 0 and grid[y][x - 1] == -1: deg += 1
			if x + 1 < bw and grid[y][x + 1] == -1: deg += 1
			if y > 0 and grid[y - 1][x] == -1: deg += 1
			if y + 1 < bh and grid[y + 1][x] == -1: deg += 1
			if deg == 0:
				return false  # Isolated 1x1 hole -> prune immediately
			if deg < best_deg:
				best_deg = deg
				ties = [Vector2i(x, y)]
			elif deg == best_deg:
				ties.append(Vector2i(x, y))

	if ties.is_empty():
		return false
	best_cell = ties[rng.randi() % ties.size()]

	var options: Array[Dictionary] = []
	var bx := best_cell.x
	var by := best_cell.y
	if bx > 0 and grid[by][bx - 1] == -1:
		options.append({"anchor": Vector2i(bx - 1, by), "c2": best_cell, "horiz": true})
	if bx + 1 < bw and grid[by][bx + 1] == -1:
		options.append({"anchor": best_cell, "c2": Vector2i(bx + 1, by), "horiz": true})
	if by > 0 and grid[by - 1][bx] == -1:
		options.append({"anchor": Vector2i(bx, by - 1), "c2": best_cell, "horiz": false})
	if by + 1 < bh and grid[by + 1][bx] == -1:
		options.append({"anchor": best_cell, "c2": Vector2i(bx, by + 1), "horiz": false})

	for i in range(options.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var tmp := options[i]
		options[i] = options[j]
		options[j] = tmp

	for opt in options:
		var a: Vector2i = opt["anchor"]
		var c2: Vector2i = opt["c2"] if opt["anchor"] == best_cell else a
		var d2: Vector2i = Vector2i(a.x + 1, a.y) if opt["horiz"] else Vector2i(a.x, a.y + 1)
		grid[a.y][a.x] = idx
		grid[d2.y][d2.x] = idx
		out.append({"id": idx, "anchor": a, "horiz": opt["horiz"]})
		if _tile_full_backtrack(grid, bw, bh, idx + 1, total_n, out, rng, budget):
			return true
		out.pop_back()
		grid[a.y][a.x] = -1
		grid[d2.y][d2.x] = -1
	return false

static func _assign_peelable_directions(bw: int, bh: int, dominoes: Array, rng: RandomNumberGenerator) -> Array:
	var n := dominoes.size()
	var grid: Array = []
	grid.resize(bh)
	for y in range(bh):
		var row: Array = []
		row.resize(bw)
		row.fill(-1)
		grid[y] = row

	for d in dominoes:
		var a: Vector2i = d["anchor"]
		var b: Vector2i = Vector2i(a.x + 1, a.y) if d["horiz"] else Vector2i(a.x, a.y + 1)
		grid[a.y][a.x] = d["id"]
		grid[b.y][b.x] = d["id"]

	var active: Array[bool] = []
	active.resize(n)
	active.fill(true)

	var assigned: Array = []
	assigned.resize(n)

	for _step in range(n):
		var candidates: Array[Dictionary] = []
		for d in dominoes:
			var did: int = d["id"]
			if not active[did]:
				continue
			var a: Vector2i = d["anchor"]
			if d["horiz"]:
				# Try LEFT
				var clear_l := true
				for x in range(a.x - 1, -1, -1):
					if grid[a.y][x] != -1:
						clear_l = false
						break
				if clear_l:
					candidates.append({"id": did, "dir": CarJamVehicleData.Direction.LEFT})
				# Try RIGHT
				var clear_r := true
				for x in range(a.x + 2, bw):
					if grid[a.y][x] != -1:
						clear_r = false
						break
				if clear_r:
					candidates.append({"id": did, "dir": CarJamVehicleData.Direction.RIGHT})
			else:
				# Try UP
				var clear_u := true
				for y in range(a.y - 1, -1, -1):
					if grid[y][a.x] != -1:
						clear_u = false
						break
				if clear_u:
					candidates.append({"id": did, "dir": CarJamVehicleData.Direction.UP})
				# Try DOWN
				var clear_d := true
				for y in range(a.y + 2, bh):
					if grid[y][a.x] != -1:
						clear_d = false
						break
				if clear_d:
					candidates.append({"id": did, "dir": CarJamVehicleData.Direction.DOWN})

		if candidates.is_empty():
			return []  # Should never happen for valid 2x1/1x2 tilings

		var pick: Dictionary = candidates[rng.randi() % candidates.size()]
		var pid: int = pick["id"]
		var dom: Dictionary = dominoes[pid]
		var a: Vector2i = dom["anchor"]
		var b: Vector2i = Vector2i(a.x + 1, a.y) if dom["horiz"] else Vector2i(a.x, a.y + 1)
		grid[a.y][a.x] = -1
		grid[b.y][b.x] = -1
		active[pid] = false

		var fp: Array[Vector2i]
		if dom["horiz"]:
			fp = [Vector2i(0, 0), Vector2i(1, 0)]
		else:
			fp = [Vector2i(0, 0), Vector2i(0, 1)]
		assigned[pid] = {
			"id": pid,
			"anchor": a,
			"dir": pick["dir"],
			"fp": fp,
		}

	return assigned

static func _get_level_loop_slots(lvl_id: int) -> int:
	return TrackShapeDefinition.create_for_level(lvl_id).total_loop_slots


## Builds arrival waves of passenger colors accounting for Left-then-Right dual feeders.
static func _build_effective_passenger_waves(lvl: CarJamLevelData) -> Array[Dictionary]:
	var lvl_id := lvl.level_id
	var loop_slots := _get_level_loop_slots(lvl_id)

	var seq: Array[String] = []
	for g in lvl.passenger_groups:
		for _k in range(g.initial_count):
			seq.append(g.color_id)

	# Group into 4-lane rows
	var rows: Array[String] = []
	for i in range(0, seq.size(), 4):
		rows.append(seq[i])

	var effective_rows: Array[String] = []
	if lvl_id == 2 or lvl_id >= 4:
		var left_rows: Array[String] = []
		var right_rows: Array[String] = []
		for r in range(rows.size()):
			if r % 2 == 0: left_rows.append(rows[r])
			else: right_rows.append(rows[r])
		var init_l_target := int(ceil(float(loop_slots) * 0.6))
		var layout_id := lvl_id if lvl_id <= 6 else (5 if lvl_id % 2 == 1 else 6)
		match layout_id:
			2: init_l_target = 21
			4: init_l_target = 13
			5: init_l_target = 15
			6: init_l_target = 17
		var init_l := mini(left_rows.size(), init_l_target)
		var init_r := mini(right_rows.size(), loop_slots - init_l)
		for i in range(maxi(init_l, init_r)):
			if i < init_l: effective_rows.append(left_rows[i])
			if i < init_r: effective_rows.append(right_rows[i])
		for i in range(init_l, left_rows.size()):
			effective_rows.append(left_rows[i])
		for i in range(init_r, right_rows.size()):
			effective_rows.append(right_rows[i])
	else:
		effective_rows = rows

	var waves: Array[Dictionary] = []
	for c in effective_rows:
		waves.append({"color": c, "count": 4})
	return waves

static func _find_solvable_color_assignment(
	bw: int,
	bh: int,
	slots: Array,
	target_colors: Array[String],
	p_waves: Array[Dictionary],
	unlocked_bays: int,
	loop_slots_cap: int,
	rng: RandomNumberGenerator
) -> Array[String]:
	var n := slots.size()
	var loop_rows := mini(loop_slots_cap, p_waves.size())

	# Compute peel layer depth (minimum unblocking depth) for each bus slot
	var depth := _compute_slot_peel_depths(bw, bh, slots)

	# Build sorted wave-preference score per color (average earliest appearance)
	var first_idx: Dictionary = {}
	for i in range(p_waves.size()):
		var c: String = p_waves[i]["color"]
		if not first_idx.has(c):
			first_idx[c] = i

	for attempt in range(40):
		var colors_cand: Array[String] = target_colors.duplicate()
		if attempt < 25:
			# Uniformly random shuffle on first 25 attempts so placement feels 100% unpredictable
			for i in range(n - 1, 0, -1):
				var j := rng.randi() % (i + 1)
				var tmp := colors_cand[i]
				colors_cand[i] = colors_cand[j]
				colors_cand[j] = tmp
		else:
			# Fallback biased ordering: pair earlier-appearing passenger colors with shallower depth slots + noise
			var slot_order: Array[int] = []
			for i in range(n): slot_order.append(i)
			slot_order.sort_custom(func(a: int, b: int) -> bool:
				return depth[a] + rng.randi_range(0, 2) < depth[b] + rng.randi_range(0, 2)
			)
			colors_cand.sort_custom(func(a: String, b: String) -> bool:
				return int(first_idx.get(a, 999)) + rng.randi_range(0, 8) < int(first_idx.get(b, 999)) + rng.randi_range(0, 8)
			)
			var mapped: Array[String] = []
			mapped.resize(n)
			for i in range(n):
				mapped[slot_order[i]] = colors_cand[i]
			colors_cand = mapped

		if _is_assignment_solvable(bw, bh, slots, colors_cand, p_waves, unlocked_bays, loop_rows):
			return colors_cand

	return []

static func _compute_slot_peel_depths(bw: int, bh: int, slots: Array) -> Array[int]:
	var n := slots.size()
	var depths: Array[int] = []
	depths.resize(n)
	depths.fill(0)
	var grid: Array = []
	grid.resize(bh)
	for y in range(bh):
		var row: Array = []
		row.resize(bw)
		row.fill(-1)
		grid[y] = row
	for s in slots:
		for off in s["fp"]:
			var c: Vector2i = s["anchor"] + off
			grid[c.y][c.x] = s["id"]
	var rem := n
	var cur_d := 0
	var done: Array[bool] = []
	done.resize(n)
	done.fill(false)
	while rem > 0 and cur_d <= n:
		var layer: Array[int] = []
		for i in range(n):
			if not done[i] and _can_slot_escape_grid(bw, bh, grid, slots[i]):
				layer.append(i)
		if layer.is_empty():
			break
		for i in layer:
			depths[i] = cur_d
			done[i] = true
			rem -= 1
			for off in slots[i]["fp"]:
				var c: Vector2i = slots[i]["anchor"] + off
				grid[c.y][c.x] = -1
		cur_d += 1
	return depths

static func _can_slot_escape_grid(bw: int, bh: int, grid: Array, slot: Dictionary) -> bool:
	var d := CarJamVehicleData.dir_to_vector(slot["dir"])
	var step := 1
	var max_s := maxi(bw, bh) + 2
	while step <= max_s:
		var any_in := false
		for off in slot["fp"]:
			var c: Vector2i = slot["anchor"] + off + d * step
			if c.x >= 0 and c.y >= 0 and c.x < bw and c.y < bh:
				any_in = true
				var occ: int = grid[c.y][c.x]
				if occ != -1 and occ != slot["id"]:
					return false
		if not any_in:
			return true
		step += 1
	return false

static func _is_assignment_solvable(
	bw: int,
	bh: int,
	slots: Array,
	colors: Array[String],
	p_waves: Array[Dictionary],
	unlocked_bays: int,
	loop_rows: int
) -> bool:
	var n := slots.size()
	var init_grid: Array = []
	init_grid.resize(bh)
	for y in range(bh):
		var row: Array = []
		row.resize(bw)
		row.fill(-1)
		init_grid[y] = row
	for s in slots:
		for off in s["fp"]:
			var c: Vector2i = s["anchor"] + off
			init_grid[c.y][c.x] = s["id"]

	# Fast DFS with memoization over (on_board_mask, parked_state)
	var visited: Dictionary = {}
	var nodes := [0]
	var init_oval: Dictionary = {}
	var f_idx := mini(loop_rows, p_waves.size())
	for i in range(f_idx):
		var wc: String = p_waves[i]["color"]
		init_oval[wc] = init_oval.get(wc, 0) + int(p_waves[i]["count"])

	var parked_rem: Dictionary = {}  # slot_id -> remaining seats
	var mask: int = (1 << n) - 1
	return _dfs_solve(bw, bh, slots, colors, p_waves, unlocked_bays, init_grid, mask, parked_rem, init_oval, f_idx, visited, nodes)

static func _dfs_solve(
	bw: int, bh: int, slots: Array, colors: Array[String],
	p_waves: Array[Dictionary], unlocked_bays: int,
	grid: Array, on_board_mask: int, parked_rem: Dictionary,
	oval_counts: Dictionary, f_idx: int,
	visited: Dictionary, nodes: Array
) -> bool:
	# Advance greedy boarding & departure
	var local_parked := parked_rem.duplicate()
	var local_oval := oval_counts.duplicate()
	var local_f := f_idx
	var progressed := true
	while progressed:
		progressed = false
		var to_remove: Array[int] = []
		for sid in local_parked.keys():
			var c: String = colors[sid]
			var avail := int(local_oval.get(c, 0))
			if avail > 0 and local_parked[sid] > 0:
				var take := mini(avail, int(local_parked[sid]))
				local_parked[sid] -= take
				local_oval[c] -= take
				progressed = true
				var rows_freed := int(take / 4)
				for _r in range(rows_freed):
					if local_f < p_waves.size():
						var wc: String = p_waves[local_f]["color"]
						local_oval[wc] = local_oval.get(wc, 0) + int(p_waves[local_f]["count"])
						local_f += 1
			if local_parked[sid] <= 0:
				to_remove.append(sid)
		for sid in to_remove:
			local_parked.erase(sid)

	if on_board_mask == 0 and local_parked.is_empty():
		return true
	if local_parked.size() >= unlocked_bays:
		return false
	if nodes[0] >= 500:
		return false
	nodes[0] += 1

	var p_keys := local_parked.keys()
	p_keys.sort()
	var key := "%d|%s" % [on_board_mask, str(p_keys)]
	if visited.has(key):
		return false
	visited[key] = true

	# Order moves: buses whose color is currently available on oval FIRST!
	var ready_moves: Array[int] = []
	var other_moves: Array[int] = []
	for i in range(slots.size()):
		if (on_board_mask & (1 << i)) == 0:
			continue
		if _can_slot_escape_grid(bw, bh, grid, slots[i]):
			if int(local_oval.get(colors[i], 0)) > 0:
				ready_moves.append(i)
			else:
				other_moves.append(i)

	for sid in ready_moves + other_moves:
		# Remove bus sid
		for off in slots[sid]["fp"]:
			var c: Vector2i = slots[sid]["anchor"] + off
			grid[c.y][c.x] = -1
		var next_parked := local_parked.duplicate()
		next_parked[sid] = 40
		if _dfs_solve(bw, bh, slots, colors, p_waves, unlocked_bays, grid, on_board_mask & ~(1 << sid), next_parked, local_oval, local_f, visited, nodes):
			return true
		for off in slots[sid]["fp"]:
			var c: Vector2i = slots[sid]["anchor"] + off
			grid[c.y][c.x] = sid

	return false

# Campaign resources are authoritative; do not regenerate legacy 40-seat layouts.
static func _load_campaign_level(id: int) -> CarJamLevelData:
	var resource := load("res://levels/level_%03d.tres" % id) as CarJamLevelData
	return resource.clone() if resource != null else null

static func create_level_1() -> CarJamLevelData:
	return _load_campaign_level(1)

static func create_level_1_with_mystery(mystery_ids: Array[int] = [1]) -> CarJamLevelData:
	var lvl := _load_campaign_level(1)
	if lvl != null:
		for v in lvl.vehicles:
			v.is_mystery = mystery_ids.has(v.id)
	return lvl

static func create_level_2() -> CarJamLevelData:
	return _load_campaign_level(2)

static func create_level_3() -> CarJamLevelData:
	return _load_campaign_level(3)

static func create_level_4() -> CarJamLevelData:
	return _load_campaign_level(4)

static func create_level_5() -> CarJamLevelData:
	return _load_campaign_level(5)

static func create_level_6() -> CarJamLevelData:
	return _load_campaign_level(6)
