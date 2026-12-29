extends "res://tests/kit.gd"
## 상자로 고른 것을 한꺼번에 다루기, 복사와 붙이기, 자리 잡기, 다시 하기


func _empty() -> Sim:
	var data := balance()
	data["start_buildings"] = []
	return Sim.new(data, 1994, false)


func _box(x: int, y: int, w: int, h: int) -> Rect2i:
	return Rect2i(x, y, w, h)


## 조립기 한 대와 거기 붙는 벨트. 케이스는 (x, y)로, 스피커는 (x+2, y+4)로 들어가고 인터폰은 (x, y+6)의 폐기구로 간다.
func _cell_block(sim: Sim, x: int, y: int) -> void:
	belts(sim, [at(x, y), at(x, y + 1)], S)
	put(sim, &"assembler", x, y + 2, S)
	belts(sim, [at(x + 2, y + 4), at(x + 1, y + 4)], N)
	ok(sim.place(&"tunnel", at(x, y + 4), S, 2).ok, "지하 벨트")
	put(sim, &"trash", x, y + 7, S)


## 두 입구에 재료를 끊임없이 대며 ticks 동안 만든 인터폰 수
func _rate(sim: Sim, mouths: Array, ticks: int) -> Array:
	var made := {}
	for i in ticks:
		for m: Array in mouths:
			feed(sim, m[0], m[1], m[2])
		sim.step()
		if i % 50 == 0:
			balanced(sim)
	for e in only(sim.take_events(), &"made"):
		made[e.id] = made.get(e.id, 0) + 1
	var out := made.values()
	out.sort()
	return out


func test_box_and_remove_many() -> void:
	var sim := _empty()
	give(sim, &"assembler")
	put(sim, &"assembler", 5, 4, E)
	belts(sim, [at(8, 4), at(11, 4)], E)
	ok(sim.place(&"tunnel", at(8, 6), E, 3).ok, "지하")
	ok(sim.plan(&"molder", at(12, 7), E).ok, "자리")
	eq(sim.cells_in(_box(0, 0, 5, 12)), [] as Array[Vector2i], "투입구는 안 잡힘")
	var some := sim.cells_in(_box(6, 5, 3, 2))
	eq([some.has(at(5, 4)), some.has(at(11, 6)), some.has(at(8, 4)), some.size()], [true, true, false, 6], "조금만 걸쳐도 통째로")
	var before := snapshot(sim, false)
	var depth := sim.undo_depth()
	var all := sim.cells_in(_box(0, 0, 20, 12))
	eq(sim.remove_many(all), {"ok": true, "reason": "", "count": 7}, "기계 하나, 벨트 넷, 지하 하나, 자리 하나")
	eq([sim.buildings.size(), sim.plans.size()], [4, 0], "고정물 넷만 남음")
	eq(sim.remove_many(all), {"ok": false, "reason": "치울 게 없어요"}, "더 치울 게 없음")
	eq(sim.undo_to(depth).count, 7, "한 번에 되돌림")
	eq(snapshot(sim, false), before, "그대로 돌아옴")


func test_copy_and_turn_clip() -> void:
	var sim := _empty()
	give(sim, &"assembler", 2)
	give(sim, &"filter", 1)
	_cell_block(sim, 4, 2)
	put(sim, &"filter", 7, 3, E)
	ok(sim.flip_filter(at(7, 3)).ok, "뒤집기")
	ok(sim.plan(&"tester", at(7, 5), W).ok, "자리")
	var clip := sim.copy(sim.cells_in(_box(4, 2, 4, 8)))
	eq(clip.size(), 9, "아홉 개를 베낌")
	eq(Sim.clip_size(clip), at(4, 8), "가로 넷, 세로 여덟")
	eq(clip.filter(func(c: Dictionary) -> bool: return c.type == &"filter").map(func(c: Dictionary) -> Array: return [c.cell, c.flipped]), [[at(3, 1), true]], "뒤집힌 것도 따라감")
	eq(clip.filter(func(c: Dictionary) -> bool: return c.type == &"tester").size(), 1, "잡아 둔 자리도 따라감")
	eq(Sim.clip_size(Sim.turn_clip(clip)), at(8, 4), "돌리면 가로세로가 바뀜")
	var turned := clip
	for i in 4:
		turned = Sim.turn_clip(turned)
	eq(turned, clip, "네 번 돌리면 처음 그대로")
	eq(sim.copy([at(0, 3), at(19, 5)] as Array[Vector2i]), [] as Array[Dictionary], "고정물은 안 베껴짐")


