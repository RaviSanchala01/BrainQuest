extends ScrollContainer
## Home: Chief avatar + rank + IQ (in the top HUD), Daily Patrol Challenge, chapter progress,
## Highway Escort / Crime Riddles mode cards, Live Ops announcement, daily login reward.

static var _login_checked_on := ""

var main: Node
var _daily_btn: Button
var _daily_wrap: Control
var _streak_label: Label
var _chapter_bar: ProgressBar
var _chapter_label: Label
var _chapter_pct: Label
var _iq_pill: PanelContainer
var _rank_label: Label


func setup(_params: Dictionary) -> void:
	pass


func build_header(slot: HBoxContainer) -> void:
	var av := IconRect.new()
	av.kind = "chief"
	av.custom_minimum_size = Vector2(112, 112)
	slot.add_child(av)
	var badge := PanelContainer.new()
	badge.add_theme_stylebox_override("panel", UITheme.box(UITheme.BROWN, UITheme.BROWN_DARK, 18, 5, 2, 12))
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_rank_label = UITheme.label(GameManager.rank_name().replace(" ", "\n"), 24, Color("#FFE0B2"), UITheme.BROWN_DARK, HORIZONTAL_ALIGNMENT_CENTER)
	badge.add_child(_rank_label)
	slot.add_child(badge)
	_iq_pill = UITheme.pill(str(GameManager.iq_score), UITheme.PURPLE, UITheme.PURPLE_DARK, "iq", 34)
	_iq_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slot.add_child(_iq_pill)


func _ready() -> void:
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 28)
	add_child(col)
	col.add_child(UITheme.spacer(4))
	_build_announcement(col)
	_build_daily(col)
	_build_chapter(col)
	_build_modes(col)
	col.add_child(UITheme.spacer(10))
	refresh()
	_check_login_reward.call_deferred()


func refresh() -> void:
	if _iq_pill:
		UITheme.set_pill_text(_iq_pill, str(GameManager.iq_score))
	if _rank_label:
		_rank_label.text = GameManager.rank_name().replace(" ", "\n")
	var total := GameManager.level_count()
	var solved := GameManager.solved_count()
	if _chapter_bar:
		_chapter_bar.max_value = total
		_chapter_bar.value = solved
		_chapter_label.text = "Level %d / %d" % [min(GameManager.unlocked_level, total), total]
		_chapter_pct.text = "%d%% Complete" % int(round(100.0 * solved / max(1, total)))
	if _daily_btn:
		var on := LiveOps.get_bool("features.dailyChallenge", true)
		_daily_wrap.visible = on
		if GameManager.is_daily_done():
			_daily_btn.text = "DONE! BACK TOMORROW"
			_daily_btn.disabled = true
		else:
			_daily_btn.text = "PLAY NOW  >"
			_daily_btn.disabled = false
		var st := GameManager.daily_streak()
		_streak_label.text = "Streak: %d day%s  ·  Reward: %d coins" % [st, "" if st == 1 else "s", LiveOps.get_int("daily.reward", 100)]


func _build_announcement(col: VBoxContainer) -> void:
	if not LiveOps.get_bool("announce.enabled", false):
		return
	var card := UITheme.card(Color("#FFF3C4"), UITheme.GOLD_DARK)
	var v := VBoxContainer.new()
	card.add_child(v)
	var title := LiveOps.get_str("announce.title", "")
	if title != "":
		v.add_child(UITheme.label(title, 40, UITheme.INK))
	v.add_child(UITheme.rich(LiveOps.get_str("announce.text", ""), 32))
	var btn_text := LiveOps.get_str("announce.button", "")
	var link := LiveOps.get_str("announce.link", "")
	if btn_text != "" and link != "":
		var b := UITheme.make_button(btn_text, UITheme.BLUE, UITheme.BLUE_DARK, 34, 90)
		b.pressed.connect(func() -> void: OS.shell_open(link))
		v.add_child(b)
	col.add_child(card)


