extends RefCounted
## 여러 개 고르기와 그것으로 하는 일: 옮기기, 치우기, 복사, 붙이기. 놓인 것(ids)과 잡아 둔 자리(spots)를 함께 다룬다.
## 끌어 옮기는 동안과 붙이기 전에는 sim을 건드리지 않고 미리보기만 보낸다. 놓을 때 한 손놀림으로 한다.

const Icons := preload("res://src/ui/icons.gd")
const FIXED: Array[StringName] = [&"source_pellet", &"source_wire", &"gate", &"back_door"]
const FLOOR := Rect2i(0, 0, FactorySim.COLS, FactorySim.ROWS)
const TAKEN := "다른 게 놓여 있어요"
const STUCK := "이건 옮길 수 없어요"

var main: Main
var ids: Array[int] = []              ## 고른 건물 번호
var spots: Array[Vector2i] = []       ## 고른 자리(잡아만 둔 것)의 왼쪽 위 칸
var box_from := FactorySim.NOWHERE    ## 상자를 끌기 시작한 칸. NOWHERE면 안 끄는 중
var box_to := FactorySim.NOWHERE
var moving := false                   ## 고른 것을 끌어 옮기는 중
var clip: Array[Dictionary] = []      ## 복사해 둔 것. 모양은 sim.copy()
var pasting := false

var _from := Vector2.ZERO             # 옮기기를 시작한 바닥 자리
var _by := Vector2i.ZERO
var _turns := 0                       # 옮기는 동안 R로 돌린 만큼. 하나만 옮길 때
var _lone := false                    # 고르지 않은 하나를 끌고 있다. 놓으면 고른 표시도 없앤다
var _origin := Vector2i.ZERO          # 붙일 자리의 왼쪽 위 칸

var sim: FactorySim:
	get: return main.sim


func _init(p_main: Main) -> void:
	main = p_main


## 고른 것과 하던 일을 놓는다. 복사해 둔 것은 남는다.
func clear() -> void:
	ids.clear()
	spots.clear()
	drop()


## 하던 일만 그만둔다. 고른 것은 남는다.
func drop() -> void:
	box_from = FactorySim.NOWHERE
	moving = false
	pasting = false
	if _lone:
		ids.clear()
	_lone = false
	show()


func is_busy() -> bool:
	return moving or pasting or box_from != FactorySim.NOWHERE


func is_empty() -> bool:
	return ids.is_empty() and spots.is_empty()


func count() -> int:
	return 0 if _lone else ids.size() + spots.size()


## 없어진 것을 빼고 표시를 다시 맞춘다. 되돌리기나 버리기 뒤에 부른다.
func refresh() -> void:
	var before := ids.size() + spots.size()
	ids.assign(ids.filter(func(id: int) -> bool: return sim.buildings.has(id)))
	spots.assign(spots.filter(func(at: Vector2i) -> bool: return not sim.plan_at(at).is_empty()))
	if before > 0:
		show()


func cells() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for id in ids:
		if sim.buildings.has(id):
			out.append_array(sim.cells_of(sim.buildings[id]))
	for at in spots:
		out.append_array(_square(at, size_of(sim.plan_at(at).get("type", &""))))
	return out


## 고른 표시를 화면에 알린다. 상자를 끄는 동안에는 지금 놓으면 골라질 것까지 보인다.
func show() -> void:
	if main.view == null:
		return
	var out := cells()
	if box_from != FactorySim.NOWHERE:
		var area := box()
		for at in sim.cells_in(Rect2i(area.cell, area.size)):
			if not out.has(at):
				out.append(at)
	main.view.set_marks(out)
	var up: Array[Vector2i] = []  # 끄는 동안 원래 자리의 기계를 살짝 든다.
	if moving:
		up = cells()
	main.view.set_lifted(up)


# ---------------------------------------------------------------- 고르기

## Shift+누르기. 있으면 빼고 없으면 더한다. 투입구, 출하구, 뒷문은 못 고른다.
func toggle(b: FactorySim.Building) -> bool:
	if b == null or FIXED.has(b.type):
		return false
	if ids.has(b.id):
		ids.erase(b.id)
	else:
		ids.append(b.id)
	show()
	return true


func box_begin(cell: Vector2i) -> void:
	box_from = cell
	box_to = cell


## 끄는 동안. cell은 바닥 안으로 당긴 칸이다.
func box_drag(cell: Vector2i) -> void:
	if cell != box_to:
		box_to = cell
		show()


func box_end() -> void:
	if box_from == FactorySim.NOWHERE:
		return
	if box_from == box_to:  # 끌지 않았다. 하나만 넣거나 뺀다.
		var at := box_from
		box_from = FactorySim.NOWHERE
		var p := sim.plan_at(at)
		if not p.is_empty():
			if spots.has(p.cell):
				spots.erase(p.cell)
			else:
				spots.append(p.cell)
		elif not toggle(sim.building_at(at)) and sim.building_at(at) != null:
			main.hands.deny(STUCK)
		show()
		return
	var found := _in_box()
	box_from = FactorySim.NOWHERE
	for id: int in found.ids:
		if not ids.has(id):
			ids.append(id)
	for at: Vector2i in found.spots:
		if not spots.has(at):
			spots.append(at)
	show()


