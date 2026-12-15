class_name TrickPuzzleController
extends VBoxContainer
## Lateral-thinking and logic stages, chosen by level.trick:
##   "laser_sun"     drag the Sun off-screen -> night -> solar lasers switch off -> tap vault
##   "balance_scale" place bars on pans, 1 weighing, tap the genuine (heavier) bar
##   "flashlight"    timed alley crossing, 2 at a time, one flashlight, total <= limit

signal solved(stars: int, moves: int)
signal failed(reason: String)
signal status_changed(text: String)
signal progress_changed(fraction: float)
signal toast(text: String)

var level: Dictionary = {}
var trick := ""
var world: Control
var action_button: Button
var finished := false
var hints_given := 0
var moves := 0
var _t := 0.0

# laser_sun
var night := 0.0
var sun_pos := Vector2.ZERO
var _sun_home := Vector2.ZERO
var _dragging := false
var _drag_off := Vector2.ZERO
var _sun_hint := false
var detective: CharacterToken
var _door_open := 0.0

# balance_scale
var bars: Array[GoldBar] = []
var weighings_left := 1
var beam_angle := 0.0
var choose_phase := false

# flashlight
var agents: Array[CharacterToken] = []
var times: Array[int] = []
var time_limit := 15
var elapsed := 0
var light_side := "L"
var walk_cap := 2
var _undo: Array[Dictionary] = []
var _busy := false


class GoldBar:
	extends Control
	signal pressed(bar: GoldBar)
	var letter := "A"
	var heavy := false
	var place := "shelf"   # "shelf", "L", "R"
	var shelf_index := 0
	var glow := false:
		set(v):
			glow = v
			queue_redraw()

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		custom_minimum_size = Vector2(150, 80)
		size = Vector2(150, 80)
		pivot_offset = size / 2.0

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			pressed.emit(self)

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if glow:
			IconRect.rounded_rect(self, Rect2(-8, -8, w + 16, h + 16), 18, Color(0.2, 0.9, 0.4, 0.5))
		var poly := PackedVector2Array([Vector2(w * 0.16, 0), Vector2(w * 0.84, 0), Vector2(w, h), Vector2(0, h)])
		draw_colored_polygon(poly, Color("#C98A0B"))
		var inner := PackedVector2Array([Vector2(w * 0.2, 6), Vector2(w * 0.8, 6), Vector2(w * 0.93, h - 10), Vector2(w * 0.07, h - 10)])
		draw_colored_polygon(inner, Color("#FFC93C"))
		draw_line(Vector2(w * 0.26, 14), Vector2(w * 0.5, 14), Color(1, 1, 1, 0.7), 5)
		var f := get_theme_default_font()
		draw_string_outline(f, Vector2(0, h * 0.78), letter, HORIZONTAL_ALIGNMENT_CENTER, w, 40, 6, Color("#8A5A00"))
		draw_string(f, Vector2(0, h * 0.78), letter, HORIZONTAL_ALIGNMENT_CENTER, w, 40, Color.WHITE)


func setup(lvl: Dictionary) -> void:
	level = lvl
	trick = str(lvl.get("trick", "laser_sun"))


