extends SceneTree

func _init() -> void:
	call_deferred("_run_qa")

func _run_qa() -> void:
	var loading := preload("res://scripts/ui/loading_screen.gd").new()
	var completed := [0]
	loading.loading_completed.connect(func(): completed[0] += 1)
	root.add_child(loading)
	# Headless mode completes synchronously and queues the node for deletion;
	# inspect the current UI immediately, not after its destruction.
	assert(loading.get_node_or_null("StaticLoadingArt") != null)
	assert(loading.get_node_or_null("LoadingDock") != null)
	assert(loading.get_node_or_null("HeroSceneFX") != null)
	if DisplayServer.get_name() == "headless":
		assert(completed[0] == 1, "Headless completion must fire exactly once")
		await process_frame
		assert(not is_instance_valid(loading))
	else:
		var deadline := Time.get_ticks_msec() + 15000
		while completed[0] == 0 and Time.get_ticks_msec() < deadline:
			await process_frame
		assert(completed[0] == 1)
	# Test the new cache preparation independently of the fast headless path.
	for i in PassengerView.EMOJI_MOODS.size():
		PassengerView.prewarm_emoji_texture(i)
		assert(PassengerView._emoji_tex_cache.has(PassengerView.EMOJI_MOODS[i]))
	print("[PASS] Loading completion lifecycle and all five emoji textures warmed")
	quit(0)
