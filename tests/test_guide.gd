extends "res://tests/kit.gd"
## 첫 줄 안내. 화면 없이, 안내가 시키는 대로만 하는 손을 만들어 끝까지 이어지는지 본다.

const Guide := preload("res://src/ui/guide.gd")
const BeltPath := preload("res://src/ui/belt_path.gd")
var last_way: Array
var last_why := ""
const MACHINES: Array[StringName] = [&"winder", &"assembler", &"tester"]


## 끌어 놓기. 게임의 손놀림과 같은 길 규칙을 쓴다. deep은 Shift를 누른 것
func _drag(sim: Sim, cells: Array[Vector2i], deep := false) -> void:
	var path := BeltPath.new(cells[0])
	for cell in cells.slice(1):
		path.move_to(Vector2(cell))
	var steps := path.plan(sim, E, false, deep)
	last_why = path.why
	for s in steps:
		if s.act == BeltPath.PLACE:
			sim.place(&"belt", s.cell, s.dir)
		elif s.act == BeltPath.ROTATE:
			sim.rotate_at(s.cell, s.dir)
		elif s.act == BeltPath.DIVE:
			if s.over:
				sim.remove_at(s.cell)
			if s.get("over_out", false):
				sim.remove_at(s.cell + Sim.DIRS[s.dir] * int(s.reach))
			sim.place(&"tunnel", s.cell, s.dir, s.reach)


## 바닥을 글자로
func _map(sim: Sim) -> String:
	var rows: Array[String] = []
	for y in Sim.ROWS:
		var row := ""
		for x in Sim.COLS:
			var b := sim.building_at(at(x, y))
			if b == null:
				row += "."
			elif b.type == &"belt":
				row += ">v<^"[b.dir]
			elif b.type == &"tunnel":
				row += "(" if b.cell == at(x, y) else ")"
			else:
				row += {&"molder": "M", &"winder": "W", &"assembler": "A", &"tester": "T", &"gate": "G"}.get(b.type, "o")
		rows.append(row)
	return "\n      " + "\n      ".join(rows)


## 안내가 그린 길을 끌어 넣는다. 받는 기계 칸까지 끈다.
func _drag_route(sim: Sim, guide: Guide) -> void:
	var way := guide.route.duplicate()
	var goal := Rect2i(guide.marks[1].cell, guide.marks[1].size)
	if not goal.has_point(way[-1]):
		for d: Vector2i in Sim.DIRS:
			if goal.has_point(way[-1] + d) and (way.size() < 2 or way[-1] + d != way[-2]) and sim.building_at(way[-1] + d) != null:
				way.append(way[-1] + d)
				break
	last_way = way
	_drag(sim, way, guide.deep)


## 기계를 spots에 적힌 자리에 놓고, 나머지는 안내를 따른다. 첫 인터폰이 실리면 "", 아니면 멈춘 안내.
## at_once면 벨트를 잇기 전에 기계부터 다 늘어놓는다. 걸린 틱은 took에 남는다.
func _follow(sim: Sim, spots: Dictionary, log: Array[String], at_once := false) -> String:
	var guide := Guide.new()
	guide.patience = 0
	var placed := {}
	if at_once:
		for type: StringName in spots:
			sim.place(type, spots[type][0], spots[type][1])
			placed[type] = true
	for turn in 70:
		guide.look(sim)
		log.append(guide.text)
		if guide.text.begins_with("다 이었어요"):
			for i in 2400:
				sim.step()
				guide.on_events(sim.take_events())
				if guide.done:
					return ""
			notes.append(_map(sim))
			return "이었다는데 안 실림"
		var before := sim.command_log.size()
		if guide.text.contains("R을 눌러"):
			var b := sim.building_at(guide.marks[0].cell)
			sim.rotate_at(b.cell, (b.dir + 1) & 3)
		elif guide.text.contains("우클릭으로"):
			for m in guide.marks:
				if sim.building_at(m.cell) != null:
					sim.remove_at(m.cell)
		elif guide.tool == &"belt" and not guide.route.is_empty():
			_drag_route(sim, guide)
		elif guide.tool in MACHINES:
			if spots.has(guide.tool) and not placed.has(guide.tool):
				placed[guide.tool] = true
				var spot: Array = spots[guide.tool]
				if sim.can_place(guide.tool, spot[0], spot[1]).ok:
					sim.place(guide.tool, spot[0], spot[1])
					continue
			if guide.marks.is_empty():
				return guide.text
			var under := sim.building_at(guide.marks[0].cell)
			if under != null and under.type == &"belt":
				sim.remove_at(under.cell)
			sim.place(guide.tool, guide.marks[0].cell, guide.facing)
		if sim.command_log.size() == before:
			notes.append(_map(sim) + "\n %s %s" % [last_way, last_why])
			return "그대로임: " + guide.text
	notes.append(_map(sim))
	notes.append_array(log.slice(-6))
	return "끝나지 않음: " + guide.text


