extends Node
## Persistent save data. Tiny KV store backed by user://save.cfg.
## Keys are strings; values can be bool/int/float/String.

signal coins_changed(new_balance: int)
signal boosters_changed(booster: String, new_count: int)
signal vip_fans_changed
const FanCatalog := preload("res://scripts/gameplay/vip_fan_catalog.gd")
const KEY_OWNED_FANS := "vip_owned_fans_v1"
const KEY_EQUIPPED_FAN := "vip_equipped_fan_v1"

const CAMPAIGN_LIMIT := preload("res://scripts/autoload/game_controller.gd").MAX_ACTIVE_LEVEL

const KEY_TUTORIAL_DONE := "tutorial_done"
const KEY_LEVEL_1_DONE := "level_1_done"
const KEY_CURRENT_LEVEL := "current_level"
const KEY_MAX_UNLOCKED_LEVEL := "max_unlocked_level"
const KEY_COINS := "coins"
const KEY_FREE_COINS_DAY := "shop_free_coins_day_v2"
const KEY_CLAIMED_RUNS := "claimed_runs"
const KEY_HINTS := "booster_hints"
const KEY_UNDOS := "booster_undos"
const KEY_EXTRA_BAYS := "booster_extra_bays"

var _data: Dictionary = {}
const DEFAULT_SAVE_PATH := "user://save.cfg"
var _path := DEFAULT_SAVE_PATH

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Headless QA uses an explicit isolated path, never the live player save.
	if DisplayServer.get_name() == "headless":
		var test_path := OS.get_environment("BUSPARTY_TEST_SAVE_PATH")
		if not test_path.is_empty() and test_path.is_absolute_path():
			_path = test_path
	_load()
	# NOTE: Do NOT unconditionally reset coins to zero here.
	# Previously stored coins (and other progress) must survive subsequent launches.
	# Defaults are only seeded for keys that are missing.
	_init_defaults()

func _init_defaults() -> void:
	if not _data.has(KEY_CURRENT_LEVEL):
		_data[KEY_CURRENT_LEVEL] = 1
	if not _data.has(KEY_MAX_UNLOCKED_LEVEL):
		_data[KEY_MAX_UNLOCKED_LEVEL] = 1
	if not _data.has(KEY_COINS):
		_data[KEY_COINS] = 0
	if not _data.has(KEY_CLAIMED_RUNS) or not (_data[KEY_CLAIMED_RUNS] is Dictionary):
		_data[KEY_CLAIMED_RUNS] = {}
	if not _data.has(KEY_HINTS):
		_data[KEY_HINTS] = 0
	if not _data.has(KEY_UNDOS):
		_data[KEY_UNDOS] = 0
	if not _data.has(KEY_EXTRA_BAYS):
		_data[KEY_EXTRA_BAYS] = 0

func apply_defaults(defaults: Dictionary) -> void:
	for k in defaults.keys():
		if not _data.has(k):
			_data[k] = defaults[k]

func get_bool(k: String, fallback: bool = false) -> bool:
	if not _data.has(k):
		return fallback
	var v = _data[k]
	if v is bool:
		return v
	if v is int or v is float:
		return bool(v)
	if v is String:
		return v == "1" or v.to_lower() == "true"
	return fallback

func get_int(k: String, fallback: int = 0) -> int:
	if not _data.has(k):
		return fallback
	return int(_data[k])

func set_value(k: String, v: Variant) -> bool:
	var had_key := _data.has(k)
	var old_value = _data.get(k)
	_data[k] = v
	if _save():
		return true
	if had_key:
		_data[k] = old_value
	else:
		_data.erase(k)
	return false

func has_key(k: String) -> bool:
	return _data.has(k)

func get_value(k: String, fallback: Variant = null) -> Variant:
	if not _data.has(k):
		return fallback
	return _data[k]

func tutorial_done() -> bool:
	return get_bool(KEY_TUTORIAL_DONE, false)

