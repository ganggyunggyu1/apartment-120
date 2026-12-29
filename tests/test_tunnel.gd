extends "res://tests/kit.gd"
## 지하 벨트


func _empty() -> Sim:
	var data := balance()
	data["fixed"] = []
	data["start_buildings"] = []
	return Sim.new(data, 1994, true)


func _tunnel(sim: Sim, x: int, y: int, dir: int, reach: int) -> void:
	var r := sim.place(&"tunnel", at(x, y), dir, reach)
	ok(r.ok, "지하 벨트 (%d,%d): %s" % [x, y, r.reason])


## 네 방향, 길이 2~5칸. 벨트로만 이은 줄과 걸리는 시간이 같다.
func test_same_time_as_belt() -> void:
	for dir in 4:
		for reach: int in [2, 3, 4, 5]:
			var times := []
			for deep: bool in [false, true]:
				var sim := _empty()
				var d: Vector2i = Sim.DIRS[dir]
				var from := at(10, 6) - d * 3
				put(sim, &"belt", from.x, from.y, dir)
				var a := from + d
				if deep:
					_tunnel(sim, a.x, a.y, dir, reach)
				else:
					for i in reach + 1:
						put(sim, &"belt", a.x + d.x * i, a.y + d.y * i, dir)
				var end := a + d * (reach + 1)
				if end.x < 0 or end.y < 0 or end.x >= 20 or end.y >= 12:
					continue
				put(sim, &"trash", end.x, end.y, dir)
				feed(sim, from, (dir + 2) & 3, P.CASE)
				while sim.items.size() > 0 and sim.tick < 500:
					var it: Sim.Item = sim.items.values()[0]
					var before := sim.item_point(it)
					sim.step()
					if sim.items.size() > 0:
						ok((sim.item_point(it) - before).length_squared() <= 1, "한 틱에 1단위")
				balanced(sim)
				times.append(sim.tick)
			if times.size() == 2:
				eq(times[1], times[0], "방향 %d 길이 %d" % [dir, reach])


## 꽉 찬 두 줄이 엇갈려도 서로 안 느려진다. 지하끼리 엇갈려도 같다.
func test_crossing_keeps_both_full() -> void:
	for both: bool in [false, true]:
		var sim := _empty()
		belts(sim, [at(2, 6), at(7, 6)], E)
		_tunnel(sim, 8, 6, E, 4)
		belts(sim, [at(13, 6), at(15, 6)], E)
		put(sim, &"trash", 16, 6, E)
		if both:
			belts(sim, [at(10, 1), at(10, 3)], S)
			_tunnel(sim, 10, 4, S, 4)
			belts(sim, [at(10, 9), at(10, 10)], S)
		else:
			belts(sim, [at(10, 1), at(10, 10)], S)
		put(sim, &"trash", 10, 11, S)
		var got := [0, 0]
		for i in 1200:
			feed(sim, at(2, 6), W, P.CASE)
			feed(sim, at(10, 1), N, P.SPEAKER)
			var a := sim._trashed.duplicate()
			sim.step()
			if i >= 400:
				got[0] += sim._trashed[P.CASE] - a[P.CASE]
				got[1] += sim._trashed[P.SPEAKER] - a[P.SPEAKER]
		balanced(sim)
		eq(got, [160, 160], "40초 동안 두 줄 모두 1초에 4개 (%s)" % both)


