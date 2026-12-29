extends RefCounted
## 처음 하는 사람에게 지금 할 일 한 줄과 가리킬 칸을 정한다. 바닥을 보고 정하니 순서를 어겨도 남은 일만 말한다.
##
## 첫 줄은 여섯 걸음이다(재설계 3-2). 권한 자리에 놓았으면 끌 길을 그려 주고, 다른 자리에 놓았으면 무엇이 안 오는지
## 한 줄로만 말한다. 그러고도 한동안 손을 못 대면 그때 찾은 길을 그려 준다. 길은 지하 벨트까지 써서 찾고,
## 그래도 없으면 무엇을 돌리거나 치우면 되는지 말한다. 그래서 어디에 무엇을 놓았든 다음 할 일이 있다.
## 뒤에는 이상한 말을 한 것 가르치기, 조립기 하나 더 놓기, 알갱이 줄 지키기, 그때그때 한 번만 하는 귀띔이 나온다.
## 첫 줄이 끝난 뒤에도 줄이 끊겨 20초 넘게 안 실리면 첫 줄 안내로 돌아가 끊긴 데를 짚어 준다.
## 첫 판별기는 인터폰이 지나는 벨트를 권한다. 거기서는 기계까지 못 지킨다는 것은 말하지 않는다. 그건 스스로 알아내는 부분이다.

const Icons := preload("res://src/ui/icons.gd")
const Words := preload("res://src/ui/words.gd")
const DIRS := FactorySim.DIRS
const E := 0
const S := 1
const FLOOR := Rect2i(0, 0, FactorySim.COLS, FactorySim.ROWS)

## 권하는 자리와 볼 쪽
const PLAN := {
	&"molder": [Vector2i(6, 2), E], &"winder": [Vector2i(6, 7), E], &"assembler": [Vector2i(9, 5), S], &"tester": [Vector2i(18, 10), E],
}
## 할 일의 차례. 놓기는 [걸음, 종류, 말], 잇기는 [걸음, 나오는 곳, 받는 곳, 꺾이는 점, 말, 자리가 다를 때의 말]
const ORDER: Array[Array] = [
	[1, &"molder", "사출기를 여기에 놓으세요"],
	[1, &"source_pellet", &"molder", [Vector2i(1, 3), Vector2i(5, 3)],
		"알갱이 투입구에서 사출기까지 드래그해서 벨트를 이으세요", "사출기에 알갱이가 안 와요. 투입구에서 이으세요"],
	[2, &"winder", "권선기를 여기에 놓으세요"],
	[2, &"source_wire", &"winder", [Vector2i(1, 8), Vector2i(5, 8)],
		"구리선 투입구에서 권선기까지 이으세요", "권선기에 구리선이 안 와요. 투입구에서 이으세요"],
	[3, &"assembler", "조립기를 여기에 놓으세요"],
	[3, &"molder", &"assembler", [Vector2i(8, 3), Vector2i(9, 3), Vector2i(9, 4)],
		"사출기에서 나온 케이스를 조립기로 보내세요", "조립기에 케이스가 안 와요. 사출기에서 이으세요"],
	[4, &"winder", &"assembler", [Vector2i(8, 8), Vector2i(10, 8), Vector2i(10, 7)],
		"권선기에서 나온 스피커도 조립기로 보내세요", "조립기에 스피커가 안 와요. 권선기에서 이으세요"],
	[5, &"assembler", &"tester", [Vector2i(9, 7), Vector2i(9, 10), Vector2i(17, 10)],
		"완성된 인터폰을 이쪽으로 빼세요. 벨트를 가로지르면 저절로 밑으로 지나가요", "인터폰은 시험대를 지나야 실려요. 조립기에서 시험대로 이으세요"],
	[6, &"tester", "시험대를 여기에 놓으세요. 여길 지나야 실려요"],
	[6, &"tester", &"gate", [Vector2i(19, 10), Vector2i(19, 6)],
		"시험대에서 출하구까지 이으세요", "출하구에 인터폰이 안 와요. 시험대에서 이으세요"],
]
const STEPS := 6
## 할 일 위에 작게 붙는 말. 그 걸음의 기계가 무엇을 하는지
const HINTS := {
	1: "사출기는 알갱이로 케이스를 찍어요", 2: "권선기는 구리선을 감아 스피커를 만들어요",
	3: "조립기는 케이스와 스피커로 인터폰을 만들어요", 4: "조립기는 케이스와 스피커로 인터폰을 만들어요",
	5: "케이스와 스피커가 만나면 인터폰이 돼요", 6: "시험대는 벨을 눌러 보고, 되는 것만 내보내요",
}
const HINT_PAUSE := "스페이스를 누르면 멈춘 채로 지을 수 있어요"
const MACHINES: Array[StringName] = [&"molder", &"winder", &"assembler"]

# 둘째 조립기. 꺾이던 칸을 분배기로 바꾸고 줄을 이어 끈다.
const SECOND := Vector2i(12, 5)
const CASE_FORK := Vector2i(9, 3)
const SPEAKER_FORK := Vector2i(10, 8)
const GROW_CASE: Array = [Vector2i(10, 3), Vector2i(12, 3), Vector2i(12, 4)]
const GROW_SPEAKER: Array = [Vector2i(11, 8), Vector2i(13, 8), Vector2i(13, 7)]
const GROW_PHONE: Array = [Vector2i(12, 7), Vector2i(12, 10)]

## look()은 0.2초마다 불린다. 아래 셋은 그 횟수다
const PATIENCE := 60           ## 자리가 다를 때 길을 그려 주기까지(12초)
const HINT_AFTER := 25         ## 같은 걸음에 이만큼 머물면(5초) 멈추고 짓는 법을 한 번 말해 준다
const HINT_FOR := 50           ## 그 말이 떠 있는 동안(10초)
const QUIET := 200             ## 뒤 단계 안내를 손 안 대고 두면 접는다(40초)
const WAKES := {&"truck_left": [0, 6], &"truck_arrived": [2, 7]}  ## 새로 할 일이 생기는 때. 접었던 뒤 단계 안내를 다시 편다
const TIP := 40                ## 귀띔 하나가 떠 있는 동안(8초)
## 집어 보라는 말은 이상한 말이 들릴 때마다 잠깐만, 몇 번까지만 한다. 못 본 척하고 싶은 사람을 계속 조르지 않는다.
const NUDGE_TICKS := 300
const NUDGES := 3
const MOVES := 3               ## 기계를 이만큼 옮겨도 안 되면 벨트를 다 걷게 한다
## 아래 넷은 틱이다
const CUT_TICKS := 400         ## 트럭이 있는데 이만큼 안 실렸고 줄이 끊겨 있으면 끊긴 데를 짚는다
const CORNER_FOR := 300        ## 야근을 시작하고 구석의 조립기를 가리키는 동안(1분). 못 본 척해도 된다
const SPILL_TICKS := 300       ## 멀쩡한 인터폰이 버려진 뒤 이만큼은 그 말을 띄운다
const SPILL := 2               ## 멀쩡한 인터폰이 이만큼 버려지면 말한다
const SLIP_TICKS := 800        ## 가르치고 이만큼 지나도 그 종류가 시험대까지 오면 판별기를 안 지난 것이다
const ROUNDS := 2              ## 같은 바닥으로 이만큼 돌아오면 기계를 옮기게 한다

