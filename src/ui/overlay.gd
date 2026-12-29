extends Control
## 공장 바닥 위에 겹쳐 그리는 표시. 막힌 이유, 가리킬 칸, 마우스가 가리키는 것, 시험대에서 들린 말.
## 바닥 좌표 g(칸 중심이 정수)를 spot으로 화면 좌표로 바꾼다. 원근이 있어서 자리마다 카메라에 묻는다.

const Kit := preload("res://src/ui/ui_kit.gd")
const Plate := preload("res://src/ui/plate.gd")
## 막힌 표시에 마우스가 이만큼 가까우면 까닭을 글로 편다
const NEAR := 46.0
## 한 칸이 화면에서 이보다 좁으면 뒷문 글자를 안 그린다
const DOOR_NEAR := 30.0

## 바닥 좌표를 주면 창 좌표를 돌려주는 함수. 카메라 뒤면 Vector2.INF
var ground_at: Callable
## 칸을 주면 그 위 기계의 윗부분 화면 자리를 돌려주는 함수. 창 좌표
var label_at: Callable
var told_below := ""                  ## 아래 말 상자에 떠 있는 말. 마우스 옆에서 같은 말을 또 하지 않는다
## 막힌 이유 [{cell, text, since}]. 자리에는 작은 표시만 두고, 글은 하나만 편다
var reasons: Array[Dictionary] = []
## 마우스가 없어도 가장 오래 막힌 곳 하나의 글을 편다. 다른 말이 떠 있으면 끈다
var tell_one := true
## 뒷문 옆 글자 {cell, text}. 안 열렸으면 비운다
var door: Dictionary = {}
## 안내가 가리키는 자리 [{cell, size}]와 벨트 길
var marks: Array[Dictionary] = []
var route: Array[Vector2i] = []
## 마우스 밑의 것 {cell, size, text, at}. at은 글자를 붙일 칸이고 없으면 네모 위에 붙인다
var hover: Dictionary = {}
## 옆 판에서 보고 있는 기계 {cell, size}
var selected: Dictionary = {}
## 짚어 줄 자리 [{cell, size}]. 든 물건을 가르칠 수 있는 판별기나, 벨트가 가로질러 꺾일 칸
var targets: Array[Dictionary] = []
## 마우스 옆 한 줄(못 놓는 이유)
var pointer_text := ""
var pointer := Vector2.ZERO
## 책상이나 기계 명판이 떠 있는 자리. 여기에는 글자 판을 안 놓는다
var keep_out: Array[Rect2] = []
## 트럭 판과 구석 띠처럼 늘 있는 판. 뒷문 글자가 이 밑이나 위로 겹치지 않게 한다
var corners_taken: Array[Rect2] = []

var _speech := ""
var _speech_cell := Vector2i.ZERO
var _speech_left := 0.0
var _clock := 0.0
var _taken: Array[Rect2] = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true


## 바닥 좌표 g의 화면 자리
func spot(g: Vector2) -> Vector2:
	return ground_at.call(g) if ground_at.is_valid() else Vector2.INF


func speak(cell: Vector2i, text: String, seconds: float) -> void:
	_speech = text
	_speech_cell = cell
	_speech_left = seconds


## 말하던 것이 가 버렸다.
func hush() -> void:
	_speech_left = 0.0


func _process(delta: float) -> void:
	_clock += delta
	_speech_left = maxf(_speech_left - delta, 0.0)
	queue_redraw()


func _draw() -> void:
	_taken.assign(keep_out)
	var beat := .55 + .45 * sin(_clock * 4.0)
	_draw_route()
	for m in marks:
		_corners(m.cell, m.size, Color(Kit.ORANGE, .7 + .3 * beat), 3.0, .3, .06 + .05 * beat)
	for t in targets:
		_corners(t.cell, t.size, Color(Kit.CREAM, .55 + .45 * beat), 3.0, .3, .04)
	if not selected.is_empty():
		_corners(selected.cell, selected.size, Kit.CREAM, 3.0, .3, .06)
	if not hover.is_empty():
		_corners(hover.cell, hover.size, Kit.CREAM, 2.0, .24, .0)
	if not door.is_empty() and _seen(door.cell):
		_draw_door()
	if _speech_left > 0.0 and _seen(_speech_cell):
		_plate("“%s”" % _speech, _label(_speech_cell) - Vector2(0, 6), 20, true)
	if pointer_text != "" and not told_below.contains(pointer_text):
		_plate(pointer_text, pointer + Vector2(0, -22), 17, true)
	elif not hover.is_empty() and hover.text != "" and _reason_near() < 0 and (selected.is_empty() or hover.get("at") != selected.cell):
		var top := spot(Vector2(hover.cell) + Vector2((hover.size.x - 1) * .5, -.5)) - Vector2(0, 12)
		_plate(hover.text, _label(hover.at) if hover.has("at") else top, 16, true)
	_draw_reasons()


