extends Node
## Automated smoke test. Run:  godot --headless --path . -- --selftest
## Optional screenshots (needs a GPU / xvfb):  godot --path . -- --shots=/abs/out/dir
## Checks every level is solvable within its par, the Live Ops resolver, and plays every
## level through the real UI until the victory modal appears.

var main: Node
var errors: Array[String] = []
var shots_dir := ""


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			shots_dir = a.substr(8)
	_run.call_deferred()


func check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   ", msg)
	else:
		print("  FAIL ", msg)
		errors.append(msg)


func frames(n: int = 3) -> void:
	for i in n:
		await get_tree().process_frame


func shot(name: String) -> void:
	if shots_dir == "":
		return
	await frames(4)
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(shots_dir.path_join(name + ".png"))
	print("  shot ", name)


func _run() -> void:
	print("== BrainQuest self-test ==")
	GameManager.reset_progress()
	GameManager.login["last_date"] = GameManager.today()   # skip login modal for deterministic flow
	_test_solvers()
	_test_resolver()
	await _test_ui()
	print("== %s (%d failures) ==" % ["PASS" if errors.is_empty() else "FAIL", errors.size()])
	for e in errors:
		print("   - ", e)
	get_tree().quit(0 if errors.is_empty() else 1)


func _all_levels() -> Array:
	var out := []
	out.append_array(GameManager.levels)
	out.append_array(GameManager.daily_pool)
	return out


func _test_solvers() -> void:
	print("-- solvers")
	for l in _all_levels():
		if l.get("type", "") == "escort":
			var c := EscortPuzzleController.new()
			c.setup(l)
			var left := {}
			for ch in l["characters"]:
				left[ch["type"]] = int(ch["count"])
			var path := c.solve_from(left, "L")
			check(path.size() == int(l["optimal_moves"]), "%s solvable in %d (par %d)" % [l["id"], path.size(), int(l["optimal_moves"])])
			c.free()
		elif l.get("trick", "") == "flashlight":
			var t := TrickPuzzleController.new()
			t.setup(l)
			t.times.clear()
			for x in l["agents"]:
				t.times.append(int(x))
			t.walk_cap = int(l.get("capacity", 2))
			var res := t.solve_alley(0, "L")
			check(int(res["cost"]) >= 0 and int(res["cost"]) <= int(l["time_limit"]), "%s best %d min <= %d" % [l["id"], int(res["cost"]), int(l["time_limit"])])
			t.free()


func _test_resolver() -> void:
	print("-- live ops resolver")
	var p := {
		"schema": 1, "version": 7,
		"values": {"ads.interstitial.startLevel": 6, "daily.reward": 80},
		"countryTiers": {"T1": ["US"], "T2": ["AE"]},
		"segments": [
			{"enabled": true, "when": {"countryTiers": ["T3"]}, "values": {"daily.reward": 120}},
			{"enabled": true, "when": {"payer": "payer"}, "values": {"ads.interstitial.enabled": false}},
			{"enabled": false, "when": {}, "values": {"daily.reward": 1}},
		],
		"schedules": [{"enabled": true, "from": "2026-12-20", "to": "2026-12-26", "values": {"theme.active": "christmas"}}],
	}
	var ctx := {"country": "IN", "installDays": 0, "payer": false, "engagement": "light", "appVersion": 1, "today": "2026-12-24"}
	var v := LiveOps.resolve(p, ctx)
	check(int(v["ads.interstitial.startLevel"]) == 6, "server value overrides default")
	check(int(v["daily.reward"]) == 120, "T3 segment applies (India)")
	check(bool(v["ads.interstitial.enabled"]) == true, "payer segment skipped for non-payer")
	check(str(v["theme.active"]) == "christmas", "schedule applies inside date range")
	ctx["country"] = "US"
	ctx["payer"] = true
	ctx["today"] = "2026-12-27"
	v = LiveOps.resolve(p, ctx)
	check(int(v["daily.reward"]) == 80 and bool(v["ads.interstitial.enabled"]) == false, "T1 payer segment")
	check(str(v["theme.active"]) == "default", "schedule ends after 'to' date")
	p["values"]["liveops.enabled"] = false
	v = LiveOps.resolve(p, ctx)
	check(int(v["ads.interstitial.startLevel"]) == 4, "kill switch restores defaults")