## 끌고 있는 상자 {cell, size}
func box() -> Dictionary:
	var area := Rect2i(box_from, Vector2i.ONE).merge(Rect2i(box_to, Vector2i.ONE))
	return {"cell": area.position, "size": area.size}


## 상자에 조금이라도 걸친 것 {ids, spots}. 고정된 것은 빠진다.
func _in_box() -> Dictionary:
	var area := box()
	var out := {"ids": [], "spots": []}
	for at in sim.cells_in(Rect2i(area.cell, area.size)):
		var b := sim.building_at(at)
		if b != null and not FIXED.has(b.type) and not out.ids.has(b.id):
			out.ids.append(b.id)
		var p := sim.plan_at(at)
		if not p.is_empty() and not out.spots.has(p.cell):
			out.spots.append(p.cell)
	return out


# ---------------------------------------------------------------- 치우기

## 고른 것을 한 손놀림으로 치운다. 잡아 둔 자리도 지운다.
func remove() -> bool:
	if is_empty() or _lone:
		return false
	main.history.begin()
	sim.remove_many(cells())
	main.history.end()
	clear()
	return true


# ---------------------------------------------------------------- 옮기기

## 누른 것(고른 것 안이면 고른 것 전부)을 끌어 옮기기 시작한다. from은 처음 누른 바닥 자리.
## 고르지 않은 벨트와 고정된 것은 끌어도 안 움직인다(false). 줄 하나만 떼어 옮길 일은 없고, 잇거나 화면을 옮기려는 손이다.
func move_begin(cell: Vector2i, from: Vector2) -> bool:
	var b := sim.building_at(cell)
	var p := sim.plan_at(cell)
	if b == null and p.is_empty():
		return false
	if b != null and FIXED.has(b.type):
		return false
	if not (b != null and ids.has(b.id) or not p.is_empty() and spots.has(p.cell)):
		if b != null and b.type == &"belt":
			return false
		ids.clear()
		spots.clear()
		_lone = true
		if b != null:
			ids.append(b.id)
		else:
			spots.append(p.cell)
	moving = true
	_from = from
	_by = Vector2i.ZERO
	_turns = 0
	show()
	return true


## 끄는 동안. 바닥 밖으로 끌면 벽에 붙는다.
func move_to(ground: Vector2) -> void:
	var extent := Rect2i(cells()[0], Vector2i.ONE)
	for at in cells():
		extent = extent.merge(Rect2i(at, Vector2i.ONE))
	_by = Vector2i((ground - _from).round()).clamp(-extent.position, FLOOR.size - extent.end)


## 놓는다. 못 놓는 자리면 까닭을 말하고 제자리에 둔다.
func move_end() -> bool:
	if not moving:
		return false
	moving = false
	var why := _move_reason()
	if why != "":
		main.hands.deny(why)
		drop()
		return false
	if _by == Vector2i.ZERO and _turns == 0:
		drop()
		return false
	main.history.begin()
	var from := cells()  # 잡아 둔 자리도 sim이 함께 옮긴다.
	var result := {"ok": true}
	if _by != Vector2i.ZERO:
		result = sim.move(from, _by)
	if result.ok and _turns != 0:  # 하나만 옮길 때다.
		if ids.is_empty():
			result = sim.turn([spots[0] + _by] as Array[Vector2i], _turns)
		else:
			var b: FactorySim.Building = sim.buildings[ids[0]]
			result = sim.rotate_at(b.cell, b.dir + _turns)
	if not result.ok:  # 미리 본 것과 달라졌다. 그 사이 다른 것이 놓였다.
		main.history.cancel()
		main.hands.deny(result.reason)
		clear()
		return false
	for i in spots.size():
		spots[i] += _by
	main.history.end()
	drop()
	return true


func _move_reason() -> String:
	for id in ids:
		if not sim.buildings.has(id):
			return "옮길 게 없어요"
		for at in sim.cells_of(sim.buildings[id]):
			var there := sim.building_at(at + _by)
			if there != null and not ids.has(there.id):
				return TAKEN
	for at in spots:
		var p := sim.plan_at(at)
		for to in _square(at + _by, size_of(p.get("type", &""))):
			var there := sim.building_at(to)
			if there != null and not ids.has(there.id):
				return TAKEN
	return ""


# ---------------------------------------------------------------- 복사와 붙이기

