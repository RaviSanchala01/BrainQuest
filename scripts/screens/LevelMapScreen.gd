extends VBoxContainer
## Scrollable city map: a winding road (Line2D) climbing to Police HQ, numbered level nodes
## with stars / locks, and a Level Preview card with START at the bottom.

const NODE_SIZE := 170.0
const SPACING := 330.0

var main: Node
var scroll: ScrollContainer
var map: Control
var road: Line2D
var road_edge: Line2D
var nodes: Array[Button] = []
var selected := 1
var _preview_title: Label
var _preview_stars: HBoxContainer
var _preview_desc: RichTextLabel
var _start: Button
var _marker: IconRect
var _marker_tw: Tween


func setup(params: Dictionary) -> void:
	selected = int(params.get("level", _current_level()))


func _current_level() -> int:
	for l in GameManager.levels:
		var id := int(l["id"])
		if GameManager.is_unlocked(id) and GameManager.stars_for(id) == 0:
			return id
	return min(GameManager.unlocked_level, GameManager.level_count())


func build_header(slot: HBoxContainer) -> void:
	var av := IconRect.new()
	av.kind = "avatar"
	av.custom_minimum_size = Vector2(112, 112)
	slot.add_child(av)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UITheme.box(UITheme.CREAM, UITheme.CREAM_EDGE, 20, 5, 2, 16))
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.add_child(UITheme.label(str(GameManager.chapter.get("map_title", "CHAPTER 1")), 28, UITheme.BLUE_DARK))
	slot.add_child(p)


func _ready() -> void:
	add_theme_constant_override("separation", 16)
	scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var frame := PanelContainer.new()
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.add_theme_stylebox_override("panel", UITheme.box(Color("#CFE8C8"), Color("#9CC69B"), 28, 6, 3, 0))
	scroll.add_child(frame)
	map = Control.new()
	var count := GameManager.level_count() + 1   # +1 "coming soon" node
	map.custom_minimum_size = Vector2(0, 560 + count * SPACING)
	map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map.clip_contents = true
	frame.add_child(map)
	map.draw.connect(_draw_map)
	road_edge = Line2D.new()
	road_edge.width = 150
	road_edge.default_color = Color("#B0BEC5")
	road_edge.joint_mode = Line2D.LINE_JOINT_ROUND
	road_edge.begin_cap_mode = Line2D.LINE_CAP_ROUND
	road_edge.end_cap_mode = Line2D.LINE_CAP_ROUND
	map.add_child(road_edge)
	road = Line2D.new()
	road.width = 120
	road.default_color = UITheme.ASPHALT
	road.joint_mode = Line2D.LINE_JOINT_ROUND
	map.add_child(road)
	var dashes := Control.new()
	dashes.set_anchors_preset(Control.PRESET_FULL_RECT)
	dashes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dashes.name = "Dashes"
	map.add_child(dashes)
	dashes.draw.connect(func() -> void:
		var pts := road.points
		for i in range(0, pts.size() - 1, 2):
			dashes.draw_line(pts[i], pts[i + 1], Color(1, 1, 1, 0.85), 8))
	for i in count:
		var b := _make_node(i + 1, i == count - 1)
		nodes.append(b)
		map.add_child(b)
	_marker = IconRect.new()
	_marker.kind = "badge"
	_marker.size = Vector2(110, 110)
	map.add_child(_marker)
	map.resized.connect(_layout_map)
	_build_preview()
	_select(selected)
	_scroll_to_selected.call_deferred()


func _path_point(y: float) -> Vector2:
	var w := map.size.x
	return Vector2(w * 0.5 + sin(y / 260.0) * w * 0.26, y)


func _node_y(level_id: int) -> float:
	return map.size.y - 260.0 - (level_id - 1) * SPACING