## 출구로는 못 들어가고, 입구는 뒤와 양옆에서 받는다. 사이 칸은 비어 있다.
func test_sides() -> void:
	var sim := _empty()
	_tunnel(sim, 5, 5, E, 3)
	for x: int in [6, 7]:
		ok(sim.can_place(&"belt", at(x, 5), E).ok, "사이 칸 %d은 비어 있음" % x)
	ok(sim.building_at(at(8, 5)) == sim.building_at(at(5, 5)), "입구와 출구는 하나")
	put(sim, &"belt", 8, 4, S)
	put(sim, &"belt", 7, 5, E)
	put(sim, &"belt", 5, 4, S)
	feed(sim, at(8, 4), N, P.CASE)
	feed(sim, at(7, 5), W, P.CASE)
	feed(sim, at(5, 4), N, P.WIRE)
	run(sim, 60)
	eq(sim.status(sim.building_at(at(8, 4))).reason, "지하 벨트 출구예요", "출구 옆에서")
	eq(sim.status(sim.building_at(at(7, 5))).reason, "지하 벨트 출구예요", "출구 뒤에서")
	eq(sim.building_at(at(5, 5)).lane.size(), 1, "입구는 옆에서 받음")
	for reach: int in [0, 1, 6]:
		ok(not sim.place(&"tunnel", at(1, 1), E, reach).ok, "길이 %d는 안 됨" % reach)
	ok(not sim.place(&"tunnel", at(17, 1), E, 4).ok, "출구가 바닥 밖")
	ok(sim.remove_at(at(8, 5)).ok and sim.building_at(at(5, 5)) == null, "출구를 치우면 둘 다 치워짐")
	ok(sim.undo().ok and sim.building_at(at(8, 5)) != null, "되돌리면 둘 다 돌아옴")
	balanced(sim)


## 거꾸로 가는 인터폰. 지하에서 돌아서 들어간 구멍으로 나오고, 지하를 지나 돌아선 것도 지하로 되돌아간다.
func test_reverse_in_tunnel() -> void:
	for reach: int in [2, 3, 4, 5]:
		for lead: int in [0, 1, 2]:
			var sim := _empty()
			give(sim, &"assembler")
			var asm := put(sim, &"assembler", 1, 4, E)
			for i in lead:
				put(sim, &"belt", 3 + i, 5, E)
			_tunnel(sim, 3 + lead, 5, E, reach)
			belts(sim, [at(4 + lead + reach, 5), at(18, 5)], E)
			var it := feed(sim, at(3, 5), W, P.PHONE, Sim.REVERSE)
			var turned_at := -1
			var seen := {}
			while sim.items.size() > 0 and sim.tick < 400:
				var before := sim.item_point(it)
				sim.step()
				balanced(sim)
				for e in only(sim.take_events(), &"reversed"):
					turned_at = sim.tick
				if sim.items.size() > 0:
					var gone := (sim.item_point(it) - before).length()
					ok(gone <= 1.0, "한 틱에 1단위 (%s)" % gone)
				seen[sim.item_point(it)] = true
			eq(turned_at, 40, "길이 %d, 앞 %d칸: 40단위 뒤에 돌아섬" % [reach, lead])
			eq([asm.taint, sim._swallowed[P.PHONE]], [1, 1], "조립기에 닿아 눈금 1칸")


func test_reverse_when_tunnel_removed() -> void:
	var sim := _empty()
	give(sim, &"assembler")
	var asm := put(sim, &"assembler", 1, 4, E)
	put(sim, &"belt", 3, 5, E)
	_tunnel(sim, 4, 5, E, 2)
	belts(sim, [at(7, 5), at(12, 5)], E)
	feed(sim, at(3, 5), W, P.PHONE, Sim.REVERSE)
	run(sim, 45)
	ok(sim.remove_at(at(4, 5)).ok, "지하 벨트를 치움")
	run(sim, 200)
	eq([asm.taint, sim._trashed[P.PHONE], sim.items.size()], [0, 1, 0], "길이 없으면 바닥에 떨어짐")


