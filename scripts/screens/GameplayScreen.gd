extends VBoxContainer
## Gameplay: top bar (Back, level pill, Hint, Restart), status pill, riddle prompt, stage with
## the puzzle controller, bottom dock (Undo, Hint, Rules + progress), and the Rules / Victory /
## Fail modals with rewards, rewarded videos, review prompt and interstitial pacing.

const ESCORT := preload("res://scripts/puzzles/EscortPuzzleController.gd")
const TRICK := preload("res://scripts/puzzles/TrickPuzzleController.gd")

var main: Node
var level: Dictionary = {}
var is_daily := false
var controller: Control
var stage: Control
var _status: PanelContainer
var _hint_label: RichTextLabel
var _hint_badge: Label
var _progress: ProgressBar
var _used_hint := false
var _ended := false


func setup(params: Dictionary) -> void:
	level = params.get("level", {})
	is_daily = bool(params.get("daily", false))


func _ready() -> void:
	add_theme_constant_override("separation", 14)
	_build_top_bar()
	var sc := CenterContainer.new()
	_status = UITheme.pill("", Color("#455A64"), UITheme.ASPHALT_DARK, "", 34)
	sc.add_child(_status)
	add_child(sc)

	var prompt_card := UITheme.card(UITheme.CREAM, UITheme.CREAM_EDGE, 20)
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 6)
	prompt_card.add_child(pv)
	pv.add_child(UITheme.rich(str(level.get("prompt", "")), 31, UITheme.INK))
	_hint_label = UITheme.rich("", 30, UITheme.GREEN_DARK)
	_hint_label.visible = false
	pv.add_child(_hint_label)
	add_child(prompt_card)

	stage = Control.new()
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.clip_contents = true
	add_child(stage)
	_build_dock()
	_load_controller()
	Studio.log_event("level_start", {"level": _id_str(), "daily": is_daily})


func _build_top_bar() -> void:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 12)
	var back := UITheme.icon_button("back", UITheme.BLUE, UITheme.BLUE_DARK, 108)
	back.pressed.connect(_go_back)
	bar.add_child(back)
	var title := "DAILY · %s" % str(level.get("title", "")).replace("Daily: ", "") if is_daily else "LVL %s · %s" % [_id_str(), str(level.get("mode", "")).to_upper()]
	var pill := UITheme.pill(title, UITheme.ORANGE, UITheme.ORANGE_DARK, "star", 30)
	pill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_child(pill)
	var hint := UITheme.icon_button("hint", UITheme.GOLD, UITheme.GOLD_DARK, 108)
	hint.pressed.connect(use_hint)
	_hint_badge = UITheme.label("", 26, Color.WHITE, UITheme.BLUE_DARK, HORIZONTAL_ALIGNMENT_CENTER)
	var badge := PanelContainer.new()
	badge.add_theme_stylebox_override("panel", UITheme.box(UITheme.BLUE, UITheme.BLUE_DARK, 22, 3, 2, 8))
	badge.add_child(_hint_badge)
	badge.position = Vector2(64, -14)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint.add_child(badge)
	bar.add_child(hint)
	var restart := UITheme.icon_button("restart", UITheme.BLUE, UITheme.BLUE_DARK, 108)
	restart.pressed.connect(restart_level)
	bar.add_child(restart)
	add_child(bar)
	_refresh_hint_badge()


func _build_dock() -> void:
	var dock := PanelContainer.new()
	var sb := UITheme.box(UITheme.DOCK, UITheme.DOCK_EDGE, 30, 8, 3, 22)
	dock.add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	dock.add_child(v)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 70)
	v.add_child(row)
	var undo := UITheme.dock_button("undo", "Undo", UITheme.BLUE, UITheme.BLUE_DARK, 128)
	(undo.get_node("Btn") as Button).pressed.connect(func() -> void:
		if controller == null or not controller.undo():
			main.toast("Nothing to undo yet."))
	row.add_child(undo)
	var hint := UITheme.dock_button("hint", "Hint", UITheme.GOLD, UITheme.GOLD_DARK, 128)
	(hint.get_node("Btn") as Button).pressed.connect(use_hint)
	row.add_child(hint)
	var rules := UITheme.dock_button("rules", "Rules", UITheme.PURPLE, UITheme.PURPLE_DARK, 128)
	(rules.get_node("Btn") as Button).pressed.connect(show_rules)
	row.add_child(rules)
	_progress = UITheme.progress_bar(UITheme.GOLD, Color("#B9773F"), 30)
	_progress.max_value = 1.0
	_progress.step = 0.01
	v.add_child(_progress)
	add_child(dock)


