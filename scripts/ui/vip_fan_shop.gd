extends CanvasLayer
## Original twenty fan cosmetics, coin economy and daily reward.
signal shop_closed
const Catalog := preload("res://scripts/gameplay/vip_fan_catalog.gd")
const DailyShop := preload("res://scripts/ui/shop_popup.gd")
const ClayStyle := preload("res://scripts/ui/style_helpers.gd")
const SmoothScroll := preload("res://scripts/ui/vip_shop_scroll.gd")
var _handles: Dictionary = {}
var _cards: Dictionary = {}
var _styles: Dictionary = {}
var _balance: Label
var _collection: Label
var _status: Label
var _progress: ProgressBar
var _scroll: ScrollContainer
var _daily: CanvasLayer
var _closing := false

func _ready() -> void:
	name = "VIPFanShop"
	layer = 110
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	var sm := _save_manager()
	if sm != null:
		sm.coins_changed.connect(_on_coins_changed)
		sm.vip_fans_changed.connect(_refresh)
	_refresh()
	PremiumPopup.animate_open(_handles)

func _save_manager() -> Node:
	return get_tree().root.get_node_or_null("SaveManager")

func _label(value: String, font_size: int, color: Color) -> Label:
	var lbl := Label.new()
	lbl.text = value
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ClayStyle.apply_label_style(lbl,font_size,color,Color.TRANSPARENT,0,Color(0,0,0,0),Vector2.ZERO,true)
	return lbl

func _pill(caption: String, size_px: Vector2, path: String, cb: Callable, font_size: int = 16) -> TextureButton:
	var button := PremiumPopup.create_texture_button(path,size_px,cb)
	var label := _label(caption,font_size,Color.WHITE)
	ClayStyle.apply_label_style(label,font_size,Color.WHITE,Color("0D2F64"),2,Color(0,0,0,0.35),Vector2(0,1),true)
	label.name = "ActionLabel"
	var wrap := button.get_node("VisualWrap")
	wrap.add_child(label)
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.offset_bottom = -2.0
	return button

