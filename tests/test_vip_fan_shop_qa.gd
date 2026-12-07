extends SceneTree
const Catalog := preload("res://scripts/gameplay/vip_fan_catalog.gd")
const Fans := preload("res://scripts/gameplay/vip_side_fans_3d.gd")
const FanShop := preload("res://scripts/ui/vip_fan_shop.gd")
const Level := preload("res://scenes/gameplay/car_jam_level.tscn")
func _init():
	call_deferred("_run")
func _run():
	DisplayServer.window_set_size(Vector2i(810,1753))
	# Isolate test writes even during the rendered preview.
	var sm := root.get_node("SaveManager")
	sm._path = OS.get_temp_dir().path_join("busparty_fan_qa_%d.cfg" % OS.get_process_id())
	sm._data = {}
	sm._init_defaults()
	assert(sm.get_equipped_vip_fan() == 7 and sm.get_owned_vip_fans() == [7])
	assert(not sm.equip_vip_fan(2))
	assert(not sm.purchase_vip_fan(2))
	assert(not sm.purchase_vip_fan(21))
	sm.set_coins(800)
	var shop := FanShop.new()
	root.add_child(shop)
	await process_frame
	await create_timer(0.3).timeout
	assert(shop._cards.size()==20)
	for id in range(1,21):
		assert(ResourceLoader.exists(Catalog.baked_path(id)))
		var entry := Fans.get_variant(id)
		assert(not entry.is_empty(), "Missing model %d" % id)
		assert(shop._cards[id].card.find_child("FanPreview",true,false).texture != null)
		var result := Fans.make_pod(entry)
		var model: Node3D = result.node
		assert(result.primary != null)
		model.free()
	print("20_FANS_AND_THUMBNAILS_PASS")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("scratch/vip20_shop_preview.png")
	# Actual shop button signal must buy, equip, and update the displayed state.
	shop._cards[1].button.pressed.emit()
	assert(sm.get_coins() == 700 and sm.get_equipped_vip_fan() == 1 and sm.get_owned_vip_fans().has(1))
	assert(shop._cards[1].button.disabled)
	assert(not sm.purchase_vip_fan(1))
	assert(sm.get_coins() == 700)
	shop._cards[20].button.pressed.emit()
	assert(sm.get_coins() == 700 and sm.get_equipped_vip_fan() == 1)
	assert(shop._status.text.contains("more coins"))
	shop._cards[7].button.pressed.emit()
	assert(sm.get_equipped_vip_fan() == 7 and sm.get_coins() == 700)
	shop._cards[1].button.pressed.emit()
	assert(sm.get_equipped_vip_fan() == 1 and sm.get_coins() == 700)
	sm._data = {}
	sm._load()
	assert(sm.get_equipped_vip_fan() == 1 and sm.get_coins() == 700 and sm.get_owned_vip_fans().has(1))
	shop._refresh()
	print("PURCHASE_EQUIP_INSUFFICIENT_DUPLICATE_RELOAD_PASS")
	shop._open_daily()
	await process_frame
	assert(is_instance_valid(shop._daily))
	shop._daily.dismiss()
	await create_timer(0.4).timeout
	assert(not is_instance_valid(shop._daily))
	shop.queue_free()
	await process_frame
	sm.set_coins(30000)
	for id in range(1,21):
		if not sm.get_owned_vip_fans().has(id):
			var before: int = sm.get_coins()
			assert(sm.purchase_vip_fan(id))
			assert(sm.get_coins() == before - Catalog.price(id))
		assert(sm.equip_vip_fan(id))
	assert(sm.get_owned_vip_fans().size()==20)
	sm._data = {}
	sm._load()
	assert(sm.get_owned_vip_fans().size()==20 and sm.get_equipped_vip_fan()==20)
	print("ALL_20_OWNERSHIP_PERSISTENCE_PASS")
	# Exercise the actual VIP controller with a non-default, purchased fan.
	var gc := root.get_node("GameController")
	gc.current_level_number = 3
	var lvl := Level.instantiate() as CarJamLevel
	root.add_child(lvl)
	await process_frame
	await create_timer(0.3).timeout
	var id: int = -1
	for candidate in lvl.vehicle_views:
		var visual := lvl.stage_3d.get_bus_3d(candidate)
		if visual != null and visual.variant_name == "car":
			id = candidate
			break
	assert(id > 0)
	var visual := lvl.stage_3d.get_bus_3d(id)
	# Every variant must mount on the real 3D vehicle and have separate spinning rotors.
	for fan_id in range(1,21):
		var pair := Fans.new()
		assert(pair.attach_to(visual,fan_id))
		assert(pair.fan_id==fan_id)
		pair.update_pose(1.0,0.5,-0.5)
		assert(pair._pods.size()==2 and pair._pods[0].position.x < 0 and pair._pods[1].position.x > 0)
		assert(is_equal_approx(pair._rotors[0].rotation.y,0.5) and is_equal_approx(pair._rotors[1].rotation.y,-0.5))
		pair.free()
	print("ALL_20_MOUNT_AND_SPIN_PASS")
	assert(sm.equip_vip_fan(20))
	lvl._on_vip_button_pressed()
	lvl._handle_vip_bus_pick(id)
	await create_timer(0.6).timeout
	var pair := visual.find_child("VIPGoldenSideFans",true,false)
	assert(is_instance_valid(pair) and pair.visible and pair.fan_id==20)
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("scratch/vip20_equipped_flight_preview.png")
	await create_timer(2.1).timeout
	assert(not is_instance_valid(pair))
	print("EQUIPPED_FAN_ACTUAL_VIP_FLIGHT_PASS")
	lvl.queue_free()
	await process_frame
	DirAccess.remove_absolute(sm._path)
	quit(0)