func set_tutorial_done(v: bool) -> void:
	set_value(KEY_TUTORIAL_DONE, v)

func level_1_done() -> bool:
	return get_bool(KEY_LEVEL_1_DONE, false)

func set_level_1_done(v: bool) -> void:
	set_value(KEY_LEVEL_1_DONE, v)

func is_level_completed(lvl: int) -> bool:
	if lvl < 1:
		return false
	return get_bool("level_%d_done" % lvl, false) or lvl < get_max_unlocked_level()

func mark_level_completed(lvl: int) -> void:
	if lvl >= 1:
		set_value("level_%d_done" % lvl, true)

func get_current_level() -> int:
	var saved := get_int(KEY_CURRENT_LEVEL, 1)
	if saved > CAMPAIGN_LIMIT:
		return clampi(get_int("preview_current_level_%d" % CAMPAIGN_LIMIT, CAMPAIGN_LIMIT),1,CAMPAIGN_LIMIT)
	return clampi(saved, 1, CAMPAIGN_LIMIT)

func set_current_level(lvl: int) -> void:
	# A temporary campaign cap must not destroy a player's later progress.
	var key := "preview_current_level_%d" % CAMPAIGN_LIMIT if get_int(KEY_CURRENT_LEVEL,1)>CAMPAIGN_LIMIT else KEY_CURRENT_LEVEL
	set_value(key, clampi(lvl, 1, CAMPAIGN_LIMIT))

func get_max_unlocked_level() -> int:
	return clampi(get_int(KEY_MAX_UNLOCKED_LEVEL, 1), 1, CAMPAIGN_LIMIT)

func unlock_level(lvl: int) -> void:
	var clamped_lvl := clampi(lvl, 1, CAMPAIGN_LIMIT)
	var cur := get_max_unlocked_level()
	if clamped_lvl > cur:
		set_value(KEY_MAX_UNLOCKED_LEVEL, clamped_lvl)

## The original golden fan remains available to existing and new players.
func get_owned_vip_fans() -> Array[int]:
	var owned: Array[int] = [FanCatalog.DEFAULT_ID]
	var saved = _data.get(KEY_OWNED_FANS, [])
	if saved is Array:
		for value in saved:
			if value is int and FanCatalog.valid(value) and not owned.has(value):
				owned.append(value)
	return owned

func get_equipped_vip_fan() -> int:
	var id := get_int(KEY_EQUIPPED_FAN, FanCatalog.DEFAULT_ID)
	return id if get_owned_vip_fans().has(id) else FanCatalog.DEFAULT_ID

func equip_vip_fan(id: int) -> bool:
	if not FanCatalog.valid(id) or not get_owned_vip_fans().has(id):
		return false
	if id == get_equipped_vip_fan():
		return true
	if not set_value(KEY_EQUIPPED_FAN, id):
		return false
	vip_fans_changed.emit()
	return true

## One durable transaction: never deduct coins without granting ownership.
## A successful purchase also equips the selected cosmetic.
func purchase_vip_fan(id: int) -> bool:
	if not FanCatalog.valid(id) or get_owned_vip_fans().has(id):
		return false
	var cost := FanCatalog.price(id)
	if cost <= 0 or get_coins() < cost:
		return false
	var before := _data.duplicate(true)
	var owned := get_owned_vip_fans()
	owned.append(id)
	var new_balance := get_coins() - cost
	_data[KEY_OWNED_FANS] = owned
	_data[KEY_EQUIPPED_FAN] = id
	_data[KEY_COINS] = new_balance
	if not _save():
		_data = before
		return false
	coins_changed.emit(new_balance)
	vip_fans_changed.emit()
	return true

func get_coins() -> int:
	return get_int(KEY_COINS, 0)

func set_coins(amount: int) -> void:
	var c := maxi(0, amount)
	if set_value(KEY_COINS, c):
		coins_changed.emit(c)