func _ready() -> void:
	add_theme_constant_override("separation", 12)
	world = Control.new()
	world.size_flags_vertical = Control.SIZE_EXPAND_FILL
	world.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	world.clip_contents = true
	world.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(world)
	world.draw.connect(_draw_world)
	world.gui_input.connect(_world_input)
	world.resized.connect(_layout)
	var cc := CenterContainer.new()
	add_child(cc)
	match trick:
		"laser_sun":
			detective = CharacterToken.new()
			detective.kind = "detective"
			detective.tapped.connect(func(_t: CharacterToken) -> void: toast.emit("The Detective is waiting for the lasers to go off."))
			world.add_child(detective)
			cc.add_child(UITheme.spacer(1))
		"balance_scale":
			weighings_left = int(level.get("weighings", 1))
			var n := int(level.get("bars", 3))
			var heavy_i := randi() % n
			for i in n:
				var b := GoldBar.new()
				b.letter = char(65 + i)
				b.heavy = i == heavy_i
				b.shelf_index = i
				b.pressed.connect(_on_bar)
				bars.append(b)
				world.add_child(b)
			action_button = UITheme.primary_button("WEIGH", 60, 130)
			action_button.custom_minimum_size = Vector2(380, 130)
			action_button.pressed.connect(_weigh)
			cc.add_child(action_button)
		"flashlight":
			time_limit = int(level.get("time_limit", 15))
			walk_cap = int(level.get("capacity", 2))
			var i := 0
			for tm in level.get("agents", [1, 2, 5, 8]):
				var a := CharacterToken.new()
				a.kind = "agent"
				a.badge = "%d min" % int(tm)
				a.index = i
				a.side = "L"
				a.tapped.connect(_on_agent)
				agents.append(a)
				times.append(int(tm))
				world.add_child(a)
				i += 1
			action_button = UITheme.primary_button("GO", 72, 136)
			action_button.custom_minimum_size = Vector2(380, 136)
			action_button.pressed.connect(_walk)
			cc.add_child(action_button)
	_emit_status()


func _process(delta: float) -> void:
	_t += delta
	if trick == "balance_scale":
		_place_bars(false)
		world.queue_redraw()
	if trick == "laser_sun" or trick == "flashlight":
		world.queue_redraw()


# --- Layout -------------------------------------------------------------------
func _layout() -> void:
	var w := world.size.x
	var h := world.size.y
	if w < 10:
		return
	match trick:
		"laser_sun":
			_sun_home = Vector2(w * 0.72, h * 0.14)
			if not _dragging and night == 0.0:
				sun_pos = _sun_home
			detective.size = Vector2(130, 169)
			detective.position = Vector2(w * 0.06, h * 0.93 - 169)
		"balance_scale":
			_place_bars(true)
		"flashlight":
			_place_agents(true)
	world.queue_redraw()


# ============================================================================
# LASER + SUN
# ============================================================================
func _sun_radius() -> float:
	return world.size.x * 0.09


func _vault_center() -> Vector2:
	return Vector2(world.size.x * 0.74, world.size.y * 0.72)


func _world_input(e: InputEvent) -> void:
	if finished:
		return
	if trick != "laser_sun":
		return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			if night < 1.0 and e.position.distance_to(sun_pos) < _sun_radius() * 1.4:
				_dragging = true
				_drag_off = sun_pos - e.position
				_sun_hint = false
				AudioSynth.play_select()
			elif e.position.distance_to(_vault_center()) < world.size.x * 0.16:
				_tap_vault()
			elif e.position.x > world.size.x * 0.42 and e.position.y > world.size.y * 0.5 and night < 1.0:
				toast.emit("The laser emitters are bolted down tight.")
				AudioSynth.play_error()
		elif _dragging:
			_dragging = false
			var r := _sun_radius()
			var out := sun_pos.x < -r * 0.3 or sun_pos.x > world.size.x + r * 0.3 or sun_pos.y < -r * 0.3 or sun_pos.y > world.size.y * 0.45
			if out:
				_go_night()
			else:
				var tw := create_tween()
				tw.tween_property(self, "sun_pos", _sun_home, 0.35).set_trans(Tween.TRANS_BACK)
	elif e is InputEventMouseMotion and _dragging:
		sun_pos = e.position + _drag_off
		world.queue_redraw()


func _go_night() -> void:
	moves += 1
	AudioSynth.play_whoosh()
	toast.emit("Night falls... the solar-powered lasers shut down!")
	var tw := create_tween()
	tw.tween_property(self, "sun_pos", Vector2(sun_pos.x, world.size.y * 1.4), 0.5)
	tw.tween_property(self, "night", 1.0, 1.2).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(_emit_status)
	progress_changed.emit(0.5)


