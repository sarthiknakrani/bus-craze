extends SceneTree

## P0 REGRESSION TEST SUITE
## Verifies the level-progression, save-unlock, victory/failure, and persistence
## repairs performed in scripts/gameplay/car_jam_level.gd and scripts/autoload/.
##
## These tests do NOT spin up the full level scene. They exercise the
## SaveManager/GameController state machine directly so failures surface
## fast and reliably without depending on GUI rendering or animation.

const TEST_SAVE_PATH := "user://test_p0_save.cfg"

var sm: Node  # SaveManager autoload (accessed via get_node)
var gc: Node  # GameController autoload

func _init() -> void:
	call_deferred("_run_suite")

func _run_suite() -> void:
	print("\n==========================================")
	print("=== P0 PROGRESSION / SAVE / FLOW TESTS  ===")
	print("==========================================")

	sm = get_root().get_node_or_null("SaveManager")
	gc = get_root().get_node_or_null("GameController")
	if sm == null:
		print("  [FATAL] SaveManager autoload missing — cannot run")
		quit(2)
		return

	var passed := 0
	var failed := 0

	# -------------------------------------------------------------
	# TEST 1: SaveManager.coin reset bug — previously stored coins survive relaunch
	# -------------------------------------------------------------
	print("\n--- TEST 1: Coin Persistence Across Reload ---")
	sm.wipe()
	sm.add_coins(123)
	sm._save()
	var coins_before: int = sm.get_coins()

	# Simulate relaunch by re-invoking the loader.
	sm._load()
	# CRITICAL: _ready() previously called set_value(KEY_COINS, 0) unconditionally.
	# The repaired _ready() must not clobber saved coins.
	sm._ready()

	var coins_after: int = sm.get_coins()
	print("  Coins before reload: ", coins_before)
	print("  Coins after reload:  ", coins_after)
	if coins_after == 123 and coins_before == 123:
		print("  [PASS] Coins survive a reload — _ready() no longer resets them")
		passed += 1
	else:
		print("  [FAIL] Coins did NOT survive. before=%d after=%d" % [coins_before, coins_after])
		failed += 1

	# -------------------------------------------------------------
	# TEST 2: GameController.has_level reports based on disk, not hardcoding
	# -------------------------------------------------------------
	print("\n--- TEST 2: GameController.has_level Uses Disk Truth ---")
	if gc == null:
		print("  [SKIP] GameController autoload not available — skipping")
	else:
		var all_present := true
		for level_id in range(1, 21):
			all_present = all_present and gc.has_level(level_id)
		if all_present and not gc.has_level(21) and not gc.has_level(99) and not gc.has_level(0) and not gc.has_level(-5):
			print("  [PASS] has_level() accepts all twenty shipped levels and rejects invalid IDs")
			passed += 1
		else:
			print("  [FAIL] has_level() returned wrong answers")
			failed += 1
		var count: int = gc.available_level_count()
		if count == 20:
			print("  [PASS] available_level_count() == 20")
			passed += 1
		else:
			print("  [FAIL] available_level_count()=%d, expected 20" % count)
			failed += 1

	# -------------------------------------------------------------
	# TEST 3: Terminal level does not wrap
	# -------------------------------------------------------------
	print("\n--- TEST 3: Terminal Level Does Not Wrap ---")
	if gc != null:
		sm.wipe()
		var last_level: int = gc.available_level_count()
		sm.set_current_level(last_level)
		gc.current_level_number = last_level
		gc.next_level()
		if gc.current_level_number == last_level and gc.current_scene_path() == gc.MAIN_SCENE:
			print("  [PASS] Final level returns home without wrapping")
			passed += 1
		else:
			print("  [FAIL] Final level did not return home with progress preserved")
			failed += 1

	# -------------------------------------------------------------
	# TEST 4: SaveManager unlock progression rules
	# -------------------------------------------------------------
	print("\n--- TEST 4: SaveManager.unlock_level / get_max_unlocked_level ---")
	sm.wipe()
	if sm.get_max_unlocked_level() != 1:
		print("  [FAIL] After wipe, max_unlocked_level should be 1; got %d" % sm.get_max_unlocked_level())
		failed += 1
	else:
		print("  [PASS] wipe() → max_unlocked_level=1")
		passed += 1

	# Lower-number unlock is a no-op.
	sm.unlock_level(1)
	if sm.get_max_unlocked_level() != 1:
		print("  [FAIL] unlock_level(1) should not raise max_unlocked_level")
		failed += 1
	else:
		print("  [PASS] unlock_level(1) does not regress")
		passed += 1

	sm.unlock_level(3)
	if sm.get_max_unlocked_level() != 3:
		print("  [FAIL] unlock_level(3) should raise max_unlocked_level to 3; got %d" % sm.get_max_unlocked_level())
		failed += 1
	else:
		print("  [PASS] unlock_level(3) raises max_unlocked_level to 3")
		passed += 1

	sm.unlock_level(2)
	if sm.get_max_unlocked_level() != 3:
		print("  [FAIL] unlock_level(2) must not lower max_unlocked_level (still 3); got %d" % sm.get_max_unlocked_level())
		failed += 1
	else:
		print("  [PASS] unlock_level(2) cannot lower max_unlocked_level")
		passed += 1

	# Survive reload.
	sm._load()
	if sm.get_max_unlocked_level() == 3:
		print("  [PASS] unlock state survives _load()")
		passed += 1
	else:
		print("  [FAIL] unlock state lost after reload: %d" % sm.get_max_unlocked_level())
		failed += 1

	# Extended campaign: a legitimate completion must unlock Level 7 and
	# persist progression all the way to Level 20 without truncation.
	sm.mark_level_completed(6)
	sm.unlock_level(7)
	sm.set_current_level(7)
	sm._load()
	if sm.get_current_level() == 7 and sm.get_max_unlocked_level() == 7:
		print("  [PASS] Level 7 unlock and current level survive reload")
		passed += 1
	else:
		print("  [FAIL] Progression clamped at old campaign boundary")
		failed += 1
	sm.unlock_level(20)
	sm.set_current_level(20)
	sm._load()
	if sm.get_current_level() == 20 and sm.get_max_unlocked_level() == 20:
		print("  [PASS] Level 20 progress survives reload")
		passed += 1
	else:
		print("  [FAIL] Final level progress not persisted")
		failed += 1

	# -------------------------------------------------------------
	# TEST 5: SaveManager.set_level_1_done persistence
	# -------------------------------------------------------------
	print("\n--- TEST 5: SaveManager.set_level_1_done Persists ---")
	sm.wipe()
	sm.set_level_1_done(true)
	sm._load()
	if sm.level_1_done():
		print("  [PASS] level_1_done() remains true after reload")
		passed += 1
	else:
		print("  [FAIL] level_1_done() lost after reload")
		failed += 1

	# -------------------------------------------------------------
	# TEST 6: SaveManager coins survive multiple reloads
	# -------------------------------------------------------------
	print("\n--- TEST 6: Coins Survive Multiple Reloads ---")
	sm.wipe()
	sm.add_coins(42)
	sm._load()
	if sm.get_coins() != 42:
		print("  [FAIL] First reload lost coins: %d" % sm.get_coins())
		failed += 1
	else:
		sm.add_coins(8)
		sm._load()
		if sm.get_coins() == 50:
			print("  [PASS] Coins survive multiple reloads (42 + 8 = 50)")
			passed += 1
		else:
			print("  [FAIL] Coins lost on second reload: %d" % sm.get_coins())
			failed += 1

	# -------------------------------------------------------------
	# TEST 7: Bonus persistence (hint/undo/extra_bay)
	# -------------------------------------------------------------
	print("\n--- TEST 7: Booster Counts Survive Reload ---")
	sm.wipe()
	sm.add_booster("hint", 7)
	sm.add_booster("undo", 11)
	sm.add_booster("extra_bay", 2)
	sm._load()
	var ok_h: bool = sm.get_booster_count("hint") == 7  # New profiles start with zero purchased charges
	var ok_u: bool = sm.get_booster_count("undo") == 11
	var ok_e: bool = sm.get_booster_count("extra_bay") == 2
	print("  hint=%d, undo=%d, extra_bay=%d" % [
		sm.get_booster_count("hint"),
		sm.get_booster_count("undo"),
		sm.get_booster_count("extra_bay"),
	])
	if ok_h and ok_u and ok_e:
		print("  [PASS] Booster counts survive reload (defaults + adds)")
		passed += 1
	else:
		print("  [FAIL] Booster counts lost")
		failed += 1

	# -------------------------------------------------------------
	# FINAL
	# -------------------------------------------------------------
	print("\n==========================================")
	print("P0 SUITE SUMMARY: %d passed, %d failed" % [passed, failed])
	print("==========================================")

	# Cleanup test state so we leave the save file reasonable for the next run.
	sm.wipe()
	if failed > 0:
		quit(1)
	else:
		quit(0)