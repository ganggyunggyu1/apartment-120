extends "res://tests/kit.gd"

const TYPES: Array[StringName] = [&"belt", &"molder", &"winder", &"assembler", &"tester", &"filter", &"splitter", &"trash", &"tunnel"]


func test_start_state() -> void:
	var sim := new_sim()
	var kinds := sim.buildings.values().map(func(b: Sim.Building) -> Array: return [b.type, b.cell, b.dir])
	eq(kinds, [[&"source_pellet", at(0, 3), 0], [&"source_wire", at(0, 8), 0], [&"gate", at(19, 5), 0], [&"back_door", at(19, 11), 0], [&"molder", at(6, 2), 0]], "처음 놓인 것")
	eq(sim.inventory, {&"molder": [], &"winder": [0], &"assembler": [0], &"tester": [0], &"filter": []}, "보관함. 벨트, 지하 벨트, 분배기, 폐기구는 세지 않음")
	eq([sim.houses.size(), sim.shelf.size(), sim.ending(), sim.pending_choice], [360, 6, &"", false], "집과 선반")


func test_can_place_reasons() -> void:
	var sim := new_sim()
	eq(sim.can_place(&"belt", at(20, 0), E), {"ok": false, "reason": "공장 밖이에요"}, "바닥 밖")
	eq(sim.can_place(&"assembler", at(19, 0), E).reason, "공장 밖이에요", "2×2가 걸침")
	eq(sim.can_place(&"belt", at(7, 3), E).reason, "다른 게 놓여 있어요", "사출기 위")
	eq(sim.can_place(&"assembler", at(5, 1), E).reason, "다른 게 놓여 있어요", "한 칸만 겹쳐도")
	eq(sim.can_place(&"filter", at(3, 3), E).reason, "보관함에 남은 게 없어요", "없는 것")
	eq(sim.can_place(&"gate", at(3, 3), E).ok, false, "고정물")
	eq(sim.can_place(&"없는것", at(3, 3), E).ok, false, "모르는 이름")
	eq(sim.can_place(&"assembler", at(12, 5), E), {"ok": true, "reason": ""}, "놓을 수 있음")
	eq(sim.inventory[&"assembler"], [0], "묻기만 하면 안 줄어듦")
	eq(sim.place(&"filter", at(3, 3), E), {"ok": false, "reason": "보관함에 남은 게 없어요", "id": 0}, "못 놓을 때의 값")
	for cell: Vector2i in [at(0, 3), at(0, 8), at(19, 5), at(19, 11), at(4, 4)]:
		eq(sim.remove_at(cell).ok, false, "고정물이나 빈칸은 못 치움")
		eq(sim.scrap_at(cell).ok, false, "고정물이나 빈칸은 못 버림")
		eq(sim.rotate_at(cell, S).ok, false, "고정물이나 빈칸은 못 돌림")
	eq(sim.command_log, [] as Array[Dictionary], "거절당한 명령은 기록 안 함")


func test_two_by_two_covers_four_cells() -> void:
	var sim := new_sim()
	var b := put(sim, &"assembler", 12, 5, E)
	for cell: Vector2i in [at(12, 5), at(13, 5), at(12, 6), at(13, 6)]:
		eq(sim.building_at(cell), b, "%s" % cell)
	eq(sim.remove_at(at(13, 6)).ok, true, "아무 칸이나 눌러 치움")
	eq(sim.building_at(at(12, 5)), null, "네 칸이 다 빔")


func test_undo_each_kind() -> void:
	var sim := new_sim()
	give(sim, &"filter")
	var states: Array[String] = [snapshot(sim, false)]
	var steps: Array[Callable] = [
		sim.place.bind(&"belt", at(3, 6), E),
		sim.place.bind(&"filter", at(4, 6), E),
		sim.flip_filter.bind(at(4, 6)),
		sim.rotate_at.bind(at(4, 6), S),
		sim.remove_at.bind(at(4, 6)),
		sim.place.bind(&"filter", at(9, 9), W),
		sim.rotate_at.bind(at(3, 6), N),
		sim.remove_at.bind(at(6, 2)),
		sim.place.bind(&"molder", at(2, 1), S),
		sim.remove_at.bind(at(3, 6)),
	]
	for step in steps:
		ok(step.call().ok, "명령 성공")
		states.append(snapshot(sim, false))
	states.pop_back()
	while not states.is_empty():
		ok(sim.undo().ok, "되돌리기")
		eq(snapshot(sim, false), states.pop_back(), "%d번째 앞 상태" % states.size())
	eq(sim.undo(), {"ok": false, "reason": "되돌릴 게 없어요"}, "더는 없음")