func _tap_vault() -> void:
	if night < 1.0:
		finished = true
		AudioSynth.play_fail()
		failed.emit("[color=#C0392B][b]ALARM![/b][/color] The Detective walked into the security lasers. They're powered by the sun, so they're live all day...")
		return
	finished = true
	AudioSynth.play_unlock()
	var target := Vector2(_vault_center().x - 160, detective.position.y)
	var tw := create_tween()
	tw.tween_property(detective, "position", target, 1.0).set_trans(Tween.TRANS_SINE)
	tw.tween_property(self, "_door_open", 1.0, 0.6)
	tw.tween_callback(func() -> void:
		progress_changed.emit(1.0)
		solved.emit(3 if hints_given == 0 else 2, moves))


func _draw_laser_scene() -> void:
	var w := world.size.x
	var h := world.size.y
	var day_top := Color("#7ED0F5")
	var day_bot := Color("#D8F1FF")
	var n_top := Color("#0B1A3A")
	var n_bot := Color("#26386B")
	var top := day_top.lerp(n_top, night)
	var bot := day_bot.lerp(n_bot, night)
	world.draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, h * 0.5), Vector2(0, h * 0.5)]), PackedColorArray([top, top, bot, bot]))
	# stars + moon
	if night > 0.05:
		for i in 26:
			var p := Vector2(fmod(i * 137.0, w), fmod(i * 59.0, h * 0.42))
			world.draw_circle(p, 2.0 + (i % 3), Color(1, 1, 1, night * (0.5 + 0.5 * sin(_t * 2.0 + i))))
		world.draw_circle(Vector2(w * 0.22, h * 0.12), w * 0.06, Color(1, 0.97, 0.8, night))
		world.draw_circle(Vector2(w * 0.25, h * 0.11), w * 0.055, top)
	# sun (draggable)
	if night < 1.0:
		var r := _sun_radius()
		for i in 12:
			var a := i * TAU / 12.0 + _t * 0.4
			world.draw_line(sun_pos + Vector2(cos(a), sin(a)) * r * 1.15, sun_pos + Vector2(cos(a), sin(a)) * r * 1.55, Color("#FFB300"), 8)
		world.draw_circle(sun_pos, r, Color("#FFC93C"))
		world.draw_circle(sun_pos, r * 0.75, Color("#FFE066"))
		if _sun_hint:
			world.draw_arc(sun_pos, r * 1.8 + sin(_t * 6.0) * 8.0, 0, TAU, 40, Color("#2ECC71"), 8, true)
	# skyline
	var sky_c := Color("#90A4AE").lerp(Color("#1C2A4A"), night)
	for i in 6:
		var bw := w / 6.0
		var bh := h * (0.12 + 0.06 * ((i * 7) % 4))
		world.draw_rect(Rect2(i * bw, h * 0.5 - bh, bw - 8, bh), sky_c)
	# bank wall
	var wall := Color("#ECE3D2").lerp(Color("#4A4F66"), night * 0.7)
	world.draw_rect(Rect2(w * 0.38, h * 0.36, w * 0.62, h * 0.64), wall)
	world.draw_rect(Rect2(w * 0.36, h * 0.33, w * 0.66, h * 0.04), Color("#8D6E63"))
	var f := get_theme_default_font()
	world.draw_string(f, Vector2(w * 0.38, h * 0.43), "CITY BANK", HORIZONTAL_ALIGNMENT_CENTER, w * 0.62, 40, Color("#5D4037"))
	# solar panel on roof, cable to the emitters
	var panel := PackedVector2Array([Vector2(w * 0.44, h * 0.33), Vector2(w * 0.56, h * 0.33), Vector2(w * 0.6, h * 0.27), Vector2(w * 0.48, h * 0.27)])
	world.draw_colored_polygon(panel, Color("#1A237E"))
	for i in 3:
		world.draw_line(Vector2(w * (0.46 + i * 0.04), h * 0.33), Vector2(w * (0.5 + i * 0.04), h * 0.27), Color("#5C6BC0"), 2)
	world.draw_polyline(PackedVector2Array([Vector2(w * 0.52, h * 0.33), Vector2(w * 0.4, h * 0.36), Vector2(w * 0.41, h * 0.6)]), Color("#37474F"), 4)
	# vault door
	var vc := _vault_center()
	var vr := w * 0.15
	world.draw_circle(vc, vr * 1.08, Color("#455A64"))
	if _door_open > 0.0:
		world.draw_circle(vc, vr, Color("#1B1B1B"))
		for i in 5:
			world.draw_rect(Rect2(vc.x - vr * 0.6 + i * vr * 0.25, vc.y + vr * 0.2, vr * 0.18, vr * 0.12), Color("#FFC93C"))
	var door_c := vc + Vector2(vr * 1.6 * _door_open, 0)
	world.draw_circle(door_c, vr * (1.0 - 0.45 * _door_open), Color("#90A4AE"))
	world.draw_circle(door_c, vr * 0.75 * (1.0 - 0.45 * _door_open), Color("#B0BEC5"))
	for i in 6:
		var a := i * TAU / 6.0 + _door_open * 4.0
		world.draw_line(door_c, door_c + Vector2(cos(a), sin(a)) * vr * 0.55 * (1.0 - 0.45 * _door_open), Color("#546E7A"), 8)
	world.draw_circle(door_c, vr * 0.14, Color("#37474F"))
	# floor
	world.draw_rect(Rect2(0, h * 0.93, w, h * 0.07), Color("#8D6E63").lerp(Color("#3E2C28"), night))
	world.draw_rect(Rect2(0, h * 0.5, w * 0.38, h * 0.43), Color("#CFD8DC").lerp(Color("#2C3450"), night))
	# emitters + lasers
	var ex1 := w * 0.43
	var ex2 := w * 0.97
	world.draw_rect(Rect2(ex1 - 14, h * 0.55, 28, h * 0.38), Color("#263238"))
	world.draw_rect(Rect2(ex2 - 14, h * 0.55, 28, h * 0.38), Color("#263238"))
	var power := 1.0 - night
	if power > 0.01:
		var flick := 0.75 + 0.25 * sin(_t * 30.0)
		for i in 5:
			var y1 := h * (0.58 + i * 0.07)
			var y2 := h * (0.62 + ((i + 2) % 5) * 0.07)
			world.draw_line(Vector2(ex1, y1), Vector2(ex2, y2), Color(1, 0.1, 0.1, 0.25 * power), 14)
			world.draw_line(Vector2(ex1, y1), Vector2(ex2, y2), Color(1, 0.2, 0.2, flick * power), 4)
	for ex in [ex1, ex2]:
		world.draw_circle(Vector2(ex, h * 0.56), 10, Color("#FF1744") if power > 0.5 else Color("#455A64"))


