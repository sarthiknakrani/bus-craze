extends SceneTree

const CarJamLevelScene := preload("res://scenes/level1.tscn")
var failures := 0

func _init() -> void:
	call_deferred("_run")

func _check(ok: bool, description: String) -> void:
	print("  [%s] %s" % ["PASS" if ok else "FAIL", description])
	if not ok:
		failures += 1

func _run() -> void:
	var level: CarJamLevel = CarJamLevelScene.instantiate()
	root.add_child(level)
	await process_frame
	var overlay := level.pause_overlay
	var panel := overlay.find_child("PopupContainer", true, false) as Control
	var dim := overlay.find_child("DimOverlay", true, false) as Control
	var close := overlay.find_child("CloseButton", true, false) as BaseButton
	_check(not overlay.visible and not paused, "Starts unpaused")
	_check(panel != null and close != null and dim != null, "Current popup controls exist")
	if panel == null or close == null or dim == null:
		quit(1)
		return
	_check(dim.mouse_filter == Control.MOUSE_FILTER_STOP, "Scrim blocks touches behind popup")
	for cycle in range(3):
		level._on_pause_pressed()
		await create_timer(0.20, true).timeout
		_check(overlay.visible and paused and panel.modulate.a >= 0.95 and panel.scale.distance_to(Vector2.ONE) < 0.05, "Pause cycle %d opens fully" % (cycle + 1))
		if cycle % 2 == 0:
			close.pressed.emit()
		else:
			level._on_pause_pressed()
		_check(not paused and not overlay.visible, "Pause cycle %d closes cleanly" % (cycle + 1))
	for cycle in range(10):
		level._on_pause_pressed()
		_check(overlay.visible and paused, "Rapid cycle %d opens" % (cycle + 1))
		level._on_resume_pressed()
		_check(not overlay.visible and not paused, "Rapid cycle %d resumes" % (cycle + 1))
	level._on_pause_pressed()
	await create_timer(0.20, true).timeout
	_check(overlay.visible and paused and panel.modulate.a >= 0.95 and panel.scale.distance_to(Vector2.ONE) < 0.05, "Popup still opens after rapid cycles")
	level._on_resume_pressed()
	level.queue_free()
	quit(1 if failures else 0)