func _build_daily(col: VBoxContainer) -> void:
	var wrap := VBoxContainer.new()
	wrap.add_theme_constant_override("separation", -34)
	col.add_child(wrap)
	_daily_wrap = wrap
	var ribbon := PanelContainer.new()
	ribbon.add_theme_stylebox_override("panel", UITheme.box(UITheme.GOLD, UITheme.GOLD_DARK, 20, 8, 3, 28))
	ribbon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ribbon.z_index = 1
	ribbon.add_child(UITheme.label("DAILY PATROL CHALLENGE", 46, Color.WHITE, Color("#8A5A00"), HORIZONTAL_ALIGNMENT_CENTER))
	wrap.add_child(ribbon)
	var card := UITheme.card()
	wrap.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 18)
	card.add_child(v)
	v.add_child(UITheme.spacer(26))
	v.add_child(_daily_art())
	var lvl := GameManager.daily_level()
	var info := UITheme.label(str(lvl.get("title", "Daily case")), 36, UITheme.INK, Color(0, 0, 0, 0), HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(info)
	_streak_label = UITheme.label("", 30, UITheme.INK_SOFT, Color(0, 0, 0, 0), HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(_streak_label)
	var cc := CenterContainer.new()
	_daily_btn = UITheme.primary_button("PLAY NOW  >", 56, 128)
	_daily_btn.custom_minimum_size = Vector2(620, 128)
	_daily_btn.pressed.connect(func() -> void: main.start_level(GameManager.daily_level(), true))
	cc.add_child(_daily_btn)
	v.add_child(cc)


func _daily_art() -> Control:
	var art := Control.new()
	art.custom_minimum_size = Vector2(0, 360)
	art.clip_contents = true
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.draw.connect(func() -> void:
		var s := art.size
		art.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(s.x, 0), Vector2(s.x, s.y * 0.5), Vector2(0, s.y * 0.5)]), PackedColorArray([Color("#7ED0F5"), Color("#7ED0F5"), Color("#D8F1FF"), Color("#D8F1FF")]))
		for i in 9:
			var bw := s.x / 8.0
			var bh := s.y * (0.18 + 0.07 * ((i * 3) % 4))
			art.draw_rect(Rect2(i * bw - 10, s.y * 0.5 - bh, bw - 10, bh), Color("#B0BEC5"))
		art.draw_rect(Rect2(0, s.y * 0.5, s.x, s.y * 0.5), UITheme.ASPHALT)
		for i in 8:
			art.draw_rect(Rect2(i * s.x / 7.0, s.y * 0.74, s.x / 14.0, 10), Color(1, 1, 1, 0.8))
		for cx in [0.12, 0.6, 0.9]:
			var p := Vector2(s.x * cx, s.y * 0.9)
			art.draw_colored_polygon(PackedVector2Array([p + Vector2(-26, 0), p + Vector2(26, 0), p + Vector2(6, -64), p + Vector2(-6, -64)]), Color("#FF7043"))
			art.draw_rect(Rect2(p.x - 18, p.y - 44, 36, 10), Color.WHITE)
		# barrier
		art.draw_rect(Rect2(s.x * 0.66, s.y * 0.6, s.x * 0.3, 18), Color.WHITE)
		for i in 5:
			art.draw_rect(Rect2(s.x * 0.66 + i * s.x * 0.06, s.y * 0.6, s.x * 0.03, 18), Color("#E74C3C")))
	var car := VehicleNode.new()
	car.style = GameManager.equipped_vehicle
	car.scale = Vector2(0.95, 0.95)
	art.add_child(car)
	var cop := CharacterToken.new()
	cop.kind = "officer"
	cop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cop.size = Vector2(120, 156)
	art.add_child(cop)
	var robber := CharacterToken.new()
	robber.kind = "robber"
	robber.mouse_filter = Control.MOUSE_FILTER_IGNORE
	robber.size = Vector2(110, 143)
	art.add_child(robber)
	art.resized.connect(func() -> void:
		car.position = Vector2(art.size.x * 0.28, art.size.y * 0.66)
		cop.position = Vector2(art.size.x * 0.52, art.size.y * 0.3)
		robber.position = Vector2(art.size.x * 0.8, art.size.y * 0.22))
	return art


func _build_chapter(col: VBoxContainer) -> void:
	var card := UITheme.card()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	card.add_child(v)
	v.add_child(UITheme.label(str(GameManager.chapter.get("name", "Chapter 1: Metro Highway")), 44, UITheme.INK, Color(0, 0, 0, 0), HORIZONTAL_ALIGNMENT_CENTER))
	var stack := Control.new()
	stack.custom_minimum_size = Vector2(0, 60)
	v.add_child(stack)
	_chapter_bar = UITheme.progress_bar(UITheme.GREEN, UITheme.BROWN, 60)
	_chapter_bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	stack.add_child(_chapter_bar)
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 24
	row.offset_right = -24
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(row)
	_chapter_label = UITheme.label("", 30, Color.WHITE, UITheme.GREEN_DARK)
	_chapter_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_chapter_label)
	_chapter_pct = UITheme.label("", 30, Color.WHITE, UITheme.BROWN_DARK)
	row.add_child(_chapter_pct)
	card.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed: main.show_screen("map"))
	col.add_child(card)


