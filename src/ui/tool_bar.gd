extends Control
## 아래 가운데 도구 띠. 도구 아홉은 실제 기계를 찍은 그림이고, 돌리기, 치우기, 되돌리기는 옆에 작게 둔다.

signal chosen(type: StringName)
signal acted(what: StringName)

const Kit := preload("res://src/ui/ui_kit.gd")
const Plate := preload("res://src/ui/plate.gd")
const Icons := preload("res://src/ui/icons.gd")
const TOOLS := preload("res://src/play/keys.gd").TOOLS
const ACTIONS: Array[Array] = [[&"rotate", "돌리기", "R"], [&"remove", "치우기", "X"], [&"undo", "되돌리기", "Z"]]
const SLOT := Vector2(82, 78)
const ACTION_WIDTH := 66.0
const PAD := 5.0
const GAP := 14.0
const HEIGHT := SLOT.y + PAD * 2       ## 띠의 높이
const MARGIN := 12.0                   ## 창 아래에서 띄우는 틈


## 띠 위의 칸 하나. 보상 고르기에서도 쓴다.
class Slot:
	extends BaseButton
	var type: StringName
	var title: String
	var key: String
	var count := -1               ## -1이면 개수를 안 쓴다
	var taint := 0                ## 다음에 나올 기계의 눈금
	var on := false
	var lit := 0.0                ## 새로 받았을 때 잠깐 밝아진다
	var asked := false            ## 안내가 가리키는 칸
	var pale := false             ## 크림 판 위에 놓였다
	var note := ""                ## 그림 밑 이름 아래 한 마디(보상 고르기)

	func _init(p_type: StringName, p_title: String, p_key: String) -> void:
		type = p_type
		title = p_title
		key = p_key
		focus_mode = Control.FOCUS_NONE
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		custom_minimum_size = SLOT
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)

	func set_all(values: Dictionary) -> void:
		for name: String in values:
			if get(name) != values[name]:
				set(name, values[name])
				queue_redraw()

	func _process(delta: float) -> void:
		if lit > 0.0:
			lit = maxf(lit - delta, 0.0)
			queue_redraw()

	func _draw() -> void:
		var light := on or pale
		var ink := Kit.INK if light else Kit.CREAM
		var soft := Kit.INK_SOFT if light else Kit.CREAM_SOFT
		var box := Rect2(Vector2.ZERO, size)
		var hot := is_hovered() or button_pressed
		if on:
			Plate.draw_on(self, box, Kit.CREAM)
		elif hot:
			Plate.draw_on(self, box, Color(Kit.INK, .1) if pale else Color(Kit.CREAM, .13))
		if lit > 0.0:
			Plate.draw_on(self, box, Color(Kit.CREAM, minf(lit, 1.0) * .3))
		if asked and not on:
			Plate.draw_on(self, box, Color(Kit.ORANGE, .16), Kit.ORANGE, 5.0, 2.0)
		var none := count == 0
		var machine := Icons.TOOL_NAMES.has(type)
		var side := 58.0 if machine else 26.0
		var top := 1.0 if machine else 21.0
		if note != "":
			side = 62.0
			top = 4.0
		var at := Rect2((size.x - side) * .5, top, side, side)
		if machine:
			Icons.paint(self, type, at, Color(1, 1, 1, .34) if none else Color.WHITE)
		else:
			Icons.draw_tool(self, type, at, ink, 2.0)
		var foot := size.y - (30.0 if note != "" else 13.0)
		Kit.write(self, title, 0, foot, Kit.TINY if note == "" else 17, Color(soft, .75) if none else ink, note != "", false, HORIZONTAL_ALIGNMENT_CENTER, size.x)
		if note != "":
			Kit.write(self, note, 0, size.y - 11, Kit.TINY, soft, false, false, HORIZONTAL_ALIGNMENT_CENTER, size.x)
		if key != "":
			Kit.write(self, key, 8, 13, 13, soft, false, true)
		if count > 0:
			var f := Kit.font(true, true)  # 그림 위에 겹쳐도 읽히게 바탕색으로 테를 두른다.
			var spot := Vector2(0, 15 + (f.get_ascent(Kit.SMALL) - f.get_descent(Kit.SMALL)) * .5)
			draw_string_outline(f, spot, str(count), HORIZONTAL_ALIGNMENT_RIGHT, size.x - 6, Kit.SMALL, 7, Kit.CREAM if on else Kit.PLATE)
			draw_string(f, spot, str(count), HORIZONTAL_ALIGNMENT_RIGHT, size.x - 6, Kit.SMALL, ink)
		for i in taint:
			draw_rect(Rect2(size.x - 14, 28 + i * 8, 5, 6), Kit.GAUGE)


var slots: Dictionary = {}
var _split := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var x := PAD
	for i in TOOLS.size():
		var slot := _add(TOOLS[i], Icons.TOOL_NAMES[TOOLS[i]], str(i + 1), x, SLOT.x)
		slot.pressed.connect(func() -> void: chosen.emit(slot.type))
		x += SLOT.x
	_split = x + GAP * .5
	x += GAP
	for spec: Array in ACTIONS:
		var slot := _add(spec[0], spec[1], spec[2], x, ACTION_WIDTH)
		slot.pressed.connect(func() -> void: acted.emit(slot.name))
		x += ACTION_WIDTH
	custom_minimum_size = Vector2(x + PAD, HEIGHT)
	size = custom_minimum_size


func _add(type: StringName, title: String, key: String, x: float, width: float) -> Slot:
	var slot := Slot.new(type, title, key)
	slot.name = type
	slot.custom_minimum_size = Vector2(width, SLOT.y)
	slot.position = Vector2(x, PAD)
	slot.size = slot.custom_minimum_size
	add_child(slot)
	slots[type] = slot
	return slot


func _draw() -> void:
	Plate.draw_on(self, Rect2(Vector2.ZERO, size), Color(Kit.PLATE, Kit.CLEAR), Color(Kit.PLATE_LINE, .8))
	draw_rect(Rect2(_split - .5, PAD + 10, 1, SLOT.y - 20), Color(Kit.PLATE_LINE, .8))


## 매 장 불러도 달라진 칸만 다시 그린다.
func refresh(sim: FactorySim, tool: StringName, asked: StringName) -> void:
	for type in TOOLS:
		var stock: Array = sim.inventory.get(type, [])
		(slots[type] as Slot).set_all({
			"count": -1 if FactorySim.FREE.has(type) else stock.size(), "on": tool == type, "asked": asked == type,
			"taint": 0 if stock.is_empty() else stock[0],
		})
	(slots[&"remove"] as Slot).set_all({"on": tool == &"remove"})


## 새로 받은 도구 칸을 잠깐 밝힌다.
func flash(types: Array) -> void:
	for type: StringName in types:
		if slots.has(type):
			(slots[type] as Slot).lit = 2.5


## 밝혀 둔 칸을 모두 끈다.
func calm() -> void:
	for type in TOOLS:
		(slots[type] as Slot).lit = 0.0
