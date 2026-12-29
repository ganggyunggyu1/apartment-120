extends RefCounted
## 놓기. 든 도구로 가리킨 자리에 무엇이 어떻게 놓일지 정하고, 누르거나 떼면 그대로 놓는다.
## 미리보기와 실제 놓기가 같은 셈을 쓴다. 보이는 대로 놓이고, 안 되면 그 까닭이 마우스 옆에 뜬다.

const BeltPath := preload("res://src/ui/belt_path.gd")
const Icons := preload("res://src/ui/icons.gd")
const MACHINES: Array[StringName] = [&"molder", &"winder", &"assembler"]
const EMPTY_STOCK := "보관함에 남은 게 없어요"
const FIRST_DIVE := "벨트를 가로지르면 저절로 밑으로 지나가요"
## 지하 벨트를 끌지 않고 눌러 놓을 때의 길이
const REACH := 3
## 놓는 방법. 그냥, 밑의 벨트를 바꿔서, 눈금 찬 기계와 바꿔서, 자리만
enum Way { PUT, OVER, SWAP, LATER }

var main: Main
var dir := 0
var dir_fixed := false                ## R로 직접 돌렸으면 방향을 저절로 바꾸지 않는다
var belt: BeltPath                    ## 끌고 있는 벨트
var deep := false                     ## Shift를 누른 채 벨트를 끈다. 기계 밑으로도 지난다
var tunnel := FactorySim.NOWHERE      ## 지하 벨트 도구로 누른 입구. NOWHERE면 안 끄는 중
var told := {}                        ## 한 번만 하는 말. 저장한다

var reach := REACH                    ## 지하 벨트를 눌러 놓을 때의 길이. 같은 도구 들기(Q)가 바꾼다
var _drawn := 0                       # 끌어서 정한 길이. 0이면 아직 안 끌었다
var _tunnel_note := ""

var sim: FactorySim:
	get: return main.sim


func _init(p_main: Main) -> void:
	main = p_main


func clear() -> void:
	dir = 0
	reach = REACH
	drop()
	dir_fixed = false


## 끌던 것을 그만둔다.
func drop() -> void:
	belt = null
	tunnel = FactorySim.NOWHERE
	_tunnel_note = ""


func is_busy() -> bool:
	return belt != null or tunnel != FactorySim.NOWHERE


## 보관함에 남은 수. 벨트처럼 얼마든지 놓는 것은 -1
func left(type: StringName) -> int:
	return -1 if FactorySim.FREE.has(type) else (sim.inventory.get(type, []) as Array).size()


# ---------------------------------------------------------------- 자리 하나

## 2×2 기계는 마우스가 한가운데 오게 놓고, 벽 가까이에서는 안쪽으로 붙인다.
## 안내가 가리킨 네모나 바꿔 끼울 기계 위라면 거기에 딱 맞춘다.
func cell_for(type: StringName, under: Vector2i, ground: Vector2) -> Vector2i:
	if under == FactorySim.NOWHERE or not type in MACHINES:
		return under
	for near in [under, under - Vector2i(1, 0), under - Vector2i(0, 1), under - Vector2i(1, 1)]:
		if main.hud.guide.asks_for(type, near):
			return near
	var b := sim.building_at(under)
	if b != null and _is_worn(b, type):
		return b.cell
	return Vector2i((ground - Vector2(.5, .5)).round()).clamp(Vector2i.ZERO, Vector2i(FactorySim.COLS - 2, FactorySim.ROWS - 2))