## 붙인 줄은 어느 쪽으로 돌려 붙여도 원래 줄과 똑같이 만든다.
func test_pasted_line_makes_the_same() -> void:
	for quarter in 4:
		var sim := _empty()
		give(sim, &"assembler", 1)
		_cell_block(sim, 2, 1)
		var clip := sim.copy(sim.cells_in(_box(2, 1, 3, 8)))
		for i in quarter:
			clip = Sim.turn_clip(clip)
		var to := at(8, 1)
		var r := sim.paste(clip, to)
		eq([r.ok, r.placed, r.planned, r.reason], [true, clip.size(), 0, ""], "%d번 돌려 붙이기" % quarter)
		# 돌린 뒤의 입구 두 칸과, 물건이 들어오는 변
		var size := Vector2i(3, 8)
		var a := at(0, 0)
		var b := at(2, 4)
		for i in quarter:
			a = Vector2i(size.y - 1 - a.y, a.x)
			b = Vector2i(size.y - 1 - b.y, b.x)
			size = Vector2i(size.y, size.x)
		var mouths := [[at(2, 1), N, P.CASE], [at(4, 5), E, P.SPEAKER], [to + a, (N + quarter) & 3, P.CASE], [to + b, (E + quarter) & 3, P.SPEAKER]]
		var made := _rate(sim, mouths, 2400)
		eq([made.size(), made[0] == made[-1], made[0] >= 14], [2, true, true], "%d번 돌린 줄도 같은 빠르기 %s" % [quarter, made])


func test_paste_with_too_few_machines() -> void:
	var sim := _empty()
	give(sim, &"assembler", 2)
	for x: int in [1, 4, 7]:
		put(sim, &"assembler", x, 1, E)
	give(sim, &"assembler", 1)
	var clip := sim.copy(sim.cells_in(_box(1, 1, 9, 2)))
	var can := sim.check_paste(clip, at(1, 5))
	eq([can.ok, can.short, can.ghosts.size()], [true, {&"assembler": 2}, 3], "세 대를 붙이는데 한 대뿐")
	ok(can.ghosts.all(func(g: Dictionary) -> bool: return g.ok and g.has_all(["type", "cell", "dir", "reach"])), "미리보기")
	eq(sim.plans.size(), 0, "물어보기만 해서는 안 바뀜")
	var r := sim.paste(clip, at(1, 5))
	eq([r.ok, r.placed, r.planned, r.reason], [true, 1, 2, "조립기 2대가 모자라요. 자리만 잡아 둘게요"], "한 대는 놓고 두 대는 자리")
	sim.take_events()
	sim._give_reward({"items": {"assembler": 1}, "choices": 0})
	eq([sim.plans.size(), sim.building_at(at(4, 5)) != null, sim.inventory[&"assembler"]], [1, true, []], "들어오자마자 잡은 차례대로 놓임")
	eq(only(sim.take_events(), &"placed").size(), 1, "놓인 이벤트")
	eq(sim.undo_to(3).count, 3, "붙이기를 한 번에 되돌림")
	eq([sim.plans.size(), (sim.inventory[&"assembler"] as Array).size(), sim.building_at(at(4, 5))], [0, 2, null], "자리는 지워지고 놓인 기계는 보관함으로")
	eq(Sim.short_words({&"winder": 1, &"filter": 2}), "권선기 1대, 판별기 2대가 모자라요. 자리만 잡아 둘게요", "두 가지가 모자랄 때")


