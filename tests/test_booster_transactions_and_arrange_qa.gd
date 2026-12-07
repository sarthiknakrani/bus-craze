extends SceneTree
func _init(): call_deferred("_run")
func _run():
	var gc=root.get_node("GameController")
	var sm=root.get_node("SaveManager")
	sm.wipe()
	var ctrl:=CarJamController.new()
	root.add_child(ctrl)
	var cfg:=load("res://levels/level_001.tres") as CarJamLevelData
	ctrl.load_level(cfg)
	var before:=ctrl.board.snapshot()
	var events: Array[String]=[]
	ctrl.powerup_used.connect(func(key):events.append(key))
	var deny:=func():return false
	assert(not ctrl.try_dispatch_vip(ctrl.vehicles.keys()[0],false,deny))
	assert(ctrl.is_vip_available() and ctrl.parking.get_slot(0).state==CarJamParkingManager.SlotState.FREE)
	assert(before==ctrl.board.snapshot() and events.is_empty())
	assert(not ctrl.try_jumble_buses(false,deny))
	assert(ctrl.is_jumble_available() and before==ctrl.board.snapshot() and events.is_empty())
	var colors:Dictionary={}
	for v in ctrl.vehicles.values(): colors[v.id]=v.color_id
	# Mixed capacity groups must conserve seats for each color, not merely number of buses.
	var capacities:Dictionary={}
	for v in ctrl.vehicles.values():
		v.capacity=20 if v.id%2==0 else 40
		capacities[v.color_id]=int(capacities.get(v.color_id,0))+v.capacity
	assert(ctrl.try_jumble_buses())
	var after:Dictionary={}
	for v in ctrl.vehicles.values():after[v.color_id]=int(after.get(v.color_id,0))+v.capacity
	assert(capacities==after)
	for v in ctrl.vehicles.values():v.color_id="red"
	ctrl._jumble_used_this_level=false
	var prior_events:=events.size()
	assert(not ctrl.try_jumble_buses() and ctrl.is_jumble_available() and events.size()==prior_events)
	ctrl.free()
	var arrange_checks:=0
	var multi:=0
	for n in range(1,21):
		gc.current_level_number=n
		var level:=CarJamLevel.new()
		root.add_child(level)
		await process_frame
		level.set_process(false)
		var grid:=level.controller.board.snapshot()
		var attempted:=level.controller.try_arrange_intelligent(false,deny)
		assert(not attempted.get("ok",false))
		assert(grid==level.controller.board.snapshot() and level.controller.is_arrange_available())
		if attempted.get("reason","")=="save_failed":
			arrange_checks+=1
		var outcome:Array=[]
		level.controller.powerup_used.connect(func(key):outcome.append(key))
		level._on_arrange_button_pressed()
		if not outcome.is_empty():
			var count:=0
			for v in level.controller.vehicles.values():
				if v.anchor!=v.initial_anchor:count+=1
			if count>1:multi+=1
			level._update_layout(Vector2(390,844))
			assert(level._traffic_layout_pending)
			await create_timer(0.65).timeout
			assert(not level.controller._arrange_animating,"Arrange animation stuck on L%d"%n)
			assert(not level._traffic_layout_pending)
			for v in level.controller.vehicles.values():
				for c in v.get_occupied_cells():assert(level.controller.board.get_vehicle_at(c)==v.id)
			assert(level.controller.verify_passenger_conservation().ok)
		level.controller._arrange_animating=true
		level.controller.restart_level()
		assert(not level.controller._arrange_animating)
		level.free()
		await process_frame
	print("[PASS] Boosters: denied transactions safe, seat capacity conserved, no-op rejected, arrange on ",arrange_checks," levels; multi-vehicle cases ",multi)
	assert(arrange_checks>0)
	quit()