# ============================================================================
# BALANCE SCALE
# ============================================================================
func _scale_geo() -> Dictionary:
	var w := world.size.x
	var h := world.size.y
	var pivot := Vector2(w * 0.5, h * 0.18)
	var half := w * 0.32
	var dir := Vector2(cos(beam_angle), sin(beam_angle))
	return {"pivot": pivot, "left": pivot - dir * half, "right": pivot + dir * half, "drop": h * 0.26, "pan_w": w * 0.28}


func _place_bars(snap: bool) -> void:
	if world == null or world.size.x < 10:
		return
	var g := _scale_geo()
	var w := world.size.x
	var h := world.size.y
	for b in bars:
		var target: Vector2
		if b.place == "shelf":
			var slots := bars.size()
			target = Vector2(w * (b.shelf_index + 0.5) / slots - b.size.x / 2.0, h * 0.8)
		else:
			var end: Vector2 = g["left"] if b.place == "L" else g["right"]
			target = Vector2(end.x - b.size.x / 2.0, end.y + float(g["drop"]) - b.size.y)
		if snap or b.place != "shelf":
			if not b.has_meta("moving"):
				b.position = target
		b.set_meta("target", target)


func _move_bar(b: GoldBar) -> void:
	_place_bars(false)
	var target: Vector2 = b.get_meta("target")
	b.set_meta("moving", true)
	var tw := b.create_tween()
	tw.tween_property(b, "position", target, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func() -> void: b.remove_meta("moving"))