func test_paste_refuses_or_skips() -> void:
	var sim := _empty()
	belts(sim, [at(2, 1), at(5, 1)], E)
	var clip := sim.copy(sim.cells_in(_box(2, 1, 4, 1)))
	put(sim, &"trash", 4, 3, E)
	var before := snapshot(sim)
	var depth := sim.command_log.size()
	eq([sim.paste(clip, at(2, 3)).reason, sim.paste(clip, at(18, 3)).reason, sim.paste([] as Array[Dictionary], at(2, 3)).reason],
		["다른 게 놓여 있어요", "공장 밖이에요", "붙여 넣을 게 없어요"], "못 붙이는 까닭")
	eq(sim.check_paste(clip, at(2, 3)).ghosts.map(func(g: Dictionary) -> bool: return g.ok), [true, true, false, true], "막힌 칸만 표시")
	eq(sim.paste(clip, at(2, 1)).reason, "이미 똑같이 놓여 있어요", "제자리")
	eq([snapshot(sim) == before, sim.command_log.size()], [true, depth], "거절하면 아무것도 안 바뀜")
	# 겹쳐 붙이면 똑같은 칸은 넘어간다
	var r := sim.paste(clip, at(4, 1))
	eq([r.ok, r.placed], [true, 2], "두 칸은 이미 있어서 두 칸만")


func test_plans() -> void:
	var sim := _empty()
	eq(sim.plan(&"belt", at(3, 3), E).reason, "이건 바로 놓을 수 있어요", "벨트는 자리를 안 잡음")
	eq(sim.plan(&"gate", at(3, 3), E).ok, false, "고정물")
	ok(sim.plan(&"molder", at(3, 5), S).ok, "자리")
	eq(sim.plan(&"filter", at(4, 6), S).reason, "이미 자리를 잡아 뒀어요", "겹치는 자리")
	eq(sim.plan(&"molder", at(19, 5), S).reason, "공장 밖이에요", "바닥 밖")
	eq(sim.plan_at(at(4, 6)).type, &"molder", "네 칸 어디를 봐도")
	var with_plan := snapshot(sim, false)
	ok(sim.unplan(at(4, 6)).ok, "지우기")
	eq([sim.plans.size(), sim.unplan(at(4, 6)).ok], [0, false], "지워짐")
	eq(sim.undo().undone, &"unplan", "지운 것을 되돌림")
	eq(snapshot(sim, false), with_plan, "자리가 돌아옴")
	ok(sim.redo().ok and sim.plans.is_empty(), "다시 지움")
	sim.undo()
	# 자리 위에 다른 것을 놓으면 사라지고, 그것을 되돌리면 자리도 돌아온다
	put(sim, &"belt", 4, 5, E)
	eq(sim.plans.size(), 0, "다른 것이 놓이면 사라짐")
	ok(sim.undo().ok, "되돌림")
	eq(snapshot(sim, false), with_plan, "벨트는 가고 자리는 돌아옴")
	# 다 물든 기계는 저절로 안 놓인다
	give(sim, &"molder", 1, 3)
	sim._fill_plans()
	eq(sim.plans.size(), 1, "물든 것은 저절로 안 놓임")
	give(sim, &"molder", 1, 1)
	sim._fill_plans()
	eq([sim.plans.size(), sim.building_at(at(3, 5)).taint], [0, 1], "덜 물든 것은 놓임")
	# 뒤집힌 판별기 자리
	ok(sim.plan(&"filter", at(9, 9), E, true).ok, "뒤집힌 자리")
	give(sim, &"filter")
	sim._fill_plans()
	eq(sim.building_at(at(9, 9)).flipped, true, "뒤집힌 채 놓임")


func test_move_and_turn_group() -> void:
	var sim := _empty()
	give(sim, &"assembler", 1)
	_cell_block(sim, 6, 1)
	var asm := sim.building_at(at(6, 3))
	asm.taint = 2
	var cells := sim.cells_in(_box(6, 1, 3, 8))
	eq(cells.size(), 11, "열한 칸")
	var before := snapshot(sim, false)
	var with_door := cells.duplicate()
	with_door.append(at(19, 5))
	eq([sim.move(with_door, at(1, 0)).reason, sim.turn(with_door).reason], ["이건 옮길 수 없어요", "이건 옮길 수 없어요"], "출하구가 끼면")
	eq(sim.move(cells, at(0, 9)).reason, "공장 밖이에요", "바닥 밖")
	eq(sim.move([at(1, 1)] as Array[Vector2i], at(1, 0)).reason, "옮길 게 없어요", "빈칸")
	ok(sim.turn(cells).ok, "통째로 돌리기")
	eq([asm.dir, asm.taint], [W, 2], "눈금을 지니고 돎")
	var t: Array = sim.buildings.values().filter(func(b: Sim.Building) -> bool: return b.reach > 0)
	eq([t[0].dir, sim.cells_of(t[0]).size()], [W, 2], "지하 벨트도 돎")
	ok(sim.undo().ok, "되돌림")
	eq(snapshot(sim, false), before, "제자리로")
	ok(sim.redo().ok, "다시 함")
	for i in 3:
		ok(sim.turn(sim.cells_in(_box(0, 0, 19, 12)).filter(func(c: Vector2i) -> bool: return sim.building_at(c).type != &"source_pellet")).ok, "마저 돌리기")
	eq(snapshot(sim, false), before, "네 번 돌리면 제자리")
	var again := _empty()
	give(again, &"assembler", 1)
	for c: Dictionary in JSON.parse_string(Scenario.to_text(sim.command_log)):
		ok(again.run_command(c).ok, "다시 틀기 %s" % c.cmd)
	again.building_at(at(6, 3)).taint = 2
	eq(snapshot(again, false), before, "기록을 다시 틀어도 같음")