func _load_controller() -> void:
	var script: GDScript = ESCORT if level.get("type", "") == "escort" else TRICK
	controller = script.new()
	controller.setup(level)
	controller.set_anchors_preset(Control.PRESET_FULL_RECT)
	controller.solved.connect(_on_solved)
	controller.failed.connect(_on_failed)
	controller.status_changed.connect(func(t: String) -> void: UITheme.set_pill_text(_status, t))
	controller.progress_changed.connect(func(f: float) -> void:
		var tw := _progress.create_tween()
		tw.tween_property(_progress, "value", f, 0.3))
	controller.toast.connect(func(t: String) -> void: main.toast(t))
	stage.add_child(controller)
	if GameManager.levels_played == 0 and int(level.get("id", 0)) == 1 and not is_daily:
		show_rules.call_deferred()


func _id_str() -> String:
	var id: Variant = level.get("id", "")
	return str(int(id)) if typeof(id) == TYPE_FLOAT or typeof(id) == TYPE_INT else str(id)


func _refresh_hint_badge() -> void:
	if _hint_badge:
		_hint_badge.text = str(GameManager.hints) if GameManager.hints > 0 else "+"


# --- Actions ----------------------------------------------------------------
func _go_back() -> void:
	main.show_screen("home" if is_daily else "map", {} if is_daily else {"level": int(level.get("id", 1))})


func restart_level() -> void:
	main.show_screen("gameplay", {"level": level, "daily": is_daily})


func use_hint() -> void:
	if _ended or controller == null:
		return
	if GameManager.hints <= 0:
		_offer_hints()
		return
	var text: String = controller.hint()
	if text == "":
		return
	GameManager.use_hint()
	_used_hint = true
	_refresh_hint_badge()
	_hint_label.text = "[b]Hint:[/b] " + text
	_hint_label.visible = true
	AudioSynth.play_select()
	Studio.log_event("hint_used", {"level": _id_str()})


func _offer_hints() -> void:
	var vb: VBoxContainer = main.open_modal("OUT OF HINTS", UITheme.GOLD_DARK)
	vb.add_child(UITheme.rich("Get more hints to crack the case!", 36, UITheme.INK, true))
	var price := LiveOps.get_int("puzzle.hintPrice", 100)
	var specs := []
	if Studio.rewarded_enabled("boosters"):
		specs.append(["+1 Hint (video)", UITheme.GREEN, UITheme.GREEN_DARK, func() -> void:
			main.close_modal()
			Studio.show_rewarded("boosters", func() -> void:
				GameManager.add_hints(1)
				_refresh_hint_badge()
				main.toast("+1 Hint!"))])
	specs.append(["3 Hints · %d coins" % price, UITheme.GOLD, UITheme.GOLD_DARK, func() -> void:
		if GameManager.spend_coins(price):
			GameManager.add_hints(3)
			_refresh_hint_badge()
			main.close_modal()
			AudioSynth.play_coin()
		else:
			main.close_modal()
			main.toast("Not enough coins.")
			if LiveOps.get_bool("shop.notEnoughCoinsOpensShop", true):
				main.show_screen("shop")])
	for s in specs:
		var b := UITheme.make_button(s[0], s[1], s[2], 38, 110)
		b.pressed.connect(s[3])
		vb.add_child(b)


func show_rules() -> void:
	var vb: VBoxContainer = main.open_modal("RULES", UITheme.PURPLE)
	vb.add_child(UITheme.label(str(level.get("title", "")), 40, UITheme.INK, Color(0, 0, 0, 0), HORIZONTAL_ALIGNMENT_CENTER))
	var text := ""
	for r in level.get("rules", []):
		text += "•  %s\n" % str(r)
	vb.add_child(UITheme.rich(text.strip_edges(), 33, UITheme.INK))
	var ok := UITheme.primary_button("GOT IT", 44, 110)
	ok.pressed.connect(main.close_modal)
	vb.add_child(ok)