## 안내가 가리킨 대로 놓으면 재설계 3-2의 여섯 걸음이 나온다.
func test_plain_line() -> void:
	var sim := new_sim()
	var log: Array[String] = []
	eq(_follow(sim, {}, log), "", "첫 인터폰이 실림")
	eq(log.size(), 10, "할 일 아홉 가지와 끝")
	eq([sim.building_at(at(6, 7)).type, sim.building_at(at(9, 5)).type, sim.building_at(at(18, 10)).type], [&"winder", &"assembler", &"tester"], "정해 둔 자리")
	var dive := sim.building_at(at(9, 7))
	ok(dive != null and dive.type == &"tunnel" and dive.dir == S and dive.reach == 2, "인터폰 줄이 스피커 줄 밑을 지하로 지남")


## 여섯 걸음을 사람 손 빠르기(한 걸음 8초)로 넣으면 1번 트럭이 3분 안에 떠난다.
func test_first_truck_leaves_in_time() -> void:
	var sim := new_sim()
	var guide := Guide.new()
	var left := -1
	var steps := {}
	for tick in 3600:
		if tick % 160 == 0 and not guide.done:
			guide.look(sim)
			steps[guide.step] = true
			if guide.tool == &"belt":
				_drag_route(sim, guide)
			elif guide.tool in MACHINES:
				sim.place(guide.tool, guide.marks[0].cell, guide.facing)
		sim.step()
		var events := sim.take_events()
		guide.on_events(events)
		if events.any(func(e: Dictionary) -> bool: return e.type == &"truck_left"):
			left = tick
			break
	ok(left > 0, "3분 안에 떠남")
	ok(steps.has("1 / 6") and steps.has("6 / 6"), "걸음 번호가 1부터 6까지: %s" % [steps.keys()])
	notes.append("첫 트럭이 떠난 때 %.0f초" % (left / 20.0))


## 자리가 다르면 길을 그리지 않고 무엇이 안 오는지만 말하다가, 한동안 손을 못 대면 그려 준다.
## 시험대 자리를 표시한 칸 안까지 벨트를 끌고 들어가도, 거기서 출하구까지 이어 버려도 시험대는 그 자리에 권한다.
func test_belt_into_the_tester_spot() -> void:
	for far: Array in [[at(18, 10)], [at(19, 10), at(19, 6)]]:
		var sim := new_sim()
		sim.place(&"winder", at(6, 7), E)
		sim.place(&"assembler", at(9, 5), S)
		for line: Array in [[at(1, 3), at(5, 3)], [at(1, 8), at(5, 8)], [at(8, 3), at(9, 3), at(9, 4)], [at(8, 8), at(10, 8), at(10, 7)], [at(9, 7), at(9, 10)] + far]:
			_drag(sim, Guide._straight(line))
		var guide := Guide.new()
		guide.look(sim)
		eq([guide.tool, guide.marks[0].cell], [&"tester", at(18, 10)], "시험대를 권한 자리에: " + guide.text)
		sim.remove_at(at(18, 10))
		ok(sim.place(&"tester", at(18, 10), E).ok, "벨트 위에 놓인다")
		guide.look(sim)
		ok(guide.text.contains("출하구") or guide.text.begins_with("다 이었어요"), "다음 말: " + guide.text)


func test_off_plan_waits_before_drawing() -> void:
	var sim := new_sim()
	var guide := Guide.new()
	sim.place(&"winder", at(4, 6), E)
	_drag(sim, _corner([at(1, 3), at(6, 3)]))
	guide.look(sim)
	eq(guide.text, "권선기에 구리선이 안 와요. 투입구에서 이으세요", "안 오는 것을 말함")
	eq(guide.route.size(), 0, "바로는 길을 안 그림")
	eq(guide.tool, &"belt", "벨트를 들게 함")
	for i in Guide.PATIENCE + 1:
		guide.look(sim)
	ok(not guide.route.is_empty(), "12초 뒤에는 길을 그림")