## 고른 것을 복사한다. 고른 것이 없으면 under(마우스 밑의 칸)에 있는 것 하나. 판별기가 배운 것은 안 따라간다.
func copy(under: Vector2i) -> bool:
	var from := cells()
	if from.is_empty() and under != FactorySim.NOWHERE:
		from.append(under)
	var out := sim.copy(from)
	if out.is_empty():
		return false
	clip = out
	return true


## 붙일 것을 마우스에 든다. 누르면 paste_at()
func paste_begin() -> bool:
	if clip.is_empty():
		return false
	clear()
	pasting = true
	return true


## 든 것의 가운데가 ground에 오게 한다. 벽 가까이에서는 안쪽으로 붙인다.
func paste_to(ground: Vector2) -> void:
	var extent := FactorySim.clip_size(clip)
	_origin = Vector2i((ground - Vector2(extent - Vector2i.ONE) * .5).round()).clamp(Vector2i.ZERO, (FLOOR.size - extent).max(Vector2i.ZERO))


## 기계는 보관함에 있으면 놓고, 없으면 자리만 잡는다. 한 군데라도 막혔으면 아무것도 안 놓는다.
## 한 번 붙이면 손이 비고, 붙인 것이 골라져 있어서 바로 끌어 옮기거나 치울 수 있다.
func paste_at() -> bool:
	var newest := sim.buildings.keys().max() as int
	var had := sim.plans.map(func(p: Dictionary) -> Vector2i: return p.cell)
	main.history.begin()
	var done := sim.paste(clip, _origin)
	main.history.end()
	if not done.ok:
		main.hands.deny(done.reason)
		return false
	if done.planned > 0:
		main.hud.notice(done.reason.replace("둘게요", "뒀어요"), 4.0)
	clear()
	for id: int in sim.buildings:
		if id > newest:
			ids.append(id)
	for p: Dictionary in sim.plans:
		if not had.has(p.cell):
			spots.append(p.cell)
	show()
	return true


## 든 것, 옮기는 것, 고른 것을 돌린다. 돌릴 것이 없으면 false
func rotate(steps: int) -> bool:
	if pasting:
		for i in posmod(steps, 4):
			clip = FactorySim.turn_clip(clip)
		return true
	if moving and ids.size() + spots.size() == 1:
		if not ids.is_empty() and sim.buildings[ids[0]].type == &"tunnel":
			main.hands.deny("지하 벨트는 치우고 다시 놓으세요")
		else:
			_turns = posmod(_turns + steps, 4)
		return true
	if moving:
		main.hands.deny("여러 개는 내려놓고 돌리세요")
		return true
	if count() < 2:
		return false
	main.history.begin()
	var held := spots.map(func(at: Vector2i) -> int: return sim.plan_at(at).id)
	var done := sim.turn(cells(), steps)
	main.history.end()
	if done.ok:  # 돌고 나서 간 자리를 다시 고른다.
		spots.assign(sim.plans.filter(func(p: Dictionary) -> bool: return held.has(p.id)).map(func(p: Dictionary) -> Vector2i: return p.cell))
	else:
		main.hands.deny(done.reason)
	show()
	return true


# ---------------------------------------------------------------- 미리보기

## 옮기거나 붙이는 동안의 {list: [{type, cell, dir, reach, ok}], why}
func ghost() -> Dictionary:
	var list: Array[Dictionary] = []
	if pasting:
		var can := sim.check_paste(clip, _origin)
		var same: bool = not can.ok and can.ghosts.all(func(g: Dictionary) -> bool: return g.ok)
		for g: Dictionary in can.ghosts if same else []:  # 막힌 데는 없는데 붙일 것도 없다. 제자리에 겹쳤다.
			g.ok = false
		return {"list": can.ghosts, "why": can.reason if not can.ok else FactorySim.short_words(can.short)}
	var why := _move_reason()
	for id in ids:
		if sim.buildings.has(id):
			var b: FactorySim.Building = sim.buildings[id]
			list.append({"type": b.type, "cell": b.cell + _by, "dir": (b.dir + _turns) & 3, "reach": b.reach, "ok": why == ""})
	for at in spots:
		var p := sim.plan_at(at)
		if not p.is_empty():
			list.append({"type": p.type, "cell": at + _by, "dir": (int(p.dir) + _turns) & 3, "reach": 0, "ok": why == ""})
	return {"list": list, "why": why}


# ---------------------------------------------------------------- 이벤트

## 고른 것이 없어지거나 옮겨졌으면 표시를 맞춘다.
func on_events(events: Array[Dictionary]) -> void:
	if events.any(func(e: Dictionary) -> bool: return e.type in [&"removed", &"scrapped", &"unplanned", &"placed", &"moved", &"rotated"]):
		refresh()


static func size_of(type: StringName) -> Vector2i:
	return Vector2i(2, 2) if type in [&"molder", &"winder", &"assembler"] else Vector2i.ONE


static func _square(cell: Vector2i, extent: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y in extent.y:
		for x in extent.x:
			out.append(cell + Vector2i(x, y))
	return out
