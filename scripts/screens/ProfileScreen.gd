extends ScrollContainer
## Profile: detective avatar, IQ shield badge, skill meters, stats grid, reset progress.

var main: Node
var col: VBoxContainer


func setup(_params: Dictionary) -> void:
	pass


func build_header(slot: HBoxContainer) -> void:
	var ic := IconRect.new()
	ic.kind = "profile"
	ic.custom_minimum_size = Vector2(100, 100)
	slot.add_child(ic)
	slot.add_child(UITheme.label("PROFILE", 54, Color.WHITE, UITheme.BLUE_DARK))


func _ready() -> void:
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col = VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 26)
	add_child(col)
	refresh()


func refresh() -> void:
	if col == null:
		return
	for c in col.get_children():
		c.queue_free()
	# identity card
	var id_card := UITheme.card()
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 24)
	id_card.add_child(h)
	var av := IconRect.new()
	av.kind = "detective"
	av.custom_minimum_size = Vector2(210, 210)
	h.add_child(av)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(info)
	info.add_child(UITheme.label("Detective", 50, UITheme.INK))
	info.add_child(UITheme.label(GameManager.rank_name(), 34, UITheme.BROWN))
	info.add_child(UITheme.label("Total stars: %d / %d" % [GameManager.total_stars(), GameManager.level_count() * 3], 32, UITheme.INK_SOFT))
	var shield := Control.new()
	shield.custom_minimum_size = Vector2(190, 210)
	var sh_icon := IconRect.new()
	sh_icon.kind = "shield"
	sh_icon.set_anchors_preset(Control.PRESET_FULL_RECT)
	shield.add_child(sh_icon)
	var iq := UITheme.label("IQ\n%d" % GameManager.iq_score, 40, Color.WHITE, Color("#8A5A00"), HORIZONTAL_ALIGNMENT_CENTER)
	iq.set_anchors_preset(Control.PRESET_FULL_RECT)
	iq.offset_top = 20
	iq.offset_bottom = -30
	shield.add_child(iq)
	h.add_child(shield)
	col.add_child(id_card)

	# skill meters
	var skills := UITheme.card()
	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 14)
	skills.add_child(sv)
	sv.add_child(UITheme.label("Detective Skills", 42, UITheme.INK))
	var escort_stars := 0
	var trick_stars := 0
	for l in GameManager.levels:
		var s := GameManager.stars_for(int(l["id"]))
		if l.get("type", "") == "escort":
			escort_stars += s
		else:
			trick_stars += s
	var n_escort := 0
	var n_trick := 0
	for l in GameManager.levels:
		if l.get("type", "") == "escort":
			n_escort += 3
		else:
			n_trick += 3
	var speed: float = clamp((GameManager.stars_for(5) / 3.0) * 0.6 + min(GameManager.daily_streak(), 7) / 7.0 * 0.4, 0.0, 1.0)
	_skill(sv, "Logic & Deduction", float(escort_stars) / max(1, n_escort), UITheme.BLUE)
	_skill(sv, "Lateral Thinking", float(trick_stars) / max(1, n_trick), UITheme.PURPLE)
	_skill(sv, "Speed & Focus", speed, UITheme.ORANGE)
	col.add_child(skills)

	# stats grid (2 columns)
	var stats_card := UITheme.card()
	var stv := VBoxContainer.new()
	stv.add_theme_constant_override("separation", 14)
	stats_card.add_child(stv)
	stv.add_child(UITheme.label("Case File", 42, UITheme.INK))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 18)
	stv.add_child(grid)
	var st := GameManager.stats
	for pair in [
		["Cases solved", str(GameManager.solved_count())],
		["Daily streak", "%d (best %d)" % [GameManager.daily_streak(), int(GameManager.daily.get("best", 0))]],
		["Escorts done", str(int(st.get("escort_wins", 0)))],
		["Riddles cracked", str(int(st.get("trick_wins", 0)))],
		["Hints left", str(GameManager.hints)],
		["Vehicles", "%d / %d" % [GameManager.owned_vehicles.size(), GameManager.VEHICLES.size()]],
	]:
		var cell := PanelContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_theme_stylebox_override("panel", UITheme.box(Color("#EAF6FD"), Color("#B3D9F2"), 18, 4, 2, 16))
		var cv := VBoxContainer.new()
		cell.add_child(cv)
		cv.add_child(UITheme.label(pair[0], 28, UITheme.INK_SOFT))
		cv.add_child(UITheme.label(pair[1], 38, UITheme.INK))
		grid.add_child(cell)
	col.add_child(stats_card)

	var reset := UITheme.make_button("Reset progress", UITheme.RED, UITheme.RED_DARK, 36, 100)
	reset.pressed.connect(_confirm_reset)
	col.add_child(reset)
	col.add_child(UITheme.label(LiveOps.status_line(), 24, Color.WHITE, UITheme.BLUE_DARK, HORIZONTAL_ALIGNMENT_CENTER))
	col.add_child(UITheme.spacer(10))


func _skill(parent: VBoxContainer, name_text: String, value: float, color: Color) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var l := UITheme.label(name_text, 32, UITheme.INK)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	row.add_child(UITheme.label("%d%%" % int(round(value * 100.0)), 32, color.darkened(0.2)))
	var bar := UITheme.progress_bar(color, Color("#E0E0E0"), 36)
	bar.max_value = 1.0
	bar.step = 0.01
	bar.value = value
	parent.add_child(bar)


func _confirm_reset() -> void:
	var vb: VBoxContainer = main.open_modal("RESET PROGRESS?", UITheme.RED)
	vb.add_child(UITheme.rich("All stars, levels, coins and vehicles will be reset. Purchases (VIP No-Ads) are kept.", 34, UITheme.INK, true))
	main.modal_buttons(vb, [
		["Cancel", UITheme.GREY, UITheme.GREY_DARK, main.close_modal],
		["Reset", UITheme.RED, UITheme.RED_DARK, func() -> void:
			GameManager.reset_progress()
			main.close_modal()
			main.toast("Progress reset. Welcome, Rookie!")
			main.show_screen("profile")],
	])