## 그 칸에 놓으면 생길 일. {ok, why, way, type, cell, dir, reach}
func aim(type: StringName, cell: Vector2i) -> Dictionary:
	var there := sim.building_at(cell)
	var out := {"ok": true, "why": "", "way": Way.PUT, "type": type, "cell": cell, "dir": dir, "reach": 0}
	if type in MACHINES and there != null and _is_worn(there, type):
		out.way = Way.SWAP
		out.dir = dir if dir_fixed else there.dir
		out.why = "새 %s 바꿔요" % _with(Icons.TOOL_NAMES[type])
		return out
	if type == &"tunnel":
		return _aim_tunnel(out)
	# 시험대, 분배기, 판별기, 폐기구는 벨트 위에 바로 놓을 수 있다.
	var over: bool = there != null and there.type == &"belt" and not type in MACHINES
	out.dir = facing(type, cell)
	var why := _floor(type, cell, over)
	if why != "":
		out.ok = false
		out.why = why
	elif left(type) == 0 and main.hud.guide.is_first_line():  # 첫 줄부터 다 깐다. 자리 잡기는 그 뒤에 쓴다.
		out.ok = false
		out.why = "지금은 없어요. 트럭이 떠나면 받아요"
	elif left(type) == 0:
		out.way = Way.LATER
		out.why = "지금은 없어요. 자리만 잡아 둬요"
		if over:
			out.ok = false
			out.why = "벨트를 치워야 자리를 잡을 수 있어요"
		elif _is_planned(type, cell):
			out.ok = false
			out.why = "이미 자리를 잡아 뒀어요"
	elif over:
		out.way = Way.OVER
	return out


## 정한 대로 놓는다. 되돌리기는 한 번이다. 놓았으면 true
func put(plan: Dictionary) -> bool:
	if not plan.ok:
		main.hands.deny(plan.why)
		return false
	var result := {"ok": true, "reason": ""}
	main.history.begin()
	match plan.way:
		Way.LATER:
			result = sim.plan(plan.type, plan.cell, plan.dir)
			if result.ok:
				main.hud.notice("자리만 잡아 뒀어요. %s 오면 여기 놓여요" % main.subject(Icons.TOOL_NAMES[plan.type]), 4.0)
		_:
			if plan.type == &"tunnel":
				for at: Vector2i in [plan.cell, plan.cell + FactorySim.DIRS[plan.dir] * int(plan.reach)]:
					if sim.building_at(at) != null:
						sim.remove_at(at)
			elif plan.way != Way.PUT:
				sim.remove_at(plan.cell)
			result = sim.place(plan.type, plan.cell, plan.dir, plan.reach)
	if not result.ok:
		main.history.cancel()
		main.hands.deny(result.reason)
		return false
	main.history.end()
	return true


## 그 칸에 놓을 때 볼 쪽. R로 고르지 않았으면 안내가 정한 쪽, 밑에 있던 벨트나 앞에서 들어오는 줄이 가던 쪽을 따른다.
func facing(type: StringName, cell: Vector2i) -> int:
	if dir_fixed:
		return dir
	if main.hud.guide.asks_for(type, cell):
		return main.hud.guide.facing
	if type in MACHINES:
		return BeltPath.open_dir(sim, cell, Vector2i(2, 2), dir)
	var there := sim.building_at(cell)
	return there.dir if there != null and there.type == &"belt" else BeltPath.single_dir(sim, cell, dir)


## 바닥 쪽 까닭. 놓을 수 있으면 "". over면 벨트 위라도 된다.
func _floor(type: StringName, cell: Vector2i, over: bool) -> String:
	if over:
		return ""
	var why: String = sim.can_place(type, cell, 0, FactorySim.REACH_MIN).reason
	return "" if why == EMPTY_STOCK else why


func _is_planned(type: StringName, cell: Vector2i) -> bool:
	var extent := main.hands.picks.size_of(type)
	for y in extent.y:
		for x in extent.x:
			if not sim.plan_at(cell + Vector2i(x, y)).is_empty():
				return true
	return false


## 같은 종류이고 보관함에 눈금이 더 적은 것이 있는지. 그 위에 놓으면 바꿔 끼운다.
func _is_worn(b: FactorySim.Building, type: StringName) -> bool:
	return b.type == type and left(type) > 0 and int(sim.inventory[type][0]) < b.taint