func _on_bar(b: GoldBar) -> void:
	if finished:
		return
	_clear_bar_glow()
	if choose_phase:
		finished = true
		if b.heavy:
			AudioSynth.play_unlock()
			progress_changed.emit(1.0)
			var tw := b.create_tween()
			tw.tween_property(b, "scale", Vector2(1.25, 1.25), 0.25).set_trans(Tween.TRANS_BACK)
			tw.tween_callback(func() -> void: solved.emit(3 if hints_given == 0 else 2, moves))
		else:
			AudioSynth.play_fail()
			var real := ""
			for x in bars:
				if x.heavy:
					real = x.letter
			failed.emit("Bar [b]%s[/b] was a [color=#C0392B]counterfeit[/color]! The genuine bar was [b]%s[/b]. Read the scale: the heavier side sinks." % [b.letter, real])
		return
	var on_l := _bar_on("L")
	var on_r := _bar_on("R")
	if b.place == "shelf":
		if on_l == null:
			b.place = "L"
		elif on_r == null:
			b.place = "R"
		else:
			toast.emit("Both pans are full. Tap a bar on a pan to take it off.")
			AudioSynth.play_error()
			return
	else:
		b.place = "shelf"
	AudioSynth.play_select()
	_move_bar(b)
	_emit_status()


func _bar_on(p: String) -> GoldBar:
	for b in bars:
		if b.place == p:
			return b
	return null


func _weigh() -> void:
	if finished or choose_phase:
		return
	var l := _bar_on("L")
	var r := _bar_on("R")
	if l == null or r == null:
		toast.emit("Put one bar on each pan first.")
		AudioSynth.play_error()
		return
	weighings_left -= 1
	moves += 1
	var target := 0.0
	if l.heavy:
		target = -0.22
	elif r.heavy:
		target = 0.22
	AudioSynth.play_whoosh()
	var tw := create_tween()
	tw.tween_property(self, "beam_angle", target * 0.4 - 0.08, 0.2)
	tw.tween_property(self, "beam_angle", target, 0.6).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func() -> void:
		choose_phase = true
		action_button.disabled = true
		action_button.text = "PICK A BAR"
		if is_zero_approx(target):
			toast.emit("Perfectly balanced! Now tap the genuine bar.")
		else:
			toast.emit("The scale tips! Now tap the genuine bar.")
		progress_changed.emit(0.6)
		_emit_status())


func _clear_bar_glow() -> void:
	for b in bars:
		b.glow = false


func _draw_scale_scene() -> void:
	var w := world.size.x
	var h := world.size.y
	world.draw_rect(Rect2(0, 0, w, h), Color("#3E4A6B"))
	for i in 8:
		world.draw_rect(Rect2(0, i * h / 8.0, w, 3), Color(1, 1, 1, 0.04))
	world.draw_rect(Rect2(0, h * 0.74, w, h * 0.26), Color("#6D4C41"))
	world.draw_rect(Rect2(0, h * 0.74, w, 12), Color("#8D6E63"))
	var g := _scale_geo()
	var pivot: Vector2 = g["pivot"]
	world.draw_rect(Rect2(pivot.x - 14, pivot.y, 28, h * 0.5), Color("#C98A0B"))
	world.draw_colored_polygon(PackedVector2Array([Vector2(pivot.x - 110, h * 0.72), Vector2(pivot.x + 110, h * 0.72), Vector2(pivot.x + 70, h * 0.66), Vector2(pivot.x - 70, h * 0.66)]), Color("#C98A0B"))
	world.draw_line(g["left"], g["right"], Color("#FFC93C"), 18)
	world.draw_circle(pivot, 22, Color("#FFE066"))
	var pw: float = g["pan_w"]
	for side in ["left", "right"]:
		var end: Vector2 = g[side]
		var pan_y: float = end.y + float(g["drop"])
		world.draw_line(end, Vector2(end.x - pw / 2.0, pan_y), Color("#B0BEC5"), 3)
		world.draw_line(end, Vector2(end.x + pw / 2.0, pan_y), Color("#B0BEC5"), 3)
		world.draw_circle(end, 9, Color("#FFC93C"))
		var pan := PackedVector2Array([Vector2(end.x - pw / 2.0, pan_y), Vector2(end.x + pw / 2.0, pan_y), Vector2(end.x + pw * 0.36, pan_y + 30), Vector2(end.x - pw * 0.36, pan_y + 30)])
		world.draw_colored_polygon(pan, Color("#FFB300"))
	var f := get_theme_default_font()
	world.draw_string(f, Vector2(0, h * 0.97), "Weighings left: %d" % weighings_left, HORIZONTAL_ALIGNMENT_CENTER, w, 34, Color("#FFE0B2"))