func test_undo_keeps_dropped_items_gone() -> void:
	var sim := new_sim()
	belts(sim, [at(1, 3), at(5, 3)], E)
	run(sim, 100)
	var on_belt := sim.building_at(at(4, 3)).lane.size()
	ok(on_belt > 0, "벨트 위에 물건이 있음")
	sim.remove_at(at(4, 3))
	eq(sim.ledger().trashed[P.PELLET], on_belt, "치우면 떨어진 만큼 버린 것")
	sim.undo()
	eq([sim.building_at(at(4, 3)).lane.size(), sim.ledger().trashed[P.PELLET]], [0, on_belt], "되돌려도 물건은 안 돌아옴")
	run(sim, 100)
	ok(sim.building_at(at(4, 3)).lane.size() > 0, "다시 흐름")


## 끌어 놓은 한 줄은 한 번에 되돌아가고, 기록을 다시 틀어도 같은 공장이 된다.
func test_undo_to() -> void:
	var sim := new_sim()
	put(sim, &"belt", 1, 3, E)
	var before := sim.undo_depth()
	eq(before, 1, "기록 하나")
	belts(sim, [at(2, 3), at(5, 3), at(5, 4)], E)
	eq(sim.undo_depth(), 6, "기록 여섯")
	eq(sim.undo_to(before), {"ok": true, "reason": "", "count": 5}, "다섯 칸을 한 번에")
	eq([sim.building_at(at(1, 3)) != null, sim.building_at(at(2, 3)) == null, sim.building_at(at(5, 4)) == null], [true, true, true], "앞의 한 칸만 남음")
	eq([sim.undo_to(before).ok, sim.undo_to(9).ok, sim.undo_depth()], [false, false, 1], "더 되돌릴 게 없음")
	eq(sim.undo_to(-3).count, 1, "음수면 처음까지")
	eq(sim.command_log.filter(func(c: Dictionary) -> bool: return c.cmd == "undo").size(), 6, "기록에는 하나씩 남음")
	var copy := new_sim()
	for c: Dictionary in sim.command_log:
		copy.run_command(c)
	eq(copy.buildings.size(), sim.buildings.size(), "다시 틀어도 같은 공장")


## 되돌리지 못한 기록도 명령 기록에서 다시 틀었을 때와 똑같이 남아 있어야 한다.
func test_failed_undo_replays_the_same() -> void:
	for way: String in ["전부", "하나", "묶음 없이"]:
		var sim := new_sim()
		give(sim, &"filter")
		var copy := new_sim()
		give(copy, &"filter")
		if way != "묶음 없이":
			put(sim, &"belt", 1, 3, E)
		put(sim, &"filter", 12, 5, E)
		sim.remove_at(at(12, 5))
		put(sim, &"filter", 3, 9, E)
		sim.scrap_at(at(3, 9))
		var logged := sim.command_log.size()
		var tried := sim.undo() if way == "묶음 없이" else sim.undo_to(1 if way == "전부" else 3)
		eq([tried.ok, sim.command_log.size()], [false, logged], "%s: 꺼낼 판별기가 없어 못 되돌림" % way)
		give(sim, &"filter")
		eq(sim.undo().ok, true, "%s: 하나 생기면 되돌림" % way)
		for c: Dictionary in sim.command_log:
			if c.cmd == "undo":
				give(copy, &"filter")
			ok(copy.run_command(c).ok, "다시 틀기 %s" % c.cmd)
		eq(snapshot(copy, false), snapshot(sim, false), "%s: 다시 틀어도 같은 바닥" % way)


