extends SceneTree

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var sm = root.get_node("SaveManager")
	var shop := ShopPopup.new()
	root.add_child(shop)
	await process_frame
	var vbox := shop.find_child("ShopVBox", true, false)
	assert(vbox != null and vbox.get_child_count() == 3, "Balance, daily claim, status only")
	assert(is_instance_valid(shop._free_btn))
	var before: int = sm.get_coins()
	var stock := [sm.get_booster_count("extra_bay"), sm.get_booster_count("undo"), sm.get_booster_count("hint")]
	shop._on_claim_daily_bonus()
	assert(sm.get_coins() == before + 50)
	assert(shop._is_daily_claimed())
	shop._on_claim_daily_bonus()
	assert(sm.get_coins() == before + 50, "Claim must remain once daily")
	assert(stock == [sm.get_booster_count("extra_bay"), sm.get_booster_count("undo"), sm.get_booster_count("hint")])
	shop.free()
	print("[PASS] Daily-only shop, 50 coins once, saved booster inventory unchanged")
	quit(0)
