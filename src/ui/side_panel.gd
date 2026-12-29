extends Control
## 왼쪽에 잠깐 떠오르는 것들. 물건을 집으면 책상이, 기계를 고르면 명판이 뜨고, 선반은 무엇이 있을 때만 보인다.
## 시험대, 출하구, 뒷문은 모두 오른쪽이라 왼쪽에 띄워야 일하는 자리를 안 가린다.
## 빈손이고 고른 것도 선반도 없으면 아무것도 그리지 않는다.

signal acted(what: StringName, arg: Variant)

const Kit := preload("res://src/ui/ui_kit.gd")
const Plate := preload("res://src/ui/plate.gd")
const Icons := preload("res://src/ui/icons.gd")
const Words := preload("res://src/ui/words.gd")
const ItemViewer := preload("res://src/ui/item_viewer.gd")
const GaugeTicks := preload("res://src/ui/gauge_ticks.gd")
const WIDTH := 288.0
const LEFT := 16.0
const TOP := 202.0        ## 첫 밤의 트럭 판이 가장 클 때 그 아래
const SHADE := 430.0      ## 책상 뒤 그늘의 폭
const FIXED: Array[StringName] = [&"source_pellet", &"source_wire", &"gate", &"back_door"]
const MAKERS: Array[StringName] = [&"molder", &"winder", &"assembler"]
## 카드 첫 줄. 무엇을 하는 것인지
const ABOUT := {
	&"belt": "물건을 화살표 쪽으로 보내요.", &"tunnel": "땅 밑으로 지나가요. 위에 다른 벨트를 놓아도 돼요.",
	&"splitter": "들어온 물건을 번갈아 나눠 보내요.", &"trash": "여기 들어온 것은 모두 버려요.",
	&"molder": "알갱이로 케이스를 찍어요.", &"winder": "구리선을 감아 스피커를 만들어요.",
	&"assembler": "케이스와 스피커로 인터폰을 만들어요.", &"tester": "벨을 눌러 보고, 되는 것만 내보내요.",
	&"source_pellet": "케이스를 찍을 알갱이가 나와요.", &"source_wire": "스피커에 감을 구리선이 나와요.",
	&"gate": "여기 들어온 인터폰이 트럭에 실려요.",
}


## 선반 한 칸
class ShelfSlot:
	extends BaseButton
	var kind := -1:
		set(value):
			if kind != value:
				kind = value
				queue_redraw()
	## 구석에 붙는 표. -1이면 아직 모르는 것(물음표), 0이면 멀쩡한 것, 그 밖에는 알아낸 이상의 종류
	var odd := -1:
		set(value):
			if odd != value:
				odd = value
				queue_redraw()

	func _init() -> void:
		focus_mode = Control.FOCUS_NONE
		custom_minimum_size = Vector2(44, 44)
		size = custom_minimum_size
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)

	func _draw() -> void:
		var box := Rect2(Vector2.ZERO, size)
		if kind < 0:
			Plate.draw_on(self, box, Color(Kit.PLATE, .5), Color(Kit.PLATE_LINE, .5), 4)
			return
		Plate.draw_on(self, box, Color(Kit.PLATE_UP if is_hovered() else Kit.PLATE, Kit.CLEAR), Color(Kit.CREAM if is_hovered() else Kit.PLATE_LINE, .9), 4)
		Icons.paint(self, Icons.ITEM_PICTURES[kind], box.grow(-4))
		if odd == 0:
			return
		var tab := Rect2(size.x - 19, 1, 18, 18)
		Plate.draw_on(self, tab, Color(Kit.PLATE, .96), Color(Kit.PLATE_LINE if odd < 0 else Kit.GAUGE, 1.0), 4)
		if odd < 0:
			Kit.write(self, "?", tab.position.x, tab.get_center().y, 13, Kit.CREAM, true, false, HORIZONTAL_ALIGNMENT_CENTER, tab.size.x)
		else:
			Icons.draw_odd(self, odd, tab.grow(-4), Kit.GAUGE)


var top := TOP            ## 책상과 명판의 위 끝. 야근에는 트럭 판이 한 줄 더 길어서 그만큼 내려간다
var viewer := ItemViewer.new()
var shelf_slots: Array[ShelfSlot] = []
var buttons: Dictionary = {}

var _desk := Control.new()
var _desk_name := Kit.label("", 22, Kit.CREAM, true)
var _heard := Kit.label("", 19, Kit.CREAM)
var _desk_rows := VBoxContainer.new()
var _card: PanelContainer
var _title := Kit.label("", 20, Kit.CREAM, true)
var _gauge := GaugeTicks.new()
var _facts := Kit.label("", 16, Kit.CREAM_SOFT)
var _shelf := Control.new()
var _shelf_name := Kit.label("선반", 14, Kit.CREAM_SOFT)
var _glow: GradientTexture2D
var _item_id := -1
var _listened: Dictionary = {}   ## 책상에서 들어 본 물건의 번호
var _card_id := -1
var _scrap_armed := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_desk()
	_build_card()
	_shelf.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_shelf)
	_shelf.add_child(_shelf_name)
	for i in 6:
		var slot := ShelfSlot.new()
		slot.pressed.connect(func() -> void: acted.emit(&"shelf", i))
		_shelf.add_child(slot)
		shelf_slots.append(slot)
	resized.connect(_place)


