extends "res://tests/kit.gd"


func _gate_sim(anomalies := false) -> Sim:
	var sim := new_sim(anomalies)
	put(sim, &"belt", 18, 5, E)
	return sim


## 시험을 마친 인터폰을 count대 실릴 때까지 넣는다. 마지막 것은 10틱을 굴러가 실리고, 한 틱 더 돈다.
func _ship(sim: Sim, count: int, mask := 0) -> void:
	var left := count
	while left > 0:
		if feed(sim, at(18, 5), W, P.PHONE, mask, true) != null:
			left -= 1
		run(sim, 1)
	run(sim, 10)


func test_first_truck_has_no_limit() -> void:
	var sim := _gate_sim()
	eq(only(sim.take_events(), &"truck_arrived"), [{"type": &"truck_arrived", "index": 0, "quota": 8}], "첫 이벤트")
	eq([sim.truck.index, sim.truck.quota, sim.truck.ticks_left, sim.truck.state], [0, 8, -1, &"loading"], "첫 트럭")
	run(sim, 2000)
	eq(sim.truck.state, &"loading", "계속 기다림")
	_ship(sim, 7)
	eq([sim.truck.loaded, sim.truck.state], [7, &"loading"], "일곱 대째")
	_ship(sim, 1)
	eq(sim.truck.state, &"away", "채우면 바로 떠남")
	eq(only(sim.take_events(), &"truck_left"), [{"type": &"truck_left", "index": 0, "loaded": 8, "quota": 8, "full": true, "ticks": sim.tick - 1}], "떠난 이벤트")
	eq(sim.houses.slice(0, 9), PackedInt32Array([1, 1, 1, 1, 1, 1, 1, 1, 0]), "1층 여덟 집")


func test_gap_and_closed_gate() -> void:
	var sim := _gate_sim()
	for i in 100:
		if sim.truck.state == &"away":
			break
		feed(sim, at(18, 5), W, P.PHONE, 0, true)
		run(sim, 1)
	eq(sim.truck.ticks_to_next, 800, "떠난 순간 40초")
	var waited := 0
	while sim.truck.state == &"away":
		feed(sim, at(18, 5), W, P.PHONE, 0, true)
		run(sim, 1)
		waited += 1
	eq(waited, 800, "정확히 40초 뒤에 옴")
	eq([sim.truck.index, sim.truck.quota, sim.truck.loaded, sim.truck.ticks_left], [1, 16, 0, 3600], "2번 트럭")
	eq(sim.building_at(at(18, 5)).lane.size(), 2, "없는 동안 출하구가 안 받음")


func test_timeout_leaves_empty_houses() -> void:
	var sim := _gate_sim()
	_ship(sim, 8)
	while sim.truck.state != &"loading":
		run(sim, 1)
	_ship(sim, 5, Sim.TALK)
	sim.take_events()
	var ticks := 0
	while sim.truck.state == &"loading":
		run(sim, 1)
		ticks += 1
	ok(ticks + 5 * 5 + 10 >= 3590, "제한 시간을 거의 다 씀")
	var events := sim.take_events()
	eq(only(events, &"truck_left"), [{"type": &"truck_left", "index": 1, "loaded": 5, "quota": 16, "full": false, "ticks": 3600}], "모자란 채 떠남")
	eq([sim.houses.count(1), sim.houses.count(2), sim.houses.count(3)], [8, 5, 11], "정상 8, 이상 5, 빈집 11")
	eq([only(events, &"reward").size(), sim.inventory[&"filter"].size()], [1, 2], "시간이 다 돼도 보상은 줌")
	while sim.truck.state != &"loading":
		run(sim, 1)
	_ship(sim, 1)
	eq(sim.houses[24], 1, "3번 트럭은 25번째 집부터")


func test_time_limit_is_exact() -> void:
	var sim := _gate_sim()
	_ship(sim, 8)
	while sim.truck.state != &"loading":
		run(sim, 1)
	var ticks := 0
	while sim.truck.state == &"loading":
		sim.step()
		ticks += 1
	eq(ticks, 3600, "2번 트럭은 3분")
	for want: int in [3000, 3000, 3000, 2400, 2400, 2400, 2400]:
		while sim.truck.state != &"loading":
			run(sim, 1)
		eq(sim.truck.ticks_left, want, "%d번 트럭 제한 시간" % (sim.truck.index + 1))
		while sim.truck.state == &"loading":
			sim.step()


func _finish(weird: int) -> Sim:
	var sim := _gate_sim(true)
	for index in 9:
		while sim.truck.state != &"loading":
			run(sim, 1)
		var bad := mini(weird, sim.truck.quota)
		weird -= bad
		_ship(sim, bad, Sim.TALK)
		_ship(sim, sim.truck.quota - bad)
	return sim