func test_taint_survives_storage() -> void:
	var sim := new_sim()
	give(sim, &"assembler")
	var b := put(sim, &"assembler", 12, 5, E)
	feed(sim, at(12, 5), W, P.CASE, Sim.TALK)
	feed(sim, at(12, 5), W, P.SPEAKER, Sim.TALK)
	eq(b.taint, 2, "눈금 2칸")
	sim.remove_at(at(12, 5))
	eq(sim.inventory[&"assembler"], [0, 2], "눈금을 지닌 채 보관함으로")
	eq([sim.ledger().trashed[P.CASE], sim.ledger().trashed[P.SPEAKER]], [1, 1], "재료 칸에 있던 것은 버린 것")
	eq(put(sim, &"assembler", 12, 5, E).taint, 0, "적은 것부터 나옴")
	var dirty := put(sim, &"assembler", 3, 9, E)
	eq(dirty.taint, 2, "그다음에 눈금 2칸짜리")
	feed(sim, at(3, 9), W, P.CASE, Sim.TALK)
	eq([dirty.taint, dirty.duration], [3, 80], "이어서 한 칸 더 차면 물듦")
	sim.remove_at(at(3, 9))
	dirty = put(sim, &"assembler", 3, 9, E)
	eq([dirty.taint, dirty.duration], [3, 80], "물든 채로 다시 놓임")
	run(sim, 80)
	eq(dirty.out_item.mask, Sim.TALK, "다시 놓아도 물든 기계")


func test_undo_remove_brings_back_same_taint() -> void:
	var sim := new_sim()
	give(sim, &"assembler")
	var b := put(sim, &"assembler", 12, 5, E)
	feed(sim, at(12, 5), W, P.CASE, Sim.TALK)
	sim.remove_at(at(12, 5))
	sim.undo()
	eq([sim.building_at(at(12, 5)).taint, sim.building_at(at(12, 5)).id], [1, b.id], "눈금과 번호가 그대로")
	eq(sim.inventory[&"assembler"], [0], "보관함에는 새것만")


## 1번 트럭은 제한 시간도 새 기계도 없어서, 하나뿐인 기계를 버리면 판이 영영 안 끝난다.
func test_only_machine_is_kept_until_first_truck_leaves() -> void:
	for type: StringName in [&"molder", &"winder", &"assembler", &"tester"]:
		var sim := new_sim()
		var spot := at(6, 2) if type == &"molder" else at(12, 5)
		if type != &"molder":
			put(sim, type, spot.x, spot.y, E)
		var before := snapshot(sim)
		var logged := sim.command_log.size()
		eq(sim.scrap_at(spot), {"ok": false, "reason": "하나뿐이라 지금은 못 버려요"}, "하나뿐인 %s" % type)
		eq([snapshot(sim) == before, sim.command_log.size()], [true, logged], "거절하면 아무것도 안 바뀜")
		give(sim, type)
		ok(sim.scrap_at(spot).ok, "보관함에 하나 더 있으면 버릴 수 있음")
	var later := new_sim()
	put(later, &"belt", 18, 5, E)
	while later.truck.state == &"loading":
		feed(later, at(18, 5), W, P.PHONE, 0, true)
		run(later, 1)
	ok(later.scrap_at(at(6, 2)).ok, "1번 트럭이 떠난 뒤에는 하나뿐이어도 버림")


func test_scrap() -> void:
	var sim := new_sim()
	give(sim, &"assembler")
	put(sim, &"belt", 3, 6, E)
	var b := put(sim, &"assembler", 12, 5, E)
	feed(sim, at(12, 5), W, P.CASE)
	sim.take_events()
	eq(sim.scrap_at(at(3, 6)).ok, false, "벨트는 폐기 대상이 아님")
	ok(sim.scrap_at(at(13, 6)).ok, "폐기")
	eq(only(sim.take_events(), &"scrapped")[0].id, b.id, "폐기 이벤트")
	eq(sim.inventory[&"assembler"], [0], "보관함으로 안 돌아옴")
	eq(sim.ledger().trashed[P.CASE], 1, "안에 있던 것은 버린 것")
	eq(sim.undo().undone, &"place", "폐기한 기계의 기록은 건너뛰고 그 앞을 되돌림")
	eq(sim.building_at(at(3, 6)), null, "벨트가 치워짐")
	eq(sim.building_at(at(12, 5)), null, "폐기한 기계는 안 돌아옴")
	# 치웠다 다시 놓아 폐기한 뒤에는 치우기를 되돌려도 기계가 늘지 않는다.
	sim = new_sim()
	give(sim, &"filter")
	put(sim, &"filter", 12, 5, E)
	sim.remove_at(at(12, 5))
	put(sim, &"filter", 3, 9, E)
	ok(sim.scrap_at(at(3, 9)).ok, "폐기")
	eq(sim.undo().ok, false, "꺼낼 기계가 없음")
	eq(sim.building_at(at(12, 5)), null, "공짜 기계 없음")


