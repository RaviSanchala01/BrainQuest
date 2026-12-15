extends ScrollContainer
## Shop: VIP No-Ads banner (IAP) + 2-column grid of police vehicles, hint bundle,
## free coins video and coin / gem packs.

var main: Node
var grid: GridContainer
var _vip: PanelContainer


func setup(_params: Dictionary) -> void:
	pass


func build_header(slot: HBoxContainer) -> void:
	var ic := IconRect.new()
	ic.kind = "shop"
	ic.custom_minimum_size = Vector2(100, 100)
	slot.add_child(ic)
	slot.add_child(UITheme.label("SHOP", 54, Color.WHITE, UITheme.BLUE_DARK))


func _ready() -> void:
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 26)
	add_child(col)
	_vip = _vip_banner()
	col.add_child(_vip)
	col.add_child(UITheme.label("POLICE GARAGE & SUPPLIES", 38, Color.WHITE, UITheme.BLUE_DARK, HORIZONTAL_ALIGNMENT_CENTER))
	grid = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 22)
	grid.add_theme_constant_override("v_separation", 22)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(grid)
	col.add_child(UITheme.spacer(12))
	Studio.purchase_completed.connect(func(_id: String) -> void: refresh())
	refresh()


func refresh() -> void:
	if grid == null:
		return
	_vip.visible = not GameManager.no_ads
	for c in grid.get_children():
		c.queue_free()
	for id in GameManager.VEHICLES:
		grid.add_child(_vehicle_card(id))
	grid.add_child(_item_card("hint", "Hint Bundle x5", "%d" % LiveOps.get_int("brainquest.hintBundlePrice", 200), "coin", _buy_hints))
	if Studio.rewarded_enabled("freeCoins"):
		grid.add_child(_item_card("video", "Free %d Coins" % LiveOps.get_int("economy.videoCoins", 50), "Watch", "", _free_coins))
	else:
		grid.add_child(_item_card("video", "Free Coins", "Tomorrow", "", func() -> void: main.toast("Come back tomorrow for more free coins!")))
	grid.add_child(_item_card("gem", "Gem Pack x60", Studio.product_price("gems_pack"), "", func() -> void: Studio.purchase("gems_pack")))
	grid.add_child(_item_card("coin", "Coin Chest x2,500", Studio.product_price("coin_chest"), "", func() -> void: Studio.purchase("coin_chest")))


func _vip_banner() -> PanelContainer:
	var card := UITheme.card(UITheme.PURPLE, UITheme.PURPLE_DARK, 26)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 20)
	card.add_child(h)
	var crown := IconRect.new()
	crown.kind = "crown"
	crown.custom_minimum_size = Vector2(150, 150)
	h.add_child(crown)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(v)
	v.add_child(UITheme.label("VIP NO-ADS", 48, UITheme.GOLD, UITheme.PURPLE_DARK))
	v.add_child(UITheme.rich("No more full-screen or banner ads. Forever.", 30, Color.WHITE))
	var b := UITheme.make_button(Studio.product_price(LiveOps.get_str("shop.removeAdsProductId", "remove_ads")), UITheme.GOLD, UITheme.GOLD_DARK, 40, 110)
	b.custom_minimum_size = Vector2(220, 110)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(func() -> void: Studio.purchase("remove_ads", func(ok: bool) -> void:
		if ok:
			main.toast("VIP activated. Enjoy ad-free patrols!")
			main._update_banner()))
	h.add_child(b)
	return card


func _card_shell(art: Control, title: String) -> Array:
	var card := UITheme.card(UITheme.CREAM, UITheme.CREAM_EDGE, 18)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	card.add_child(v)
	art.custom_minimum_size = Vector2(0, 190)
	v.add_child(art)
	var l := UITheme.label(title, 32, UITheme.INK, Color(0, 0, 0, 0), HORIZONTAL_ALIGNMENT_CENTER)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(0, 84)
	v.add_child(l)
	return [card, v]


func _vehicle_card(id: String) -> PanelContainer:
	var info: Dictionary = GameManager.VEHICLES[id]
	var art := Panel.new()
	art.add_theme_stylebox_override("panel", UITheme.box(Color("#DCEFFB"), Color("#B3D9F2"), 18, 0, 0, 0))
	art.clip_contents = true
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var car := VehicleNode.new()
	car.style = id
	car.scale = Vector2(0.62, 0.62)
	art.add_child(car)
	art.resized.connect(func() -> void: car.position = Vector2(art.size.x / 2.0, art.size.y * 0.62))
	var shell := _card_shell(art, str(info["name"]))
	var v: VBoxContainer = shell[1]
	var owned := GameManager.owned_vehicles.has(id)
	var equipped := GameManager.equipped_vehicle == id
	var b: Button
	if equipped:
		b = UITheme.make_button("EQUIPPED", UITheme.GREEN, UITheme.GREEN_DARK, 32, 96)
		b.disabled = true
	elif owned:
		b = UITheme.make_button("EQUIP", UITheme.BLUE, UITheme.BLUE_DARK, 34, 96)
		b.pressed.connect(func() -> void:
			GameManager.equip_vehicle(id)
			AudioSynth.play_unlock()
			refresh())
	else:
		var gem: bool = info["currency"] == "gems"
		b = _price_button(UITheme.format_int(int(info["price"])), "gem" if gem else "coin")
		b.pressed.connect(func() -> void:
			if GameManager.buy_vehicle(id):
				AudioSynth.play_unlock()
				main.toast("%s unlocked!" % info["name"])
				Studio.log_event("vehicle_buy", {"id": id})
				refresh()
			else:
				AudioSynth.play_error()
				main.toast("Not enough %s." % ("gems" if gem else "coins")))
	v.add_child(b)
	return shell[0]


func _item_card(icon: String, title: String, price: String, price_icon: String, action: Callable) -> PanelContainer:
	var art := IconRect.new()
	art.kind = icon
	var shell := _card_shell(art, title)
	var b := _price_button(price, price_icon)
	b.pressed.connect(action)
	(shell[1] as VBoxContainer).add_child(b)
	return shell[0]


func _price_button(text: String, icon: String) -> Button:
	var b := UITheme.make_button(("      " + text) if icon != "" else text, UITheme.GREEN, UITheme.GREEN_DARK, 34, 96)
	if icon != "":
		var ic := IconRect.new()
		ic.kind = icon
		ic.size = Vector2(54, 54)
		ic.position = Vector2(26, 18)
		b.add_child(ic)
	return b


func _buy_hints() -> void:
	var price := LiveOps.get_int("brainquest.hintBundlePrice", 200)
	if GameManager.spend_coins(price):
		GameManager.add_hints(5)
		AudioSynth.play_coin()
		main.toast("+5 Hints!")
	else:
		AudioSynth.play_error()
		main.toast("Not enough coins. Watch a video for free coins!")


func _free_coins() -> void:
	Studio.show_rewarded("freeCoins", func() -> void:
		GameManager.add_coins(LiveOps.get_int("economy.videoCoins", 50))
		AudioSynth.play_coin()
		refresh())