func _build_desk() -> void:
	_desk.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_desk)
	var soft := Gradient.new()
	soft.offsets = PackedFloat32Array([0.0, .3, .62, .85, 1.0])
	soft.colors = PackedColorArray([Color(Kit.PLATE, .93), Color(Kit.PLATE, .84), Color(Kit.PLATE, .46), Color(Kit.PLATE, .12), Color(Kit.PLATE, 0)])
	_glow = GradientTexture2D.new()
	_glow.gradient = soft
	_desk.draw.connect(func() -> void:
		_desk.draw_texture_rect(_glow, Rect2(-_desk.position, Vector2(SHADE, size.y)), false))
	_desk.add_child(viewer)
	_desk_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_heard.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_desk.add_child(_desk_name)
	_desk.add_child(_heard)
	_desk_rows.add_theme_constant_override("separation", 6)
	_desk_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_desk.add_child(_desk_rows)
	_desk_rows.add_child(_pair([_button(&"listen", "들어 보기"), _button(&"teach", "등록")]))
	_desk_rows.add_child(_pair([_button(&"shelve", "선반에 두기"), _button(&"discard", "버리기")]))


func _build_card() -> void:
	_card = Kit.panel(Kit.dark(16, 14))
	_card.visible = false
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	column.custom_minimum_size.x = WIDTH - 32
	_card.add_child(column)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_gauge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	column.add_child(_pair([_title, _gauge]))
	column.add_child(_facts)
	column.add_child(_pair([_button(&"rotate_card", "돌리기"), _button(&"flip", "뒤집기"), _button(&"remove_card", "치우기"), _button(&"scrap", "버리기")]))


func _process(delta: float) -> void:
	if _scrap_armed > 0.0:
		_scrap_armed -= delta
		if _scrap_armed <= 0.0:
			_disarm()


## make_model(kind, mask)은 화면 쪽의 모형 만드는 함수
func refresh(sim: FactorySim, card: FactorySim.Building, make_model: Callable) -> void:
	var stored := 0
	for i in shelf_slots.size():
		shelf_slots[i].kind = sim.shelf[i].kind if sim.shelf[i] != null else -1
		shelf_slots[i].odd = _known(sim, sim.shelf[i])
		stored += 1 if sim.shelf[i] != null else 0
	var id := sim.hand.id if sim.hand != null else -1
	if id != _item_id:
		_item_id = id
		_heard.text = ""
		viewer.show_model(make_model.call(sim.hand.kind, sim.hand.mask) if id >= 0 else null)
	var card_id := card.id if card != null else -1
	if card_id != _card_id:
		_card_id = card_id
		_disarm()
	_desk.visible = id >= 0
	_card.visible = card != null and id < 0
	_shelf.visible = stored > 0 or id >= 0
	for slot in shelf_slots:  # 빈 칸은 물건을 들고 있을 때만 보인다.
		slot.visible = id >= 0 or slot.kind >= 0
	if card != null:
		_fill_card(sim, card)
	if id >= 0:
		_desk_name.text = FactorySim.KIND_NAMES[sim.hand.kind]
		(buttons[&"listen"] as Button).disabled = sim.hand.kind != FactorySim.Kind.PHONE
		(buttons[&"shelve"] as Button).disabled = not sim.shelf.has(null)
		var filters := sim.buildings.values().any(func(b: FactorySim.Building) -> bool: return b.type == &"filter")
		(buttons[&"teach"] as Button).disabled = not filters
	_place()


func _place() -> void:
	var shelf := Vector2(94, 164)
	var tall := clampf(size.y - top - shelf.y - 44, 260, 430)
	_desk.size = Vector2(WIDTH, tall)
	_desk.position = Vector2(LEFT, top)
	var view := tall - 156
	viewer.position = Vector2(-LEFT, 32)
	viewer.size = Vector2(WIDTH + LEFT * 2, view)
	_desk_name.position = Vector2(0, 4)
	_desk_name.size = Vector2(WIDTH, 30)
	_heard.position = Vector2(0, 34 + view)
	_heard.size = Vector2(WIDTH, 28)
	_desk_rows.position = Vector2(0, tall - 86)
	_desk_rows.size = Vector2(WIDTH, 86)
	_card.position = Vector2(LEFT, top)
	_card.size = Vector2(WIDTH, 0)
	# 선반은 왼쪽 아래 구석. 두 칸씩 세 줄이고 아래 줄부터 채운다.
	_shelf.size = shelf
	_shelf.position = Vector2(LEFT, size.y - shelf.y - 12)
	var highest := 120.0
	for i in 6:
		shelf_slots[i].position = Vector2((i % 2) * 50, 120 - (i / 2) * 50)
		if shelf_slots[i].visible:
			highest = minf(highest, shelf_slots[i].position.y)
	_shelf_name.position = Vector2(1, highest - 21)