func test_filter_memory_moves_with_it() -> void:
	var sim := new_sim()
	give(sim, &"filter", 2)
	var filter := put(sim, &"filter", 5, 9, E)
	filter.taught = Sim.TALK
	sim.remove_at(at(5, 9))
	eq([sim.inventory[&"filter"], sim.stored_filters], [[0, 0], [0, Sim.TALK]], "보관함에서도 기억함")
	eq(put(sim, &"filter", 3, 8, E).taught, Sim.TALK, "방금 치운 배운 판별기가 먼저 나옴")
	eq(put(sim, &"filter", 3, 6, E).taught, 0, "다음은 새것")
	sim.undo()
	sim.undo()
	sim.undo()
	eq(sim.building_at(at(5, 9)).taught, Sim.TALK, "되돌려도 기억함")


func test_hand_and_shelf() -> void:
	var sim := new_sim()
	belts(sim, [at(1, 8), at(6, 8)], E)
	run(sim, 100)
	eq(sim.grab(9999).ok, false, "없는 물건")
	var it: Sim.Item = sim.items.values()[0]
	var lane := sim.building_at(it.cell).lane.size()
	var cell := it.cell
	ok(sim.grab(it.id).ok, "집기")
	eq([sim.hand, sim.items.has(it.id), sim.building_at(cell).lane.size()], [it, false, lane - 1], "벨트에서 빠짐")
	balanced(sim)
	eq(sim.grab(sim.items.keys()[0]).ok, false, "한 번에 하나")
	eq(sim.hand_to_shelf().index, 0, "첫 칸에")
	eq(sim.hand_to_shelf().ok, false, "빈손")
	eq([sim.shelf_to_hand(1).ok, sim.shelf_to_hand(6).ok, sim.shelf_to_hand(-1).ok], [false, false, false], "빈 칸과 없는 칸")
	ok(sim.shelf_to_hand(0).ok, "다시 듦")
	eq(sim.shelf_to_hand(0).ok, false, "손이 차 있음")
	ok(sim.discard_hand().ok, "버리기")
	eq([sim.discard_hand().ok, sim.ledger().trashed[P.WIRE]], [false, 1], "한 번만 버려짐")
	for i in 6:
		run(sim, 60)
		sim.grab(sim.items.keys()[0])
		ok(sim.hand_to_shelf().ok, "선반 채우기")
	run(sim, 60)
	sim.grab(sim.items.keys()[0])
	eq(sim.hand_to_shelf().ok, false, "일곱째는 안 됨")
	balanced(sim)


func test_grab_from_tester_resets_it() -> void:
	var sim := new_sim()
	var tester := put(sim, &"tester", 5, 9, E)
	put(sim, &"belt", 6, 9, E)
	var it := feed(sim, at(5, 9), W, P.PHONE)
	run(sim, 20)
	ok(sim.grab(it.id).ok, "시험대에서 집기")
	eq([tester.progress, tester.lane.size()], [0, 0], "시험대가 빔")
	feed(sim, at(5, 9), W, P.PHONE)
	run(sim, 29)
	eq(tester.lane.size(), 1, "다음 것은 처음부터 시험")
	run(sim, 1)
	eq(tester.lane.size(), 0, "30틱 뒤 나감")


func test_rotate_carries_items() -> void:
	var sim := new_sim()
	put(sim, &"belt", 5, 9, E)
	put(sim, &"belt", 5, 10, S)
	feed(sim, at(5, 9), W, P.CASE)
	run(sim, 3)
	eq(sim.rotate_at(at(5, 9), E).ok, false, "같은 방향")
	ok(sim.rotate_at(at(5, 9), S).ok, "돌리기")
	run(sim, 10)
	eq(sim.building_at(at(5, 10)).lane.size(), 1, "위에 있던 물건이 새 방향으로 감")