const WIDE := FactorySim.COLS + 2
const COST_STEP := 10
const COST_TURN := 3
const COST_DIVE := 8

## 첫 인터폰이 실렸다
var done := false
var text := ""
## 첫 줄 몇째 걸음인지 "2 / 6". 첫 줄이 끝나면 ""
var step := ""
## 할 일 위에 작게 붙일 말. 없으면 ""
var hint := ""
## 골라야 할 도구와 놓을 때 볼 쪽. 도구 말고 speed일 수도 있다
var tool: StringName = &""
var facing := 0
var item := -1                ## 집으라고 가리키는 물건의 번호. 없으면 -1
var marks: Array[Dictionary] = []
var route: Array[Vector2i] = []
## 길이 기계 밑을 지난다. Shift를 누르고 끌어야 한다
var deep := false
var patience := PATIENCE

var _odd_heard := false
var _odd_id := -1            ## 마지막으로 이상한 말을 한 인터폰
var _nudges := 0
var _nudge_now := false
var _nudge_until := 0
var _lesson_done := false
var _guarded := false        ## 말하는 것을 배운 판별기가 알갱이 줄에도 있다
var _hint_left := HINT_FOR
var _now := 0                ## 마지막으로 살핀 틱
var _shipped_at := 0
var _whole := {}             ## 바닥마다 첫 줄이 이어져 있는지 {seen, on}
var _spill := {"id": -1, "count": 0, "at": 0}   ## 멀쩡한 인터폰을 버린 폐기구
var _taught_at := 0
var _slip := 0               ## 가르친 뒤에 시험대까지 온 이상한 것의 종류
var _gauge_id := -1          ## 이상한 말을 듣기 전에 눈금이 오른 기계
var _door_open := false
var _grown := false
var _corner := 0             ## 야근을 시작할 때 구석에 놓인 물든 조립기의 번호. 이었거나 할 말을 다 했으면 0
var _corner_left := 0
var _corner_seen := -1
var _tips: Array[Dictionary] = []     ## 차례를 기다리는 귀띔 {name, text, tool, id}
var _tip_age := 0
var _told := {}                       ## 이미 한 귀띔의 이름

var _seen: Array = []                 ## 마지막으로 살핀 때의 명령 수와 되돌리기 깊이
var _waited := 0                      ## 바닥이 그대로인 동안 불린 횟수
var _quiet := 0                       ## 뒤 단계 안내를 손 안 대고 둔 횟수
var _line: Dictionary = {}
var _visits := {}                     ## 바닥 모양 -> 그 모양을 만난 횟수
var _going_round := false             ## 같은 바닥을 되풀이하는 중이다. 두 기계가 서로 자리를 물고 있다
var _tangled := false                 ## 벨트를 다 걷으라고 한 뒤다
var _about: FactorySim.Building       ## 지금 말하는 기계
var _bad := {}                        ## 놓았더니 길이 안 나던 자리 [종류, 칸]. 다시 권하지 않는다


func look(sim: FactorySim) -> void:
	var now := [sim.command_log.size(), sim.undo_depth(), sim.redo_depth()]
	if _seen != now:
		_seen = now
		_waited = 0
		_quiet = 0
		_line.clear()
		if not done:
			var floor := _floor_mark(sim)
			_visits[floor] = _visits.get(floor, 0) + 1
			_going_round = _visits[floor] > ROUNDS
	_waited += 1
	_quiet += 1
	_now = sim.tick
	_wipe()
	if _tell_spill(sim):
		return
	var cut := done and _is_cut_off(sim)
	if not done or cut:
		# 바닥이 그대로면 앞에 찾은 것을 그대로 쓴다. 길을 그려 줄 때가 되면 한 번 더 찾는다.
		var draw := _waited > patience
		if _line.is_empty() or _line.draw != draw:
			_first_line(sim, draw)
			_line = {"draw": draw, "text": text, "step": step, "hint": hint, "tool": tool, "facing": facing, "marks": marks.duplicate(), "route": route.duplicate(), "deep": deep}
		else:
			for name: String in ["text", "step", "hint", "tool", "facing", "deep"]:
				set(name, _line[name])
			marks.assign(_line.marks)
			route.assign(_line.route)
		if cut:
			step = ""
			hint = ""
		elif _waited > HINT_AFTER and _hint_left > 0:
			_hint_left -= 1
			hint = HINT_PAUSE
		if not cut or not (marks.is_empty() and route.is_empty()):
			return
		_wipe()  # 줄은 끊겼는데 권할 것이 없다(기계가 모자라다). 다른 말을 한다.
	if not _later(sim):
		_queue_tips(sim)
		_tell_tip(sim)


## 첫 인터폰이 실리기 전인지
func is_first_line() -> bool:
	return not done


## 첫 줄을 까는 동안 이 도구를 쥐고 있으라고 하는지
func is_asking_for(type: StringName) -> bool:
	return not done and tool == type


## 이 이름의 말을 처음 하는 것이면 적어 두고 true
func tell_once(name: StringName) -> bool:
	if _told.has(name):
		return false
	_told[name] = true
	return true


func _wipe() -> void:
	text = ""
	step = ""
	hint = ""
	tool = &""
	item = -1
	deep = false
	marks.clear()
	route.clear()


func on_events(events: Array[Dictionary]) -> void:
	for e in events:
		if int(e.get("index", -1)) in WAKES.get(e.type, []):
			_quiet = 0
		match e.type:
			&"shipped", &"truck_left":
				_shipped_at = _now
				_spill.count = 0
				if not done:
					_tip(&"speed", "기다리는 동안 Tab을 누르면 빨라져요", &"speed")
				done = true
			&"speed":
				_told[&"speed"] = true
				_tips = _tips.filter(func(t: Dictionary) -> bool: return t.name != &"speed")
			&"tested":
				if e.said and e.mask & FactorySim.TALK:
					_odd_heard = true
					_odd_id = int(e.get("item_id", -1))
					_nudge_now = _nudges < NUDGES
					_nudges += 1
				if e.mask != 0 and _lesson_done and _now - _taught_at > SLIP_TICKS:
					_slip |= int(e.mask)
			&"taught":
				_taught_at = _now
			&"trashed":
				if int(e.get("kind", -1)) == FactorySim.Kind.PHONE and int(e.mask) == 0:
					_spill = {"id": e.id, "count": int(_spill.count) + 1 if _spill.id == e.id else 1, "at": _now}
			&"gauge":
				if e.taint < 3:
					_gauge_id = e.id
			&"tainted":
				_tip(&"sick", "물든 기계는 이상한 것만 만들어요. 버리고 새 기계를 놓으세요. 뒷문에서도 받을 수 있어요", &"", e.id)
			&"back_opened":
				_door_open = true
			&"overtime_started":
				_corner = int(e.get("machine", 0))
				_corner_left = CORNER_FOR
				_quiet = 0
			&"choice_offered":
				if e.get("from", &"") == &"back":  # 이미 뒷문을 쓰고 있다.
					_told[&"door"] = true
					_tips = _tips.filter(func(t: Dictionary) -> bool: return t.name != &"door")


## 한 번만 하는 말을 줄 세운다.
func _tip(name: StringName, line: String, asked: StringName = &"", id := -1) -> void:
	if not _told.has(name):
		_told[name] = true
		_tips.append({"name": name, "text": line, "tool": asked, "id": id})