static func _with(word: String) -> String:
	var last := (word.unicode_at(word.length() - 1) - 0xAC00) % 28
	return word + ("로" if last == 0 or last == 8 else "으로")


# ---------------------------------------------------------------- 지하 벨트 도구

## 누른 곳이 입구, 뗀 곳이 출구다.
func tunnel_begin(cell: Vector2i) -> void:
	tunnel = cell
	_drawn = 0
	_tunnel_note = ""


## 끄는 동안. 더 많이 끈 축으로 곧게 가고 두 칸에서 다섯 칸 사이로 맞춘다.
func tunnel_to(ground: Vector2) -> bool:
	var way := ground - Vector2(tunnel)
	var before := [_drawn, dir]
	if maxf(absf(way.x), absf(way.y)) > .6:
		var axis := 0 if absf(way.x) >= absf(way.y) else 1
		dir = axis if way[axis] > 0 else axis + 2
		dir_fixed = true
		var far := roundi(absf(way[axis]))
		_drawn = clampi(far, FactorySim.REACH_MIN, FactorySim.REACH_MAX)
		_tunnel_note = BeltPath.TOO_FAR if far > FactorySim.REACH_MAX else ""
	return before != [_drawn, dir]


## 입구와 출구에 있던 벨트는 바꿔 놓는다.
func _aim_tunnel(out: Dictionary) -> Dictionary:
	if tunnel != FactorySim.NOWHERE:
		out.cell = tunnel
	out.reach = _drawn if tunnel != FactorySim.NOWHERE and _drawn > 0 else reach
	if not dir_fixed:
		out.dir = facing(&"tunnel", out.cell)
	var exit: Vector2i = out.cell + FactorySim.DIRS[out.dir] * int(out.reach)
	for at: Vector2i in [out.cell, exit]:
		if not _is_belt(at):
			var why: String = sim.can_place(&"belt", at, 0).reason
			if why != "":
				out.ok = false
				out.why = why
	if out.ok:
		out.why = _tunnel_note
	return out


func _is_belt(cell: Vector2i) -> bool:
	var b := sim.building_at(cell)
	return b != null and b.type == &"belt"


# ---------------------------------------------------------------- 벨트 끌기

func belt_begin(cell: Vector2i) -> void:
	belt = BeltPath.new(cell)
	deep = false


## 끌던 길대로 놓는다. 하나도 못 놓았으면 까닭을 말한다.
func belt_end() -> void:
	var path := belt
	belt = null
	var steps := path.plan(sim, dir, dir_fixed, deep)
	main.history.begin()
	for s in steps:
		match s.act:
			BeltPath.PLACE:
				sim.place(&"belt", s.cell, s.dir)
			BeltPath.ROTATE:
				sim.rotate_at(s.cell, s.dir)
			BeltPath.DIVE:
				if s.over:
					sim.remove_at(s.cell)
				if s.get("over_out", false):
					sim.remove_at(s.cell + FactorySim.DIRS[s.dir] * int(s.reach))
				sim.place(&"tunnel", s.cell, s.dir, s.reach)
	var changed := main.history.end()
	if path.dives > 0:
		told[FIRST_DIVE] = true
	if path.why != "":
		main.hands.deny(path.why)
	elif not changed and steps.is_empty():
		main.hands.deny("다른 게 놓여 있어요")


## 벨트 미리보기 {list, why}. 벨트를 들고 빈 칸을 가리키기만 해도 한 칸짜리로 보인다.
func belt_ghost(path: BeltPath) -> Dictionary:
	var list: Array[Dictionary] = []
	for s in path.plan(sim, dir, dir_fixed, deep):
		list.append({"type": &"tunnel" if s.act == BeltPath.DIVE else &"belt", "cell": s.cell, "dir": s.dir, "reach": s.get("reach", 0), "ok": true})
	var why := path.why
	if why == "" and path.dives > 0 and not told.has(FIRST_DIVE):
		why = FIRST_DIVE
	return {"list": list, "why": why}