func _layout_map() -> void:
	var pts := PackedVector2Array()
	var y := map.size.y + 40.0
	while y > 300.0:
		pts.append(_path_point(y))
		y -= 24.0
	pts.append(Vector2(map.size.x * 0.5, 230))
	road.points = pts
	road_edge.points = pts
	for i in nodes.size():
		var c := _path_point(_node_y(i + 1))
		nodes[i].position = c - Vector2(NODE_SIZE, NODE_SIZE) / 2.0
	map.get_node("Dashes").queue_redraw()
	map.queue_redraw()
	_place_marker()


func _make_node(id: int, coming_soon: bool) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(NODE_SIZE, NODE_SIZE)
	b.size = Vector2(NODE_SIZE, NODE_SIZE)
	b.focus_mode = Control.FOCUS_NONE
	var unlocked := GameManager.is_unlocked(id) and not coming_soon
	var bg := UITheme.GOLD if unlocked else UITheme.GREY
	var edge := UITheme.GOLD_DARK if unlocked else UITheme.GREY_DARK
	if unlocked and GameManager.stars_for(id) == 0:
		bg = UITheme.ORANGE
		edge = UITheme.ORANGE_DARK
	UITheme.style_button(b, bg, edge, 64)
	for s in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var sb: StyleBoxFlat = b.get_theme_stylebox(s).duplicate()
		sb.set_corner_radius_all(int(NODE_SIZE / 2.0))
		sb.border_width_bottom = 10
		b.add_theme_stylebox_override(s, sb)
	if unlocked:
		b.text = str(id)
	else:
		var lock := IconRect.new()
		lock.kind = "lock"
		lock.set_anchors_preset(Control.PRESET_FULL_RECT)
		lock.offset_left = 40
		lock.offset_right = -40
		lock.offset_top = 30
		lock.offset_bottom = -50
		b.add_child(lock)
		var n := UITheme.label(str(id), 34, Color.WHITE, UITheme.GREY_DARK, HORIZONTAL_ALIGNMENT_CENTER)
		n.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		n.offset_top = -56
		n.offset_bottom = -14
		b.add_child(n)
	if unlocked:
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 0)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		row.offset_top = 8
		row.offset_bottom = 70
		row.offset_left = -20
		row.offset_right = 20
		for k in 3:
			var st := IconRect.new()
			st.kind = "star" if k < GameManager.stars_for(id) else "star_empty"
			st.custom_minimum_size = Vector2(62, 62)
			row.add_child(st)
		b.add_child(row)
	b.pressed.connect(func() -> void:
		if coming_soon:
			main.toast("More cases are on the way, Detective!")
			return
		_select(id))
	return b


func _place_marker() -> void:
	if selected < 1 or selected > nodes.size():
		return
	var n := nodes[selected - 1]
	_marker.position = n.position + Vector2(NODE_SIZE / 2.0 - 55, -120)
	if _marker_tw:
		_marker_tw.kill()
	_marker_tw = _marker.create_tween().set_loops()
	_marker_tw.tween_property(_marker, "position:y", _marker.position.y - 14, 0.45).set_trans(Tween.TRANS_SINE)
	_marker_tw.tween_property(_marker, "position:y", _marker.position.y, 0.45).set_trans(Tween.TRANS_SINE)


func _scroll_to_selected() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var y := _node_y(selected) - scroll.size.y * 0.6
	scroll.scroll_vertical = int(clamp(y, 0.0, map.size.y))


func _build_preview() -> void:
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 0)
	add_child(outer)
	var head := PanelContainer.new()
	var hs := UITheme.box(UITheme.BLUE, UITheme.BLUE_DARK, 24, 6, 0, 20)
	hs.corner_radius_bottom_left = 0
	hs.corner_radius_bottom_right = 0
	head.add_theme_stylebox_override("panel", hs)
	_preview_title = UITheme.label("", 42, Color.WHITE, UITheme.BLUE_DARK, HORIZONTAL_ALIGNMENT_CENTER)
	head.add_child(_preview_title)
	outer.add_child(head)
	var card := UITheme.card(UITheme.CREAM, UITheme.CREAM_EDGE, 22)
	var cs: StyleBoxFlat = card.get_theme_stylebox("panel").duplicate()
	cs.corner_radius_top_left = 0
	cs.corner_radius_top_right = 0
	card.add_theme_stylebox_override("panel", cs)
	outer.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	card.add_child(v)
	_preview_stars = HBoxContainer.new()
	_preview_stars.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(_preview_stars)
	_preview_desc = UITheme.rich("", 34, UITheme.INK, true)
	v.add_child(_preview_desc)
	var cc := CenterContainer.new()
	_start = UITheme.primary_button("START  >", 56, 120)
	_start.custom_minimum_size = Vector2(520, 120)
	_start.pressed.connect(func() -> void: main.start_level(GameManager.get_level(selected)))
	cc.add_child(_start)
	v.add_child(cc)


