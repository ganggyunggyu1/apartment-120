extends "res://tests/kit.gd"


func _until_made(sim: Sim, limit: int) -> int:
	for i in limit:
		sim.step()
		balanced(sim)
		if not only(sim.take_events(), &"made").is_empty():
			return i + 1
	return -1


func test_times_and_recipes() -> void:
	var sim := new_sim()
	var molder := sim.building_at(at(6, 2))
	for i in 2:
		ok(feed(sim, at(7, 2), N, P.PELLET) != null, "알갱이를 받음")
	eq(_until_made(sim, 200), 80, "사출기 4초")
	eq(molder.out_item.kind, P.CASE, "케이스가 나옴")
	var winder := put(sim, &"winder", 7, 7, E)
	feed(sim, at(7, 7), W, P.WIRE)
	eq(_until_made(sim, 200), 80, "권선기 4초")
	eq(winder.out_item.kind, P.SPEAKER, "스피커가 나옴")
	var assembler := put(sim, &"assembler", 12, 5, E)
	feed(sim, at(12, 5), N, P.CASE)
	run(sim, 100)
	eq(assembler.progress, 0, "스피커가 없으면 안 만듦")
	eq(sim.status(assembler), {"state": &"wait", "reason": "스피커가 안 와요"}, "기다리는 이유")
	feed(sim, at(12, 6), S, P.SPEAKER)
	eq(_until_made(sim, 300), 160, "조립기 8초")
	eq(assembler.out_item.kind, P.PHONE, "인터폰이 나옴")


func test_buffer_two_batches() -> void:
	var sim := new_sim()
	belts(sim, [at(1, 3), at(5, 3)], E)
	var molder := sim.building_at(at(6, 2))
	for i in 1200:
		run(sim, 1)
		if molder.in_buf.has(P.PELLET) and molder.in_buf[P.PELLET].size() > 4:
			ok(false, "알갱이를 4개 넘게 받음")
			return
	eq(molder.in_buf[P.PELLET].size(), 4, "막히면 두 번 분량을 채움")
	ok(molder.out_item != null, "나갈 칸이 없으면 들고 멈춤")
	eq(sim.status(molder), {"state": &"blocked", "reason": "출구 쪽이 끊겼어요"}, "막힌 이유")
	eq(sim.ledger().created[P.CASE], 1, "하나 만들고 멈춤")
	belts(sim, [at(8, 3), at(18, 3)], E)
	run(sim, 1600)
	eq(sim.ledger().created[P.CASE], 1 + 20, "뚫리면 4초에 하나")


func test_out_cells_and_sides() -> void:
	var want := [at(10, 9), at(8, 10), at(7, 8), at(9, 7)]
	for dir in 4:
		var sim := new_sim()
		var b := put(sim, &"assembler", 8, 8, dir)
		eq(sim.out_cell(b), want[dir], "방향 %d의 나가는 칸" % dir)
		put(sim, &"belt", want[dir].x, want[dir].y, dir)
		feed(sim, b.cell, (dir + 2) & 3, P.CASE)
		feed(sim, b.cell, (dir + 2) & 3, P.SPEAKER)
		run(sim, 160)
		eq(sim.building_at(want[dir]).lane.size(), 1, "방향 %d로 내보냄" % dir)


## 둘레 여덟 칸 어디로 밀어 넣어도 받는다. 나오는 구멍 한 칸만 안 받는다.
func test_takes_from_every_cell_but_its_mouth() -> void:
	var around := {W: [at(-1, 0), at(-1, 1)], E: [at(2, 0), at(2, 1)], N: [at(0, -1), at(1, -1)], S: [at(0, 2), at(1, 2)]}
	for dir in 4:
		for side: int in around:
			for from: Vector2i in around[side]:
				var sim := new_sim()
				var b := put(sim, &"assembler", 8, 8, dir)
				var spot: Vector2i = b.cell + from
				put(sim, &"belt", spot.x, spot.y, (side + 2) & 3)
				feed(sim, spot, side, P.CASE)
				run(sim, 12)
				eq(sim._stock_of(b, P.CASE), int(spot != sim.out_cell(b)), "방향 %d, 바깥 칸 %s에서 받기" % [dir, from])


