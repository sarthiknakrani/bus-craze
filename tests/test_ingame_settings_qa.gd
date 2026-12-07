extends SceneTree

const CarJamLevelScene := preload("res://scenes/level1.tscn")
const MainScene := preload("res://scenes/main.tscn")

var failures := 0

func _init() -> void:
	call_deferred("_run")

func _check(ok: bool, description: String) -> void:
	print("  [%s] %s" % ["PASS" if ok else "FAIL", description])
	if not ok:
		failures += 1

func _run() -> void:
	var lvl: CarJamLevel = CarJamLevelScene.instantiate()
	root.add_child(lvl)
	await process_frame
	lvl._on_pause_pressed()
	await create_timer(0.20, true).timeout
	var overlay := lvl.pause_overlay
	_check(overlay.visible and paused, "Gameplay pause opens and freezes gameplay")
	var resume := overlay.find_child("ResumeButton", true, false) as BaseButton
	var home := overlay.find_child("HomeButton", true, false) as BaseButton
	_check(resume != null and home != null, "Pause has Resume and Home actions")
	var pause_manager := root.get_node_or_null("SettingsManager")
	_check(overlay.find_child("PauseIllustration", true, false) == null, "Pause illustration removed")
	for config in [["Sound", "sound_enabled", "set_sound"], ["Music", "music_enabled", "set_music"], ["Vibration", "haptics_enabled", "set_haptics"]]:
		var pause_row := overlay.find_child(config[0] + "Row", true, false)
		var pause_hit := pause_row.find_child("ToggleHitButton", true, false) as BaseButton if pause_row != null else null
		_check(pause_hit != null, "In-game %s toggle exists" % config[0])
		if pause_hit == null or pause_manager == null:
			continue
		var old_value: bool = pause_manager.call(config[1])
		pause_hit.pressed.emit()
		await create_timer(0.16, true).timeout
		_check(pause_manager.call(config[1]) != old_value and bool(pause_row.get_meta("is_on")) != old_value and paused, "%s works while gameplay stays paused" % config[0])
		pause_hit.pressed.emit()
		await create_timer(0.16, true).timeout
		_check(pause_manager.call(config[1]) == old_value, "%s restores original setting" % config[0])
	var body := overlay.find_child("BodyVBox", true, false) as VBoxContainer
	_check(body != null and body.get_combined_minimum_size().y <= body.size.y + 0.1, "Settings content fits popup without clipping")
	if resume != null:
		resume.pressed.emit()
	_check(not paused and not overlay.visible, "Resume action closes pause")
	lvl.free()
	paused = false

	var main := MainScene.instantiate()
	root.add_child(main)
	await process_frame
	main._show_settings_overlay()
	await create_timer(0.20, true).timeout
	var settings := main.find_child("SettingsOverlay", true, false)
	var manager := root.get_node_or_null("SettingsManager")
	var save := root.get_node_or_null("SaveManager")
	_check(settings != null and manager != null and save != null, "Home settings and managers exist")
	if settings != null and manager != null and save != null:
		for config in [
			["Sound", "sound_enabled", "settings_sound"],
			["Music", "music_enabled", "settings_music"],
			["Vibration", "haptics_enabled", "settings_haptics"]
		]:
			var row := settings.find_child(config[0] + "Row", true, false)
			var hit := row.find_child("ToggleHitButton", true, false) as BaseButton if row != null else null
			var knob := row.find_child("ToggleKnob", true, false) as TextureRect if row != null else null
			_check(hit != null and knob != null, "%s toggle uses the current texture UI" % config[0])
			if hit == null or knob == null:
				continue
			var before: bool = manager.call(config[1])
			var before_x := knob.position.x
			hit.pressed.emit()
			await create_timer(0.16, true).timeout
			_check(manager.call(config[1]) != before and bool(row.get_meta("is_on")) != before, "%s changes manager and UI state" % config[0])
			_check(not is_equal_approx(knob.position.x, before_x), "%s knob changes position" % config[0])
			hit.pressed.emit()
			await create_timer(0.16, true).timeout
			_check(manager.call(config[1]) == before, "%s restores its original state" % config[0])
		var close := settings.find_child("CloseButton", true, false) as BaseButton
		if close != null:
			close.pressed.emit()
			await create_timer(0.25, true).timeout
		_check(not is_instance_valid(settings) or not settings.visible, "Settings close action works")
	main.queue_free()
	quit(1 if failures else 0)
