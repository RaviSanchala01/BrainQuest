class_name EscortPuzzleController
extends VBoxContainer
## Highway Escort (river-crossing) puzzles, fully driven by levels.json:
##   vehicle.capacity, vehicle.driver_types, characters[{type,count}], constraints[...]
## Constraint kinds:
##   outnumber       {predator, guard}  fail if predator > guard while guard > 0 on a curb
##   unattended_pair {a, b, guard}      fail if a and b share a curb without guard

signal solved(stars: int, moves: int)
signal failed(reason: String)
signal status_changed(text: String)
signal progress_changed(fraction: float)
signal toast(text: String)

const SLOT_COLS := 2
const SLOT_ROWS := 4

var level: Dictionary = {}
var capacity := 2
var driver_types: Array = []
var constraints: Array = []
var optimal := 0

var world: Control
var car: VehicleNode
var go_button: Button
var tokens: Array[CharacterToken] = []
var in_car: Array[CharacterToken] = []
var car_side := "L"
var moves := 0
var busy := false
var finished := false
var _undo: Array[Dictionary] = []
var _slots := {"L": [], "R": []}
var _car_scale := 0.8
var _tok_size := Vector2(110, 143)
var _laid_out := false


func setup(lvl: Dictionary) -> void:
	level = lvl
	var veh: Dictionary = lvl.get("vehicle", {})
	capacity = int(veh.get("capacity", 2))
	driver_types = veh.get("driver_types", [])
	constraints = lvl.get("constraints", [])
	optimal = int(lvl.get("optimal_moves", 0))


func _ready() -> void:
	add_theme_constant_override("separation", 12)
	world = Control.new()
	world.size_flags_vertical = Control.SIZE_EXPAND_FILL
	world.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	world.clip_contents = true
	world.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(world)
	world.draw.connect(_draw_world)
	world.resized.connect(_layout)

	var idx := 0
	for c in level.get("characters", []):
		for i in int(c.get("count", 1)):
			var t := CharacterToken.new()
			t.kind = str(c.get("type", "officer"))
			t.index = idx
			t.side = "L"
			idx += 1
			t.tapped.connect(_on_token_tapped)
			tokens.append(t)
			world.add_child(t)
	car = VehicleNode.new()
	car.style = GameManager.equipped_vehicle
	world.add_child(car)

	var cc := CenterContainer.new()
	go_button = UITheme.primary_button("GO", 72, 136)
	go_button.custom_minimum_size = Vector2(380, 136)
	go_button.pressed.connect(press_go)
	cc.add_child(go_button)
	add_child(cc)
	_emit_status()


# --- Layout ---------------------------------------------------------------
func _curb_w() -> float:
	return world.size.x * 0.25


func _layout() -> void:
	if world.size.x < 10:
		return
	var cw := _curb_w()
	var tw: float = min(cw * 0.46, 124.0)
	_tok_size = Vector2(tw, tw * 1.3)
	var hw := world.size.x - 2.0 * cw
	_car_scale = clamp((hw * 0.5) / 300.0, 0.5, 0.95)
	car.scale = Vector2(_car_scale, _car_scale)
	for t in tokens:
		t.size = _tok_size
	if not _laid_out:
		_slots = {"L": [], "R": []}
		for s in ["L", "R"]:
			_slots[s].resize(SLOT_COLS * SLOT_ROWS)
		for t in tokens:
			_take_slot(t, "L")
		_laid_out = true
	car.position = _car_pos(car_side)
	car.facing = 1 if car_side == "L" else -1
	_snap_all()
	world.queue_redraw()


func _car_pos(s: String) -> Vector2:
	var cw := _curb_w()
	var half := 145.0 * _car_scale
	var y := world.size.y * 0.62
	return Vector2(cw + half + 16.0, y) if s == "L" else Vector2(world.size.x - cw - half - 16.0, y)