func _test_ui() -> void:
	print("-- screens")
	for s in ["home", "map", "shop", "profile"]:
		main.show_screen(s)
		await frames(4)
		check(main.current_name == s and is_instance_valid(main.current), "screen %s opens" % s)
		await shot("screen_" + s)
	main.show_settings()
	await frames(3)
	await shot("modal_settings")
	main.close_all_modals()
	print("-- play every level")
	GameManager.levels_played = 0
	for l in GameManager.levels:
		await _play(l, false)
	await _play(GameManager.daily_level(), true)
	check(GameManager.unlocked_level == GameManager.level_count(), "all levels unlocked after wins")
	check(GameManager.is_daily_done(), "daily challenge recorded")
	print("-- fail path")
	main.start_level(GameManager.get_level(1))
	await frames(6)
	var c: EscortPuzzleController = main.current.controller
	for t in c.tokens:
		if t.kind == "robber" and c.in_car.size() < 2:
			c._on_token_tapped(t)
	# load 2 robbers -> leaves 3 officers + 1 robber left: legal; send 2 officers instead to fail
	for t in c.in_car.duplicate():
		c._on_token_tapped(t)
	var sent := 0
	for t in c.tokens:
		if t.kind == "officer" and sent < 2:
			c._on_token_tapped(t)
			sent += 1
	c.press_go()
	await get_tree().create_timer(2.2).timeout
	check(main.has_modal(), "fail modal shown when robbers outnumber officers")
	await shot("modal_fail")
	main.close_all_modals()
	main.show_screen("home")
	await frames(3)


func _play(l: Dictionary, daily: bool) -> void:
	main.start_level(l, daily)
	await frames(8)
	var gp: Node = main.current
	main.close_all_modals()
	await frames(2)
	var c: Node = gp.controller
	if daily == false and int(l.get("id", 0)) == 1:
		await shot("gameplay_level1")
	var won := [false]
	c.solved.connect(func(_s: int, _m: int) -> void: won[0] = true)
	match str(l.get("type", "")) + ":" + str(l.get("trick", "")):
		"escort:":
			var ec := c as EscortPuzzleController
			var path := ec.solve_from(ec._counts("L"), ec.car_side)
			for mv in path:
				var need: Dictionary = mv.duplicate()
				for t in ec.tokens:
					if t.side == ec.car_side and int(need.get(t.kind, 0)) > 0:
						need[t.kind] = int(need[t.kind]) - 1
						ec._on_token_tapped(t)
				ec.press_go()
				await get_tree().create_timer(1.25).timeout
		"trick:laser_sun":
			var tc := c as TrickPuzzleController
			await shot("gameplay_laser_day")
			tc._go_night()
			await get_tree().create_timer(1.9).timeout
			await shot("gameplay_laser_night")
			tc._tap_vault()
			await get_tree().create_timer(1.9).timeout
		"trick:balance_scale":
			var tc := c as TrickPuzzleController
			tc._on_bar(tc.bars[0])
			tc._on_bar(tc.bars[1])
			await get_tree().create_timer(0.4).timeout
			tc._weigh()
			await get_tree().create_timer(1.2).timeout
			await shot("gameplay_scale")
			for b in tc.bars:
				if b.heavy:
					tc._on_bar(b)
			await get_tree().create_timer(0.6).timeout
		"trick:flashlight":
			var tc := c as TrickPuzzleController
			await shot("gameplay_alley_" + str(l["id"]))
			for i in 12:
				var res := tc.solve_alley(tc._alley_mask(), tc.light_side)
				if (res["move"] as Array).is_empty():
					break
				for idx in res["move"]:
					tc._on_agent(tc.agents[idx])
				tc._walk()
				await get_tree().create_timer(2.0).timeout
				if tc.finished:
					break
	await get_tree().create_timer(0.6).timeout
	check(won[0], "level %s solved through the UI" % str(l.get("id", "")))
	check(main.has_modal(), "victory modal shown for %s" % str(l.get("id", "")))
	if int(l.get("id", 0)) == 1 and not daily:
		await get_tree().create_timer(1.0).timeout
		await shot("modal_victory")
	main.close_all_modals()
	await frames(2)