func test_move_and_plan() -> void:
	var sim := _empty()
	sim.inventory[&"assembler"] = [0] as Array[int]
	var asm := put(sim, &"assembler", 1, 4, E)
	asm.taint = 2
	belts(sim, [at(3, 5), at(5, 5)], E)
	_tunnel(sim, 6, 5, E, 2)
	feed(sim, at(1, 4), W, P.CASE)
	feed(sim, at(3, 5), W, P.PHONE)
	sim.step()
	var cells: Array[Vector2i] = [at(1, 4), at(3, 5), at(4, 5), at(5, 5), at(6, 5)]
	ok(not sim.move(cells, at(-2, 0)).ok, "바닥 밖")
	ok(sim.move(cells, at(1, 3)).ok, "한 묶음을 옮김(자기 자리와 겹쳐도)")
	eq([asm.cell, asm.taint, sim._stock_of(asm, P.CASE)], [at(2, 7), 2, 1], "눈금과 재료를 지님")
	ok(sim.building_at(at(9, 8)) != null and sim.building_at(at(9, 8)).reach == 2, "지하 벨트도 옮겨짐")
	eq(sim._trashed[P.PHONE], 1, "벨트 위 물건은 버림")
	balanced(sim)
	ok(sim.undo().ok, "되돌림")
	eq([asm.cell, asm.taint], [at(1, 4), 2], "제자리")
	# 자리 잡아 두기
	sim.place(&"assembler", at(10, 0), E)
	ok(sim.plan(&"assembler", at(12, 0), S).ok and sim.plan(&"assembler", at(15, 0), S).ok, "자리 둘을 잡음")
	ok(sim.place(&"belt", at(15, 0), E).ok, "잡아 둔 자리에 다른 것을 놓을 수 있음")
	sim._stock_add(&"assembler", 0, 0)
	sim._fill_plans()
	eq([sim.building_at(at(13, 1)).type, sim.plans.size(), (sim.inventory[&"assembler"] as Array).size()], [&"assembler", 0, 0], "들어오자마자 놓이고, 막힌 자리는 사라짐")
	balanced(sim)


## 되돌아가는 동안 지나온 자리의 길이 바뀌면, 모르는 길로 들어가지 않고 떨어진다.
func test_reverse_when_path_is_replaced() -> void:
	for how: String in ["그대로", "더 긴 지하", "벨트 하나", "돌린 지하"]:
		var sim := _empty()
		give(sim, &"assembler")
		var asm := put(sim, &"assembler", 1, 4, E)
		_tunnel(sim, 3, 5, E, 2)
		belts(sim, [at(6, 5), at(14, 5)], E)
		var it := feed(sim, at(3, 5), W, P.PHONE, Sim.REVERSE)
		while not it.reversing and sim.tick < 200:
			run(sim, 1)
		eq([it.reversing, it.cell.x > 5], [true, true], "%s: 지하를 지난 뒤 돌아섬" % how)
		if how != "그대로":
			ok(sim.remove_at(at(5, 5)).ok, "지하를 치움")
			match how:
				"더 긴 지하":
					eq(it.cell, at(7, 5), "아직 여섯째 칸에 안 들어감")
					ok(sim.remove_at(at(6, 5)).ok, "벨트도 치움")
					_tunnel(sim, 3, 5, E, 3)
				"벨트 하나":
					put(sim, &"belt", 3, 5, E)
				"돌린 지하":
					_tunnel(sim, 3, 5, S, 2)
		run(sim, 300)
		var book := sim.ledger()
		eq([asm.taint, book.swallowed[P.PHONE], book.trashed[P.PHONE]], [1, 1, 0] if how == "그대로" else [0, 0, 1], how)


## 지하 출구와 벨트가 마주 보면 둘이 겹치지 않게 떨어져 선다.
func test_tunnel_exit_faces_belt() -> void:
	for dir in 4:
		var sim := _empty()
		var d: Vector2i = Sim.DIRS[dir]
		var from := at(9, 5)
		_tunnel(sim, from.x, from.y, dir, 3)
		var facing: Vector2i = from + d * 4
		put(sim, &"belt", facing.x, facing.y, (dir + 2) & 3)
		for i in 400:
			feed(sim, from, (dir + 2) & 3, P.CASE)
			feed(sim, facing, dir, P.SPEAKER)
			run(sim, 1)
		var points: Array = sim.items.values().map(func(it: Sim.Item) -> Vector2i: return sim.item_point(it))
		var least := 99
		for i in points.size():
			for j in i:
				var gap: Vector2i = (points[i] - points[j]).abs()
				least = mini(least, gap.x + gap.y)
		ok(least >= Sim.GAP, "방향 %d: 가장 가까운 둘 사이가 %d" % [dir, least])
		eq(sim.status(sim.building_at(from)).state, &"blocked", "막혔다고 말함")