## 잡아 둔 자리도 고른 것과 같이 옮겨지고 돌아간다. 옮긴 뒤에 기계가 들어와도 되돌리기가 맞는다.
func test_plans_move_along() -> void:
	var sim := _empty()
	belts(sim, [at(2, 2), at(4, 2)], E)
	ok(sim.plan(&"molder", at(5, 1), E).ok and sim.plan(&"filter", at(5, 4), S, true).ok and sim.plan(&"molder", at(12, 8), E).ok, "자리 셋")
	var start := snapshot(sim, false)
	var cells := sim.cells_in(_box(2, 1, 5, 4))
	eq(sim.move(cells, at(6, 6)).reason, "이미 자리를 잡아 뒀어요", "다른 자리와 겹침")
	eq(sim.move(cells, at(0, 8)).reason, "공장 밖이에요", "자리가 바닥 밖으로 나감")
	eq(sim.move(cells, at(1, 3)), {"ok": true, "reason": "", "count": 5}, "벨트 셋과 자리 둘")
	eq([sim.plan_at(at(7, 5)).type, sim.plan_at(at(6, 7)).flipped, sim.plan_at(at(5, 1))], [&"molder", true, {}], "자리도 옮겨짐")
	ok(sim.turn(sim.cells_in(_box(3, 4, 5, 4))).ok, "같이 돌리기")
	eq(sim.plans.map(func(p: Dictionary) -> int: return p.dir), [S, W, E], "자리의 방향도 돎. 차례는 그대로")
	eq(sim.undo_to(3).ok, true, "둘 다 되돌림")
	eq(sim.redo_to(0).ok, true, "다시 함")
	sim.undo_to(6)
	eq(snapshot(sim, false), start, "옮기기 전으로")
	# 자리만 골라도 옮겨진다
	ok(sim.move([at(5, 1)] as Array[Vector2i], at(3, 0)).ok, "자리만 옮김")
	# 옮긴 자리에 기계가 들어온 뒤 되돌리면, 기계가 옮기기 전 자리로 갔다가 보관함으로 돌아간다
	give(sim, &"molder")
	sim._fill_plans()
	eq([sim.building_at(at(8, 1)).type, sim.plans.size()], [&"molder", 2], "옮긴 자리에 놓임")
	eq([sim.undo().undone, sim.building_at(at(5, 1)) != null, sim.building_at(at(8, 1))], [&"move", true, null], "옮기기를 되돌림")
	sim.undo_to(3)
	eq([sim.building_at(at(5, 1)), sim.inventory[&"molder"], sim.plans.size()], [null, [0], 0], "자리 잡기를 되돌리면 보관함으로")
	balanced(sim)


## 옮겼다 되돌리면, 위에 있던 물건 말고는 옮기기 전과 똑같다.
func test_move_then_undo() -> void:
	var sim := _empty()
	give(sim, &"assembler", 1)
	_cell_block(sim, 6, 1)
	_rate(sim, [[at(6, 1), N, P.CASE], [at(8, 5), E, P.SPEAKER]], 130)
	var asm := sim.building_at(at(6, 3))
	var inside := func() -> Array: return [asm.cell, asm.dir, asm.progress, asm.in_buf.keys(), sim._stock_of(asm, P.CASE), sim._stock_of(asm, P.SPEAKER), asm.out_item]
	var before: Array = inside.call()
	var floor_before := snapshot(sim, false)
	var on_belt := sim.items.size()
	var thrown: int = Array(sim._trashed).reduce(func(a: int, b: int) -> int: return a + b)
	ok(on_belt > 0, "벨트 위에 물건이 있음")
	ok(sim.move(sim.cells_in(_box(6, 1, 3, 8)), at(4, 2)).ok, "옮김")
	ok(sim.undo().ok, "되돌림")
	eq([inside.call() == before, snapshot(sim, false) == floor_before], [true, true], "기계 속까지 그대로")
	eq([sim.items.size(), Array(sim._trashed).reduce(func(a: int, b: int) -> int: return a + b) - thrown], [0, on_belt], "벨트 위 물건만 버려짐")
	balanced(sim)