## 바닥을 봐야 할 수 있는 귀띔. 때가 되기 전에는 줄에 세우지 않는다.
func _queue_tips(sim: FactorySim) -> void:
	if _gauge_id >= 0 and _odd_heard:  # 이상한 말을 듣기 전에는 무슨 말인지 모른다.
		_tip(&"gauge", "이 기계가 이상한 걸 삼켰어요. 세 번 삼키면 이상한 것만 만들어요", &"", _gauge_id)
		_gauge_id = -1
	if _slip != 0:
		for b in _all(sim, &"filter"):
			if b.taught & _slip:
				_tip(&"slip", "방금 건 판별기를 안 지나갔어요. 인터폰이 지나는 벨트에도 하나 놓으세요", &"", b.id)
		_slip = 0
	if _door_open and _lesson_done:
		_tip(&"door", "", &"", -2)


func _tell_tip(sim: FactorySim) -> void:
	if _tips.is_empty() or sim.pending_choice:
		return
	_tip_age += 1
	if _tip_age > TIP:
		_tip_age = 0
		_tips.pop_front()
		return
	var now := _tips[0]
	if now.name == &"door":
		_show_door(sim)
		return
	text = now.text
	tool = now.tool
	var b: FactorySim.Building = _find(sim, &"back_door") if now.id == -2 else sim.buildings.get(now.id)
	if b != null:
		_mark(b)


## 뒷문 쓰는 법. 판별기 옆길에서 뒷문까지 갈 길을 그려 준다. 옆길에 폐기구가 있으면 그것부터 치우라고 한다.
func _show_door(sim: FactorySim) -> void:
	var door := _find(sim, &"back_door")
	var price := int(sim.back.get("price", 0))
	text = "판별기 옆 출구를 뒷문까지 이으세요. 이상한 것 %d개당 기계 한 대를 받아요" % price
	for b in _all(sim, &"filter"):
		if b.taught == 0 or door == null:
			continue
		var way := sim.filter_side_dir(b)
		var side := b.cell + DIRS[way]
		var here := sim.building_at(side)
		if not FLOOR.has_point(side) or (here != null and here.type != &"trash"):
			continue
		var found := _way(sim, b, {"open": [[side, way]], "ids": {b.id: true}}, [], door, false, {side: true} if here != null else {})
		if found.is_empty():
			continue
		if here != null:
			text = "폐기구를 치우고 여기서 뒷문까지 이으세요. 이상한 것 %d개당 기계 한 대를 받아요" % price
		route = found
		marks.append({"cell": side, "size": Vector2i.ONE})
		break
	if door != null:
		_mark(door)


## 폐기구가 멀쩡한 인터폰을 먹고 있으면 그 폐기구를 짚는다.
func _tell_spill(sim: FactorySim) -> bool:
	if int(_spill.count) < SPILL or _now - int(_spill.at) > SPILL_TICKS or not sim.buildings.has(_spill.id):
		return false
	text = "멀쩡한 인터폰이 버려지고 있어요. 폐기구를 치우거나 벨트를 돌리세요"
	_mark(sim.buildings[_spill.id])
	return true


## 트럭이 와 있는데 한동안 아무것도 안 실렸고, 투입구에서 출하구까지 이어진 줄도 없는지
func _is_cut_off(sim: FactorySim) -> bool:
	if sim.truck.state != &"loading" or sim.pending_choice or sim.hand != null or _now - maxi(_shipped_at, int(sim.truck.since)) < CUT_TICKS:
		return false
	if _whole.get("seen") != _seen:
		_whole = {"seen": _seen, "on": _is_whole(sim)}
	return not _whole.on


func _is_whole(sim: FactorySim) -> bool:
	for maker in _all(sim, &"assembler"):
		var trace := _trace(sim, maker)
		if _reaches(sim, trace, &"tester") and _reaches(sim, trace, &"gate") and _is_fed(sim, maker, &"molder", &"source_pellet") and _is_fed(sim, maker, &"winder", &"source_wire"):
			return true
	return false


## maker에 닿는 type이 하나라도 있고, 그것이 투입구에서 재료를 받거나 물들어 혼자 도는지
func _is_fed(sim: FactorySim, maker: FactorySim.Building, type: StringName, source: StringName) -> bool:
	var raw: Array = _trace(sim, _find(sim, source)).ends
	return _all(sim, type).any(func(b: FactorySim.Building) -> bool:
		return (raw.has(b) or b.taint >= 3) and _trace(sim, b).ends.has(maker))


## 안내가 이 도구를 이 칸에 놓으라고 했는지. 그렇다면 facing 쪽을 보게 놓는다.
func asks_for(type: StringName, cell: Vector2i) -> bool:
	return type != &"belt" and type == tool and not marks.is_empty() and marks[0].cell == cell


# ---------------------------------------------------------------- 첫 줄

func _first_line(sim: FactorySim, draw: bool) -> void:
	_about = null
	for b: FactorySim.Building in sim.buildings.values():  # 투입구 코앞에 대고 내보내는 기계는 돌리기 전에는 이을 수 없다.
		if (b.type in MACHINES or b.type == &"tester") and _is_source_exit(sim, sim.out_cell(b)) and _ask_to_open(sim, b):
			return
	for one in ORDER:
		var said := _ask_to_put(sim, one[1], one[2]) if one.size() == 3 else _ask_to_link(sim, one, draw)
		if said:
			step = "%d / %d" % [one[0], STEPS]
			hint = HINTS[one[0]]
			if _going_round and _about != null and not _about.type in FIXED:
				_ask_to_move(sim, _about)
			return
	text = "다 이었어요. 첫 인터폰이 실릴 때까지 지켜보세요"


## 바닥에 하나도 없으면 놓을 자리를 권한다.
func _ask_to_put(sim: FactorySim, type: StringName, line: String) -> bool:
	if _find(sim, type) != null or _left(sim, type) == 0:
		return false
	if type == &"tester":
		return _ask_to_put_tester(sim, line)
	var spot := _spot(sim, type)
	if spot.is_empty() and not _bad.is_empty():  # 다 물린 자리면 처음부터 다시 권한다. 그사이 바닥이 달라졌다.
		_bad.clear()
		spot = _spot(sim, type)
	if spot.is_empty():
		text = "%s 놓을 자리가 없어요. 표시한 벨트를 우클릭으로 치우세요" % Words.josa(Icons.TOOL_NAMES[type], "을", "를")
		_mark_clearing(sim, PLAN[type][0])
		return true
	_put(type, spot[0], Vector2i(2, 2), spot[1], line)
	return true


## 안 쓰는 벨트만 치우면 기계가 놓일 가장 가까운 자리를 찾아 그 벨트들을 가리킨다. 둘레 한 칸까지 튼다.
func _mark_clearing(sim: FactorySim, home: Vector2i) -> void:
	var loose := _loose(sim)
	var best := 1 << 30
	var found: Array[Vector2i] = []
	for y in range(1, FactorySim.ROWS - 2):
		for x in range(1, FactorySim.COLS - 2):
			var belts: Array[Vector2i] = []
			var clear := true
			for i in 16:
				var cell := Vector2i(x - 1 + i % 4, y - 1 + i / 4)
				if loose.has(cell):
					belts.append(cell)
				elif sim.building_at(cell) != null:
					clear = false
			var cost := (Vector2i(x, y) - home).length_squared() + belts.size() * 8
			if clear and not belts.is_empty() and cost < best:
				best = cost
				found = belts
	for cell in found:
		_mark(sim.building_at(cell))