## 받은 조립기를 안내대로 더하면 둘째 조립기도 인터폰을 싣는다.
func test_second_assembler() -> void:
	var sim := new_sim()
	var log: Array[String] = []
	eq(_follow(sim, {}, log), "", "첫 줄")
	give(sim, &"assembler")
	var guide := Guide.new()
	guide.done = true
	sim.truck.index = 2
	var told: Array[String] = []
	for turn in 12:
		guide.look(sim)
		if guide.text == "" or guide._grown:
			break
		told.append(guide.text)
		if guide.tool == &"belt":
			_drag_route(sim, guide)
		else:
			var under := sim.building_at(guide.marks[0].cell)
			if under != null:
				sim.remove_at(under.cell)
			ok(sim.place(guide.tool, guide.marks[0].cell, guide.facing).ok, "놓기: " + guide.text)
	eq(told.size(), 6, "여섯 가지")
	ok(guide._grown, "다 늘림: %s" % [told])
	var second := sim.building_at(at(12, 5))
	var made := 0
	for i in 2400:
		sim.step()
		for e in sim.take_events():
			made += int(e.type == &"made" and e.id == second.id)
	ok(made >= 3, "둘째 조립기가 만든 수 %d" % made)


## 벽이나 구석, 서로 붙은 자리.
func test_awkward_layouts() -> void:
	var layouts := {
		"낮음": {&"winder": [at(3, 10), E], &"assembler": [at(10, 5), E], &"tester": [at(15, 8), E]},
		"벽 옆에": {&"winder": [at(12, 8), E], &"assembler": [at(18, 9), E], &"tester": [at(15, 2), E]},
		"거꾸로": {&"winder": [at(12, 1), E], &"assembler": [at(12, 9), W], &"tester": [at(4, 6), E]},
		"위에": {&"winder": [at(7, 10), N], &"assembler": [at(16, 1), N], &"tester": [at(10, 6), S]},
		"붙여서": {&"winder": [at(6, 4), E], &"assembler": [at(8, 2), S], &"tester": [at(8, 4), E]},
		"구석에": {&"winder": [at(0, 0), N], &"assembler": [at(17, 3), W], &"tester": [at(19, 6), S]},
	}
	for name: String in layouts:
		for at_once: bool in [true, false]:
			var log: Array[String] = []
			eq(_follow(new_sim(), layouts[name], log, at_once), "", "%s, 한꺼번에 %s" % [name, at_once])


## 아무 데나 놓아도 안내만 따라가면 첫 인터폰이 실린다.
func test_random_layouts() -> void:
	_random(120, 60, false)


func test_random_layouts_all_machines_first() -> void:
	_random(1994, 60, true)


## 벨트를 아무렇게나 흩어 놓은 바닥에서 시작해도 끝까지 간다.
func test_random_layouts_with_stray_belts() -> void:
	_random(7, 40, true, 14)


## 바닥이 거의 다 막힌 판. 치우기, 옮기기, 걷어 내기까지 가서라도 이어진다.
func test_tangled_layouts() -> void:
	_random(503, 40, true, 40)
	_random(602, 20, true, 24)


func _random(seed_value: int, count: int, at_once: bool, strays := 0) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var stops := {}
	var good := 0
	var longest := 0
	var slowest := 0
	for i in count:
		var spots := {}
		for type in MACHINES:
			spots[type] = [at(rng.randi_range(1, 17), rng.randi_range(0, 10)), rng.randi_range(0, 3)]
		var log: Array[String] = []
		var began := Time.get_ticks_msec()
		var sim := new_sim()
		for n in strays:
			sim.place(&"belt", at(rng.randi_range(0, 19), rng.randi_range(0, 11)), rng.randi_range(0, 3))
		var stop := _follow(sim, spots, log, at_once)
		slowest = maxi(slowest, Time.get_ticks_msec() - began)
		longest = maxi(longest, log.size())
		if stop == "":
			good += 1
		else:
			stops[stop] = stops.get(stop, 0) + 1
			if stops[stop] <= 2:
				notes.append("%s <- %d번째 %s" % [stop, i, spots])
	notes.append("%d판 가운데 %d판 끝까지, 가장 긴 안내 %d번, 가장 느린 판 %dms, 멈춘 말 %s" % [count, good, longest, slowest, stops])
	eq(good, count, "모두 끝까지 감")


