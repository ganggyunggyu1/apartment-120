extends Control
## 오른쪽 위 작은 띠. 멈춤, 빠르기, 메뉴.

signal acted(what: StringName)

const Kit := preload("res://src/ui/ui_kit.gd")
const Plate := preload("res://src/ui/plate.gd")
const Icons := preload("res://src/ui/icons.gd")
const HEIGHT := 40.0
const PAD := 4.0


class Chip:
	extends BaseButton
	var what: StringName
	var title: String
	var key: String
	var on := false
	var speed := 0        ## 1~3이면 빠르기 표시
	var asked := false

	func _init(p_what: StringName, p_title: String, p_key: String, wide: float) -> void:
		what = p_what
		title = p_title
		key = p_key
		focus_mode = Control.FOCUS_NONE
		custom_minimum_size = Vector2(wide, HEIGHT - PAD * 2)
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)

	func set_all(values: Dictionary) -> void:
		for name: String in values:
			if get(name) != values[name]:
				set(name, values[name])
				queue_redraw()

	func _draw() -> void:
		var ink := Kit.INK if on else Kit.CREAM
		var soft := Kit.INK_SOFT if on else Kit.CREAM_SOFT
		var box := Rect2(Vector2.ZERO, size)
		if on:
			Plate.draw_on(self, box, Kit.CREAM, Color.TRANSPARENT, 4)
		elif is_hovered():
			Plate.draw_on(self, box, Color(Kit.CREAM, .13), Color.TRANSPARENT, 4)
		if asked and not on:
			Plate.draw_on(self, box, Color(Kit.ORANGE, .16), Kit.ORANGE, 4, 2)
		var x := 9.0
		var middle := size.y * .5
		if speed > 0:
			for i in 3:
				var a := Vector2(x + i * 7, middle)
				draw_polyline(PackedVector2Array([a + Vector2(0, -5), a + Vector2(5, 0), a + Vector2(0, 5)]), ink if i < speed else Color(ink, .28), 2.0, true)
			x += 28
		elif what == &"pause":
			Icons.draw_tool(self, &"play" if on else &"pause", Rect2(x - 1, middle - 7, 14, 14), ink, 2.5)
			x += 20
		Kit.write(self, title, x, middle, 15, ink)
		Kit.write(self, key, 0, middle, 13, soft, false, false, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 9)


var chips: Dictionary = {}


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var x := PAD
	for spec: Array in [[&"pause", "멈춤", "Space", 108.0], [&"speed", "1배", "Tab", 96.0], [&"menu", "메뉴", "Esc", 78.0]]:
		var chip := Chip.new(spec[0], spec[1], spec[2], spec[3])
		chip.name = spec[0]
		chip.position = Vector2(x, PAD)
		chip.size = chip.custom_minimum_size
		chip.pressed.connect(func() -> void: acted.emit(chip.what))
		add_child(chip)
		chips[chip.what] = chip
		x += chip.size.x + 2
	custom_minimum_size = Vector2(x - 2 + PAD, HEIGHT)
	size = custom_minimum_size


func _draw() -> void:
	Plate.draw_on(self, Rect2(Vector2.ZERO, size), Color(Kit.PLATE, Kit.CLEAR), Color(Kit.PLATE_LINE, .8))


func refresh(paused: bool, speed: float, asked: StringName) -> void:
	(chips[&"pause"] as Chip).set_all({"on": paused, "title": "계속" if paused else "멈춤", "asked": asked == &"pause"})
	(chips[&"speed"] as Chip).set_all({"speed": clampi(roundi(speed), 1, 3), "title": "%d배" % roundi(speed), "asked": asked == &"speed"})