## 시험대는 권한 자리가 줄 끝이면 거기, 아니면 출하구로 가는 벨트의 마지막 칸 위.
func _ask_to_put_tester(sim: FactorySim, line: String) -> bool:
	var maker := _find(sim, &"assembler")
	if maker == null:
		return false
	var trace := _trace(sim, maker)
	if _is_planned(maker) and _meets(sim, trace, PLAN[&"tester"][0]):
		_put(&"tester", PLAN[&"tester"][0], Vector2i.ONE, E, line)
		return true
	if not _reaches(sim, trace, &"gate"):
		return false
	var own := _own(sim, maker, trace)
	if not own.is_empty():  # 줄에서 가장 뒤쪽 벨트. 대개 출하구 바로 앞이다.
		_put(&"tester", own[-1], Vector2i.ONE, sim.building_at(own[-1]).dir, "시험대를 출하구 앞 벨트 위에 놓으세요. 여길 지나야 실려요")
		return true
	var home: Vector2i = PLAN[&"tester"][0]
	for far in range(0, FactorySim.COLS):
		for x in range(home.x - far, home.x + 1):
			for y in range(1, FactorySim.ROWS - 1):
				var here := Rect2i(x - 1, y - 1, 3, 3)
				if not _bad.has([&"tester", Vector2i(x, y)]) and FLOOR.encloses(here) and range(9).all(func(i: int) -> bool: return sim.building_at(here.position + Vector2i(i % 3, i / 3)) == null):
					_put(&"tester", Vector2i(x, y), Vector2i.ONE, E, "시험대를 여기에 놓으세요. 여길 지나야 실려요")
					return true
	return false


func _ask_to_link(sim: FactorySim, one: Array, draw: bool) -> bool:
	var from := _find(sim, one[1])
	if from == null:
		return false
	var to := _find(sim, one[2])
	var trace := _trace(sim, from)
	var planned := _is_planned(from) and (to == null or _is_planned(to))
	if one[2] == &"tester":
		# 시험대가 아직 없으면 권한 자리 앞까지, 권한 배치가 아니면 바로 출하구까지 잇는다.
		if _reaches(sim, trace, &"tester") or (to == null and _reaches(sim, trace, &"gate")):
			return false
		if to == null:
			if planned and _meets(sim, trace, PLAN[&"tester"][0]):
				return false
			if not planned:
				to = _find(sim, &"gate")
	elif to == null or _reaches(sim, trace, one[2]):
		return false
	var goal_mark := {"cell": PLAN[&"tester"][0], "size": Vector2i.ONE} if to == null else {"cell": to.cell, "size": to.size}

	var own := _own(sim, from, trace)
	if own.is_empty() and trace.open.is_empty():  # 나오는 구멍부터 막혔거나 바로 다른 줄에 붙었다.
		if _ask_to_open(sim, from):
			return true
	var goal: String = "%s 자리" % Icons.TOOL_NAMES[one[2]] if to == null else Icons.TOOL_NAMES[to.type]
	if planned:
		var way := _planned_way(sim, one[3], trace)
		if not way.is_empty():
			var said: String = one[4]
			if not own.is_empty():
				said = "벨트가 %s까지 안 갔어요. 점선대로 마저 이으세요" % goal
			elif _has_stray(sim, sim.out_cell(from)):
				said = "벨트가 %s에 안 닿았어요. 점선대로 다시 이으세요" % Icons.TOOL_NAMES[from.type]
			_draw(way, goal_mark, said)
			return true
	_about = to if to != null and not to.type in FIXED else from
	var line: String = one[5]
	if to == null:
		to = _find(sim, &"gate")
		goal_mark = {"cell": to.cell, "size": to.size}
	if one[2] == &"tester" and to.type == &"gate":
		line = "출하구에 인터폰이 안 와요. 조립기에서 이으세요"
	if not own.is_empty() and not trace.open.is_empty():  # 이으려고 끌었는데 빗나갔다.
		line = "벨트 끝이 %s에 안 닿았어요. 표시한 데서 이으세요" % goal
	elif own.is_empty() and _has_stray(sim, sim.out_cell(from)):
		line = "벨트가 %s에 안 닿았어요. 표시한 데서 이으세요" % Icons.TOOL_NAMES[from.type]
	var found := _way(sim, from, trace, own, to, false)
	if found.is_empty():
		found = _way(sim, from, trace, own, to, true)
		deep = not found.is_empty()
	if found.is_empty():
		deep = false
		_unstick(sim, from, to, trace, own)
		return true
	text = line
	tool = &"belt"
	if draw:
		_draw(found, goal_mark, line if not deep else "Shift를 누른 채 이 길로 드래그하면 기계 밑으로 지나가요")
	else:
		marks.append({"cell": found[0], "size": Vector2i.ONE})
		marks.append(goal_mark)
	return true


## at 가까이에 어디에도 안 이어진 벨트가 있는지. 한 칸 빗나가게 끈 줄이다.
func _has_stray(sim: FactorySim, at: Vector2i) -> bool:
	for cell: Vector2i in _loose(sim):
		if absi(cell.x - at.x) <= 1 and absi(cell.y - at.y) <= 1:
			return true
	return false


## 나오는 구멍이 막힌 기계. 돌리면 트이는 쪽이 있으면 돌리라고, 없으면 막은 것을 치우라고 한다.
func _ask_to_open(sim: FactorySim, b: FactorySim.Building) -> bool:
	_about = b
	if not b.type in FIXED:
		for turn: int in [1, 3, 2]:
			var ahead := _exit_of(sim, b.cell, b.size, (b.dir + turn) & 3)
			if FLOOR.has_point(ahead) and sim.building_at(ahead) == null and not _is_source_exit(sim, ahead):
				text = "%s 출구가 막혔어요. 마우스를 올리고 R을 눌러 돌리세요" % Icons.TOOL_NAMES[b.type]
				_mark(b)
				return true
	var here := sim.building_at(sim.out_cell(b))
	if here != null and not here.type in FIXED:
		text = "%s 출구가 막혔어요. 앞에 있는 걸 우클릭으로 치우세요" % Icons.TOOL_NAMES[b.type]
		_mark(here)
		return true
	return false


func _is_source_exit(sim: FactorySim, cell: Vector2i) -> bool:
	return cell == sim.out_cell(_find(sim, &"source_pellet")) or cell == sim.out_cell(_find(sim, &"source_wire"))


## 지하로도 길이 없다. 안 쓰는 벨트만 치우면 길이 나는지 먼저 보고, 그래도 없으면 받는 쪽 기계를 옮기게 한다.
func _unstick(sim: FactorySim, from: FactorySim.Building, to: FactorySim.Building, trace: Dictionary, own: Array) -> void:
	var loose := _loose(sim)
	for under: bool in [false, true]:
		for cell in _way(sim, from, trace, own, to, under, loose):
			if loose.has(cell):
				_mark(sim.building_at(cell))
		if not marks.is_empty():
			text = "길을 막은 벨트가 있어요. 표시한 벨트를 우클릭으로 치우세요"
			return
	var b := to if not to.type in FIXED else from
	if b.type in FIXED:
		text = "벨트가 길을 막았어요. 막은 벨트를 우클릭으로 치우세요"
		for d in 4:
			var near := sim.building_at(to.cell + DIRS[d])
			if near != null and not near.type in FIXED:
				_mark(near)
		return
	_ask_to_move(sim, b)