# ---------------------------------------------------------------- 벨트 끌기

func _corner(corners: Array) -> Array[Vector2i]:
	var out: Array[Vector2i] = [corners[0]]
	for corner: Vector2i in corners.slice(1):
		while out[-1] != corner:
			out.append(out[-1] + (corner - out[-1]).sign())
	return out


func _dirs(sim: Sim, cells: Array[Vector2i]) -> Array:
	return cells.map(func(cell: Vector2i) -> int: return sim.building_at(cell).dir if sim.building_at(cell) != null else -1)


## 출하구에서 있던 줄 끝까지 거꾸로 끌면 흐르는 쪽으로 뒤집혀 이어진다.
func test_drag_back_to_belt_end() -> void:
	for from_gate: bool in [true, false]:
		var sim := new_sim()
		_drag(sim, _corner([at(1, 8), at(16, 8)]))
		var back := _corner([at(18, 5), at(18, 8), at(16, 8)])
		if from_gate:
			back.push_front(at(19, 5))
		_drag(sim, back)
		var line := _corner([at(1, 8), at(18, 8), at(18, 5)])
		eq(_dirs(sim, line), [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 3, 3, 3, 0], "출하구 칸부터 %s: 한 줄로 흐름" % from_gate)


## 있던 줄을 거슬러 끌면 그 줄의 방향이 바뀐다. 이것까지 뒤집어 읽으면 아무 일도 안 일어난다.
func test_drag_against_line_turns_it() -> void:
	var sim := new_sim()
	_drag(sim, _corner([at(3, 10), at(10, 10)]))
	_drag(sim, _corner([at(10, 10), at(3, 10)]))
	eq(_dirs(sim, _corner([at(3, 10), at(10, 10)])), [2, 2, 2, 2, 2, 2, 2, 2], "모두 서쪽으로")
	# 새 칸에서 시작해 줄을 거슬러 덮어 끄는 것도 그 줄을 돌리려는 것이다.
	_drag(sim, _corner([at(2, 10), at(10, 10)]))
	eq(_dirs(sim, _corner([at(2, 10), at(10, 10)])), [0, 0, 0, 0, 0, 0, 0, 0, 0], "모두 동쪽으로")


## 있던 줄을 곧게 가로지르면 그 칸이 꺾인다. 미리보기가 알려 줄 칸이다.
func test_crossed_cells() -> void:
	var sim := new_sim()
	_drag(sim, _corner([at(3, 6), at(12, 6)]))
	var path := BeltPath.new(at(8, 4))
	for cell in _corner([at(8, 4), at(8, 9)]).slice(1):
		path.move_to(Vector2(cell))
	eq(path.crossed(sim), [at(8, 6)], "가로지른 칸")
	path = BeltPath.new(at(8, 4))
	path.move_to(Vector2(8, 6))
	eq(path.crossed(sim), [], "줄에 붙이고 멈추면 가로지른 것이 아님")
	path = BeltPath.new(at(3, 6))
	path.move_to(Vector2(12, 6))
	eq(path.crossed(sim), [], "줄을 따라가면 가로지른 것이 아님")
	path = BeltPath.new(at(8, 6))
	path.move_to(Vector2(8, 9))
	eq(path.crossed(sim), [], "줄에서 갈라져 나오면 가로지른 것이 아님")


## R로 안 돌렸으면 나가는 칸이 빈 쪽으로 놓는다.
func test_open_dir() -> void:
	var sim := new_sim()
	eq(BeltPath.open_dir(sim, at(10, 5), Vector2i(2, 2), E), E, "트인 데서는 그대로")
	eq(BeltPath.open_dir(sim, at(18, 9), Vector2i(2, 2), E), S, "오른쪽 벽에서는 아래로")
	eq(BeltPath.open_dir(sim, at(18, 10), Vector2i(2, 2), E), N, "오른쪽 아래 구석에서는 위로")
	eq(BeltPath.open_dir(sim, at(9, 0), Vector2i(2, 2), W), W, "빈칸을 보면 그대로")
	put(sim, &"assembler", 12, 5, E)
	eq(BeltPath.open_dir(sim, at(10, 5), Vector2i(2, 2), E), S, "옆 기계에 막히면 아래로")


# ---------------------------------------------------------------- 첫 줄이 끝난 뒤