func test_redo() -> void:
	var sim := _empty()
	give(sim, &"filter", 1)
	eq(sim.redo(), {"ok": false, "reason": "다시 실행할 게 없어요"}, "되돌린 적이 없음")
	var states: Array[String] = [snapshot(sim, false)]
	var steps: Array[Callable] = [
		sim.place.bind(&"belt", at(3, 6), E),
		sim.place.bind(&"filter", at(4, 6), E),
		sim.flip_filter.bind(at(4, 6)),
		sim.rotate_at.bind(at(4, 6), S),
		sim.place.bind(&"tunnel", at(8, 2), S, 4),
		sim.move.bind([at(3, 6), at(4, 6)] as Array[Vector2i], at(1, 1)),
		sim.plan.bind(&"molder", at(10, 6), S),
		sim.turn.bind([at(4, 7), at(5, 7)] as Array[Vector2i], 1),
		sim.unplan.bind(at(11, 7)),
		sim.remove_at.bind(at(8, 2)),
	]
	for step in steps:
		ok(step.call().ok, "명령 성공")
		states.append(snapshot(sim, false))
	eq(sim.undo_to(0).count, steps.size(), "전부 되돌림")
	eq([snapshot(sim, false), sim.redo_depth()], [states[0], steps.size()], "처음 상태")
	for i in steps.size():
		ok(sim.redo().ok, "%d번째 다시 하기" % (i + 1))
		# 새로 놓은 것은 번호가 새것이라 번호를 빼고 본다.
		eq(_shape(sim), _shape_of(states[i + 1]), "%d번째 뒤 바닥" % (i + 1))
	eq(sim.redo().ok, false, "더는 없음")
	sim.undo()
	put(sim, &"belt", 1, 1, E)
	eq([sim.redo_depth(), sim.redo().ok], [0, false], "되돌린 뒤 새로 놓으면 다시 할 것이 지워짐")
	# 여러 개를 한 번에
	var depth := sim.undo_depth()
	belts(sim, [at(2, 10), at(8, 10)], E)
	var left := sim.redo_depth()
	sim.undo_to(depth)
	eq([sim.redo_to(left).count, sim.building_at(at(8, 10)) != null, sim.undo_depth()], [7, true, depth + 7], "한 줄을 한 번에 다시")
	ok(not sim.command_log.any(func(c: Dictionary) -> bool: return c.cmd == "redo"), "기록에는 처음 했던 명령으로 남음")
	var again := _empty()
	give(again, &"filter", 1)
	eq(replay(sim, again, true), [] as Array[Dictionary], "다시 틀 때 거절 없음")
	eq(snapshot(again, false), snapshot(sim, false), "다시 틀어도 같은 바닥")


func _shape(sim: Sim) -> String:
	return _shape_of(snapshot(sim, false))


func _shape_of(text: String) -> String:
	var number := RegEx.create_from_string("\\[\\d+, &")
	return number.sub(text, "[&", true)


## 땅속에 있는 것은 손이 안 닿는다.
func test_grab_underground() -> void:
	var sim := _empty()
	ok(sim.place(&"tunnel", at(3, 5), E, 4).ok, "지하")
	var it := feed(sim, at(3, 5), W, P.CASE)
	run(sim, 9)
	ok(not sim._is_buried(it), "입구 칸에서는 보임")
	run(sim, 1)
	eq(sim.grab(it.id), {"ok": false, "reason": "땅속을 지나는 중이에요"}, "땅속")
	run(sim, 29)
	eq(sim.grab(it.id).ok, false, "끝까지 땅속")
	run(sim, 1)
	ok(sim.grab(it.id).ok, "출구로 나오면 집음")
	balanced(sim)