## 아무 명령이나 섞어 넣는다. 거절돼도 되지만 개수는 늘 맞아야 한다.
func _wander(sim: Sim, rng: RandomNumberGenerator, ticks: int) -> void:
	for i in ticks:
		if rng.randi_range(0, 11) == 0:
			var cell := at(rng.randi_range(0, 19), rng.randi_range(0, 11))
			match rng.randi_range(0, 19):
				0, 1, 2, 3, 4, 5, 6:
					sim.place(&"belt", cell, rng.randi_range(0, 3))
				7, 8, 9:
					sim.place(TYPES[rng.randi_range(1, 7)], cell, rng.randi_range(0, 3))
				10:
					sim.remove_at(cell)
				11:
					if rng.randi_range(0, 9) == 0:
						sim.scrap_at(cell)
				12, 13:
					sim.rotate_at(cell, rng.randi_range(0, 3))
				14:
					sim.flip_filter(cell)
				15:
					sim.undo()
				16:
					if not sim.items.is_empty():
						sim.grab(sim.items.keys()[rng.randi_range(0, sim.items.size() - 1)])
				17:
					for b: Sim.Building in sim.buildings.values():
						if b.type == &"filter" and sim.hand != null:
							sim.teach(b.cell)
				18:
					sim.hand_to_shelf()
					sim.shelf_to_hand(rng.randi_range(0, 5))
					sim.discard_hand()
				19:
					sim.choose_reward(TYPES[rng.randi_range(0, 7)])
		sim.step()
		if not balanced(sim):
			return


func test_random_play_and_replay() -> void:
	for seed_value: int in [1, 2, 3, 4, 5, 6]:
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value
		var data := balance()
		# 이상품이 자주 나오고 트럭이 빨리 도는 판이라야 구석이 많이 나온다.
		data["start_inventory"] = {"molder": 3, "winder": 3, "assembler": 4, "tester": 2, "filter": 4}
		for key: String in data["anomalies"]:
			data["anomalies"][key]["one_in"] = 3 if seed_value % 2 == 1 else 40
			data["anomalies"][key]["from_truck"] = 1
		data["anomalies"]["reverse"]["one_in"] = 2
		for spec: Dictionary in data["trucks"]:
			spec["limit"] = 500
		var sim := Sim.new(data, seed_value, true)
		belts(sim, [at(1, 3), at(5, 3)], E)
		belts(sim, [at(1, 8), at(6, 8)], E)
		put(sim, &"winder", 7, 7, E)
		belts(sim, [at(8, 3), at(12, 3), at(12, 4)], S)
		belts(sim, [at(9, 8), at(12, 8), at(12, 7)], N)
		put(sim, &"assembler", 12, 5, E)
		belts(sim, [at(14, 6), at(17, 6)], E)
		put(sim, &"tester", 18, 6, N)
		put(sim, &"belt", 18, 5, E)
		run(sim, 600)
		_wander(sim, rng, 1900)
		var again := Sim.new(data, seed_value, true)
		var player := Scenario.new()
		player.commands = sim.command_log.duplicate(true)
		while again.tick < sim.tick:
			player.pump(again)
			again.step()
		player.pump(again)
		eq(player.refused.size(), 0, "기록한 명령은 다시 해도 다 됨")
		ok(snapshot(sim) == snapshot(again), "시드 %d: 같은 명령이면 결과가 같음" % seed_value)
		var book := sim.ledger()
		notes.append("시드 %d: 명령 %d개, 인터폰 %d대, 되삼킴 %d, 물든 기계가 만든 것 %s" % [
			seed_value, sim.command_log.size(), book.created[P.PHONE], book.swallowed[P.PHONE], book.conjured])


func test_text_round_trip() -> void:
	var sim := new_sim(true)
	belts(sim, [at(1, 3), at(5, 3), at(5, 4)], E)
	run(sim, 30)
	sim.grab(sim.items.keys()[0])
	sim.hand_to_shelf()
	sim.rotate_at(at(5, 4), S)
	sim.undo()
	run(sim, 100)
	var player := Scenario.new()
	player.commands = JSON.parse_string(Scenario.to_text(sim.command_log))
	eq(player.commands.size(), 10, "명령 열 개")
	var again := new_sim(true)
	while again.tick < sim.tick:
		player.pump(again)
		again.step()
	ok(snapshot(sim) == snapshot(again), "글로 바꿨다 읽어도 결과가 같음")


func test_seed_changes_only_anomalies() -> void:
	var a := new_sim(false, 1)
	var b := new_sim(false, 2)
	for sim: Sim in [a, b]:
		belts(sim, [at(1, 3), at(5, 3)], E)
		run(sim, 500)
	ok(snapshot(a) == snapshot(b), "이상 현상을 끄면 시드와 상관없음")