func test_endings_and_rewards() -> void:
	for spec: Array in [[0, &"clean"], [59, &"clean"], [60, &"tainted"]]:
		var sim := _finish(spec[0])
		eq(sim.ending(), spec[1], "이상한 집 %d집" % spec[0])
		eq(sim.weird_houses(), spec[0], "이상한 집 수")
		eq(sim.truck.state, &"done", "트럭이 끝남")
		eq(only(sim.take_events(), &"ended"), [{"type": &"ended", "kind": spec[1], "weird": spec[0]}], "끝 이벤트")
		eq(sim.houses.count(0), 0, "남은 집 없음")
		# 시작 1,1,1과 보상이 들어 있고, 고르기 세 번(5, 7, 8번 트럭)이 남아 있다.
		var counts := {}
		for type: StringName in sim.inventory:
			counts[type] = sim.inventory[type].size()
		eq(counts, {&"molder": 1, &"winder": 2, &"assembler": 3, &"tester": 2, &"filter": 5}, "보상 합계")
		eq(sim.stored_filters.size(), 5, "판별기 기억 칸")
		var before := sim.command_log.size()
		eq(sim.choose_reward(&"belt").ok, false, "벨트는 못 고름")
		ok(sim.choose_reward(&"assembler").ok and sim.pending_choice, "하나 고름")
		ok(sim.choose_reward(&"molder").ok and sim.pending_choice, "둘째도 고름")
		ok(sim.choose_reward(&"filter").ok and not sim.pending_choice, "셋째도 고름")
		eq(sim.choose_reward(&"tester").ok, false, "더는 없음")
		eq(sim.command_log.size(), before + 3, "성공한 것만 기록")
		run(sim, 100)
		eq(feed(sim, at(18, 5), W, P.PHONE, 0, true) != null, true, "끝난 뒤에도 벨트는 돎")
		run(sim, 30)
		eq(sim.ledger().shipped[P.PHONE], 360, "끝난 뒤에는 안 실림")


## 못 채운 집이 많으면 모자란 납품이다. 이상한 집과 섞어 세지 않아서, 물든 기계로 빈집을 메우는 것도 길이 된다.
func test_empty_houses_have_their_own_ending() -> void:
	var weird := int(balance()["tainted_ending_houses"])
	var limit := int(balance()["short_ending_houses"])
	# [이상한 집, 빈집, 결말, 이상 현상을 껐을 때의 결말]
	for spec: Array in [[0, limit - 1, &"clean", &"clean"], [0, limit, &"short", &"short"], [weird - 1, limit - 1, &"clean", &"clean"],
			[weird - 1, limit, &"short", &"short"], [weird, 0, &"tainted", &"clean"], [weird, limit, &"tainted", &"short"]]:
		for anomalies: bool in [true, false]:
			var sim := new_sim(anomalies)
			sim.houses.fill(Sim.HOUSE_OK)
			for i in int(spec[0]):
				sim.houses[i] = Sim.HOUSE_WEIRD
			for i in int(spec[1]):
				sim.houses[100 + i] = Sim.HOUSE_EMPTY
			sim.truck.index = 8
			sim.truck.loaded = sim.truck.quota
			sim._truck_leaves()
			var what := "이상 %d, 빈집 %d, 이상 현상 %s" % [spec[0], spec[1], anomalies]
			var want: StringName = spec[2] if anomalies else spec[3]
			eq(sim.ending(), want, what)
			eq(sim.falls_short(), want == &"short", what + ", 모자란 납품인지")


func test_talk_and_reverse_count_noshadow_does_not() -> void:
	var sim := _gate_sim()
	_ship(sim, 1, Sim.NOSHADOW)
	_ship(sim, 1, Sim.TALK)
	_ship(sim, 1, Sim.TALK | Sim.NOSHADOW)
	_ship(sim, 1, Sim.REVERSE)
	_ship(sim, 1)
	eq(sim.truck.loaded, 3, "그림자 없는 것만 안 잡힘")
	eq(sim.houses.slice(0, 4), PackedInt32Array([2, 2, 1, 0]), "집 상태")


func test_two_lanes_never_overload() -> void:
	var sim := _gate_sim()
	put(sim, &"belt", 19, 4, S)
	put(sim, &"belt", 19, 6, N)
	for i in 100:
		for spec: Array in [[at(18, 5), W], [at(19, 4), N], [at(19, 6), S]]:
			feed(sim, spec[0], spec[1], P.PHONE, 0, true)
		run(sim, 1)
	eq([sim.truck.loaded, sim.ledger().shipped[P.PHONE]], [8, 8], "세 줄로 넣어도 8대만")


## 트럭마다 실은 대수, 걸린 시간, 이상한 집 수가 떠난 순서대로 남는다.
func test_records() -> void:
	var sim := _gate_sim()
	_ship(sim, 8)
	eq(sim.records, [{"index": 0, "loaded": 8, "quota": 8, "ticks": sim.tick - 1, "weird": 0, "tick": sim.tick - 1}], "1번 트럭")
	while sim.truck.state != &"loading":
		run(sim, 1)
	var arrived := sim.tick
	_ship(sim, 3, Sim.TALK)
	_ship(sim, 2)
	_ship(sim, 1, Sim.NOSHADOW)
	while sim.truck.state == &"loading":
		run(sim, 1)
	eq(sim.records.size(), 2, "두 대째")
	eq(sim.records[1], {"index": 1, "loaded": 5, "quota": 16, "ticks": 3600, "weird": 3, "tick": arrived + 3600}, "못 채우고 떠난 2번 트럭. 그림자 없는 것은 안 실린 것")
	eq(sim.records.map(func(r: Dictionary) -> int: return r.loaded).reduce(func(a: int, b: int) -> int: return a + b), 13, "합이 집 수와 같음")


## "처음이에요"는 뒤쪽 네 트럭의 시간만 넉넉하다.
func test_easy_limits() -> void:
	var hard := balance()
	var easy: Dictionary = Scenario.load_balance(Scenario.BALANCE_PATH, true)
	var limits := func(d: Dictionary) -> Array: return d["trucks"].map(func(t: Dictionary) -> int: return int(t["limit"]))
	eq(limits.call(hard), [-1, 3600, 3000, 3000, 3000, 2400, 2400, 2400, 2400], "보통")
	eq(limits.call(easy), [-1, 3600, 3000, 3000, 3000, 3000, 3000, 3000, 3000], "처음이에요")
	var sim := Sim.new(easy, 1994, true)
	sim._truck_arrives(5)
	eq(sim.truck.ticks_left, 3000, "판에도 그대로")
