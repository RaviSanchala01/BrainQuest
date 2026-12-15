class_name CharacterToken
extends Control
## A tappable character. Game logic only uses `kind`, `side`, `index` and the `tapped` signal,
## so art can be swapped by dropping res://assets/sprites/characters/<kind>.png in place.

signal tapped(token: CharacterToken)

const NAMES := {
	"officer": "Officer", "robber": "Robber", "detective": "Detective", "k9": "K-9",
	"suspect": "Suspect", "briefcase": "Cash", "agent": "Agent",
}

@export var kind: String = "officer"
var side: String = "L"        # "L", "R" or "car"
var index: int = 0
var slot: int = -1
var badge: String = ""         # e.g. "5 min" for agents
var selected: bool = false:
	set(v):
		selected = v
		queue_redraw()
var highlight: bool = false:
	set(v):
		highlight = v
		_update_pulse()
var _sprite: TextureRect
var _pulse: Tween
var _t := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	pivot_offset = size / 2.0
	resized.connect(func() -> void: pivot_offset = size / 2.0)
	var path := "res://assets/sprites/characters/%s.png" % kind
	if ResourceLoader.exists(path):
		_sprite = TextureRect.new()
		_sprite.texture = load(path)
		_sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_sprite.set_anchors_preset(Control.PRESET_FULL_RECT)
		_sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_sprite)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		tapped.emit(self)


func _update_pulse() -> void:
	if _pulse:
		_pulse.kill()
		_pulse = null
	scale = Vector2.ONE
	if highlight and is_inside_tree():
		_pulse = create_tween().set_loops()
		_pulse.tween_property(self, "scale", Vector2(1.12, 1.12), 0.35).set_trans(Tween.TRANS_SINE)
		_pulse.tween_property(self, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_SINE)
	queue_redraw()


func shake() -> void:
	var x := position.x
	var tw := create_tween()
	for i in 3:
		tw.tween_property(self, "position:x", x + 12, 0.04)
		tw.tween_property(self, "position:x", x - 12, 0.04)
	tw.tween_property(self, "position:x", x, 0.04)