func add_coins(amount: int) -> void:
	var c := maxi(0, get_coins() + amount)
	if set_value(KEY_COINS, c):
		coins_changed.emit(c)

## Returns the list of slot IDs that have been purchased for a specific level.
func get_purchased_plus_slots(level_id: int) -> Array[int]:
	var key := "purchased_plus_slots_lvl_%d" % level_id
	var val = get_value(key, [])
	var res: Array[int] = []
	if val is Array:
		for item in val:
			res.append(int(item))
	return res

## Returns true if a specific Plus parking slot was purchased on the given level.
func is_plus_slot_purchased(level_id: int, slot_id: int) -> bool:
	return slot_id in get_purchased_plus_slots(level_id)

## Purchases a Plus parking slot for 100 coins atomically.
## Rechecks coin balance, verifies the slot isn't already purchased, saves to disk,
## and rolls back if saving fails. Returns true on success.
func purchase_plus_slot(level_id: int, slot_id: int, cost: int = 100) -> bool:
	if cost <= 0 or level_id < 1 or level_id > CAMPAIGN_LIMIT or slot_id <= 0:
		return false
	if is_plus_slot_purchased(level_id, slot_id):
		return false
	var cur_coins := get_coins()
	if cur_coins < cost:
		return false
	var purchased := get_purchased_plus_slots(level_id)
	purchased.append(slot_id)
	var new_bal := cur_coins - cost
	_data[KEY_COINS] = new_bal
	_data["purchased_plus_slots_lvl_%d" % level_id] = purchased
	var ok: bool = _save()
	if not ok:
		# Rollback on save failure
		_data[KEY_COINS] = cur_coins
		purchased.erase(slot_id)
		_data["purchased_plus_slots_lvl_%d" % level_id] = purchased
		return false
	coins_changed.emit(new_bal)
	return true

## Awards exactly `amount` coins (default 50) for a legitimate completed level run.
## Guarantees strict per-attempt idempotency: the exact same (level_id, run_id) can never pay twice.
## Returns true if the reward was newly granted and saved, false if already claimed or invalid.
func award_level_completion_reward(level_id: int, run_id: String, amount: int = 50) -> bool:
	if level_id < 1 or level_id > CAMPAIGN_LIMIT or amount <= 0 or run_id.is_empty():
		return false

	if not _data.has(KEY_CLAIMED_RUNS) or not (_data[KEY_CLAIMED_RUNS] is Dictionary):
		_data[KEY_CLAIMED_RUNS] = {}

	var claimed: Dictionary = _data[KEY_CLAIMED_RUNS]
	var run_key: String = "%d_%s" % [level_id, run_id]
	if claimed.has(run_key):
		# Already rewarded for this gameplay attempt!
		return false

	claimed[run_key] = Time.get_unix_time_from_system()
	_data[KEY_CLAIMED_RUNS] = claimed

	var new_bal: int = get_coins() + amount
	_data[KEY_COINS] = new_bal
	if not _save():
		claimed.erase(run_key)
		_data[KEY_COINS] = new_bal - amount
		return false
	coins_changed.emit(new_bal)
	return true


## Commit completion, reward and campaign unlock together. A retry after
## an interrupted save is idempotent and cannot duplicate the reward.
func commit_level_completion(level_id: int, run_id: String, amount: int = 50) -> bool:
	if level_id < 1 or level_id > CAMPAIGN_LIMIT or run_id.is_empty() or amount <= 0:
		return false
	var before := _data.duplicate(true)
	var old_balance := get_coins()
	var claimed: Dictionary = _data.get(KEY_CLAIMED_RUNS, {})
	var run_key := "%d_%s" % [level_id, run_id]
	if not claimed.has(run_key):
		claimed[run_key] = Time.get_unix_time_from_system()
		_data[KEY_COINS] = old_balance + amount
	_data[KEY_CLAIMED_RUNS] = claimed
	_data["level_%d_done" % level_id] = true
	if level_id == 1:
		_data[KEY_LEVEL_1_DONE] = true
	if level_id < CAMPAIGN_LIMIT:
		_data[KEY_MAX_UNLOCKED_LEVEL] = maxi(get_int(KEY_MAX_UNLOCKED_LEVEL,1),level_id+1)
	if not _save():
		_data = before
		return false
	if get_coins() != old_balance:
		coins_changed.emit(get_coins())
	return true