const BeltPath := preload("res://src/ui/belt_path.gd")

func _pull(sim: Sim, corners: Array, deep := false) -> Array[Dictionary]:
	var path := BeltPath.new(corners[0])
	for c: Vector2i in corners.slice(1):
		path.move_to(Vector2(c))
	var steps := path.plan(sim, E, false, deep)
	for s in steps:
		match s.act:
			BeltPath.PLACE:
				ok(sim.place(&"belt", s.cell, s.dir).ok, "벨트")
			BeltPath.ROTATE:
				ok(sim.rotate_at(s.cell, s.dir).ok, "돌림")
			BeltPath.DIVE:
				if s.over:
					ok(sim.remove_at(s.cell).ok, "있던 벨트를 치움")
				ok(sim.place(&"tunnel", s.cell, s.dir, s.reach).ok, "지하")
	return steps


func _acts(steps: Array[Dictionary]) -> String:
	return " ".join(steps.map(func(s: Dictionary) -> String: return {"place": "놓", "rotate": "돌", "keep": "둠", "dive": "지%d" % s.get("reach", 0)}[String(s.act)]))


func test_drag_dives_by_itself() -> void:
	# 한 줄, 붙은 두 줄, 네 줄을 가로지르기
	for wide: int in [1, 2, 4, 5]:
		var sim := _empty()
		for i in wide:
			belts(sim, [at(2, 3 + i), at(12, 3 + i)], E)
		var steps := _pull(sim, [at(7, 1), at(7, 10)])
		if wide <= 4:
			eq(_acts(steps).count("지"), 1, "%d줄: 지하 한 번" % wide)
			eq(_acts(steps).count("돌"), 0, "%d줄: 있던 줄은 그대로" % wide)
			put(sim, &"trash", 7, 11, S)
			feed(sim, at(7, 1), N, P.CASE)
			run(sim, 120)
			eq(sim._trashed[P.CASE], 1, "%d줄 밑을 지나 도착" % wide)
		else:
			eq(_acts(steps).count("지"), 0, "다섯 줄은 못 건넘")
	# 있던 줄 끝에서 이어 끌면 그 끝 벨트가 입구가 된다
	var sim := _empty()
	belts(sim, [at(2, 5), at(6, 5)], E)
	belts(sim, [at(7, 1), at(7, 10)], S)
	eq(_acts(_pull(sim, [at(6, 5), at(12, 5)])), "지2 놓 놓 놓 놓", "끝 벨트를 지하 입구로")
	put(sim, &"trash", 13, 5, E)
	feed(sim, at(2, 5), W, P.CASE)
	run(sim, 160)
	eq(sim._trashed[P.CASE], 1, "이어진 줄로 도착")
	# 가로지르지 않고 옆구리에 붙이면 예전처럼 합쳐진다
	sim = _empty()
	belts(sim, [at(2, 5), at(12, 5)], E)
	eq(_acts(_pull(sim, [at(6, 1), at(6, 5)])).count("지"), 0, "끝이 벨트 위면 합치기")
	# 기계 밑은 Shift를 눌러야 간다
	sim = _empty()
	give(sim, &"assembler")
	put(sim, &"assembler", 6, 4, E)
	eq(_acts(_pull(sim, [at(3, 5), at(10, 5)], true)), "놓 놓 지3 놓 놓", "Shift로 기계 밑")
	# 지하끼리도 엇갈린다
	eq(_acts(_pull(sim, [at(5, 2), at(5, 9)])).count("지"), 1, "지하 입구를 가로지름")


