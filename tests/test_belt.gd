extends "res://tests/kit.gd"


## 막힌 줄 끝에 물건을 채워 넣는다.
func _fill(sim: Sim, cell: Vector2i, side: int, ticks: int, kind := P.CASE, mask := 0) -> void:
	for i in ticks:
		feed(sim, cell, side, kind, mask)
		sim.step()
		balanced(sim)


func test_speed_and_first_pellet() -> void:
	var sim := new_sim()
	belts(sim, [at(1, 3), at(5, 3)], E)
	sim.step()
	eq(sim.items.size(), 1, "벨트를 잇자마자 첫 알갱이")
	var it: Sim.Item = sim.items.values()[0]
	eq([it.cell, it.pos], [at(1, 3), 0], "첫 자리")
	run(sim, 20)
	eq([it.cell, it.pos], [at(3, 3), 0], "1초에 2칸")
	eq(sim.items.size(), 2, "1초에 1봉지")
	run(sim, 29)
	var molder := sim.building_at(at(6, 3))
	eq(sim._stock_of(molder, P.PELLET), 0, "49단위까지는 벨트 위")
	run(sim, 1)
	eq(sim._stock_of(molder, P.PELLET), 1, "50단위 뒤 사출기에 들어감")


func test_no_unit_jump_and_spacing() -> void:
	var sim := new_sim()
	belts(sim, [at(1, 3), at(5, 3)], E)
	belts(sim, [at(8, 3), at(12, 3), at(12, 9), at(4, 9)], W)
	var before := {}
	for i in 1500:
		sim.step()
		var on := {}
		for it: Sim.Item in sim.items.values():
			var p := sim.item_point(it)
			if before.has(it.id):
				var d: Vector2i = (p - before[it.id]).abs()
				if d.x + d.y > 1:
					ok(false, "%d틱에 물건 %d가 %s만큼 뜀" % [sim.tick, it.id, d])
					return
			on[it.id] = p
		before = on
		for b: Sim.Building in sim.buildings.values():
			for k in range(1, b.lane.size()):
				if b.lane[k - 1].pos - b.lane[k].pos < Sim.GAP:
					ok(false, "%d틱 %s칸 간격이 좁음" % [sim.tick, b.cell])
					return
	balanced(sim)
	var tail := sim.building_at(at(4, 9))
	eq([tail.lane[0].pos, tail.lane[1].pos], [9, 4], "끊긴 벨트 끝에서 5단위 간격으로 섬")
	eq(sim.status(tail).state, &"blocked", "끊긴 벨트 상태")


func test_full_line_moves_together() -> void:
	var sim := new_sim()
	belts(sim, [at(2, 10), at(9, 10)], E)
	_fill(sim, at(2, 10), W, 200)
	eq(sim.items.size(), 16, "여덟 칸에 열여섯 개")
	give(sim, &"trash")
	put(sim, &"trash", 10, 10, E)
	run(sim, 1)
	run(sim, 75)
	eq(sim.items.size(), 0, "꽉 찬 줄이 5틱에 하나씩 빠짐")


func _merge_order(sides: int) -> Array:
	var sim := new_sim()
	give(sim, &"trash")
	belts(sim, [at(10, 10), at(12, 10)], E)
	put(sim, &"trash", 13, 10, E)
	belts(sim, [at(6, 10), at(9, 10)], E)
	put(sim, &"belt", 10, 9, S)
	if sides == 3:
		put(sim, &"belt", 10, 11, N)
	var order: Array = []
	var last := -1
	for i in 600:
		feed(sim, at(6, 10), W, P.CASE)
		feed(sim, at(10, 9), N, P.SPEAKER)
		if sides == 3:
			feed(sim, at(10, 11), S, P.PELLET)
		sim.step()
		balanced(sim)
		var lane := sim.building_at(at(10, 10)).lane
		if not lane.is_empty() and lane[-1].id != last:
			last = lane[-1].id
			order.append(lane[-1].kind)
	return order.slice(10)


