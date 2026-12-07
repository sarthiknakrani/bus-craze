extends RefCounted
## Independent campaign prototype. No reference level data is read.
## Uses the existing board peel algorithm, then builds balanced queue waves
## from a legal escape witness. Does not activate the live campaign.

const Factory = preload("res://scripts/gameplay/level_factory.gd")
const Validator = preload("res://scripts/gameplay/level_validator.gd")
const Solver = preload("res://scripts/gameplay/puzzle_solver.gd")
const PALETTE := ["blue","orange","pink","cyan","purple","yellow","red","green","brown"]
# Runtime-supported candidates, pending exact initial badge confirmation by type.
const CAPACITIES := [16,24,40]
const LANES := 4
const TrackShape = preload("res://scripts/gameplay/track_shape_definition.gd")

# Reference-inspired progression: increasing baseline with recovery levels.
# The source enum is Normal/Hard/SupperHard; exact assignments are unknown.
# This independent cadence is deliberately not copied from reference layouts.
enum Difficulty { NORMAL, HARD, SUPER_HARD }
const DIFFICULTY_LABELS := ["Normal", "Hard", "Super Hard"]
const DIFFICULTY_CYCLE := [0, 0, 1, 0, 0, 1, 0, 1, 0, 2]
const RECOVERY_OFFSET := [-2, 0, 3, -2, 0, 3, -2, 3, -1, 6]

static func difficulty_for_level(level_id: int) -> int:
	if level_id <= 5:
		return Difficulty.NORMAL
	return DIFFICULTY_CYCLE[posmod(level_id - 6, DIFFICULTY_CYCLE.size())]

static func campaign_profile(level_id: int) -> Dictionary:
	var n := maxi(1, level_id)
	var tier := difficulty_for_level(n)
	var cycle_index := posmod(n - 6, DIFFICULTY_CYCLE.size())
	var growth := clampf(float(n - 6) / 90.0, 0.0, 1.0)
	var baseline := mini(22, 10 + int((n - 6) / 3.0))
	var count := n + 5 if n <= 5 else clampi(baseline + RECOVERY_OFFSET[cycle_index], 6, 28)
	var colors := mini(7, 3 + int((n - 1) / 12.0)) + tier
	var density := 0.48 + growth * 0.12 + float(tier) * 0.10
	if n <= 5:
		density = 0.48 + float(n - 1) * 0.015
	return {
		"difficulty": tier,
		"label": DIFFICULTY_LABELS[tier],
		"vehicle_count": count,
		"color_count": mini(colors, PALETTE.size()),
		"target_board_density": density,
		"wave_batch": tier + 1,
		"minimum_blocked_ratio": [0.0, 0.30, 0.45][tier],
		"maximum_blocked_ratio": [0.65, 0.85, 0.95][tier],
		"recovery": n > 6 and tier == Difficulty.NORMAL and difficulty_for_level(n - 1) != Difficulty.NORMAL,
	}