## 아무렇게나 놓고 치우고 옮겨도 개수가 맞고, 기록을 다시 돌리면 같다.
func test_random_with_tunnels() -> void:
	for seed_value: int in [1, 2]:
		var data: Dictionary = Scenario.load_balance("res://data/night1.json").duplicate(true)
		data["start_inventory"] = {"molder": 2, "winder": 3, "assembler": 4, "tester": 2, "filter": 4}
		for key: String in data["anomalies"]:
			data["anomalies"][key]["one_in"] = 3
			data["anomalies"][key]["from_truck"] = 1
		data["anomalies"]["reverse"]["one_in"] = 2
		data["back_door"]["from_truck"] = 1
		for t: Dictionary in data["trucks"]:
			t["limit"] = 600
		var sim := Sim.new(data, seed_value, true)
		belts(sim, [at(1, 3), at(5, 3)], E)
		belts(sim, [at(1, 8), at(5, 8)], E)
		put(sim, &"winder", 6, 7, E)
		put(sim, &"assembler", 9, 5, S)
		belts(sim, [at(8, 3), at(9, 3), at(9, 4)], S)
		belts(sim, [at(8, 8), at(10, 8), at(10, 7)], N)
		_tunnel(sim, 9, 7, S, 2)
		belts(sim, [at(9, 10), at(17, 10)], E)
		put(sim, &"tester", 18, 10, E)
		belts(sim, [at(19, 10), at(19, 6)], N)
		run(sim, 500)
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value
		var done := {}
		for i in 700:
			var c := at(rng.randi_range(0, 19), rng.randi_range(0, 11))
			var r := {}
			var what: String = ["tunnel", "belt", "move", "move", "remove", "plan", "undo", "splitter", "rotate", "tunnel"][rng.randi_range(0, 9)]
			match what:
				"tunnel":
					r = sim.place(&"tunnel", c, rng.randi_range(0, 3), rng.randi_range(2, 5))
				"belt", "splitter":
					r = sim.place(StringName(what), c, rng.randi_range(0, 3))
				"move":
					var cells: Array[Vector2i] = []
					for k in rng.randi_range(1, 4):
						cells.append(c + at(k, 0))
					r = sim.move(cells, at(rng.randi_range(-3, 3), rng.randi_range(-3, 3)))
				"remove":
					r = sim.remove_at(c) if rng.randi_range(0, 3) == 0 else {"ok": false}
				"plan":
					r = sim.plan(&"assembler", c, rng.randi_range(0, 3))
				"undo":
					r = sim.undo()
				"rotate":
					r = sim.rotate_at(c, rng.randi_range(0, 3))
			done[what] = done.get(what, 0) + int(r.ok)
			if sim.pending_choice:
				sim.choose_reward(&"assembler")
			run(sim, 3)
			for at_ in sim._grid.size():
				var b: Sim.Building = sim._grid[at_]
				if b != null and not sim.cells_of(b).has(at(at_ % 20, at_ / 20)):
					ok(false, "칸 표가 어긋남 %s" % b.type)
			if not fails.is_empty():
				return
		var again := Sim.new(data, seed_value, true)
		var player := Scenario.new()
		player.commands = JSON.parse_string(Scenario.to_text(sim.command_log))
		while again.tick < sim.tick:
			player.pump(again)
			again.step()
		player.pump(again)
		ok(snapshot(sim) == snapshot(again), "시드 %d: 기록을 다시 돌리면 같음(거절 %s)" % [seed_value, player.refused.slice(0, 2)])
		notes.append("시드 %d: 성공 %s, 돌아섬 되삼킴 %d, 뒷문 %d" % [seed_value, done, sim._swallowed[4], sim.back.total])