func _select(id: int) -> void:
	selected = clamp(id, 1, GameManager.level_count())
	var lvl := GameManager.get_level(selected)
	_preview_title.text = "LEVEL %d · %s" % [selected, lvl.get("mode", "")]
	for c in _preview_stars.get_children():
		c.queue_free()
	for k in 3:
		var st := IconRect.new()
		st.kind = "star" if k < GameManager.stars_for(selected) else "star_empty"
		st.custom_minimum_size = Vector2(70, 70)
		_preview_stars.add_child(st)
	var unlocked := GameManager.is_unlocked(selected)
	_preview_desc.text = "[center][b]%s[/b]\n%s[/center]" % [lvl.get("title", ""), lvl.get("description", "") if unlocked else "Solve the previous case to unlock."]
	_start.disabled = not unlocked
	if is_instance_valid(_marker) and map.size.y > 0:
		_place_marker()
	AudioSynth.play_select()


func _draw_map() -> void:
	var w := map.size.x
	var h := map.size.y
	# city blocks along both sides
	var y := 380.0
	var i := 0
	while y < h:
		for side in [0, 1]:
			var bx := 16.0 if side == 0 else w - 196.0
			var bh := 150.0 + ((i * 37) % 90)
			var col: Color = [Color("#E8A87C"), Color("#90CAF9"), Color("#FFE082"), Color("#CE93D8"), Color("#A5D6A7")][(i + side * 2) % 5]
			map.draw_rect(Rect2(bx, y, 180, bh), col.darkened(0.15))
			map.draw_rect(Rect2(bx + 6, y + 6, 168, bh - 14), col)
			for wy in range(int((bh - 40) / 44.0)):
				for wx in 3:
					map.draw_rect(Rect2(bx + 20 + wx * 52, y + 24 + wy * 44, 34, 24), Color("#E3F2FD"))
			map.draw_circle(Vector2(bx + (200.0 if side == 0 else -20.0), y + bh + 30), 30, Color("#66BB6A"))
		y += 300.0
		i += 1
	# Police HQ at the top
	var cx := w * 0.5
	map.draw_rect(Rect2(cx - 260, 40, 520, 200), Color("#ECEFF1"))
	map.draw_colored_polygon(PackedVector2Array([Vector2(cx - 290, 50), Vector2(cx, -20), Vector2(cx + 290, 50)]), Color("#1F5FBF"))
	for k in 6:
		map.draw_rect(Rect2(cx - 220 + k * 84, 70, 26, 150), Color("#CFD8DC"))
	map.draw_rect(Rect2(cx - 50, 140, 100, 100), Color("#1F5FBF"))
	map.draw_colored_polygon(IconRect.shield_points(Vector2(cx, 20), 26), Color("#FFC93C"))
	map.draw_circle(Vector2(cx - 240, 40), 14, Color("#2979FF"))
	map.draw_circle(Vector2(cx + 240, 40), 14, Color("#2979FF"))
	var f := get_theme_default_font()
	map.draw_string_outline(f, Vector2(cx - 260, 290), "POLICE HQ", HORIZONTAL_ALIGNMENT_CENTER, 520, 40, 8, Color.WHITE)
	map.draw_string(f, Vector2(cx - 260, 290), "POLICE HQ", HORIZONTAL_ALIGNMENT_CENTER, 520, 40, UITheme.BLUE_DARK)