## 지금 떠 있는 것이 왼쪽 끝에서 얼마나 가리는지
func covered() -> float:
	return WIDTH + LEFT * 2 if visible and (_desk.visible or _card.visible) else 0.0


## 지금 떠 있는 것들의 자리
func taken() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for part: Control in [_desk, _card, _shelf]:
		if part.visible:
			out.append(part.get_rect())
	return out


## 이 물건을 사람이 어디까지 아는지. 말은 시험대나 책상에서 들어 봐야 알고, 나머지는 그 종류를 가르친 적이 있어야 안다.
func _known(sim: FactorySim, it: FactorySim.Item) -> int:
	if it == null:
		return -1
	var listened := it.kind == FactorySim.Kind.PHONE and (it.tested or _listened.has(it.id))
	var lessons := sim._known_lessons()
	for kind: int in Icons.ODD_NAMES:
		if it.mask & kind and (lessons & kind or kind == FactorySim.TALK and listened):
			return kind
	return 0 if it.mask == 0 and listened else -1


func heard(text: String) -> void:
	if _item_id >= 0:
		_listened[_item_id] = true
	_heard.text = "“%s”" % text


func _fill_card(sim: FactorySim, b: FactorySim.Building) -> void:
	_title.text = Icons.TOOL_NAMES[b.type]
	var machine := b.type in MAKERS
	var fixed := b.type in FIXED
	_gauge.visible = machine
	_gauge.taint = b.taint
	var facts: Array[String] = []
	if ABOUT.has(b.type):
		facts.append(ABOUT[b.type])
	if b.type == &"filter":
		facts.append("%s 옆 출구로 보내요." % Words.josa(Icons.ODD_NAMES[b.taught], "을", "를") if b.taught != 0
			else "등록한 게 없어요. 이상한 물건을 집어서 넣으면 같은 종류를 옆 출구로 보내요.")
	if b.type == &"back_door" and sim.back.open:
		facts.append("이상한 것만 받아요. %d개가 차면 기계 하나를 내줘요." % sim.back.price)
	if machine and b.taint >= 3:
		facts.append("물들었어요. 두 배로 빠르지만 이상한 것만 만들어요.")
	else:
		var reason: String = sim.status(b).reason
		if reason != "" and b.type != &"filter":
			facts.append(reason + ".")
		elif machine:
			facts.append("잘 돌아가고 있어요.")
	if fixed and b.type != &"back_door":
		facts.append("벽에 붙어 있어서 못 옮겨요.")
	_facts.text = Kit.wrap("\n".join(facts), WIDTH - 34, 16)
	for name: StringName in [&"rotate_card", &"remove_card", &"scrap", &"flip"]:
		(buttons[name] as Button).visible = not fixed
	# 첫 트럭 동안에는 못 버린다. 하나뿐인 기계를 버리면 첫 줄을 이을 수 없다.
	(buttons[&"scrap"] as Button).visible = not fixed and not FactorySim.FREE.has(b.type) and sim.truck.index > 0
	(buttons[&"flip"] as Button).visible = b.type == &"filter"


func _button(name: StringName, text: String) -> Button:
	var out := Kit.button(text, func() -> void: _pressed(name))
	out.add_theme_font_size_override("font_size", 16)
	for state: String in ["normal", "hover", "pressed", "disabled"]:
		var fill: Color = {"normal": Color(Kit.PLATE, .94), "hover": Kit.PLATE_UP, "pressed": Kit.CREAM, "disabled": Color(Kit.PLATE, .6)}[state]
		out.add_theme_stylebox_override(state, Plate.make(fill, Color(Kit.PLATE_LINE, .4 if state == "disabled" else 1.0), 6, 8, 4))
	out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons[name] = out
	return out


## 기계 버리기는 되돌릴 수 없어서 두 번 눌러야 한다.
func _pressed(name: StringName) -> void:
	if name == &"scrap" and _scrap_armed <= 0.0:
		_scrap_armed = 3.0
		(buttons[&"scrap"] as Button).text = "확인"
		return
	_disarm()
	acted.emit(name, null)


func _disarm() -> void:
	_scrap_armed = 0.0
	(buttons[&"scrap"] as Button).text = "버리기"


func _pair(children: Array) -> HBoxContainer:
	return Kit.row(children, 6)