func test_wrong_kind_waits() -> void:
	var sim := new_sim()
	belts(sim, [at(1, 8), at(6, 8)], E)
	put(sim, &"assembler", 7, 7, E)
	run(sim, 300)
	var tail := sim.building_at(at(6, 8))
	eq(tail.lane[0].kind, P.WIRE, "구리선이 벨트 끝에서 기다림")
	eq(sim.status(tail).reason, "이 기계는 구리선은 안 받아요", "이유")


func test_tester_time_and_gate() -> void:
	for mask: int in [0, Sim.TALK, Sim.NOSHADOW, Sim.REVERSE]:
		var sim := new_sim()
		sim._lessons = sim._lesson_count  # 처음 몇 대를 오래 붙잡는 것은 anomaly 묶음에서 본다.
		var tester := put(sim, &"tester", 17, 5, E)
		put(sim, &"belt", 18, 5, E)
		eq(feed(sim, at(17, 5), W, P.CASE), null, "시험대는 인터폰만 받음")
		feed(sim, at(17, 5), W, P.PHONE, mask)
		var ticks := 0
		while tester.lane.size() > 0 and ticks < 100:
			run(sim, 1)
			ticks += 1
		eq(ticks, 60 if mask == Sim.TALK else 30, "이상 비트 %d의 시험 시간" % mask)
		var tested := only(sim.take_events(), &"tested")
		eq(tested.size(), 1, "시험 이벤트 한 번")
	var gate := new_sim()
	put(gate, &"belt", 18, 5, E)
	feed(gate, at(18, 5), W, P.PHONE)
	run(gate, 50)
	eq(gate.truck.loaded, 0, "시험 안 한 인터폰은 안 실림")
	eq(gate.status(gate.building_at(at(18, 5))).reason, "시험대를 먼저 지나야 해요", "이유")


func test_tester_throughput() -> void:
	var sim := new_sim()
	give(sim, &"trash")
	belts(sim, [at(2, 10), at(5, 10)], E)
	put(sim, &"tester", 6, 10, E)
	put(sim, &"belt", 7, 10, E)
	put(sim, &"trash", 8, 10, E)
	for i in 700:
		feed(sim, at(2, 10), W, P.PHONE)
		run(sim, 1)
	var before: int = sim.ledger().trashed[P.PHONE]
	for i in 1200:
		feed(sim, at(2, 10), W, P.PHONE)
		run(sim, 1)
	eq(sim.ledger().trashed[P.PHONE] - before, 40, "정상품은 1분에 40대")


func test_tainted_machine() -> void:
	for spec: Array in [[&"molder", P.PELLET, P.CASE, 40], [&"winder", P.WIRE, P.SPEAKER, 40], [&"assembler", P.CASE, P.PHONE, 80]]:
		var sim := new_sim()
		give(sim, spec[0])
		give(sim, &"trash")
		var b := put(sim, spec[0], 10, 8, E)
		belts(sim, [at(12, 9), at(14, 9)], E)
		put(sim, &"trash", 15, 9, E)
		for i in 3:
			if i == 2 and spec[0] != &"molder":
				b.in_buf[spec[1]].pop_back()  # 재료 칸이 두 개라 세 번째를 넣을 자리를 만든다.
				sim._trashed[spec[1]] += 1
			ok(feed(sim, b.cell, W, spec[1], Sim.NOSHADOW) != null, "이상한 재료 %d번째" % (i + 1))
		eq(b.taint, 3, "%s 눈금 3칸" % spec[0])
		eq(only(sim.take_events(), &"tainted").size(), 1, "물든 이벤트")
		ok(b.in_buf.is_empty(), "재료 칸이 빔")
		var binned: int = sim.ledger().trashed[spec[1]]
		for i in 9:
			ok(feed(sim, b.cell, W, spec[1], Sim.NOSHADOW) != null, "물든 기계는 재료를 끝없이 받음")
		eq([sim.ledger().trashed[spec[1]] - binned, b.in_buf.size(), b.taint], [9, 0, 3], "받는 대로 버리고 눈금은 그대로")
		run(sim, 1200)
		var made := only(sim.take_events(), &"made").filter(func(e: Dictionary) -> bool: return e.id == b.id)
		eq(made.size(), 1200 / int(spec[3]), "%s 절반 시간" % spec[0])
		ok(made.all(func(e: Dictionary) -> bool: return e.item_mask == Sim.TALK), "말하는 것만 만듦")