## 정해 둔 자리에 첫 줄을 놓고 한 대 실릴 때까지 돌린 판과 그 안내
func _lined(anomalies := false) -> Array:
	var sim := new_sim(anomalies)
	var guide := Guide.new()
	sim.place(&"winder", at(6, 7), E)
	sim.place(&"assembler", at(9, 5), S)
	for line: Array in [[at(1, 3), at(5, 3)], [at(1, 8), at(5, 8)], [at(8, 3), at(9, 3), at(9, 4)], [at(8, 8), at(10, 8), at(10, 7)],
			[at(9, 7), at(9, 10), at(17, 10)], [at(19, 10), at(19, 6)]]:
		_drag(sim, Guide._straight(line))
	sim.place(&"tester", at(18, 10), E)
	_live(sim, guide, 3000, func() -> bool: return guide.done)
	ok(guide.done and not guide.is_first_line(), "첫 인터폰이 실림")
	return [sim, guide]


## 게임처럼 0.2초마다 안내를 부르며 돌린다. 그동안 한 말을 돌려준다.
func _live(sim: Sim, guide: Guide, ticks: int, until := func() -> bool: return false) -> Array[String]:
	var said: Array[String] = []
	for i in ticks:
		sim.step()
		guide.on_events(sim.take_events())
		if sim.tick % 4 == 0:
			guide.look(sim)
			if guide.text != "" and not said.has(guide.text):
				said.append(guide.text)
		if until.call():
			break
	return said


## 첫 출하 뒤에 줄이 끊겨도 어디가 끊겼는지 짚어 주고, 이으면 그만둔다.
func test_cut_line_is_pointed_at() -> void:
	for broken: Array in [[at(13, 10), &"belt"], [at(18, 10), &"tester"], [at(3, 3), &"belt"]]:
		var pair := _lined()
		var sim: Sim = pair[0]
		var guide: Guide = pair[1]
		var b := sim.building_at(broken[0])
		var facing := b.dir
		sim.remove_at(broken[0])
		_live(sim, guide, 900, func() -> bool: return guide.text != "")
		ok(guide.text != "" and (not guide.marks.is_empty() or guide.tool != &""), "%s 치운 뒤: %s" % [broken[0], guide.text])
		ok(not guide.is_first_line() and guide.step == "", "첫 줄 걸음 번호는 다시 안 붙는다")
		sim.place(broken[1], broken[0], facing)
		_live(sim, guide, 900)
		eq(guide._is_cut_off(sim), false, "이으면 끊겼다고 안 한다")


## 폐기구가 멀쩡한 인터폰을 먹으면 그 폐기구를 짚는다.
func test_spilled_phones_are_told() -> void:
	var pair := _lined()
	var sim: Sim = pair[0]
	var guide: Guide = pair[1]
	sim.remove_at(at(14, 10))
	sim.place(&"trash", at(14, 10), E)
	var said := _live(sim, guide, 1200)
	ok(said.any(func(t: String) -> bool: return t.begins_with("멀쩡한 인터폰이 버려지고")), "한 말 %s" % [said])
	_live(sim, guide, 400, func() -> bool: return guide.text.begins_with("멀쩡한"))
	eq(guide.marks[0].cell if not guide.marks.is_empty() else null, at(14, 10), "그 폐기구를 가리킨다")


## 벨트가 한 칸 빗나가면 안 닿았다고 말한다.
func test_missed_ends_are_told() -> void:
	var sim := new_sim()
	_drag(sim, Guide._straight([at(1, 3), at(4, 3)]))
	var guide := Guide.new()
	guide.look(sim)
	ok(guide.text.contains("안 갔어요") or guide.text.contains("안 닿았어요"), "사출기 앞에서 끊김: " + guide.text)
	sim = new_sim()
	_drag(sim, Guide._straight([at(1, 4), at(5, 4)]))
	guide = Guide.new()
	guide.look(sim)
	ok(guide.text.contains("안 닿았어요"), "한 칸 아래로 끈 줄: " + guide.text)