func _ask_to_move(sim: FactorySim, b: FactorySim.Building) -> void:
	_wipe()
	_bad[[b.type, b.cell]] = true
	if _tangled or _bad.size() > MOVES:  # 옮겨도 안 풀리면 남은 줄이 엉킨 것이다. 걷어 내면 반드시 이어진다.
		for one: FactorySim.Building in sim.buildings.values().filter(_is_line):
			_mark(one)
		_tangled = not marks.is_empty()
		if _tangled:
			_bad.clear()
			text = "벨트가 엉켰어요. 우클릭으로 모두 치우고 다시 이으세요"
			return
	text = "%s 주변이 막혔어요. 우클릭으로 치우고 넓은 데 다시 놓으세요" % Icons.TOOL_NAMES[b.type]
	_mark(b)


static func _is_line(b: FactorySim.Building) -> bool:
	return b.type in [&"belt", &"tunnel", &"splitter"]


## 바닥 모양 하나를 나타내는 수
static func _floor_mark(sim: FactorySim) -> int:
	var out := 0
	for b: FactorySim.Building in sim.buildings.values():
		out ^= hash([b.type, b.cell, b.dir, b.reach])
	return out


## 어느 기계에서도 안 이어지는 벨트 칸들
func _loose(sim: FactorySim) -> Dictionary:
	var out := {}
	for b: FactorySim.Building in sim.buildings.values():
		if b.type == &"belt":
			out[b.cell] = true
	for b: FactorySim.Building in sim.buildings.values():
		if b.type in MACHINES or b.type in FIXED or b.type == &"tester":
			for cell: Vector2i in _trace(sim, b).belts:
				out.erase(cell)
	return out


# ---------------------------------------------------------------- 줄 따라가기

const FIXED: Array[StringName] = [&"source_pellet", &"source_wire", &"gate", &"back_door"]


## from이 내보낸 것이 가는 데. {ends: 닿은 기계 [Building], open: 빈 바닥에서 끊긴 곳 [[칸, 가던 쪽]], belts: 지나는 벨트 칸 [칸], ids: 지나는 것의 번호}
func _trace(sim: FactorySim, from: FactorySim.Building) -> Dictionary:
	var seen := {}
	var out := {"ends": [], "open": [], "belts": [], "ids": seen}
	var line: Array[Array] = [[sim.out_cell(from), from.dir]]
	while not line.is_empty():
		var now: Array = line.pop_front()
		var cell: Vector2i = now[0]
		var dir: int = now[1]
		var b := sim.building_at(cell)
		if b == null and FLOOR.has_point(cell):
			out.open.append([cell, dir])
			continue
		if b == null or not _accepts(sim, b, cell, dir) or seen.has(b.id):
			continue
		seen[b.id] = true
		if b.size != Vector2i.ONE or b.type in [&"gate", &"trash", &"back_door"]:
			out.ends.append(b)
			continue
		if b.type == &"tester":
			out.ends.append(b)
		elif b.type == &"belt":
			out.belts.append(cell)
		if b.type == &"splitter":
			for d in 4:
				if d != (dir + 2) & 3 and sim.building_at(cell + DIRS[d]) != null:
					line.append([cell + DIRS[d], d])
			continue
		line.append([sim.out_cell(b), b.dir])
		if b.type == &"filter":
			line.append([cell + DIRS[sim.filter_side_dir(b)], sim.filter_side_dir(b)])
	return out


func _reaches(sim: FactorySim, trace: Dictionary, type: StringName) -> bool:
	return trace.ends.any(func(b: FactorySim.Building) -> bool: return b.type == type)


## 줄이 시험대를 권한 자리 앞까지 왔는지. 표시한 칸 안까지 벨트를 끌고 들어갔어도 온 것으로 친다. 시험대는 벨트 위에 놓인다.
static func _meets(sim: FactorySim, trace: Dictionary, cell: Vector2i) -> bool:
	return (trace.belts.has(cell) and sim.building_at(cell).dir == E) or trace.open.any(func(end: Array) -> bool: return end[0] == cell)


## dir 쪽으로 가던 것이 b의 cell 칸에 들어갈 수 있는지
func _accepts(sim: FactorySim, b: FactorySim.Building, cell: Vector2i, dir: int) -> bool:
	var back := (dir + 2) & 3
	match b.type:
		&"source_pellet", &"source_wire":
			return false
		&"gate", &"trash", &"back_door", &"splitter":
			return true
		&"molder", &"winder", &"assembler":
			return cell + DIRS[back] != sim.out_cell(b)
		&"tunnel":
			return cell == b.cell and b.dir != back
		&"filter":
			return b.dir != back and sim.filter_side_dir(b) != back
	return b.dir != back


## trace의 벨트 가운데 다른 데서 나온 것과 안 섞인 칸들
func _own(sim: FactorySim, from: FactorySim.Building, trace: Dictionary) -> Array:
	var shared := {}
	for b: FactorySim.Building in sim.buildings.values():
		if b.id != from.id and (b.type in MACHINES or b.type in [&"source_pellet", &"source_wire", &"tester"]):
			for cell: Vector2i in _trace(sim, b).belts:
				shared[cell] = true
	return trace.belts.filter(func(cell: Vector2i) -> bool: return not shared.has(cell))


# ---------------------------------------------------------------- 길 찾기

## 정해 둔 길에서 아직 안 놓은 뒷부분. 줄 끝이 그 길 위에 없거나 막혔으면 빈 목록
func _planned_way(sim: FactorySim, corners: Array, trace: Dictionary) -> Array[Vector2i]:
	var way := _straight(corners)
	for end: Array in trace.open:
		var at := way.find(end[0])
		if at < 0:
			continue
		var rest: Array[Vector2i] = way.slice(at)
		for i in range(1, rest.size()):
			var b := sim.building_at(rest[i])
			if b == null:
				continue
			# 곧게 가로지르는 벨트만 지날 수 있다.
			var before := rest[i] - rest[i - 1]
			var good := b.type in [&"belt", &"tunnel"] and i + 1 < rest.size() and rest[i + 1] - rest[i] == before
			if not good or (b.type == &"belt" and b.dir % 2 == DIRS.find(before) % 2):
				return []
			# 밑으로 지나 나온 칸에서는 한 칸 더 곧게 가야 한다.
			if i + 2 < rest.size() and rest[i + 2] - rest[i + 1] != before:
				return []
		return rest
	return []


static func _straight(corners: Array) -> Array[Vector2i]:
	var out: Array[Vector2i] = [corners[0]]
	for corner: Vector2i in corners.slice(1):
		while out[-1] != corner:
			out.append(out[-1] + (corner - out[-1]).sign())
	return out