## 분배기는 멀쩡한 기계에 먼저 주고, 그쪽이 찼을 때만 물든 기계로 넘긴다.
## 인터폰과 재료가 번갈아 오면 차례가 늘 물든 쪽부터라, 가리지 않으면 멀쩡한 기계가 굶는다.
func test_splitter_feeds_clean_machine_first() -> void:
	var sim := new_sim()
	give(sim, &"winder")
	give(sim, &"splitter")
	give(sim, &"trash", 2)
	put(sim, &"belt", 9, 6, E)
	put(sim, &"splitter", 10, 6, E)
	put(sim, &"tester", 11, 6, E)
	put(sim, &"trash", 12, 6, E)
	var well := put(sim, &"winder", 10, 4, W)
	put(sim, &"trash", 9, 4, E)
	var sick := put(sim, &"winder", 10, 7, S)
	for i in 3:
		sim._gauge_up(sick)
	var fed := 0
	for i in 1600:
		if feed(sim, at(9, 6), W, P.WIRE if fed % 2 == 0 else P.PHONE) != null:
			fed += 1
		run(sim, 1)
	var made := only(sim.take_events(), &"made").filter(func(e: Dictionary) -> bool: return e.id == well.id).size()
	ok(made >= 18, "멀쩡한 권선기는 쉬지 않음 (%d개)" % made)
	ok(sim.ledger().trashed[P.WIRE] >= 10, "넘치는 재료는 물든 쪽이 받아 버림 (%d개)" % sim.ledger().trashed[P.WIRE])


func test_full_line_rate() -> void:
	var sim := new_sim()
	belts(sim, [at(1, 3), at(5, 3)], E)
	belts(sim, [at(1, 8), at(6, 8)], E)
	put(sim, &"winder", 7, 7, E)
	belts(sim, [at(8, 3), at(12, 3), at(12, 4)], S)
	belts(sim, [at(9, 8), at(12, 8), at(12, 7)], N)
	put(sim, &"assembler", 12, 5, E)
	belts(sim, [at(14, 6), at(14, 5), at(15, 5)], E)
	put(sim, &"tester", 16, 5, E)
	belts(sim, [at(17, 5), at(18, 5)], E)
	run(sim, 600)
	var before: int = sim.ledger().created[P.PHONE]
	run(sim, 1600)
	eq(sim.ledger().created[P.PHONE] - before, 10, "조립기 한 대는 80초에 10대")


## 알갱이 하나를 골라 번호를 따라가면 실린 인터폰까지 끊기지 않는다. 따라가기 화면이 이 이벤트를 쓴다.
func test_follow_one_pellet_to_the_truck() -> void:
	var sim := new_sim()
	belts(sim, [at(1, 3), at(5, 3)], E)
	belts(sim, [at(1, 8), at(6, 8)], E)
	put(sim, &"winder", 7, 7, E)
	belts(sim, [at(8, 3), at(12, 3), at(12, 4)], S)
	belts(sim, [at(9, 8), at(12, 8), at(12, 7)], N)
	put(sim, &"assembler", 12, 5, E)
	belts(sim, [at(14, 6), at(14, 5), at(15, 5)], E)
	put(sim, &"tester", 16, 5, E)
	belts(sim, [at(17, 5), at(18, 5)], E)
	var chain: Array[int] = []
	var into: Array[int] = []
	var shipped := -1
	for i in 2400:
		run(sim, 1)
		for e in sim.take_events():
			match e.type:
				&"consumed":
					if not chain.is_empty() and e.item_id == chain[-1]:
						into.append(e.kind)
				&"made":
					if not chain.is_empty() and (e.from_ids as Array).has(chain[-1]):
						chain.append(e.item_id)
				&"shipped":
					if not chain.is_empty() and e.item_id == chain[-1]:
						shipped = e.house
		if chain.is_empty() and sim.tick == 200:  # 셋째 알갱이쯤을 고른다.
			for it: Sim.Item in sim.items.values():
				if it.kind == P.PELLET:
					chain.append(it.id)
					break
	eq([chain.size(), into], [3, [P.PELLET, P.CASE]], "알갱이, 케이스, 인터폰 %s" % [chain])
	ok(shipped >= 0, "인터폰이 %d번째 집에 달림" % (shipped + 1))