## 이상한 것이 안 지나는 데 놓은 판별기를 가르쳐도 끝났다고 하지 않고, 지나는 벨트를 짚어 준다.
func test_filter_off_the_way() -> void:
	var pair := _lined(true)
	var sim: Sim = pair[0]
	var guide: Guide = pair[1]
	give(sim, &"filter", 2)
	guide._odd_heard = true
	put(sim, &"belt", 13, 6, E)
	put(sim, &"filter", 14, 6, E).taught = Sim.TALK
	guide.look(sim)
	ok(guide.text.begins_with("여기로는"), "말: " + guide.text)
	eq(guide.marks.size(), 2, "판별기와 옮길 자리를 짚는다")
	eq(guide._lesson_done, false, "아직 안 끝났다")
	var spot: Vector2i = guide.marks[-1].cell
	sim.remove_at(at(14, 6))
	sim.remove_at(spot)
	put(sim, &"filter", spot.x, spot.y, E).taught = Sim.TALK
	guide.look(sim)
	ok(not guide.text.begins_with("여기로는"), "옮기면 다음 말: " + guide.text)


## 눈금 귀띔은 이상한 말을 들은 뒤에, 뒷문 귀띔은 가르친 뒤에 나온다.
func test_tips_wait_their_turn() -> void:
	var pair := _lined(true)
	var sim: Sim = pair[0]
	var guide: Guide = pair[1]
	guide._grown = true
	sim._gauge_up(sim.building_at(at(9, 5)))
	guide.on_events([{"type": &"back_opened"}] as Array[Dictionary])
	var said := _live(sim, guide, 200)
	ok(not said.any(func(t: String) -> bool: return t.contains("세 번 삼키면") or t.contains("뒷문")), "듣기 전에는 말하지 않는다 %s" % [said])
	guide._odd_heard = true
	guide._lesson_done = true
	put_filter_and_trash(sim)
	said = _live(sim, guide, 600)
	ok(said.any(func(t: String) -> bool: return t.contains("세 번 삼키면")), "들은 뒤에 말한다 %s" % [said])
	ok(said.any(func(t: String) -> bool: return t.begins_with("폐기구를 치우고") and t.contains("기계 한 대")), "가르친 뒤에 뒷문을 말한다 %s" % [said])


## 야근을 시작하면 구석에서 저 혼자 도는 조립기를 가리킨다. 시키는 대로 시험대를 놓고 길을 그으면 그 조립기가 만든 것이 트럭에 실린다.
func test_corner_is_led_to_the_gate() -> void:
	var sim: Sim = Scenario.load_state("res://tools/scenarios/truck9.save.json")
	if not ok(sim != null, "truck9를 읽음"):
		return
	var from := sim.tick
	var player := scenario("night_good")
	player.commands = player.commands.filter(func(c: Dictionary) -> bool: return int(c.tick) >= from)
	while sim.ending() == &"" and sim.tick < from + 3000:
		player.pump(sim)
		sim.step()
	eq(sim.start_overtime().ok, true, "야근")
	var guide := Guide.new()
	guide.done = true
	guide.on_events(sim.take_events())
	var corner: Sim.Building = sim.buildings.get(guide._corner)
	if not ok(corner != null and corner.taint >= sim._taint_limit, "구석에 물든 조립기가 있다"):
		return
	guide.look(sim)
	eq([guide.tool, guide.marks[0].cell if not guide.marks.is_empty() else null], [&"tester", sim.out_cell(corner)], "시험대부터: " + guide.text)
	ok(guide.hint.begins_with("구석의 조립기"), "무엇인지 먼저 말한다")
	ok(sim.place(&"tester", guide.marks[0].cell, guide.facing).ok, "시험대를 놓음")
	guide.look(sim)
	if not ok(guide.tool == &"belt" and not guide.route.is_empty(), "다음은 출하구까지 길: " + guide.text):
		return
	_drag_route(sim, guide)
	guide.look(sim)
	eq([guide._corner, guide.hint.begins_with("구석의")], [0, false], "이으면 그만 말한다: %s %s%s" % [guide.text, last_why, _map(sim)])
	while sim.truck.state == &"away":
		sim.step()
	while sim.truck.state == &"loading":
		sim.step()
	ok(sim.records.back().weird >= 15, "10번 트럭에 이상한 것이 %d대 실림" % sim.records.back().weird)
	eq(sim.records.back().loaded, 80, "안내대로만 이어도 10번 트럭은 다 찬다")