## 이 줄의 끝이나 제 벨트 가운데서 시작해 to에 닿는 가장 싼 길. under면 기계 밑으로도 간다.
## 끄는 손놀림(belt_path.gd)과 같은 규칙이다. 곧게 가로지를 벨트가 바로 앞에 있으면 지하로 내려가고 첫 빈칸에서 나온다.
## loose에 든 벨트는 없는 셈 친다.
func _way(sim: FactorySim, from: FactorySim.Building, trace: Dictionary, own: Array, to: FactorySim.Building, under: bool,
		loose := {}) -> Array[Vector2i]:
	var busy := {}
	for b: FactorySim.Building in sim.buildings.values():
		if loose.has(b.cell):
			continue
		for cell in sim.cells_of(b):
			busy[cell] = true
		if b.id != from.id and not trace.ids.has(b.id) and not b.type in [&"gate", &"trash", &"back_door"]:
			busy[sim.out_cell(b)] = true  # 다른 것이 나올 자리. 여기로 지나면 섞인다.
	var costs := {}      # 칸*4+방향 -> 값
	var came := {}       # 상태 -> [앞 상태, 지나온 칸들]
	var buckets := {}
	var put := func(state: int, cost: int, before: int, cells: Array) -> void:
		if costs.get(state, 1 << 30) <= cost or _crosses_itself(came, before, cells):
			return
		costs[state] = cost
		came[state] = [before, cells]
		if not buckets.has(cost):
			buckets[cost] = []
		buckets[cost].append(state)
	for end: Array in trace.open:
		if not busy.has(end[0]) or end[0] == sim.out_cell(from):
			put.call(_state(end[0], end[1]), 0, -1, [end[0]])
	for i in own.size():  # 제 벨트 가운데서 갈라 나가도 된다. 끝에서 멀수록 비싸다.
		var b := sim.building_at(own[i])
		put.call(_state(own[i], b.dir), 60 + (own.size() - i) * 6, -1, [own[i]])
	var cost := 0
	var limit := 4000
	while cost < limit and not buckets.is_empty():
		if not buckets.has(cost):
			cost += 1
			continue
		var states: Array = buckets[cost]
		if states.is_empty():
			buckets.erase(cost)
			continue
		var state: int = states.pop_back()
		if costs[state] != cost:
			continue
		var cell := Vector2i(state / 4 % WIDE, state / 4 / WIDE)
		var dir := state % 4
		var here := sim.building_at(cell)
		for turn: int in [0, 1, 3]:
			var d := (dir + turn) & 3
			var next := cell + DIRS[d]
			if not FLOOR.has_point(next):
				continue
			var paid := cost + COST_STEP + (COST_TURN if turn != 0 else 0)
			var b := sim.building_at(next)
			if b != null and b.id == to.id:
				if _accepts(sim, b, next, d):
					return _unroll(came, state)
				continue
			if not busy.has(next):
				put.call(_state(next, d), paid, state, [next])
				continue
			if b == null or (here != null and here.dir % 2 != d % 2):
				continue
			_dive(sim, cell, d, to, under, busy, paid, state, put, came)
			if came.has(-1):
				return _unroll(came, -1)
	return []


## cell에서 d 쪽으로 지하를 놓아 본다. 나온 칸 다음은 곧게 한 칸 더 가야 해서 그 칸까지를 한 걸음으로 친다.
func _dive(sim: FactorySim, cell: Vector2i, d: int, to: FactorySim.Building, under: bool, busy: Dictionary, paid: int,
		state: int, put: Callable, came: Dictionary) -> void:
	var cells: Array = []
	for k in range(1, FactorySim.REACH_MAX + 1):
		var at := cell + DIRS[d] * k
		if not FLOOR.has_point(at):
			return
		cells.append(at)
		var b := sim.building_at(at)
		if b != null:
			var across := b.dir % 2 != d % 2 if b.type == &"belt" else b.type == &"tunnel" or (under and b.id != to.id)
			if not across:
				return
			continue
		if k < FactorySim.REACH_MIN or busy.has(at):
			return
		var after := at + DIRS[d]
		if not FLOOR.has_point(after):
			return
		var ahead := sim.building_at(after)
		if ahead != null and ahead.id == to.id and _accepts(sim, ahead, after, d):
			if not _crosses_itself(came, state, cells):
				came[-1] = [state, cells]
		elif not busy.has(after):
			cells.append(after)
			put.call(_state(after, d), paid + COST_STEP * k + COST_DIVE, state, cells)
		return


## 지금까지 온 길을 다시 밟는지
static func _crosses_itself(came: Dictionary, last: int, cells: Array) -> bool:
	while last >= 0:
		for cell: Vector2i in came[last][1]:
			if cells.has(cell):
				return true
		last = came[last][0]
	return false


static func _state(cell: Vector2i, dir: int) -> int:
	return (cell.y * WIDE + cell.x) * 4 + dir


static func _unroll(came: Dictionary, last: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var state := last
	while true:
		var part: Array = came[state][1].duplicate()
		part.reverse()
		out.append_array(part)
		state = came[state][0]
		if state < 0:
			break
	out.reverse()
	return out


## 기계를 놓을 자리와 볼 쪽. 권하는 자리, 아니면 가까운 데서 둘레가 트인 자리. 없으면 빈 목록
func _spot(sim: FactorySim, type: StringName) -> Array:
	var home: Vector2i = PLAN[type][0]
	var want: int = PLAN[type][1]
	if not _bad.has([type, home]) and sim.can_place(type, home, want).ok:
		var ahead := _exit_of(sim, home, Vector2i(2, 2), want)
		var there := sim.building_at(ahead)
		# 다 깐 줄에서 기계만 빠졌으면 벨트가 기다리는 제자리가 맞다.
		if _accepts(sim, there, ahead, want) if there != null and done else there == null and _room(sim, home) >= 9:
			return [home, want]
	var cells: Array[Vector2i] = []
	for y in range(0, FactorySim.ROWS - 1):
		for x in range(0, FactorySim.COLS - 1):
			cells.append(Vector2i(x, y))
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return (a - home).length_squared() < (b - home).length_squared())
	for need: int in [12, 9, 6, 1]:  # 둘레 열두 칸 가운데 빈 칸 수
		for cell in cells:
			if _bad.has([type, cell]) or not sim.can_place(type, cell, want).ok or _room(sim, cell) < need:
				continue
			for turn in 4:
				var ahead := _exit_of(sim, cell, Vector2i(2, 2), (want + turn) & 3)
				if FLOOR.has_point(ahead) and sim.building_at(ahead) == null and not _is_source_exit(sim, ahead):
					return [cell, (want + turn) & 3]
	return []


## 2×2 기계를 cell에 놓았을 때 둘레의 빈 칸 수
func _room(sim: FactorySim, cell: Vector2i) -> int:
	var b := FactorySim.Building.new()
	b.cell = cell
	b.size = Vector2i(2, 2)
	return _ring(b).filter(func(at: Vector2i) -> bool: return sim.building_at(at) == null).size()


## 둘레 칸들. 바닥 밖은 뺀다.
static func _ring(b: FactorySim.Building) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var body := Rect2i(b.cell, b.size)
	for y in range(-1, b.size.y + 1):
		for x in range(-1, b.size.x + 1):
			var at := b.cell + Vector2i(x, y)
			if FLOOR.has_point(at) and not body.has_point(at):
				out.append(at)
	return out


## cell에 dir로 놓았다고 칠 때 나오는 칸
static func _exit_of(sim: FactorySim, cell: Vector2i, extent: Vector2i, dir: int) -> Vector2i:
	var b := FactorySim.Building.new()
	b.cell = cell
	b.size = extent
	b.dir = dir
	return sim.out_cell(b)


func _is_planned(b: FactorySim.Building) -> bool:
	return b.type in FIXED or (PLAN.has(b.type) and b.cell == PLAN[b.type][0] and b.dir == PLAN[b.type][1])


# ---------------------------------------------------------------- 뒤 단계