func _draw() -> void:
	var s: float = min(size.x / 100.0, size.y / 130.0)
	var off := Vector2((size.x - 100.0 * s) / 2.0, size.y - 130.0 * s)
	# shadow + selection ring
	draw_set_transform(off, 0.0, Vector2(s, s))
	var ring := Color(1, 1, 1, 0.0)
	if selected:
		ring = Color("#FFE066")
	if highlight:
		ring = Color("#2ECC71")
	_ellipse(Vector2(50, 122), 40, 9, Color(0, 0, 0, 0.25))
	if ring.a > 0.0:
		_ellipse_ring(Vector2(50, 122), 44, 11, ring)
	if _sprite == null:
		_paint_body()
	if badge != "":
		IconRect.rounded_rect(self, Rect2(14, 0, 72, 30), 14, Color("#263238"))
		var font := get_theme_default_font()
		draw_string(font, Vector2(14, 23), badge, HORIZONTAL_ALIGNMENT_CENTER, 72, 22, Color.WHITE)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _ellipse(c: Vector2, rx: float, ry: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 24:
		var a := i * TAU / 24.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	draw_colored_polygon(pts, col)


func _ellipse_ring(c: Vector2, rx: float, ry: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 25:
		var a := i * TAU / 24.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	draw_polyline(pts, col, 5.0, true)


func _person(shirt: Color, pants: Color, skin: Color = Color("#FFD7B0")) -> void:
	# legs
	draw_rect(Rect2(36, 92, 11, 28), pants)
	draw_rect(Rect2(53, 92, 11, 28), pants)
	draw_rect(Rect2(33, 116, 16, 6), Color("#212121"))
	draw_rect(Rect2(51, 116, 16, 6), Color("#212121"))
	# torso + arms
	IconRect.rounded_rect(self, Rect2(28, 52, 44, 46), 10, shirt)
	IconRect.rounded_rect(self, Rect2(18, 56, 12, 34), 6, shirt.darkened(0.1))
	IconRect.rounded_rect(self, Rect2(70, 56, 12, 34), 6, shirt.darkened(0.1))
	draw_circle(Vector2(24, 92), 6, skin)
	draw_circle(Vector2(76, 92), 6, skin)
	# head
	draw_circle(Vector2(50, 36), 20, skin)
	draw_circle(Vector2(43, 37), 2.6, Color("#263238"))
	draw_circle(Vector2(57, 37), 2.6, Color("#263238"))


func _paint_body() -> void:
	match kind:
		"officer":
			_person(Color("#3D7BD9"), Color("#1A3A7A"))
			draw_colored_polygon(PackedVector2Array([Vector2(45, 52), Vector2(55, 52), Vector2(50, 74)]), Color("#1A3A7A"))
			draw_colored_polygon(IconRect.star_points(Vector2(38, 64), 5, 2.2), Color("#FFC93C"))
			draw_rect(Rect2(28, 86, 44, 6), Color("#212121"))
			draw_arc(Vector2(50, 46), 6, 0.3, PI - 0.3, 8, Color("#A1584A"), 2.0, true)
			draw_colored_polygon(PackedVector2Array([Vector2(28, 28), Vector2(32, 14), Vector2(50, 9), Vector2(68, 14), Vector2(72, 28)]), Color("#1A3A7A"))
			draw_rect(Rect2(28, 26, 44, 6), Color("#0E234D"))
			draw_colored_polygon(IconRect.star_points(Vector2(50, 18), 5, 2.2), Color("#FFC93C"))
		"robber":
			_person(Color.WHITE, Color("#37474F"))
			for i in 4:
				draw_rect(Rect2(28, 56 + i * 11, 44, 5), Color("#263238"))
			draw_rect(Rect2(31, 31, 38, 11), Color("#212121"))
			draw_circle(Vector2(43, 36), 3, Color.WHITE)
			draw_circle(Vector2(57, 36), 3, Color.WHITE)
			draw_circle(Vector2(43, 36), 1.6, Color("#263238"))
			draw_circle(Vector2(57, 36), 1.6, Color("#263238"))
			draw_colored_polygon(PackedVector2Array([Vector2(30, 30), Vector2(33, 16), Vector2(50, 12), Vector2(67, 16), Vector2(70, 30)]), Color("#37474F"))
			draw_circle(Vector2(84, 96), 12, Color("#A1887F"))
			draw_rect(Rect2(80, 82, 8, 6), Color("#795548"))
		"detective":
			_person(Color("#A1887F"), Color("#5D4037"))
			draw_colored_polygon(PackedVector2Array([Vector2(44, 52), Vector2(56, 52), Vector2(50, 80)]), Color("#ECEFF1"))
			draw_line(Vector2(50, 60), Vector2(50, 98), Color("#6D4C41"), 3)
			draw_rect(Rect2(28, 84, 44, 5), Color("#6D4C41"))
			draw_arc(Vector2(50, 46), 6, 0.3, PI - 0.3, 8, Color("#A1584A"), 2.0, true)
			draw_rect(Rect2(24, 24, 52, 6), Color("#4E342E"))
			draw_colored_polygon(PackedVector2Array([Vector2(33, 25), Vector2(36, 10), Vector2(64, 10), Vector2(67, 25)]), Color("#5D4037"))
			draw_rect(Rect2(34, 19, 32, 4), Color("#212121"))
		"suspect":
			_person(Color("#FF8F3C"), Color("#F57C00"))
			draw_rect(Rect2(36, 70, 28, 10), Color("#B0BEC5"))
			draw_circle(Vector2(24, 92), 6, Color("#90A4AE"))
			draw_circle(Vector2(76, 92), 6, Color("#90A4AE"))
			draw_line(Vector2(42, 46), Vector2(58, 46), Color("#A1584A"), 2.5)
			draw_colored_polygon(PackedVector2Array([Vector2(31, 30), Vector2(36, 16), Vector2(64, 16), Vector2(69, 30)]), Color("#3E2723"))
		"agent":
			_person(Color("#263238"), Color("#212121"))
			draw_colored_polygon(PackedVector2Array([Vector2(45, 52), Vector2(55, 52), Vector2(50, 78)]), Color.WHITE)
			draw_line(Vector2(50, 54), Vector2(50, 74), Color("#E74C3C"), 3)
			draw_rect(Rect2(36, 32, 28, 8), Color("#111111"))
			draw_colored_polygon(PackedVector2Array([Vector2(30, 30), Vector2(34, 18), Vector2(50, 14), Vector2(66, 18), Vector2(70, 30)]), Color("#3E2723"))
		"k9":
			# German-shepherd style police dog with a vest
			_ellipse(Vector2(52, 92), 30, 16, Color("#8D6E63"))
			draw_rect(Rect2(30, 96, 9, 24), Color("#6D4C41"))
			draw_rect(Rect2(66, 96, 9, 24), Color("#6D4C41"))
			IconRect.rounded_rect(self, Rect2(34, 78, 36, 22), 6, Color("#1F5FBF"))
			draw_string(get_theme_default_font(), Vector2(34, 95), "K9", HORIZONTAL_ALIGNMENT_CENTER, 36, 14, Color.WHITE)
			draw_line(Vector2(80, 88), Vector2(94, 70), Color("#6D4C41"), 6)
			draw_circle(Vector2(30, 66), 20, Color("#8D6E63"))
			draw_colored_polygon(PackedVector2Array([Vector2(16, 56), Vector2(18, 34), Vector2(30, 50)]), Color("#4E342E"))
			draw_colored_polygon(PackedVector2Array([Vector2(36, 50), Vector2(44, 32), Vector2(46, 56)]), Color("#4E342E"))
			_ellipse(Vector2(20, 74), 14, 9, Color("#D7CCC8"))
			draw_circle(Vector2(10, 72), 4, Color("#212121"))
			draw_circle(Vector2(30, 62), 3, Color("#212121"))
		"briefcase":
			IconRect.rounded_rect(self, Rect2(16, 62, 68, 50), 8, Color("#6D4C41"))
			draw_rect(Rect2(16, 80, 68, 5), Color("#4E342E"))
			draw_arc(Vector2(50, 62), 12, PI, TAU, 12, Color("#4E342E"), 5, true)
			draw_rect(Rect2(44, 76, 12, 12), Color("#FFC93C"))
			IconRect.rounded_rect(self, Rect2(56, 40, 38, 22), 4, Color("#66BB6A"))
			draw_string(get_theme_default_font(), Vector2(56, 58), "$", HORIZONTAL_ALIGNMENT_CENTER, 38, 20, Color("#1B5E20"))
		_:
			_person(Color("#90A4AE"), Color("#546E7A"))