## Record the day and award the balance in one durable transaction.
func claim_daily_bonus(day: int, amount: int = 50) -> bool:
	if day <= 0 or amount <= 0 or get_int(KEY_FREE_COINS_DAY, 0) >= day:
		return false
	var previous := _data.duplicate(true)
	var new_balance := get_coins() + amount
	_data[KEY_FREE_COINS_DAY] = day
	_data[KEY_COINS] = new_balance
	if not _save():
		_data = previous
		return false
	coins_changed.emit(new_balance)
	return true

func get_booster_count(booster: String) -> int:
	match booster:
		"hint": return get_int(KEY_HINTS, 0)
		"undo": return get_int(KEY_UNDOS, 0)
		"extra_bay": return get_int(KEY_EXTRA_BAYS, 0)
		_: return 0

func _booster_key(booster: String) -> String:
	match booster:
		"hint": return KEY_HINTS
		"undo": return KEY_UNDOS
		"extra_bay": return KEY_EXTRA_BAYS
		_: return ""


func use_booster(booster: String) -> bool:
	var key := _booster_key(booster)
	var cnt := get_booster_count(booster)
	if key.is_empty() or cnt <= 0 or not set_value(key, cnt - 1):
		return false
	boosters_changed.emit(booster, cnt - 1)
	return true


func add_booster(booster: String, count: int = 1) -> void:
	var key := _booster_key(booster)
	if key.is_empty() or count <= 0:
		return
	var cnt := get_booster_count(booster) + count
	if set_value(key, cnt):
		boosters_changed.emit(booster, cnt)


func get_level_stars(lvl: int) -> int:
	return get_int("level_%d_stars" % lvl, 0)

func set_level_stars(lvl: int, stars: int) -> void:
	var prev := get_level_stars(lvl)
	if stars > prev:
		set_value("level_%d_stars" % lvl, clampi(stars, 0, 3))

const FALLBACK_PATH: String = "res://.user_save.cfg"

func save_data() -> bool:
	return _save()

func _write_atomic(cfg: ConfigFile, path: String) -> bool:
	var temporary := path + ".tmp"
	if cfg.save(temporary) != OK:
		return false
	var err := DirAccess.rename_absolute(ProjectSettings.globalize_path(temporary), ProjectSettings.globalize_path(path))
	if err != OK:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(temporary))
		return false
	return true


func _save() -> bool:
	var cfg := ConfigFile.new()
	for k in _data.keys():
		cfg.set_value("data", k, _data[k])
	if _write_atomic(cfg, _path):
		return true
	if _path != DEFAULT_SAVE_PATH:
		push_warning("SaveManager: failed to save isolated path %s" % _path)
		return false
	# Retain the fallback used by development environments. A previously
	# readable primary must never be shadowed by a newer fallback.
	if not FileAccess.file_exists(_path) and _write_atomic(cfg, FALLBACK_PATH):
		return true
	push_warning("SaveManager: could not persist save data")
	return false

func _load() -> void:
	var cfg := ConfigFile.new()
	var err := cfg.load(_path)
	if err != OK and _path == DEFAULT_SAVE_PATH:
		err = cfg.load(FALLBACK_PATH)
	if err != OK:
		# First launch / missing save — fine.
		_data = {}
		return
	_data = {}
	for k in cfg.get_section_keys("data"):
		_data[k] = cfg.get_value("data", k)

func wipe() -> void:
	_data = {}
	_init_defaults()
	_save()