## 못 본 척하면 1분 뒤에 그만둔다. 치워도 그만둔다.
func test_corner_can_be_ignored() -> void:
	for remove: bool in [false, true]:
		var sim := new_sim(true)
		var id := sim._leave_in_corner(&"assembler")
		var guide := Guide.new()
		guide.done = true
		guide._shipped_at = 0
		guide.on_events([{"type": &"overtime_started", "index": 9, "quota": 80, "machine": id}] as Array[Dictionary])
		guide._lead_corner(sim)
		ok(guide.text != "", "가리킨다")
		var left := guide._corner_left
		for i in 5:  # 멈춰 두고 둘러보는 동안
			guide._lead_corner(sim)
		eq(guide._corner_left, left, "멈춰 있으면 시간이 가지 않는다")
		if remove:
			sim.remove_at(sim.buildings[id].cell)
			guide._wipe()
			guide._lead_corner(sim)
		else:
			for i in Guide.CORNER_FOR:
				sim.step()
				guide._wipe()
				guide._lead_corner(sim)
		eq([guide.text, guide._corner], ["", 0], "치웠을 때 %s" % remove)


func put_filter_and_trash(sim: Sim) -> void:
	give(sim, &"filter")
	sim.remove_at(at(14, 10))
	put(sim, &"filter", 14, 10, E).taught = Sim.TALK
	put(sim, &"trash", 14, 11, E)


## 7번 트럭이 떠나면 알갱이 줄에도 판별기를 두라고 하고, 가르치면 그만둔다.
func test_pellet_line_needs_a_filter() -> void:
	var pair := _lined(true)
	var sim: Sim = pair[0]
	var guide: Guide = pair[1]
	guide._grown = true
	guide._odd_heard = true
	guide._lesson_done = true
	put_filter_and_trash(sim)
	give(sim, &"filter")
	sim.truck.index = 7
	guide.look(sim)
	ok(guide.text.contains("알갱이에서도") and guide.tool == &"filter" and not guide.marks.is_empty(), "말: " + guide.text)
	var spot: Vector2i = guide.marks[0].cell
	eq(spot.y, 3, "알갱이 줄")
	sim.remove_at(spot)
	put(sim, &"filter", spot.x, spot.y, E)
	guide.look(sim)
	ok(guide.text.contains("등록"), "놓으면 등록하라고 한다: " + guide.text)
	sim.building_at(spot).taught = Sim.TALK
	guide.look(sim)
	guide.look(sim)
	ok(guide._guarded and not guide.text.contains("판별기"), "가르치면 끝: '%s'" % guide.text)


## 도구를 안 쥐었을 때의 말은 까닭을 지우지 않고 번호만 끼워 넣는다.
func test_advice_keeps_its_reason() -> void:
	const Words := preload("res://src/ui/words.gd")
	eq(Words.with_tool("사출기를 여기에 놓으세요", &"molder"), "4번 사출기를 골라 여기에 놓으세요", "놓기")
	eq(Words.with_tool("다음 차는 한 대로 빠듯해요. 조립기를 여기에 놓으세요", &"assembler"), "다음 차는 한 대로 빠듯해요. 6번 조립기를 골라 여기에 놓으세요", "까닭이 앞에")
	eq(Words.with_tool("시험대에서 출하구까지 이으세요", &"belt"), "1번 벨트를 고르고 시험대에서 출하구까지 이으세요", "이름이 없으면")


## 손을 놓고 구경하던 사람에게도 새 기계를 받은 때와 3번 트럭이 온 때는 다시 짚어 준다.
func test_wakes_when_there_is_news() -> void:
	var sim := new_sim()
	var log: Array[String] = []
	eq(_follow(sim, {}, log), "", "첫 줄")
	give(sim, &"assembler")
	var guide := Guide.new()
	guide.done = true
	sim.truck.index = 2
	for i in Guide.QUIET + 1:
		guide.look(sim)
	eq(guide.text, "", "40초 뒤에는 접는다")
	guide.on_events([{"type": &"truck_arrived", "index": 2, "quota": 24}] as Array[Dictionary])
	guide.look(sim)
	ok(guide.tool == &"assembler" and guide.text.contains("이번 차는"), "다시 편다: " + guide.text)


## 다 깐 줄에서 기계만 치웠으면 벨트가 기다리는 제자리를 권한다.
func test_missing_machine_goes_back_home() -> void:
	for at_cell: Vector2i in [at(6, 2), at(6, 7), at(9, 5)]:
		var sim := new_sim()
		var log: Array[String] = []
		eq(_follow(sim, {}, log), "", "첫 줄")
		var guide := Guide.new()
		guide.done = true
		var gone := sim.building_at(at_cell)
		var before := [gone.type, gone.cell, gone.dir]
		sim.remove_at(at_cell)
		eq([before[0], guide._spot(sim, before[0])], [before[0], [before[1], before[2]]], "제자리")