# --- Results ----------------------------------------------------------------
func _on_solved(stars: int, moves: int) -> void:
	if _ended:
		return
	_ended = true
	if _used_hint and level.get("type", "") == "escort":
		stars = min(stars, 2)
	var id: Variant = level.get("id", 0)
	var lvl_id := int(id) if typeof(id) != TYPE_STRING else 0
	var reward := GameManager.complete_level(lvl_id, stars, is_daily)
	Studio.log_event("level_win", {"level": _id_str(), "stars": stars, "moves": moves, "daily": is_daily})
	AudioSynth.play_victory()
	var vb: VBoxContainer = main.open_modal("CASE SOLVED!", UITheme.GREEN_DARK, false)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	vb.add_child(row)
	for k in 3:
		var st := IconRect.new()
		st.kind = "star" if k < stars else "star_empty"
		st.custom_minimum_size = Vector2(150, 150) if k == 1 else Vector2(120, 120)
		row.add_child(st)
		if k < stars:
			st.modulate.a = 0.0
			var tw := st.create_tween()
			tw.tween_interval(0.25 + k * 0.25)
			tw.tween_callback(func() -> void:
				AudioSynth.play_star(k)
				UITheme.pop_in(st))
	var msg := "Solved in [b]%d[/b] moves." % moves if level.get("type", "") == "escort" else "Brilliant deduction, Detective!"
	if is_daily and int(reward.get("streak_bonus", 0)) > 0:
		msg += "\n[color=#D35400][b]Streak bonus +%d![/b][/color]" % int(reward["streak_bonus"])
	vb.add_child(UITheme.rich(msg, 34, UITheme.INK, true))
	var rewards_row := HBoxContainer.new()
	rewards_row.alignment = BoxContainer.ALIGNMENT_CENTER
	rewards_row.add_theme_constant_override("separation", 24)
	var coin_pill := UITheme.pill("+%d" % int(reward["coins"]), UITheme.GOLD, UITheme.GOLD_DARK, "coin", 40)
	rewards_row.add_child(coin_pill)
	rewards_row.add_child(UITheme.pill("+%d IQ" % int(reward["iq"]), UITheme.PURPLE, UITheme.PURPLE_DARK, "iq", 40))
	vb.add_child(rewards_row)
	if LiveOps.get_bool("rewards.doubleWithVideo", true) and Studio.rewarded_enabled("doubleCoins"):
		var dbl := UITheme.make_button("x2 Coins  (watch video)", UITheme.SKY, UITheme.SKY_DARK, 38, 100)
		dbl.pressed.connect(func() -> void:
			dbl.disabled = true
			Studio.show_rewarded("doubleCoins", func() -> void:
				GameManager.add_coins(int(reward["coins"]))
				UITheme.set_pill_text(coin_pill, "+%d" % (int(reward["coins"]) * 2))
				AudioSynth.play_coin()))
		vb.add_child(dbl)
	var has_next := not is_daily and lvl_id < GameManager.level_count()
	var next_text := "NEXT LEVEL  >" if has_next else ("HOME" if is_daily else "BACK TO MAP")
	var next := UITheme.primary_button(next_text, 50, 124)
	next.pressed.connect(func() -> void:
		main.close_modal()
		_after_win(stars, func() -> void:
			if has_next:
				main.start_level(GameManager.get_level(lvl_id + 1))
			elif is_daily:
				main.show_screen("home")
			else:
				main.show_screen("map")))
	vb.add_child(next)
	var replay := UITheme.make_button("Replay", UITheme.GREY, UITheme.GREY_DARK, 34, 90)
	replay.pressed.connect(func() -> void:
		main.close_modal()
		_after_win(stars, restart_level))
	vb.add_child(replay)


## Review prompt is shown INSTEAD of the full-screen ad that time (studio rule).
func _after_win(stars: int, proceed: Callable) -> void:
	if Studio.should_ask_review(stars):
		main.show_review_prompt(proceed)
	else:
		Studio.maybe_show_interstitial(false, proceed)


func _on_failed(reason: String) -> void:
	if _ended:
		return
	GameManager.record_fail()
	Studio.log_event("level_fail", {"level": _id_str(), "daily": is_daily})
	var vb: VBoxContainer = main.open_modal("CASE FAILED", UITheme.RED, false)
	var face := PanelContainer.new()
	face.add_theme_stylebox_override("panel", UITheme.box(Color("#FDEDEC"), Color("#F5B7B1"), 20, 4, 2, 20))
	face.add_child(UITheme.rich(reason, 36, UITheme.INK, true))
	vb.add_child(face)
	if controller.can_undo() and LiveOps.get_bool("brainquest.continueWithVideo", true) and Studio.rewarded_enabled("continue"):
		var cont := UITheme.make_button("Undo last move  (video)", UITheme.SKY, UITheme.SKY_DARK, 38, 110)
		cont.pressed.connect(func() -> void:
			main.close_modal()
			Studio.show_rewarded("continue", func() -> void:
				controller.undo()
				main.toast("Back one move. You've got this!")))
		vb.add_child(cont)
	var retry := UITheme.primary_button("RETRY", 50, 124)
	retry.pressed.connect(func() -> void:
		main.close_modal()
		Studio.maybe_show_interstitial(true, restart_level))
	vb.add_child(retry)
	var back := UITheme.make_button("Back to map", UITheme.GREY, UITheme.GREY_DARK, 34, 90)
	back.pressed.connect(func() -> void:
		main.close_modal()
		_go_back())
	vb.add_child(back)