func _slot_pos(s: String, slot: int) -> Vector2:
	var cw := _curb_w()
	var col := slot % SLOT_COLS
	var row := slot / SLOT_COLS
	var x0 := 0.0 if s == "L" else world.size.x - cw
	var gap := (cw - SLOT_COLS * _tok_size.x) / (SLOT_COLS + 1)
	var top := world.size.y * 0.30
	var pitch: float = min(_tok_size.y * 0.95, (world.size.y * 0.68) / SLOT_ROWS)
	var x := x0 + gap + col * (_tok_size.x + gap)
	if s == "R":
		x = x0 + cw - gap - (col + 1) * _tok_size.x - col * gap
	return Vector2(x, top + row * pitch)


func _seat_pos(i: int, count: int) -> Vector2:
	var seats := car.seat_offsets(max(count, capacity))
	var seat: Vector2 = seats[i] * _car_scale
	return car.position + seat - Vector2(_tok_size.x / 2.0, _tok_size.y * 0.32)


func _take_slot(t: CharacterToken, s: String) -> void:
	var arr: Array = _slots[s]
	for i in arr.size():
		if arr[i] == null:
			arr[i] = t
			t.slot = i
			t.side = s
			return
	arr.append(t)
	t.slot = arr.size() - 1
	t.side = s


func _free_slot(t: CharacterToken) -> void:
	if t.side in ["L", "R"] and t.slot >= 0:
		var arr: Array = _slots[t.side]
		if t.slot < arr.size() and arr[t.slot] == t:
			arr[t.slot] = null
	t.slot = -1


func _target_pos(t: CharacterToken) -> Vector2:
	if t.side == "car":
		return _seat_pos(in_car.find(t), in_car.size())
	return _slot_pos(t.side, t.slot)


func _snap_all() -> void:
	for t in tokens:
		t.position = _target_pos(t)


func _animate_to_targets(time: float = 0.22) -> void:
	for t in tokens:
		var p := _target_pos(t)
		if t.position.distance_to(p) > 1.0:
			var tw := t.create_tween()
			tw.tween_property(t, "position", p, time).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# --- Input ------------------------------------------------------------------
func _on_token_tapped(t: CharacterToken) -> void:
	if busy or finished:
		return
	_clear_highlights()
	if t.side == "car":
		in_car.erase(t)
		t.side = car_side
		_take_slot(t, car_side)
		AudioSynth.play_select()
	elif t.side == car_side:
		if in_car.size() >= capacity:
			AudioSynth.play_error()
			t.shake()
			toast.emit("The car is full (max %d)." % capacity)
			return
		_free_slot(t)
		t.side = "car"
		in_car.append(t)
		AudioSynth.play_select()
	else:
		AudioSynth.play_error()
		t.shake()
		toast.emit("The patrol car is on the other curb.")
		return
	_animate_to_targets()