func _later(sim: FactorySim) -> bool:
	if sim.pending_choice:
		return false
	if _quiet < QUIET and _left(sim, &"tester") > 0 and _find(sim, &"tester") == null and _ask_to_put_tester(sim, ""):
		return true
	if _corner > 0:
		_lead_corner(sim)
		if text != "":
			return true
	if _odd_heard and not _lesson_done:
		_lesson(sim)
		if text != "":
			return true
	var gone: bool = sim.truck.index >= 1 or sim.truck.state == &"away"
	if gone and not _grown and sim.hand == null and _quiet < QUIET:
		_grow(sim)
	if text == "" and not _guarded and sim.anomalies_on() and _quiet < QUIET and (sim.truck.index >= 7 or sim.truck.index == 6 and sim.truck.state == &"away"):
		_guard(sim)
	return text != ""


## 야근. 구석에서 저 혼자 도는 조립기가 무엇을 만드는지 말하고, 시험대를 거쳐 출하구까지 이을 길을 그려 준다.
func _lead_corner(sim: FactorySim) -> void:
	var b: FactorySim.Building = sim.buildings.get(_corner)
	if sim.tick != _corner_seen:  # 멈춰 두고 둘러보는 동안은 세지 않는다.
		_corner_left -= 1
	_corner_seen = sim.tick
	var trace := _trace(sim, b) if b != null and _corner_left > 0 else {}
	if trace.is_empty() or _reaches(sim, trace, &"tester") and _reaches(sim, trace, &"gate"):
		_corner = 0
		return
	hint = "구석의 조립기가 재료도 없이 혼자 돌아요. 빠르지만 다 이상한 인터폰이에요"
	var out := sim.out_cell(b)
	if not _reaches(sim, trace, &"tester"):
		if sim.building_at(out) == null and FLOOR.has_point(out) and _left(sim, &"tester") > 0:
			_put(&"tester", out, Vector2i.ONE, b.dir, "모자랄 것 같으면 시험대를 여기에 놓고 출하구까지 이으세요")
			return
		text = "모자랄 것 같으면 시험대를 거쳐 출하구까지 이으세요"
		_mark(b)
		return
	var gate := _find(sim, &"gate")
	var way := _way(sim, b, trace, [], gate, false)
	if way.is_empty():
		text = "시험대에서 출하구까지 이으세요"
		_mark(b)
	else:
		_draw(way, {"cell": gate.cell, "size": gate.size}, "여기서 출하구까지 이으면 혼자 만든 인터폰이 실려요")


## 8번 트럭부터는 알갱이에도 말하는 것이 섞인다. 알갱이 줄에 말하는 것을 배운 판별기를 두게 한다.
func _guard(sim: FactorySim) -> void:
	var line := {}
	for type: StringName in [&"source_pellet", &"molder"]:
		for b in _all(sim, type):
			line.merge(_trace(sim, b).ids)
	var blank: FactorySim.Building = null
	for b in _all(sim, &"filter"):
		if line.has(b.id) and b.taught & FactorySim.TALK:
			_guarded = true
			return
		if line.has(b.id) and b.taught == 0:
			blank = b
	if blank != null:
		var kept := sim.shelf.any(func(it: FactorySim.Item) -> bool: return it != null and it.mask & FactorySim.TALK)
		text = "이 판별기에 말하는 것을 등록하세요. " + ("선반에 둔 걸 들어서 넣으면 돼요" if kept or sim.hand != null else "이상한 말을 한 걸 집어서 넣으면 돼요")
		_mark(blank)
		return
	const NEWS := "8번 트럭부터는 알갱이에서도 말하는 것이 나와요. "
	if _left(sim, &"filter") == 0:
		text = NEWS + "안 쓰는 판별기를 알갱이 줄로 옮기세요"
		return
	var spot := _catch_spot(sim, _find(sim, &"source_pellet"))
	if spot.is_empty():
		text = NEWS + "판별기를 알갱이 줄에 놓으세요"
		tool = &"filter"
	else:
		_put(&"filter", spot[0], Vector2i.ONE, spot[1], NEWS + "판별기를 여기에 놓으세요")


## from에서 나온 것이 첫 기계나 시험대에 닿기 전에 지나는 곧은 벨트 가운데 옆길이 빈 마지막 칸과 그 방향. 없으면 빈 목록
func _catch_spot(sim: FactorySim, from: FactorySim.Building) -> Array:
	var out: Array = []
	if from == null:
		return out
	var seen := {}
	var cell := sim.out_cell(from)
	var dir := from.dir
	while true:
		var b := sim.building_at(cell)
		if b == null or seen.has(b.id) or b.size != Vector2i.ONE or b.type in [&"tester", &"gate", &"trash", &"back_door"]:
			return out
		seen[b.id] = true
		var side := cell + DIRS[(dir + 1) & 3]
		if b.type == &"belt" and b.dir == dir and FLOOR.has_point(side) and sim.building_at(side) == null and not _is_source_exit(sim, cell):
			out = [cell, dir]
		cell = sim.out_cell(b)
		dir = b.dir
	return out


## 가르친 판별기가 제 줄에 있는지. 반장이 칭찬해도 되는지 묻는 데 쓴다.
func is_catching(sim: FactorySim, id: int) -> bool:
	var b: FactorySim.Building = sim.buildings.get(id)
	return b != null and b.type == &"filter" and _is_on_way(sim, b)


## 이 판별기가 배운 종류가 지나는 줄에 있는지. 말하는 것은 구리선에서, 그림자 없는 것은 알갱이에서 나와 기계를 거쳐 간다.
func _is_on_way(sim: FactorySim, filter: FactorySim.Building) -> bool:
	var from: Array[StringName] = [&"assembler"]
	if filter.taught & FactorySim.TALK:
		from.append_array([&"source_wire", &"winder"])
	if filter.taught & FactorySim.NOSHADOW or filter.taught & FactorySim.TALK and sim.truck.index >= 7:
		from.append_array([&"source_pellet", &"molder"])
	for type in from:
		for b in _all(sim, type):
			if _trace(sim, b).ids.has(filter.id):
				return true
	return false


func _lesson(sim: FactorySim) -> void:
	if _nudge_now:
		_nudge_now = false
		_nudge_until = sim.tick + NUDGE_TICKS
	var filters := _all(sim, &"filter")
	var astray: FactorySim.Building = null
	for b in filters:
		if b.taught == 0:
			continue
		if not _is_on_way(sim, b):
			astray = b
			continue
		var side := b.cell + DIRS[sim.filter_side_dir(b)]
		if sim.building_at(side) != null:
			_lesson_done = true
			return
		if not FLOOR.has_point(side):
			text = "판별기 옆 출구가 벽 쪽이에요. F를 눌러 뒤집으세요"
			_mark(b)
			return
		_put(&"trash", side, Vector2i.ONE, sim.filter_side_dir(b), "골라낸 게 나오는 옆 출구에 폐기구를 놓으세요")
		return
	if astray != null:
		text = "여기로는 이상한 게 안 지나가요. 판별기를 인터폰이 지나는 벨트로 옮기세요"
		_mark(astray)
		var to := _catch_spot(sim, _find(sim, &"assembler"))
		if not to.is_empty():
			marks.append({"cell": to[0], "size": Vector2i.ONE})
		return
	if filters.is_empty() and _left(sim, &"filter") == 0:
		return
	if sim.hand != null and sim.hand.mask != 0:
		if filters.is_empty():
			var spot := _catch_spot(sim, _find(sim, &"assembler"))
			if spot.is_empty():
				text = "판별기를 인터폰이 지나는 벨트 위에 놓으세요. 손에 든 걸 등록할 수 있어요"
				tool = &"filter"
			else:
				_put(&"filter", spot[0], Vector2i.ONE, spot[1], "판별기를 여기에 놓으세요. 손에 든 걸 등록할 수 있어요")
			return
		text = "판별기를 눌러 손에 든 걸 등록하세요. 다음부터 알아서 걸러요"
		for b in filters:
			_mark(b)
	elif sim.tick >= _nudge_until:
		return
	elif sim.shelf.any(func(it: FactorySim.Item) -> bool: return it != null and it.mask != 0):
		text = "선반에 둔 걸 다시 들면 판별기에 등록할 수 있어요"
	elif sim.hand == null and sim.items.has(_odd_id):  # 벌써 실려 나갔으면 다음 것을 기다린다.
		text = "이상한 말을 한 인터폰을 눌러 집으세요. 스페이스를 누르면 멈춰요"
		item = _odd_id


