extends SceneTree
const Shop := preload("res://scripts/ui/vip_fan_shop.gd")
var failures := 0
func _init():
	call_deferred("_run")
func check(ok: bool,label: String):
	print("PASS " if ok else "FAIL ",label)
	if not ok: failures += 1
func touch(pos: Vector2,down: bool):
	var e := InputEventScreenTouch.new()
	e.index = 0
	e.position = pos
	e.pressed = down
	root.push_input(e,true)
func drag(pos: Vector2,rel: Vector2):
	var e := InputEventScreenDrag.new()
	e.index = 0
	e.position = pos
	e.relative = rel
	e.screen_relative = rel
	e.velocity = rel * 60.0
	e.screen_velocity = e.velocity
	root.push_input(e,true)
func _run():
	DisplayServer.window_set_size(Vector2i(810,1753))
	var sm := root.get_node("SaveManager")
	sm._path = OS.get_temp_dir().path_join("busparty_audio_scroll_%d.cfg" % OS.get_process_id())
	sm._data = {}
	sm._init_defaults()
	sm.set_coins(800)
	var audio := root.get_node("SettingsManager")
	check(ProjectSettings.get_setting("audio/general/ios/session_category") == 3,"iOS Playback category")
	if DisplayServer.get_name() != "headless":
		audio.set_music(true)
		audio.set_sound(true)
		await create_timer(0.25).timeout
		check(audio._music_player.playing,"music playing")
		var mus := AudioServer.get_bus_index("Music")
		var sfx := AudioServer.get_bus_index("SFX")
		check(AudioServer.get_bus_peak_volume_left_db(mus,0) > -70.0,"music produces mixer signal")
		audio.play_sfx("level_win")
		await create_timer(0.10).timeout
		check(AudioServer.get_bus_peak_volume_left_db(sfx,0) > -70.0,"SFX produces mixer signal")
		audio.set_music(false)
		check(not audio._music_player.playing and AudioServer.is_bus_mute(mus),"music toggle stops music")
		check(not AudioServer.is_bus_mute(sfx),"music toggle preserves sound")
		audio.set_music(true)
		audio.set_sound(false)
		check(AudioServer.is_bus_mute(sfx) and not AudioServer.is_bus_mute(mus),"sound toggle independent")
		audio.set_sound(true)
		audio.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
		check(audio._music_player.stream_paused,"background pauses music")
		audio.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
		await process_frame
		await process_frame
		check(audio._music_player.playing and not audio._music_player.stream_paused,"foreground resumes music")
	var shop := Shop.new()
	root.add_child(shop)
	await process_frame
	await create_timer(0.35).timeout
	var scroll := shop._scroll
	var buy: TextureButton = shop._cards[1].button
	var pos := buy.get_global_transform_with_canvas() * (buy.size * 0.5)
	touch(pos,true)
	await process_frame
	for i in range(1,7):
		drag(pos+Vector2(0,-20*i),Vector2(0,-20))
		await process_frame
	touch(pos+Vector2(0,-120),false)
	await create_timer(0.15).timeout
	check(scroll.scroll_vertical > 30,"touch drag starting on Buy scrolls catalogue")
	var before: int = sm.get_coins()
	buy.pressed.emit()
	check(sm.get_coins()==before,"drag cannot buy a fan")
	await create_timer(1.0).timeout
	scroll.scroll_vertical = 0
	await process_frame
	var fresh := buy.get_global_transform_with_canvas() * (buy.size*0.5)
	touch(fresh,true)
	await process_frame
	touch(fresh,false)
	await process_frame
	check(sm.get_coins()==before-100 and sm.get_equipped_vip_fan()==1,"fresh touch tap buys exactly once")
	scroll._scroll_wheel(1.0)
	await create_timer(0.30).timeout
	check(scroll.scroll_vertical > 70,"eased wheel scrolling")
	var bar: VScrollBar = scroll.get_v_scroll_bar()
	scroll._scroll_wheel(100.0)
	await create_timer(0.30).timeout
	check(absf(bar.value-(bar.max_value-bar.page)) < 2.0,"last fan reachable at bottom")
	scroll._scroll_wheel(-100.0)
	await create_timer(0.30).timeout
	check(scroll.scroll_vertical <= 1,"smooth return to top")
	scroll.scroll_vertical = 0
	await process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("scratch/vip_shop_polished.png")
	shop.queue_free()
	await process_frame
	DirAccess.remove_absolute(sm._path)
	quit(1 if failures else 0)