func _build_modes(col: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	col.add_child(row)
	row.add_child(_mode_card("Highway Escort", "escort", UITheme.SKY))
	row.add_child(_mode_card("Crime Riddles", "trick", Color("#3E6A9A")))


func _mode_card(title: String, kind: String, art_color: Color) -> PanelContainer:
	var card := UITheme.card(UITheme.CREAM, UITheme.CREAM_EDGE, 18)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(v)
	var art := Panel.new()
	art.custom_minimum_size = Vector2(0, 230)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.add_theme_stylebox_override("panel", UITheme.box(art_color, art_color.darkened(0.3), 18, 0, 0, 0))
	art.clip_contents = true
	v.add_child(art)
	if kind == "escort":
		var car := VehicleNode.new()
		car.style = GameManager.equipped_vehicle
		car.scale = Vector2(0.75, 0.75)
		art.add_child(car)
		art.resized.connect(func() -> void: car.position = Vector2(art.size.x * 0.5, art.size.y * 0.66))
		var play := IconRect.new()
		play.kind = "play"
		art.add_child(play)
		art.resized.connect(func() -> void:
			play.size = Vector2(70, 70)
			play.position = art.size - Vector2(90, 90))
	else:
		var mag := IconRect.new()
		mag.kind = "magnifier"
		mag.set_anchors_preset(Control.PRESET_FULL_RECT)
		mag.offset_top = 24
		mag.offset_bottom = -24
		art.add_child(mag)
		var badge := IconRect.new()
		badge.kind = "badge"
		badge.size = Vector2(90, 90)
		art.add_child(badge)
		art.resized.connect(func() -> void: badge.position = art.size - Vector2(110, 110))
	var l := UITheme.label(title, 40, UITheme.INK, Color(0, 0, 0, 0), HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(l)
	card.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			UITheme.bounce(card)
			var id := GameManager.next_level_of(kind)
			if GameManager.is_unlocked(id):
				main.start_level(GameManager.get_level(id))
			else:
				main.toast("Solve earlier cases to unlock %s!" % title)
				main.show_screen("map"))
	return card


func _check_login_reward() -> void:
	if _login_checked_on == GameManager.today() or main.has_modal():
		return
	_login_checked_on = GameManager.today()
	var info := GameManager.check_login_reward()
	if info.is_empty():
		return
	var vb: VBoxContainer = main.open_modal("DAILY REWARD", UITheme.GREEN_DARK, false)
	vb.add_child(UITheme.rich("Welcome back, Detective! Day [b]%d[/b] of 7." % int(info["day"]), 36, UITheme.INK, true))
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	var rewards: Array = LiveOps.get_list("login.rewards", [50, 75, 100, 125, 150, 200, 300])
	for d in 7:
		var cell := PanelContainer.new()
		var today_cell: bool = d + 1 == int(info["day"])
		var past: bool = d + 1 < int(info["day"])
		var bg := UITheme.GREEN if today_cell else (Color("#C8E6C9") if past else Color("#FFF3E0"))
		cell.add_theme_stylebox_override("panel", UITheme.box(bg, bg.darkened(0.25), 16, 5, 2, 8))
		cell.custom_minimum_size = Vector2(180, 150)
		var cv := VBoxContainer.new()
		cv.alignment = BoxContainer.ALIGNMENT_CENTER
		cell.add_child(cv)
		cv.add_child(UITheme.label("Day %d" % (d + 1), 26, Color.WHITE if today_cell else UITheme.INK, Color(0, 0, 0, 0), HORIZONTAL_ALIGNMENT_CENTER))
		var ic := IconRect.new()
		ic.kind = "hint" if d == 6 else "coin"
		ic.custom_minimum_size = Vector2(0, 54)
		cv.add_child(ic)
		cv.add_child(UITheme.label(str(rewards[min(d, rewards.size() - 1)]), 28, Color.WHITE if today_cell else UITheme.INK, Color(0, 0, 0, 0), HORIZONTAL_ALIGNMENT_CENTER))
		grid.add_child(cell)
	var gc := CenterContainer.new()
	gc.add_child(grid)
	vb.add_child(gc)
	var specs := [["Claim", UITheme.BLUE, UITheme.BLUE_DARK, func() -> void:
		GameManager.claim_login_reward(info)
		AudioSynth.play_coin()
		main.close_modal()]]
	if LiveOps.get_bool("rewards.doubleWithVideo", true) and Studio.rewarded_enabled("doubleCoins"):
		specs.append(["Claim x2  (video)", UITheme.GREEN, UITheme.GREEN_DARK, func() -> void:
			main.close_modal()
			Studio.show_rewarded("doubleCoins", func() -> void:
				GameManager.claim_login_reward(info, 2)
				AudioSynth.play_coin())])
	main.modal_buttons(vb, specs)