## 조립기 하나 더. 첫 줄이 권한 대로면 한 걸음씩 짚어 주고, 아니면 방법만 한 번 말한다.
func _grow(sim: FactorySim) -> void:
	var made := _all(sim, &"assembler")
	if made.size() < 2 and _left(sim, &"assembler") == 0:
		return
	if not _can_grow_on_plan(sim):
		_grown = true
		if made.size() < 2:
			_tip(&"grow", "조립기가 한 대 더 있어요. 케이스와 스피커 벨트에 분배기를 놓아 둘로 나누세요", &"assembler")
		return
	var second := sim.building_at(SECOND)
	if second == null:
		var why := "두 대면 두 배로 나와요"
		if sim.truck.index >= 2:
			why = "이번 차는 한 대로 빠듯해요"
		elif sim.truck.index == 1 and sim.truck.state == &"away":
			why = "다음 차는 한 대로 빠듯해요"
		_put(&"assembler", SECOND, Vector2i(2, 2), S, "받은 조립기를 여기에 놓으세요. " + why)
		return
	var forks: Array[Array] = [
		[&"molder", CASE_FORK, GROW_CASE, "케이스 벨트가 꺾이는 칸에 분배기를 놓으세요", "분배기에서 새 조립기까지 케이스 벨트를 이으세요"],
		[&"winder", SPEAKER_FORK, GROW_SPEAKER, "스피커 벨트가 꺾이는 칸에도 분배기를 놓으세요", "여기서 새 조립기까지 스피커 벨트를 이으세요"],
	]
	for fork in forks:
		var trace := _trace(sim, _find(sim, fork[0]))
		if trace.ends.has(second):
			continue
		if sim.building_at(fork[1]).type != &"splitter":
			_put(&"splitter", fork[1], Vector2i.ONE, E, fork[3])
		else:
			_draw(_rest_of(sim, fork[2]), {"cell": second.cell, "size": second.size}, fork[4])
		return
	if not _reaches(sim, _trace(sim, second), &"gate"):
		_draw(_rest_of(sim, GROW_PHONE), {"cell": Vector2i(12, 10), "size": Vector2i.ONE}, "새 조립기 인터폰도 아래 줄로 보내세요. 가로지르는 벨트 밑은 저절로 지나가요")
		return
	_grown = true


## 정해 둔 길에서 이미 놓은 앞부분을 뺀 나머지
func _rest_of(sim: FactorySim, corners: Array) -> Array[Vector2i]:
	var way := _straight(corners)
	var at := 0
	while at < way.size() - 1:
		var b := sim.building_at(way[at])
		if b == null or not b.type in [&"belt", &"tunnel"] or b.dir != DIRS.find(way[at + 1] - way[at]):
			break
		at += 1
	return way.slice(at)


## 첫 줄이 권한 대로이고 둘째 조립기와 그 벨트가 들어갈 칸이 비었는지. 이미 놓던 중이면 그것도 된다.
func _can_grow_on_plan(sim: FactorySim) -> bool:
	for type in PLAN:
		var b := _find(sim, type)
		if b == null or not _is_planned(b):
			return false
	for fork: Vector2i in [CASE_FORK, SPEAKER_FORK]:
		var b := sim.building_at(fork)
		if b == null or not b.type in [&"belt", &"splitter"]:
			return false
	var second := sim.building_at(SECOND)
	if second != null and (second.type != &"assembler" or second.cell != SECOND or second.dir != S):
		return false
	if second == null and not sim.can_place(&"assembler", SECOND, S).ok:
		return false
	for corners: Array in [GROW_CASE, GROW_SPEAKER, GROW_PHONE]:
		var way := _straight(corners)
		for i in way.size():
			var b := sim.building_at(way[i])
			if b != null and not b.type in [&"belt", &"tunnel"]:
				return false
	return true


# ---------------------------------------------------------------- 말하기

func _put(type: StringName, cell: Vector2i, extent: Vector2i, dir: int, line: String) -> void:
	text = line
	tool = type
	facing = dir
	marks.append({"cell": cell, "size": extent})


func _draw(way: Array[Vector2i], goal: Dictionary, line: String) -> void:
	text = line
	tool = &"belt"
	route = way
	marks.append({"cell": way[0], "size": Vector2i.ONE})
	marks.append(goal)


func _mark(b: FactorySim.Building) -> void:
	marks.append({"cell": b.cell, "size": b.size})


func _all(sim: FactorySim, type: StringName) -> Array[FactorySim.Building]:
	var out: Array[FactorySim.Building] = []
	for b: FactorySim.Building in sim.buildings.values():
		if b.type == type:
			out.append(b)
	return out


## 그 종류의 첫 번째. 권한 자리에 있는 것을 먼저 친다.
func _find(sim: FactorySim, type: StringName) -> FactorySim.Building:
	var all := _all(sim, type)
	for b in all:
		if _is_planned(b):
			return b
	return all[0] if not all.is_empty() else null


## 보관함에 남은 수. 얼마든지 놓는 것은 넉넉한 수로 친다.
static func _left(sim: FactorySim, type: StringName) -> int:
	return 99 if FactorySim.FREE.has(type) else (sim.inventory.get(type, []) as Array).size()


# ---------------------------------------------------------------- 저장

## 이미 한 말과 지나온 걸음
func to_dict() -> Dictionary:
	return {"done": done, "odd_heard": _odd_heard, "nudges": _nudges, "lesson_done": _lesson_done, "grown": _grown, "told": _told.keys(),
		"guarded": _guarded, "hint_left": _hint_left, "door_open": _door_open, "taught_at": _taught_at,
		"corner": _corner, "corner_left": _corner_left}


func from_dict(d: Dictionary) -> void:
	done = d.get("done", false)
	_odd_heard = d.get("odd_heard", false)
	_nudges = d.get("nudges", 0)
	_lesson_done = d.get("lesson_done", false)
	_grown = d.get("grown", false)
	_guarded = d.get("guarded", false)
	_hint_left = d.get("hint_left", 0 if done else HINT_FOR)
	_door_open = d.get("door_open", false)
	_taught_at = d.get("taught_at", 0)
	_corner = d.get("corner", 0)
	_corner_left = d.get("corner_left", 0)
	for name: Variant in d.get("told", []):
		_told[StringName(name)] = true