# ============================================================================
# FLASHLIGHT ALLEY
# ============================================================================
func _agent_slot(a: CharacterToken) -> Vector2:
	var w := world.size.x
	var h := world.size.y
	var zone := w * 0.26
	var tw := a.size.x
	var col := a.index % 2
	var row := a.index / 2
	var x := zone * 0.5 - tw - 6 + col * (tw + 12)
	if a.side == "R":
		x = w - zone * 0.5 - tw - 6 + col * (tw + 12)
	var y := h * 0.28 + row * a.size.y * 0.95
	if a.selected:
		var picked := _picked()
		var k := picked.find(a)
		var ax := zone + 20 + k * (tw * 0.8) if light_side == "L" else w - zone - 20 - tw - k * (tw * 0.8)
		return Vector2(ax, h * 0.62)
	return Vector2(x, y)


func _place_agents(snap: bool) -> void:
	var w := world.size.x
	var s: float = min(w * 0.26 / 2.2, 118.0)
	for a in agents:
		a.size = Vector2(s, s * 1.3)
		var p := _agent_slot(a)
		if snap:
			a.position = p
		else:
			var tw := a.create_tween()
			tw.tween_property(a, "position", p, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _picked() -> Array[CharacterToken]:
	var out: Array[CharacterToken] = []
	for a in agents:
		if a.selected:
			out.append(a)
	return out


func _on_agent(a: CharacterToken) -> void:
	if finished or _busy:
		return
	for x in agents:
		x.highlight = false
	if a.side != light_side:
		toast.emit("The flashlight is on the other side.")
		AudioSynth.play_error()
		a.shake()
		return
	if not a.selected and _picked().size() >= walk_cap:
		toast.emit("Only %d can share the flashlight." % walk_cap)
		AudioSynth.play_error()
		return
	a.selected = not a.selected
	AudioSynth.play_select()
	_place_agents(false)


func _walk() -> void:
	if finished or _busy:
		return
	var group := _picked()
	if group.is_empty():
		toast.emit("Pick 1 or 2 agents to carry the flashlight.")
		AudioSynth.play_error()
		return
	for x in agents:
		x.highlight = false
	_undo.append({"sides": agents.map(func(x: CharacterToken) -> String: return x.side), "light": light_side, "elapsed": elapsed, "moves": moves})
	var slow := 0
	for a in group:
		slow = max(slow, times[a.index])
	elapsed += slow
	moves += 1
	_busy = true
	action_button.disabled = true
	var to := "R" if light_side == "L" else "L"
	var dur := 0.5 + 0.1 * slow
	AudioSynth.play_whoosh()
	var tw := create_tween().set_parallel(true)
	for a in group:
		var dest_x := world.size.x - world.size.x * 0.26 - 20 - a.size.x if to == "R" else world.size.x * 0.26 + 20
		tw.tween_property(a, "position:x", dest_x, dur).set_trans(Tween.TRANS_SINE)
	tw.chain().tween_callback(func() -> void:
		light_side = to
		for a in group:
			a.side = to
			a.selected = false
		_place_agents(false)
		_busy = false
		action_button.disabled = false
		_emit_status()
		_check_alley())


func _check_alley() -> void:
	if elapsed > time_limit:
		finished = true
		AudioSynth.play_fail()
		failed.emit("The flashlight died after [b]%d minutes[/b]. %d minutes used: the agents are stuck in the dark alley!" % [time_limit, elapsed])
		return
	var all_r := true
	for a in agents:
		if a.side != "R":
			all_r = false
	if all_r:
		finished = true
		AudioSynth.play_unlock()
		await get_tree().create_timer(0.4).timeout
		solved.emit(3 if hints_given == 0 else 2, moves)


func _alley_mask() -> int:
	var m := 0
	for a in agents:
		if a.side == "R":
			m |= 1 << a.index
	return m


## Dijkstra over (mask of agents on the right, light side). Returns {cost, move: Array[int]}.
func solve_alley(start_mask: int, start_light: String) -> Dictionary:
	var n := times.size()
	var full := (1 << n) - 1
	var dist := {}
	var first := {}
	var start_key := "%d|%s" % [start_mask, start_light]
	dist[start_key] = 0
	first[start_key] = []
	var open: Array = [[0, start_mask, start_light]]
	while not open.is_empty():
		open.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		var cur: Array = open.pop_front()
		var c: int = cur[0]
		var m: int = cur[1]
		var l: String = cur[2]
		var key := "%d|%s" % [m, l]
		if c > int(dist.get(key, 1 << 30)):
			continue
		if m == full and l == "R":
			return {"cost": c, "move": first[key]}
		var here: Array[int] = []
		for i in n:
			var on_r := ((m >> i) & 1) == 1
			if (l == "R") == on_r:
				here.append(i)
		var groups: Array = []
		for i in here.size():
			groups.append([here[i]])
			if walk_cap >= 2:
				for j in range(i + 1, here.size()):
					groups.append([here[i], here[j]])
		for gr in groups:
			var cost := 0
			var nm := m
			for i in gr:
				cost = max(cost, times[i])
				nm ^= 1 << i
			var nl := "L" if l == "R" else "R"
			var nk := "%d|%s" % [nm, nl]
			var nc := c + cost
			if nc < int(dist.get(nk, 1 << 30)):
				dist[nk] = nc
				first[nk] = gr if (first[key] as Array).is_empty() else first[key]
				open.append([nc, nm, nl])
	return {"cost": -1, "move": []}


func _draw_alley_scene() -> void:
	var w := world.size.x
	var h := world.size.y
	var zone := w * 0.26
	world.draw_rect(Rect2(0, 0, w, h), Color("#0E1426"))
	# alley bricks
	for r in 18:
		for c in 8:
			var bx := zone + c * (w - 2 * zone) / 6.0 - (20.0 if r % 2 == 0 else 0.0)
			world.draw_rect(Rect2(bx, r * h / 18.0, (w - 2 * zone) / 6.0 - 6, h / 18.0 - 6), Color("#1B2440"))
	# street sides
	world.draw_rect(Rect2(0, 0, zone, h), Color("#37474F"))
	world.draw_rect(Rect2(w - zone, 0, zone, h), Color("#2E4A62"))
	var f := get_theme_default_font()
	world.draw_string(f, Vector2(0, h * 0.2), "START", HORIZONTAL_ALIGNMENT_CENTER, zone, 30, Color("#CFD8DC"))
	world.draw_string(f, Vector2(w - zone, h * 0.2), "SAFE HOUSE", HORIZONTAL_ALIGNMENT_CENTER, zone, 28, Color("#B3E5FC"))
	# flashlight beam on the light side
	var lx := zone + 40 if light_side == "L" else w - zone - 40
	var dir := 1.0 if light_side == "L" else -1.0
	var flick := 0.85 + 0.15 * sin(_t * 9.0)
	var beam := PackedVector2Array([Vector2(lx, h * 0.6), Vector2(lx + dir * (w - 2 * zone - 60), h * 0.42), Vector2(lx + dir * (w - 2 * zone - 60), h * 0.82)])
	world.draw_colored_polygon(beam, Color(1, 0.95, 0.6, 0.16 * flick))
	IconRect.rounded_rect(world, Rect2(lx - 22, h * 0.6 - 12, 44, 24), 8, Color("#FFC93C"))
	world.draw_circle(Vector2(lx + dir * 22, h * 0.6), 13, Color(1, 1, 0.7, flick))
	# battery bar
	var left: float = clamp(1.0 - float(elapsed) / float(time_limit), 0.0, 1.0)
	IconRect.rounded_rect(world, Rect2(w * 0.3, h * 0.04, w * 0.4, 40), 12, Color("#263238"))
	var bc := UITheme.GREEN if left > 0.4 else (UITheme.GOLD if left > 0.15 else UITheme.RED)
	if left > 0.0:
		IconRect.rounded_rect(world, Rect2(w * 0.3 + 6, h * 0.04 + 6, (w * 0.4 - 12) * left, 28), 9, bc)
	world.draw_string(f, Vector2(w * 0.3, h * 0.04 + 84), "Battery %d min" % max(0, time_limit - elapsed), HORIZONTAL_ALIGNMENT_CENTER, w * 0.4, 30, Color.WHITE)


# ============================================================================
# Shared
# ============================================================================
func _draw_world() -> void:
	match trick:
		"laser_sun":
			_draw_laser_scene()
		"balance_scale":
			_draw_scale_scene()
		"flashlight":
			_draw_alley_scene()


func _emit_status() -> void:
	match trick:
		"laser_sun":
			status_changed.emit("Lasers: %s" % ("OFF" if night >= 1.0 else "ON"))
		"balance_scale":
			status_changed.emit("Weighings left: %d" % weighings_left)
			if not choose_phase:
				var placed := 0
				for b in bars:
					if b.place != "shelf":
						placed += 1
				progress_changed.emit(placed * 0.25)
		"flashlight":
			status_changed.emit("Time: %d / %d min" % [elapsed, time_limit])
			var r := 0
			for a in agents:
				if a.side == "R":
					r += 1
			progress_changed.emit(float(r) / float(max(1, agents.size())))


func can_undo() -> bool:
	return trick == "flashlight" and not _undo.is_empty() and not _busy


func undo() -> bool:
	if not can_undo():
		if trick == "balance_scale" and not choose_phase:
			for b in bars:
				if b.place != "shelf":
					b.place = "shelf"
					_move_bar(b)
			_emit_status()
			return true
		return false
	var s: Dictionary = _undo.pop_back()
	for i in agents.size():
		agents[i].side = s["sides"][i]
		agents[i].selected = false
		agents[i].highlight = false
	light_side = s["light"]
	elapsed = int(s["elapsed"])
	moves = int(s["moves"])
	finished = false
	_place_agents(false)
	_emit_status()
	AudioSynth.play_whoosh()
	return true


func hint() -> String:
	if finished:
		return ""
	hints_given += 1
	var list: Array = level.get("hints", [])
	match trick:
		"laser_sun":
			if hints_given >= list.size():
				_sun_hint = true
			return str(list[min(hints_given - 1, list.size() - 1)]) if not list.is_empty() else "Drag the Sun away."
		"balance_scale":
			if choose_phase:
				for b in bars:
					b.glow = b.heavy
				return "The glowing bar is the genuine one!"
			var l := _bar_on("L")
			var r := _bar_on("R")
			if l == null or r == null:
				for b in bars:
					b.glow = b.place == "shelf" and (l == null or r == null) and b.shelf_index < 2 and b != l and b != r
				return str(list[0]) if not list.is_empty() else "Put bars on both pans."
			return "Press WEIGH and read which way the scale tips."
		"flashlight":
			for a in agents:
				a.selected = false
				a.highlight = false
			_place_agents(false)
			var res := solve_alley(_alley_mask(), light_side)
			if int(res["cost"]) < 0 or elapsed + int(res["cost"]) > time_limit:
				return "Too much time used already. Tap Undo to go back."
			var names := []
			for i in res["move"]:
				agents[i].highlight = true
				names.append("%d-min" % times[i])
			return "Send the %s agent%s next (best finish: %d min)." % [" + ".join(names), "s" if names.size() > 1 else "", elapsed + int(res["cost"])]
	return ""