## 문패를 가리지 않게 문 위로 한 칸쯤 올리고 공장 바깥쪽으로 비킨다. 화면을 돌려도 바깥쪽은 바깥쪽이다.
## 멀리 물러났거나 구석의 판에 걸리면 안 그린다. 몇 개 줬는지는 가까이 볼 때만 필요하다.
func _draw_door() -> void:
	var here := spot(Vector2(door.cell))
	var out := here - spot(Vector2(door.cell) - Vector2.RIGHT)
	var wide := maxf(out.length(), here.distance_to(spot(Vector2(door.cell) - Vector2.DOWN)))
	if not is_finite(wide) or wide < DOOR_NEAR:
		return
	var at := _label(door.cell) + Vector2(out.x * .5, -wide * .62)
	var extent := Vector2(Kit.width_of(door.text, 16, false, true) + 20, 32)
	var box := Rect2(at - Vector2(extent.x * .5, extent.y), extent)
	if not corners_taken.any(func(other: Rect2) -> bool: return other.intersects(box)):
		_plate(door.text, at, 16, false, true)


## 벨트를 끌 길. 점이 가는 쪽으로 흐른다.
func _draw_route() -> void:
	for i in route.size():
		var walk := fposmod(_clock * 7.0 - i, 9.0)
		var p := spot(Vector2(route[i]))
		if not p.is_finite():
			continue
		draw_circle(p, 7.0, Color(Kit.PLATE, .35), true, -1, true)
		draw_circle(p, 5.0 if walk < 1.4 else 3.5, Color(Kit.ORANGE, 1.0 if walk < 1.4 else .75), true, -1, true)
	if route.size() > 1:  # 끝에는 화살촉
		var last := Vector2(route[-1])
		var way := (last - Vector2(route[-2])).normalized()
		var tip := PackedVector2Array([spot(last + way * .42), spot(last + way.orthogonal() * .3), spot(last - way.orthogonal() * .3)])
		if tip[0].is_finite() and tip[1].is_finite() and tip[2].is_finite():
			draw_colored_polygon(tip, Kit.ORANGE)


## 마우스가 가까이 있는 막힌 표시의 차례. 없으면 -1
func _reason_near() -> int:
	var best := -1
	var near := NEAR
	for i in reasons.size():
		var far := (_label(reasons[i].cell) - Vector2(0, 10)).distance_to(pointer)
		if far < near:
			near = far
			best = i
	return best


func _draw_reasons() -> void:
	var open := _reason_near()
	if open < 0 and tell_one:
		var since := INF
		for i in reasons.size():
			if reasons[i].since < since and _seen(reasons[i].cell):
				since = reasons[i].since
				open = i
	for i in reasons.size():
		if i == open or not _seen(reasons[i].cell):
			continue
		var at := _label(reasons[i].cell)
		var box := Rect2(at - Vector2(10, 22), Vector2(20, 20))
		if _taken.any(func(other: Rect2) -> bool: return other.intersects(box)):
			continue
		_taken.append(box)
		Plate.draw_on(self, box, Color(Kit.PLATE, .94), Kit.ORANGE, 4.0, 1.5)
		Kit.write(self, "!", box.position.x, box.get_center().y, 15, Kit.ORANGE, true, false, HORIZONTAL_ALIGNMENT_CENTER, 20)
	if open >= 0:
		_plate(reasons[open].text, _label(reasons[open].cell), 16, false)


## 가까이 보느라 화면 밖으로 나간 기계의 글자는 그리지 않는다.
func _seen(cell: Vector2i) -> bool:
	return Rect2(Vector2.ZERO, size).has_point(_label(cell))


func _label(cell: Vector2i) -> Vector2:
	return label_at.call(cell) - global_position - Vector2(0, 6)


## 네 모서리만 꺾은 선으로.
func _corners(cell: Vector2, extent: Vector2, color: Color, width: float, arm: float, grow: float) -> void:
	var a := cell - Vector2(.5 + grow, .5 + grow)
	var b := cell + extent - Vector2(.5 - grow, .5 - grow)
	for at: Vector2 in [a, Vector2(b.x, a.y), b, Vector2(a.x, b.y)]:
		var in_x := arm if at.x == a.x else -arm
		var in_y := arm if at.y == a.y else -arm
		var line := PackedVector2Array([spot(at + Vector2(in_x, 0)), spot(at), spot(at + Vector2(0, in_y))])
		if line[0].is_finite() and line[1].is_finite() and line[2].is_finite():
			draw_polyline(line, color, width, true)


## 글자 판. at은 판 아래쪽 가운데. 이미 그린 판과 겹치면 위로 비키고, 자리가 없으면 안 그린다.
func _plate(text: String, at: Vector2, font_size: int, bright: bool, digits := false) -> void:
	var extent := Vector2(Kit.width_of(text, font_size, false, digits) + 20, font_size + 13)
	var box := Rect2(at - Vector2(extent.x * .5, extent.y + 3), extent)
	box.position = box.position.clamp(Vector2(6, 6), (size - box.size - Vector2(6, 6)).max(Vector2(6, 6)))
	for i in 3:
		var hit := _taken.filter(func(other: Rect2) -> bool: return other.grow(2).intersects(box))
		if hit.is_empty():
			break
		if i == 2:
			return
		box.position.y = (hit[0] as Rect2).position.y - box.size.y - 4
	if box.position.y < 0:
		return
	_taken.append(box)
	Plate.draw_on(self, box, Kit.CREAM if bright else Color(Kit.PLATE, .94), Color.TRANSPARENT if bright else Color(Kit.PLATE_LINE, .9), 4.0)
	Kit.write(self, text, box.position.x + 10, box.get_center().y, font_size, Kit.INK if bright else Kit.CREAM, false, digits)