func _panel_style(fill: Color, edge: Color, radius: int, padding: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(1 if edge.a > 0.0 else 0)
	style.set_corner_radius_all(radius)
	style.content_margin_left = padding
	style.content_margin_right = padding
	style.content_margin_top = padding
	style.content_margin_bottom = padding
	return style

func _build() -> void:
	var screen := get_viewport().get_visible_rect().size
	var panel_w := minf(386.0,screen.x * 0.94)
	var panel_h := minf(screen.y * 0.84,700.0)
	_handles = PremiumPopup.build_popup("FanShopOverlay","VIP Fans",dismiss,{"panel_width":panel_w,"panel_aspect":panel_h/panel_w,"z_index":110})
	add_child(_handles.root)
	var content: Control = _handles.content
	var stack := VBoxContainer.new()
	stack.name = "FanShopVBox"
	stack.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stack.add_theme_constant_override("separation",8)
	content.add_child(stack)
	var header := HBoxContainer.new()
	header.alignment = BoxContainer.ALIGNMENT_CENTER
	header.add_theme_constant_override("separation",8)
	stack.add_child(header)
	var wallet := PanelContainer.new()
	wallet.add_theme_stylebox_override("panel",_panel_style(Color("DFEEFF"),Color("B7D8F5"),16,5))
	header.add_child(wallet)
	var wallet_row := HBoxContainer.new()
	wallet_row.add_theme_constant_override("separation",5)
	wallet.add_child(wallet_row)
	var coin := PremiumPopup.make_tex_rect(PremiumPopup.TEX_COIN_ICON,Vector2(27,27),"BalanceCoin")
	wallet_row.add_child(coin)
	_balance = _label("0",21,Color("12417D"))
	wallet_row.add_child(_balance)
	var space := Control.new()
	space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(space)
	var daily := _pill("Daily +50",Vector2(108,38),PremiumPopup.TEX_BTN_PILL_BLUE_BLANK,_open_daily,14)
	header.add_child(daily)
	var collection_row := HBoxContainer.new()
	collection_row.add_theme_constant_override("separation",10)
	stack.add_child(collection_row)
	_collection = _label("",14,Color("164880"))
	collection_row.add_child(_collection)
	_progress = ProgressBar.new()
	_progress.max_value = 20
	_progress.show_percentage = false
	_progress.custom_minimum_size.y = 8
	_progress.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_progress.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_progress.add_theme_stylebox_override("background",_panel_style(Color("D7E7FA"),Color.TRANSPARENT,6,0))
	_progress.add_theme_stylebox_override("fill",_panel_style(Color("29A9F5"),Color.TRANSPARENT,6,0))
	collection_row.add_child(_progress)
	var scroll := SmoothScroll.new()
	_scroll = scroll
	scroll.name = "FanCatalogScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stack.add_child(scroll)
	var grid := GridContainer.new()
	grid.name = "FanCatalogGrid"
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.mouse_filter = Control.MOUSE_FILTER_PASS
	grid.add_theme_constant_override("h_separation",9)
	grid.add_theme_constant_override("v_separation",10)
	scroll.add_child(grid)
	var order: Array[int] = [Catalog.DEFAULT_ID]
	for id in range(1,21):
		if id != Catalog.DEFAULT_ID: order.append(id)
	var width := floorf((content.size.x - 24.0) / 2.0)
	for id in order:
		_add_card(grid,id,width)
	var footer := PanelContainer.new()
	footer.add_theme_stylebox_override("panel",_panel_style(Color("DCEBFA"),Color.TRANSPARENT,12,5))
	stack.add_child(footer)
	_status = _label("Equip a fan for your next VIP flight.",13,Color("164880"))
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size.y = 26
	_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	footer.add_child(_status)

func _add_card(grid: GridContainer,id: int,width: float) -> void:
	var card := PanelContainer.new()
	card.name = "FanCard_%02d" % id
	card.custom_minimum_size.x = width
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	grid.add_child(card)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_PASS
	box.add_theme_constant_override("separation",5)
	card.add_child(box)
	var stage := PanelContainer.new()
	stage.mouse_filter = Control.MOUSE_FILTER_PASS
	stage.add_theme_stylebox_override("panel",_panel_style(Color("DCEBFC"),Color("C9DFF7"),11,2))
	box.add_child(stage)
	var pic := TextureRect.new()
	pic.name = "FanPreview"
	pic.texture = load(Catalog.thumbnail(id)) as Texture2D
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.custom_minimum_size = Vector2(0,112)
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(pic)
	var title := _label(Catalog.title(id),15,Color("123D76"))
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.custom_minimum_size.y = 33
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	box.add_child(title)
	var state := _label("",12,Color("32619A"))
	state.custom_minimum_size.y = 17
	box.add_child(state)
	var button := _pill("",Vector2(0,46),PremiumPopup.TEX_BTN_PILL_GREEN_BLANK,func(): _activate(id),15)
	button.name = "FanAction"
	button.mouse_filter = Control.MOUSE_FILTER_PASS
	box.add_child(button)
	_scroll.register_action(button)
	_cards[id] = {"card":card,"state":state,"button":button,"stage":stage}

func _card_style(equipped: bool, owned: bool) -> StyleBoxFlat:
	var key := "active" if equipped else ("owned" if owned else "locked")
	if _styles.has(key): return _styles[key]
	var style := _panel_style(Color("F7FFF5") if equipped else Color("F9FCFF"),Color("45B842") if equipped else (Color("64B7F5") if owned else Color("B5D6F0")),15,7)
	style.set_border_width_all(2)
	style.border_width_bottom = 3
	style.shadow_color = Color(0.04,0.19,0.42,0.10)
	style.shadow_size = 2
	style.shadow_offset = Vector2(0,2)
	_styles[key] = style
	return style

func _on_coins_changed(_new_balance: int) -> void:
	_refresh()

func _refresh() -> void:
	var sm := _save_manager()
	if sm == null or not is_instance_valid(_balance): return
	var owned: Array = sm.get_owned_vip_fans()
	var equipped: int = sm.get_equipped_vip_fan()
	var balance: int = sm.get_coins()
	_balance.text = str(balance)
	_collection.text = "%d / 20 collected" % owned.size()
	_progress.value = owned.size()
	for id in _cards:
		var item: Dictionary = _cards[id]
		var is_equipped: bool = id == equipped
		var is_owned: bool = owned.has(id)
		var button: TextureButton = item.button
		var state: Label = item.state
		var action: Label = button.find_child("ActionLabel",true,false)
		var art: TextureRect = button.find_child("ButtonArt",true,false)
		var texture_path := PremiumPopup.TEX_BTN_PILL_GREEN_BLANK
		if is_equipped:
			state.text = "ACTIVE FAN"
			state.add_theme_color_override("font_color",Color("26822B"))
			action.text = "Equipped"
			texture_path = PremiumPopup.TEX_BTN_PILL_MUTED_BLANK
		elif is_owned:
			state.text = "OWNED"
			state.add_theme_color_override("font_color",Color("226BA7"))
			action.text = "Equip"
			texture_path = PremiumPopup.TEX_BTN_PILL_BLUE_BLANK
		else:
			var price := Catalog.price(id)
			state.text = "LOCKED"
			state.add_theme_color_override("font_color",Color("56758D"))
			action.text = "Buy %d" % price
			if balance < price:
				texture_path = PremiumPopup.TEX_BTN_PILL_MUTED_BLANK
		button.disabled = is_equipped
		art.texture = load(texture_path) as Texture2D
		button.texture_normal = art.texture
		(item.card as PanelContainer).add_theme_stylebox_override("panel",_card_style(is_equipped,is_owned))
		(item.stage as PanelContainer).add_theme_stylebox_override("panel",_panel_style(Color("E0F4DF") if is_equipped else Color("DCEBFC"),Color("C4E8BF") if is_equipped else Color("C9DFF7"),11,2))

func _activate(id: int) -> void:
	if _closing or is_instance_valid(_daily) or (is_instance_valid(_scroll) and not _scroll.allows_action()): return
	var sm := _save_manager()
	if sm == null or not Catalog.valid(id): return
	var owned: Array = sm.get_owned_vip_fans()
	if owned.has(id):
		if sm.equip_vip_fan(id):
			_status.text = "%s equipped!" % Catalog.title(id)
		else:
			_status.text = "Could not save selection. Try again."
	elif sm.get_coins() < Catalog.price(id):
		_status.text = "Need %d more coins." % (Catalog.price(id)-sm.get_coins())
	elif sm.purchase_vip_fan(id):
		_status.text = "%s unlocked and equipped!" % Catalog.title(id)
	else:
		_status.text = "Purchase not saved. No coins spent."
	_refresh()

func _open_daily() -> void:
	if is_instance_valid(_daily) or _closing: return
	_scroll.cancel_interaction()
	_scroll.set_process_input(false)
	_daily = DailyShop.new()
	add_child(_daily)
	_daily.layer = 120
	_daily.shop_closed.connect(func(): _daily = null; _scroll.set_process_input(true); _refresh())

func dismiss() -> void:
	if _closing or is_instance_valid(_daily): return
	_closing = true
	_scroll.cancel_interaction()
	_scroll.set_process_input(false)
	PremiumPopup.animate_close(_handles,func(): shop_closed.emit(); queue_free())
