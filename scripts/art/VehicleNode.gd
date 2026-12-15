class_name VehicleNode
extends Node2D
## Side-view police vehicle centred on its origin (about 280 x 190 px at scale 1).
## Drop res://assets/sprites/vehicles/<style>.png to replace the drawing.

const STYLES := {
	"patrol_suv": {"body": Color("#F5F5F5"), "lower": Color("#212121"), "stripe": Color("#1F5FBF")},
	"swat_truck": {"body": Color("#263238"), "lower": Color("#111111"), "stripe": Color("#FFC93C")},
	"undercover": {"body": Color("#C62828"), "lower": Color("#7F0000"), "stripe": Color("#212121")},
	"chopper": {"body": Color("#1F5FBF"), "lower": Color("#0E234D"), "stripe": Color.WHITE},
}

@export var style: String = "patrol_suv":
	set(v):
		style = v if STYLES.has(v) else "patrol_suv"
		_load_sprite()
		queue_redraw()
@export var facing: int = 1        # 1 = right, -1 = left
var lights_on: bool = true
var driving: bool = false
var _t := 0.0
var _sprite: Sprite2D


func _ready() -> void:
	_load_sprite()


func _load_sprite() -> void:
	if _sprite:
		_sprite.queue_free()
		_sprite = null
	var path := "res://assets/sprites/vehicles/%s.png" % style
	if ResourceLoader.exists(path) and is_inside_tree():
		_sprite = Sprite2D.new()
		_sprite.texture = load(path)
		add_child(_sprite)


func seat_offsets(count: int) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var span := 70.0 if count <= 2 else 52.0
	for i in count:
		var x := (i - (count - 1) / 2.0) * span
		out.append(Vector2(x * facing, -86))
	return out


func _process(delta: float) -> void:
	_t += delta
	if _sprite:
		_sprite.flip_h = facing < 0
	queue_redraw()


func _draw() -> void:
	if _sprite:
		return
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(facing, 1))
	var st: Dictionary = STYLES[style]
	var body: Color = st["body"]
	var lower: Color = st["lower"]
	var stripe: Color = st["stripe"]
	# shadow
	var sh := PackedVector2Array()
	for i in 24:
		var a := i * TAU / 24.0
		sh.append(Vector2(cos(a) * 140, 70 + sin(a) * 14))
	draw_colored_polygon(sh, Color(0, 0, 0, 0.28))
	if style == "chopper":
		_draw_chopper(body, lower, stripe)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	var bob := sin(_t * 18.0) * 1.5 if driving else 0.0
	var big := style == "swat_truck"
	var top := -96.0 if big else -86.0
	# cabin (windows)
	var cabin := PackedVector2Array([Vector2(-104, -36 + bob), Vector2(-96, top + bob), Vector2(54, top + bob), Vector2(92, -36 + bob)])
	draw_colored_polygon(cabin, body)
	var win := Color(0.55, 0.8, 0.95, 0.55)
	draw_colored_polygon(PackedVector2Array([Vector2(-90, -40 + bob), Vector2(-84, top + 8 + bob), Vector2(-12, top + 8 + bob), Vector2(-12, -40 + bob)]), win)
	draw_colored_polygon(PackedVector2Array([Vector2(-2, -40 + bob), Vector2(-2, top + 8 + bob), Vector2(48, top + 8 + bob), Vector2(80, -40 + bob)]), win)
	# body
	IconRect.rounded_rect(self, Rect2(-138, -42 + bob, 276, 70), 18, body)
	IconRect.rounded_rect(self, Rect2(-138, 6 + bob, 276, 26), 12, lower)
	draw_rect(Rect2(-130, -20 + bob, 260, 9), stripe)
	if style != "undercover":
		draw_colored_polygon(IconRect.shield_points(Vector2(-30, -16 + bob), 16), Color("#FFC93C"))
	# lights + bumpers
	draw_rect(Rect2(126, -30 + bob, 12, 14), Color("#FFF59D"))
	draw_rect(Rect2(-138, -30 + bob, 10, 14), Color("#E53935"))
	draw_rect(Rect2(128, 4 + bob, 18, 20), Color("#424242"))
	# lightbar
	var blink := int(_t * 6.0) % 2 == 0
	var red := Color("#FF1744") if (blink or not lights_on) else Color("#7F0000")
	var blue := Color("#2979FF") if (not blink or not lights_on) else Color("#0D2A6B")
	var lx := -40.0
	IconRect.rounded_rect(self, Rect2(lx - 34, top - 14 + bob, 34, 16), 6, red)
	IconRect.rounded_rect(self, Rect2(lx, top - 14 + bob, 34, 16), 6, blue)
	if lights_on:
		draw_circle(Vector2(lx - 17, top - 6 + bob), 26, Color(red.r, red.g, red.b, 0.18 if blink else 0.05))
		draw_circle(Vector2(lx + 17, top - 6 + bob), 26, Color(blue.r, blue.g, blue.b, 0.05 if blink else 0.18))
	# wheels
	var spin := _t * 12.0 if driving else 0.0
	for wx in [-82.0, 82.0]:
		draw_circle(Vector2(wx, 32), 28, Color("#212121"))
		draw_circle(Vector2(wx, 32), 14, Color("#B0BEC5"))
		for k in 3:
			var a: float = spin + k * TAU / 3.0
			draw_line(Vector2(wx, 32), Vector2(wx, 32) + Vector2(cos(a), sin(a)) * 13, Color("#607D8B"), 3)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_chopper(body: Color, lower: Color, stripe: Color) -> void:
	var lift := sin(_t * 3.0) * 4.0
	# tail
	draw_colored_polygon(PackedVector2Array([Vector2(-60, -40 + lift), Vector2(-170, -56 + lift), Vector2(-170, -42 + lift), Vector2(-60, -14 + lift)]), body)
	draw_rect(Rect2(-176, -78 + lift, 12, 40), lower)
	# cabin
	IconRect.rounded_rect(self, Rect2(-80, -100 + lift, 190, 90), 40, body)
	draw_colored_polygon(PackedVector2Array([Vector2(20, -92 + lift), Vector2(88, -92 + lift), Vector2(108, -50 + lift), Vector2(20, -50 + lift)]), Color(0.55, 0.8, 0.95, 0.6))
	draw_rect(Rect2(-80, -40 + lift, 190, 10), stripe)
	# skids
	draw_line(Vector2(-60, 0 + lift), Vector2(90, 0 + lift), Color("#424242"), 7)
	draw_line(Vector2(-30, -12 + lift), Vector2(-30, 0 + lift), Color("#424242"), 5)
	draw_line(Vector2(60, -12 + lift), Vector2(60, 0 + lift), Color("#424242"), 5)
	# rotor
	var w := 150.0 * absf(cos(_t * 20.0)) + 30.0
	draw_rect(Rect2(10, -112 + lift, 12, 14), lower)
	draw_line(Vector2(16 - w, -114 + lift), Vector2(16 + w, -114 + lift), Color(0.1, 0.1, 0.1, 0.8), 6)
	var blink := int(_t * 6.0) % 2 == 0
	draw_circle(Vector2(-20, -104 + lift), 7, Color("#FF1744") if blink else Color("#2979FF"))