func press_go() -> void:
	if busy or finished:
		return
	_clear_highlights()
	if in_car.is_empty():
		AudioSynth.play_error()
		toast.emit("Load at least one passenger first.")
		return
	if not driver_types.is_empty():
		var has_driver := false
		for t in in_car:
			if t.kind in driver_types:
				has_driver = true
		if not has_driver:
			AudioSynth.play_error()
			toast.emit("Only the %s can drive!" % _names(driver_types))
			return
	_push_undo()
	moves += 1
	busy = true
	go_button.disabled = true
	AudioSynth.play_engine()
	AudioSynth.play_siren()
	var to := "R" if car_side == "L" else "L"
	car.facing = 1 if to == "R" else -1
	_snap_passengers()
	var target := _car_pos(to)
	var dx := target.x - car.position.x
	car.driving = true
	var tw := create_tween().set_parallel(true)
	tw.tween_property(car, "position:x", target.x, 1.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	for t in in_car:
		tw.tween_property(t, "position:x", t.position.x + dx, 1.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.chain().tween_callback(_arrive.bind(to))
	_emit_status()


func _snap_passengers() -> void:
	for t in in_car:
		t.position = _seat_pos(in_car.find(t), in_car.size())


func _arrive(to: String) -> void:
	car.driving = false
	car_side = to
	for t in in_car.duplicate():
		in_car.erase(t)
		_take_slot(t, to)
	_animate_to_targets(0.3)
	busy = false
	go_button.disabled = false
	_emit_status()
	var reason := _check_state(_counts("L"), _counts("R"))
	if reason != "":
		finished = true
		AudioSynth.play_fail()
		await get_tree().create_timer(0.45).timeout
		failed.emit(reason)
		return
	if _counts("L").values().reduce(func(a, b): return a + b, 0) == 0:
		finished = true
		var stars := 3 if moves <= optimal else (2 if moves <= optimal + LiveOps.get_int("puzzle.parSlack", 4) else 1)
		await get_tree().create_timer(0.5).timeout
		solved.emit(stars, moves)


# --- Rules ------------------------------------------------------------------
func _types() -> Array:
	var out := []
	for c in level.get("characters", []):
		out.append(str(c["type"]))
	return out


func _counts(s: String) -> Dictionary:
	var d := {}
	for ty in _types():
		d[ty] = 0
	for t in tokens:
		var where := t.side
		if where == "car":
			where = car_side
		if where == s:
			d[t.kind] = int(d.get(t.kind, 0)) + 1
	return d


func _check_side(c: Dictionary) -> String:
	for rule in constraints:
		match str(rule.get("kind", "")):
			"outnumber":
				var p := int(c.get(rule["predator"], 0))
				var g := int(c.get(rule["guard"], 0))
				if g > 0 and p > g:
					return str(rule.get("message", "Rule broken!"))
			"unattended_pair":
				if int(c.get(rule["a"], 0)) > 0 and int(c.get(rule["b"], 0)) > 0 and int(c.get(rule["guard"], 0)) == 0:
					return str(rule.get("message", "Rule broken!"))
	return ""


func _check_state(left: Dictionary, right: Dictionary) -> String:
	var r := _check_side(left)
	return r if r != "" else _check_side(right)


# --- Undo / continue ---------------------------------------------------------
func _push_undo() -> void:
	var sides := []
	var slots := []
	for t in tokens:
		sides.append(t.side if t.side != "car" else car_side)
		slots.append(t.slot)
	_undo.append({"sides": sides, "car_side": car_side, "moves": moves})


func can_undo() -> bool:
	return not _undo.is_empty() and not busy


func undo() -> bool:
	if not can_undo():
		return false
	var snap: Dictionary = _undo.pop_back()
	in_car.clear()
	_slots = {"L": [], "R": []}
	for s in ["L", "R"]:
		_slots[s].resize(SLOT_COLS * SLOT_ROWS)
	car_side = snap["car_side"]
	moves = int(snap["moves"])
	for i in tokens.size():
		tokens[i].slot = -1
		_take_slot(tokens[i], snap["sides"][i])
	finished = false
	car.facing = 1 if car_side == "L" else -1
	var tw := create_tween()
	tw.tween_property(car, "position", _car_pos(car_side), 0.35).set_trans(Tween.TRANS_SINE)
	_animate_to_targets(0.3)
	_clear_highlights()
	_emit_status()
	AudioSynth.play_whoosh()
	return true


# --- Hint: BFS solver over (left counts, car side) --------------------------
func hint() -> String:
	if busy or finished:
		return ""
	var path := solve_from(_counts("L"), car_side)
	if path.is_empty():
		return "This position can't be solved. Try Undo or Restart."
	var move: Dictionary = path[0]
	# highlight tokens to put in the car (prefer ones already loaded)
	_clear_highlights()
	var need := move.duplicate()
	var wrong_in_car := false
	for t in in_car:
		if int(need.get(t.kind, 0)) > 0:
			need[t.kind] = int(need[t.kind]) - 1
		else:
			wrong_in_car = true
			t.highlight = true
	if wrong_in_car:
		return "Unload the glowing passenger first."
	var any := false
	for t in tokens:
		if t.side == car_side and int(need.get(t.kind, 0)) > 0:
			need[t.kind] = int(need[t.kind]) - 1
			t.highlight = true
			any = true
	var names := []
	for k in move:
		for i in int(move[k]):
			names.append(CharacterToken.NAMES.get(k, k))
	if not any:
		return "Press GO to drive %s across!" % " + ".join(names)
	return "Load the %s, then press GO." % " + ".join(names)


func _clear_highlights() -> void:
	for t in tokens:
		if t.highlight:
			t.highlight = false


static func _key(left: Dictionary, side: String, types: Array) -> String:
	var parts := []
	for ty in types:
		parts.append(str(int(left.get(ty, 0))))
	return ",".join(parts) + "|" + side


## Returns the shortest list of moves (each {type: count}) from this state to the goal.
func solve_from(left: Dictionary, side: String) -> Array:
	var types := _types()
	var totals := {}
	for c in level.get("characters", []):
		totals[str(c["type"])] = int(c.get("count", 1))
	var start_key := _key(left, side, types)
	var queue: Array = [[left.duplicate(), side]]
	var prev := {start_key: null}
	var via := {}
	var head := 0
	while head < queue.size():
		var cur: Array = queue[head]
		head += 1
		var cl: Dictionary = cur[0]
		var cs: String = cur[1]
		var ck := _key(cl, cs, types)
		var all_right := true
		for ty in types:
			if int(cl[ty]) > 0:
				all_right = false
		if all_right and cs == "R":
			var path := []
			var k: Variant = ck
			while prev[k] != null:
				path.push_front(via[k])
				k = prev[k]
			return path
		var here := {}
		for ty in types:
			here[ty] = int(cl[ty]) if cs == "L" else int(totals[ty]) - int(cl[ty])
		for mv in _loads(here, types, 0, {}, 0):
			if not driver_types.is_empty():
				var ok := false
				for d in driver_types:
					if int(mv.get(d, 0)) > 0:
						ok = true
				if not ok:
					continue
			var nl := cl.duplicate()
			for ty in mv:
				nl[ty] = int(nl[ty]) - int(mv[ty]) if cs == "L" else int(nl[ty]) + int(mv[ty])
			var ns := "R" if cs == "L" else "L"
			var nk := _key(nl, ns, types)
			if prev.has(nk):
				continue
			var nr := {}
			for ty in types:
				nr[ty] = int(totals[ty]) - int(nl[ty])
			if _check_state(nl, nr) != "":
				continue
			prev[nk] = ck
			via[nk] = mv
			queue.append([nl, ns])
	return []


## All non-empty passenger multisets of size <= capacity from `avail`.
func _loads(avail: Dictionary, types: Array, i: int, cur: Dictionary, n: int) -> Array:
	var out := []
	if i >= types.size():
		if n > 0:
			out.append(cur.duplicate())
		return out
	var ty: String = types[i]
	for k in range(0, min(int(avail[ty]), capacity - n) + 1):
		var nxt := cur.duplicate()
		if k > 0:
			nxt[ty] = k
		out.append_array(_loads(avail, types, i + 1, nxt, n + k))
	return out


# --- Status / drawing -------------------------------------------------------
func _names(types: Array) -> String:
	var n := []
	for t in types:
		n.append(CharacterToken.NAMES.get(t, t))
	return " or ".join(n)


func _emit_status() -> void:
	status_changed.emit("Escort Moves: %d/%d" % [moves, optimal])
	var right := 0
	for t in tokens:
		if t.side == "R":
			right += 1
	progress_changed.emit(float(right) / float(max(1, tokens.size())))


func _draw_world() -> void:
	var w := world.size.x
	var h := world.size.y
	var cw := _curb_w()
	# asphalt
	world.draw_rect(Rect2(cw, 0, w - 2 * cw, h), UITheme.ASPHALT)
	# tire marks / texture
	for i in 6:
		world.draw_line(Vector2(cw + 60 + i * 70, h * 0.1 + i * 40), Vector2(cw + 40 + i * 70, h * 0.9), Color(0, 0, 0, 0.06), 10)
	# lanes: 4 lanes, dashed white + double yellow centre
	var hw := w - 2 * cw
	for lane in [0.25, 0.75]:
		var x: float = cw + hw * lane
		var y := -20.0
		while y < h:
			world.draw_rect(Rect2(x - 5, y, 10, 44), Color(1, 1, 1, 0.85))
			y += 84.0
	world.draw_rect(Rect2(cw + hw * 0.5 - 10, 0, 6, h), Color("#FFD54F"))
	world.draw_rect(Rect2(cw + hw * 0.5 + 4, 0, 6, h), Color("#FFD54F"))
	# edge lines
	world.draw_rect(Rect2(cw + 6, 0, 6, h), Color(1, 1, 1, 0.9))
	world.draw_rect(Rect2(w - cw - 12, 0, 6, h), Color(1, 1, 1, 0.9))
	# crosswalk where the car crosses
	var cy := h * 0.62
	for i in 7:
		world.draw_rect(Rect2(cw + 20, cy - 110 + i * 34, 26, 20), Color(1, 1, 1, 0.35))
		world.draw_rect(Rect2(w - cw - 46, cy - 110 + i * 34, 26, 20), Color(1, 1, 1, 0.35))
	# curbs (sidewalks)
	for s in [0, 1]:
		var x0 := 0.0 if s == 0 else w - cw
		world.draw_rect(Rect2(x0, 0, cw, h), Color("#D7CCC8"))
		var yy := 0.0
		while yy < h:
			world.draw_line(Vector2(x0, yy), Vector2(x0 + cw, yy), Color("#BCAAA4"), 2)
			yy += 70.0
		var edge_x := x0 + cw - 14 if s == 0 else x0
		world.draw_rect(Rect2(edge_x, 0, 14, h), Color("#A1887F"))
	# left: shop front + tree
	world.draw_rect(Rect2(0, 0, cw, h * 0.2), Color("#C0705A"))
	for i in 3:
		world.draw_rect(Rect2(14 + i * (cw - 28) / 3.0, h * 0.04, (cw - 28) / 3.0 - 10, h * 0.07), Color("#B3E5FC"))
	for i in 6:
		world.draw_rect(Rect2(i * cw / 6.0, h * 0.2 - 30, cw / 6.0, 30), Color("#E74C3C") if i % 2 == 0 else Color.WHITE)
	_label(Vector2(0, h * 0.27), cw, "LEFT CURB", Color("#5D4037"))
	# right: police precinct
	var px := w - cw
	world.draw_rect(Rect2(px, 0, cw, h * 0.2), Color("#E3F2FD"))
	world.draw_rect(Rect2(px, h * 0.2 - 16, cw, 16), Color("#1F5FBF"))
	world.draw_rect(Rect2(px + cw * 0.3, h * 0.09, cw * 0.4, h * 0.11 - 16), Color("#1F5FBF"))
	world.draw_colored_polygon(IconRect.shield_points(Vector2(px + cw * 0.5, h * 0.05), 20), Color("#FFC93C"))
	world.draw_circle(Vector2(px + 20, h * 0.03), 9, Color("#2979FF"))
	world.draw_circle(Vector2(px + cw - 20, h * 0.03), 9, Color("#FF1744"))
	_label(Vector2(px, h * 0.27), cw, "PRECINCT", UITheme.BLUE_DARK)


func _label(pos: Vector2, width: float, text: String, col: Color) -> void:
	var f := get_theme_default_font()
	world.draw_string_outline(f, pos, text, HORIZONTAL_ALIGNMENT_CENTER, width, 26, 6, Color.WHITE)
	world.draw_string(f, pos, text, HORIZONTAL_ALIGNMENT_CENTER, width, 26, col)