func test_merge_alternates() -> void:
	for sides: int in [2, 3]:
		var order := _merge_order(sides)
		ok(order.size() > 90, "모이는 칸이 꽉 차서 흐름 (%d개)" % order.size())
		eq(order.slice(0, sides).reduce(func(all: Array, kind: int) -> Array: return all if all.has(kind) else all + [kind], []).size(), sides, "모든 줄이 들어감")
		for i in range(sides, order.size()):
			if order[i] != order[i - sides]:
				ok(false, "%d줄이 번갈아 안 들어감: %s" % [sides, order.slice(i - 6, i + 3)])
				break


func test_merge_with_one_empty_side() -> void:
	var sim := new_sim()
	give(sim, &"trash")
	belts(sim, [at(6, 10), at(12, 10)], E)
	put(sim, &"trash", 13, 10, E)
	put(sim, &"belt", 10, 9, S)
	_fill(sim, at(6, 10), W, 400)
	ok(sim.ledger().trashed[P.CASE] >= 64, "빈 옆줄 때문에 늦어지지 않음 (%d개)" % sim.ledger().trashed[P.CASE])


func test_belt_refuses_from_its_exit() -> void:
	var sim := new_sim()
	put(sim, &"belt", 5, 10, E)
	eq(feed(sim, at(5, 10), E, P.CASE), null, "나가는 쪽에서는 안 받음")
	for side: int in [S, W, N]:
		sim = new_sim()
		put(sim, &"belt", 5, 10, E)
		ok(feed(sim, at(5, 10), side, P.CASE) != null, "뒤와 옆에서는 받음 (%d)" % side)


## 벨트 두 줄이 마주 보면 서로 넘기지 않고, 맞닿은 두 물건이 겹치지 않게 멈추고, 까닭을 말한다.
func test_head_on_belts_stop_apart() -> void:
	var sim := new_sim()
	belts(sim, [at(3, 10), at(5, 10)], E)
	belts(sim, [at(8, 10), at(6, 10)], W)
	var left := sim.building_at(at(5, 10))
	var right := sim.building_at(at(6, 10))
	for i in 120:
		feed(sim, at(3, 10), W, P.CASE)
		feed(sim, at(8, 10), E, P.SPEAKER)
		run(sim, 1)
	eq([left.lane.size(), right.lane.size()], [2, 1], "한쪽은 끝에서, 맞은편은 칸 가운데에서 선다")
	ok(left.lane.all(func(it: Sim.Item) -> bool: return it.kind == P.CASE), "넘어온 물건이 없음")
	var all := sim.items.values()
	var least := 99
	for a: Sim.Item in all:
		for b: Sim.Item in all:
			if a.id < b.id:
				least = mini(least, (sim.item_point(a) - sim.item_point(b)).length_squared())
	ok(least >= Sim.GAP * Sim.GAP, "물건끼리 5단위 넘게 떨어짐 (제곱 %d)" % least)
	for b: Sim.Building in [left, right]:
		eq(sim.status(b), {"state": &"blocked", "reason": "앞 벨트 방향이 반대예요"}, "막힌 까닭")
	sim.remove_at(at(6, 10))
	put(sim, &"belt", 6, 10, S)
	run(sim, 30)
	eq(sim.building_at(at(6, 10)).lane.size() > 0, true, "앞을 돌리면 다시 흐름")


func test_loop_keeps_moving() -> void:
	var sim := new_sim()
	belts(sim, [at(3, 9), at(6, 9), at(6, 11), at(3, 11), at(3, 10)], N)
	for i in 60:
		feed(sim, at(3, 9), W, P.CASE)
		run(sim, 1)
	var count := sim.items.size()
	ok(count >= 10, "고리에 물건이 있음 (%d)" % count)
	var seen := {}
	var it: Sim.Item = sim.items.values()[0]
	for i in 300:
		run(sim, 1)
		seen[it.cell] = true
	eq(seen.size(), 10, "고리 한 바퀴")
	eq(sim.items.size(), count, "고리에서 물건이 안 사라짐")