static func generate(level_id: int, seed_value: int, difficulty: int = -1) -> Dictionary:
	if level_id < 1 or difficulty < -1 or difficulty > 2:
		return {"ok": false, "reason": "Invalid generation input"}
	var automatic := difficulty == -1
	var profile := campaign_profile(level_id)
	if automatic:
		difficulty = int(profile.difficulty)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var count := clampi(6 + (level_id - 1) / 2 + difficulty * 4, 6, 28)
	var side := maxi(4, ceili(sqrt(float(count) * (2.8 - 0.25 * difficulty))))
	var color_count := mini(3 + difficulty + (level_id - 1) / 6, PALETTE.size())
	if automatic:
		count = int(profile.vehicle_count)
		color_count = int(profile.color_count)
		side = maxi(4, ceili(sqrt(2.0 * count / float(profile.target_board_density))))
	var colors: Array[String] = []
	for c in PALETTE:
		colors.append(c)
	for i in range(colors.size() - 1, 0, -1):
		var j := rng.randi_range(0,i)
		var t := colors[i]
		colors[i] = colors[j]
		colors[j] = t
	for attempt in range(32):
		var layout := Factory._generate_random_dominoes(side, side, count, rng)
		if layout.size() != count:
			continue
		var directions := Factory._assign_peelable_directions(side, side, layout, rng)
		if directions.size() != count:
			continue
		var lvl := CarJamLevelData.new()
		lvl.level_id = level_id
		lvl.rea_reconstructed = true # Retain authored independent waves and seeded board.
		lvl.title = "Level %d" % level_id
		lvl.board_size = Vector2i(side, side)
		lvl.parking_slots_count = 8
		lvl.unlocked_slot_ids = [1,2,3,4]
		lvl.plus_slot_ids = [5,6,7]
		lvl.ideal_moves = count
		# Prototype design range, not a recovered reference rule.
		var rows: int = TrackShape.create_for_level(level_id).total_loop_slots
		lvl.oval_capacity = rows * LANES
		var board := CarJamBoardModel.new()
		board.setup(lvl.board_size)
		var models: Array[VehicleModel] = []
		for i in count:
			var d: Dictionary = directions[i]
			var v := CarJamVehicleData.new()
			v.id = i + 1
			v.code = "proc_%d_%d" % [level_id,v.id]
			v.anchor = d.anchor
			v.initial_anchor = v.anchor
			v.direction = d.dir
			v.footprint.assign(d.fp)
			v.color_id = colors[i % color_count] if i < color_count else colors[rng.randi_range(0,color_count - 1)]
			v.capacity = CAPACITIES[i] if i < 3 else CAPACITIES[rng.randi_range(0,CAPACITIES.size()-1)]
			v.vehicle_type = "car" if v.capacity == 16 else "bus"
			lvl.vehicles.append(v)
			var model := VehicleModel.new()
			model.setup_from_data(v)
			if not board.place_vehicle(model):
				return {"ok": false,"reason":"Generated footprint collision"}
			models.append(model)
		var witness: Array[int] = []
		var initially_free := 0
		for v in models:
			if board.check_swept_escape(v).can_escape:
				initially_free += 1
		var blocked_ratio := 1.0 - float(initially_free) / float(count)
		if automatic and (blocked_ratio < float(profile.minimum_blocked_ratio) or blocked_ratio > float(profile.maximum_blocked_ratio)):
			continue
		while not models.is_empty():
			var available: Array[VehicleModel] = []
			for v in models:
				if board.check_swept_escape(v).can_escape:
					available.append(v)
			if available.is_empty():
				break
			var selected := available[rng.randi_range(0,available.size()-1)]
			witness.append(selected.id)
			board.remove_vehicle(selected.id)
			models.erase(selected)
		if witness.size() != count:
			continue
		# Construct passenger waves from the witness; split vehicle demand
		# into 4-person multiples. Interleave within batches of up to 3
		# vehicles so queue order is unique, not a copied source sequence.
		var batch_size := int(profile.wave_batch) if automatic else mini(3, difficulty + 1)
		var group_id := 0
		for start in range(0, count, batch_size):
			var pending: Array[Dictionary] = []
			for i in range(start, mini(start + batch_size, count)):
				var v := lvl.vehicles[witness[i]-1]
				pending.append({"color":v.color_id,"remaining":v.capacity})
			while not pending.is_empty():
				var index := rng.randi_range(0,pending.size()-1)
				var entry: Dictionary = pending[index]
				var take := mini(int(entry.remaining),4*rng.randi_range(1,3))
				lvl.passenger_groups.append(PassengerGroupData.new(group_id,entry.color,take))
				group_id += 1
				entry.remaining -= take
				if entry.remaining == 0:
					pending.remove_at(index)
		var valid := Validator.validate(lvl)
		if not valid.ok:
			continue
		var solved := Solver.solve(lvl, 30000)
		if solved.solvable:
			return {"ok":true,"level":lvl,"seed":seed_value,"difficulty":difficulty,"rows":rows,"lanes":LANES,"witness":witness,"solver_moves":solved.moves,"initially_free":initially_free,"blocked_ratio":1.0 - float(initially_free)/float(count),"board_density":2.0*count/float(side*side),"difficulty_label":DIFFICULTY_LABELS[difficulty],"automatic_difficulty":automatic,"attempt":attempt+1}
	return {"ok":false,"reason":"No validated candidate within attempt budget"}
