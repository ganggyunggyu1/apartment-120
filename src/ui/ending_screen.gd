extends "res://src/ui/sheet.gd"
## 결과 화면. 360집이 어떻게 됐는지와 트럭마다 걸린 시간을 보여 준다. 다시 한 트럭은 앞 기록을 옆에 둔다.
## 정상 납품이면 야근을 이어 할 수 있고, 야근이 끝나면 야근 트럭만 보여 준다.

signal again
signal to_title
signal chapters_asked
signal overtime_asked            ## 끝낸 공장 그대로 야근을 시작한다
signal overtime_again            ## 야근을 처음부터 다시 한다

const Words := preload("res://src/ui/words.gd")
const HouseGrid := preload("res://src/ui/house_grid.gd")
const TITLES := {&"clean": "정상 납품", &"tainted": "물든 납품", &"short": "모자란 납품", &"over_tainted": "야근 끝", &"over_short": "야근 끝"}
const TABLE_WIDTH := 640.0
const COLUMNS: Array[float] = [0.0, 118.0, 250.0, 380.0]   ## 번호, 대수, 시간, 앞 기록


## 트럭 표 한 줄
class Row:
	extends Control
	var truck: Dictionary
	var before: Dictionary

	func _init(p_truck: Dictionary, p_before: Dictionary) -> void:
		truck = p_truck
		before = p_before
		custom_minimum_size = Vector2(TABLE_WIDTH, 23)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var y := size.y * .5
		var full: bool = truck.loaded >= truck.quota
		Kit.write(self, "%d번 트럭" % (int(truck.index) + 1), COLUMNS[0], y, 17, Kit.CREAM_SOFT, false, true)
		Kit.write(self, "%d대" % truck.loaded if full else "%d / %d대" % [truck.loaded, truck.quota], COLUMNS[1], y, 17, Kit.CREAM if full else Kit.ORANGE, false, true)
		Kit.write(self, Words.took(int(truck.get("ticks", 0))), COLUMNS[2], y, 17, Kit.CREAM, false, true)
		if not before.is_empty():
			Kit.write(self, "이전 %d대, %s" % [before.loaded, Words.took(before.ticks)], COLUMNS[3], y, 16, Kit.CREAM_SOFT, false, true)


var houses := HouseGrid.new()
var again_button: Item
var has_chapters := false
var has_overtime := false        ## 야근을 시작하는 저장점이 있다

var _title := Kit.label("", 54, Kit.CREAM, true)
var _lead := Kit.label("", 20, Kit.CREAM_SOFT)
var _rows := VBoxContainer.new()
var _chapters: Item
var _over: Item                  ## 야근 하기
var _over_again: Item


func _init() -> void:
	super()
	# 칸 그림이 끝나는 데(800)까지는 뒤의 아파트 창과 동 이름표가 비치지 않게 한다
	shade_width = 1300.0
	_shade.gradient.offsets = PackedFloat32Array([0.0, .62, .68, .75, .83, .91, 1.0])  # 끝에 세로 경계가 안 보이게 천천히 걷힌다
	_shade.gradient.colors = PackedColorArray([.98, .98, .92, .72, .4, .14, 0.0].map(func(a: float) -> Color: return Color(Kit.PLATE, a)))
	column.offset_top = 14
	column.offset_bottom = -14
	add(_title)
	add(_lead)
	add(Kit.gap(26))
	add(houses)
	add(Kit.gap(12))
	_rows.add_theme_constant_override("separation", 0)
	add(_rows)
	add(Kit.gap(14))
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 26)
	_over = Item.new("야근하기", "", 23)
	_over.strong = true
	_over.pressed.connect(func() -> void: overtime_asked.emit())
	_over_again = Item.new("야근 다시 하기", "", 23)
	_over_again.pressed.connect(func() -> void: overtime_again.emit())
	again_button = Item.new("다시 하기", "", 23)
	again_button.pressed.connect(func() -> void: again.emit())
	_chapters = Item.new("트럭 선택", "", 23)
	_chapters.pressed.connect(func() -> void: chapters_asked.emit())
	var home := Item.new("처음 화면으로", "", 23)
	home.pressed.connect(func() -> void: to_title.emit())
	for button: Item in [_over, _over_again, again_button, _chapters, home]:
		buttons.add_child(button)
	add(buttons)


## trucks는 [{index, loaded, quota, ticks, before(앞 기록, 없어도 됨)}]. best는 이번 야근 앞까지의 최고 기록 {loaded, truck}
func open(kind: StringName, sim: FactorySim, trucks: Array[Dictionary], best := {}) -> void:
	var over := sim.is_overtime()
	if over:
		trucks = trucks.filter(func(t: Dictionary) -> bool: return int(t.index) >= sim.night_trucks())
		houses.show_overtime(sim.houses, sim.shift_start(), trucks)
	else:
		houses.show_night(sim.houses)
	_title.text = TITLES.get(kind, "")
	_lead.text = Kit.wrap(_tell_overtime(kind, sim, trucks, best) if over else _tell_night(kind, sim), TABLE_WIDTH, 20)
	for old in _rows.get_children():
		_rows.remove_child(old)
		old.queue_free()
	for t in trucks:
		_rows.add_child(Row.new(t, t.get("before", {})))
	_over.visible = sim.can_overtime()
	_over_again.visible = over and has_overtime
	again_button.visible = not over
	_chapters.visible = has_chapters
	visible = true
	focus_first(_over if _over.visible else _over_again if _over_again.visible else again_button)


## 몇 대를 실었고 왜 끝났는지, 최고 기록인지
func _tell_overtime(kind: StringName, sim: FactorySim, trucks: Array[Dictionary], best: Dictionary) -> String:
	var loaded := 0
	for t in trucks:
		loaded += int(t.loaded)
	var line := "야근 트럭 %d대에 인터폰 %d대를 실었어요." % [trucks.size(), loaded]
	if kind == &"over_tainted":
		line += "\n이상한 집이 %d곳이 돼서 끝났어요." % sim.weird_houses()
	else:
		line += "\n빈집이 %d곳이 돼서 끝났어요." % sim.empty_houses()
		if sim.weird_houses() > 0:
			line += " 이상한 집은 %d곳이에요." % sim.weird_houses()
	if not best.is_empty():
		line += "\n" + ("야근 신기록이에요. 이전 기록은 %d대였어요." if loaded > int(best.loaded) else "야근 최고 기록은 %d대예요.") % best.loaded
	return line


func _tell_night(kind: StringName, sim: FactorySim) -> String:
	var weird := sim.weird_houses()
	var empty := sim.empty_houses()
	var line := "%d집 중 %d집에 이상한 인터폰이 달렸어요." % [sim.houses.size(), weird] if weird > 0 else "이상한 인터폰은 한 대도 안 나갔어요."
	if empty > 0:
		line += " %d집은 아직 비어 있어요." % empty
	if kind == &"short":
		line += "\n빈집이 %d곳을 넘으면 모자란 납품이에요." % (sim.empty_limit() - 1)
	elif kind == &"tainted":
		line += "\n이상한 집이 %d곳을 넘으면 물든 납품이에요." % (sim.weird_limit() - 1)
	if int(sim.back.get("total", 0)) > 0:
		line += "\n뒷문으로 %d개를 보냈어요." % sim.back.total
	if sim.can_overtime():
		line += "\n트럭이 더 온대요. 이 공장 그대로 야근할 수 있어요."
	return line