func _splitter_sim() -> Sim:
	var sim := new_sim()
	give(sim, &"splitter")
	give(sim, &"trash", 3)
	belts(sim, [at(2, 10), at(4, 10)], E)
	put(sim, &"splitter", 5, 10, E)
	belts(sim, [at(6, 10), at(7, 10)], E)
	put(sim, &"trash", 8, 10, E)
	belts(sim, [at(5, 9), at(5, 8)], N)
	return sim


func test_splitter_alternates() -> void:
	var sim := _splitter_sim()
	put(sim, &"trash", 5, 7, E)
	var went := {}
	for i in 600:
		feed(sim, at(2, 10), W, P.CASE)
		run(sim, 1)
		for it: Sim.Item in sim.items.values():
			if it.cell == at(6, 10) or it.cell == at(5, 9):
				went[it.id] = it.cell
	var ids := went.keys()
	ids.sort()
	ok(ids.size() > 40, "분배기를 지난 개수 (%d)" % ids.size())
	for i in range(1, ids.size()):
		if went[ids[i]] == went[ids[i - 1]]:
			ok(false, "같은 쪽으로 두 번 감")
			break


func test_splitter_blocked_side_then_all() -> void:
	var sim := _splitter_sim()  # 북쪽 줄은 끝이 끊겨 있다.
	for i in 800:
		feed(sim, at(2, 10), W, P.CASE)
		run(sim, 1)
	eq(sim.building_at(at(5, 8)).lane.size() + sim.building_at(at(5, 9)).lane.size(), 4, "막힌 쪽이 가득 참")
	ok(sim.ledger().trashed[P.CASE] > 60, "막히면 다른 쪽으로 다 감 (%d)" % sim.ledger().trashed[P.CASE])
	ok(sim.remove_at(at(8, 10)).ok, "남은 출구도 끊음")
	run(sim, 200)
	var splitter := sim.building_at(at(5, 10))
	eq(splitter.lane.size(), 1, "분배기가 물건을 들고 기다림")
	eq(sim.status(splitter).state, &"blocked", "분배기 막힘 상태")
	var before: int = sim.ledger().trashed[P.CASE]
	put(sim, &"trash", 8, 10, E)
	run(sim, 100)
	ok(sim.ledger().trashed[P.CASE] >= before + 8, "길이 열리면 다시 흐름")


func test_splitter_never_sends_back() -> void:
	var sim := _splitter_sim()
	put(sim, &"belt", 5, 11, N)  # 분배기로 들어오는 두 번째 줄
	for i in 400:
		feed(sim, at(2, 10), W, P.CASE)
		run(sim, 1)
	eq(sim.building_at(at(5, 11)).lane.size(), 0, "들어오는 벨트로 되돌려 보내지 않음")


func test_splitter_reroutes_when_exit_fills() -> void:
	var sim := new_sim()
	give(sim, &"splitter")
	belts(sim, [at(2, 10), at(4, 10)], E)
	put(sim, &"splitter", 5, 10, E)
	put(sim, &"belt", 6, 10, E)
	feed(sim, at(5, 10), W, P.CASE)
	run(sim, 5)
	eq(sim.building_at(at(5, 10)).lane[0].to_dir, E, "동쪽으로 정함")
	feed(sim, at(6, 10), N, P.CASE)
	run(sim, 3)
	sim.building_at(at(6, 10)).lane[0].pos = 0  # 나가려는 순간 앞칸이 찬 상황을 만든다.
	run(sim, 1)
	sim.building_at(at(6, 10)).lane[0].pos = 0
	put(sim, &"belt", 5, 9, N)
	run(sim, 1)
	sim.building_at(at(6, 10)).lane[0].pos = 0
	var passed := false
	for i in 40:
		run(sim, 1)
		passed = passed or sim.building_at(at(5, 9)).lane.size() > 0
		sim.building_at(at(6, 10)).lane[0].pos = 0
	ok(passed, "가던 길이 막히면 다른 길로 돌림")
