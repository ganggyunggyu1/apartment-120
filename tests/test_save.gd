extends "res://tests/kit.gd"
## 아무 때나 저장했다 불러도 그 뒤가 똑같이 흘러가는지


func test_save_anywhere() -> void:
	var data: Dictionary = Scenario.load_balance("res://data/night1.json")
	var log: Array = JSON.parse_string(FileAccess.get_file_as_string("res://tools/scenarios/night_rough.json"))
	var sim := Sim.new(data, 1994, true)
	var player := Scenario.new()
	player.commands = log
	var twins: Array = []
	var most := 0
	var bytes := 0
	while sim.tick < 27000 and sim.ending() == &"":
		player.pump(sim)
		if sim.tick % 1499 == 700:
			var start := Time.get_ticks_usec()
			var raw := var_to_bytes(sim.to_dict())
			var twin := Sim.new(data, 1994, true)
			twin.from_dict(bytes_to_var(raw))
			most = maxi(most, Time.get_ticks_usec() - start)
			bytes = maxi(bytes, raw.size())
			ok(snapshot(sim) == snapshot(twin), "%d틱: 불러온 상태가 같음" % sim.tick)
			var hands := Scenario.new()
			hands.commands = log
			hands.cursor = player.cursor
			twins.append([twin, hands, sim.tick + 1400])
		sim.step()
		for t: Array in twins.duplicate():
			if t[0].tick < sim.tick - 1:
				t[1].pump(t[0])
			t[1].pump(t[0])
			t[0].step()
			if t[0].tick >= t[2]:
				ok(snapshot(sim) == snapshot(t[0]), "%d틱까지 간 뒤에도 같음" % sim.tick)
				twins.erase(t)
	notes.append("저장하고 불러오기 가장 오래 %dμs, 가장 큰 파일 %dKB, 끝 %s" % [most, bytes / 1024, sim.ending()])


## 못 읽는 저장은 까닭을 말하고, 하던 판은 손대지 않는다.
func test_refuses_other_games() -> void:
	var sim := Scenario.load_state("res://tools/scenarios/truck5.save.json")
	if not ok(sim != null, "truck5를 읽음"):
		return
	var good := sim.to_dict()
	var fresh := new_sim(true)
	put(fresh, &"belt", 3, 5, E)
	var before := snapshot(fresh)
	var spoil := func(change: Callable) -> Dictionary:
		var d := good.duplicate(true)
		change.call(d)
		return d
	const OLD := "버전이 달라서 이 판은 이어할 수 없어요"
	const BROKEN := "저장 파일을 읽을 수 없어요"
	for spec: Array in [
			["판 번호", OLD, func(d: Dictionary) -> void: d.version -= 1],
			["숫자 지문", OLD, func(d: Dictionary) -> void: d.mark = "다른 숫자"],
			["빈 사전", OLD, func(d: Dictionary) -> void: d.clear()],
			["물건 목록이 없음", BROKEN, func(d: Dictionary) -> void: d.erase("items")],
			["집이 없음", BROKEN, func(d: Dictionary) -> void: d.plain.erase(&"houses")],
			["집이 글자", BROKEN, func(d: Dictionary) -> void: d.plain[&"houses"] = "360"],
			["선반 칸 수", BROKEN, func(d: Dictionary) -> void: d.shelf.pop_back()],
			["묶음이 없음", BROKEN, func(d: Dictionary) -> void: d.bags.clear()]]:
		var bad: Dictionary = spoil.call(spec[2])
		eq([fresh.save_problem(bad), fresh.from_dict(bad), snapshot(fresh) == before], [spec[1], false, true], spec[0])
	eq([fresh.save_problem(good), fresh.from_dict(good), snapshot(fresh) == snapshot(sim)], ["", true, true], "멀쩡한 것")
	# 숫자가 하나라도 다르면, "처음이에요"와 "해 봤어요"도, 이상 현상을 켠 판과 끈 판도 서로 안 섞인다.
	var tuned := balance()
	tuned["trucks"][3]["quota"] = 33
	eq(Sim.new(tuned, 1994, true).from_dict(good), false, "물량이 다른 판")
	eq(Sim.new(Scenario.load_balance(Scenario.BALANCE_PATH, true), 1994, true).from_dict(good), false, "처음이에요")
	eq(new_sim(false).from_dict(good), false, "이상 현상을 끈 판")


## tools/scenarios의 중간 판이 지금 규칙과 숫자로 만든 것인지. 기록을 그 틱까지 틀면 똑같아야 한다.
## 숫자를 고치기 앞 판의 저장에는 뒤에 더한 것이 없다. 그래도 열리고, 없던 것은 처음 값에서 시작한다.
func test_opens_saves_from_before() -> void:
	for easy: bool in [false, true]:
		var sim := Scenario.load_state("res://tools/scenarios/truck9.save.json")
		var old := sim.to_dict()
		old.mark = Sim.OLD_MARKS[int(easy)]
		for key in Sim.SAVE_LATER:
			old.plain.erase(key)
		var extra := 0
		for slot: int in old.bags.keys():
			if slot >= Sim._KIND_COUNT:
				old.bags.erase(slot)
				extra += 1
		eq(extra, 1, "뒤에 더한 이상 묶음 하나")
		var back := Sim.new(Scenario.load_balance(Scenario.BALANCE_PATH, easy), 1, true)
		eq(back.save_problem(old), "", "옛 저장에 문제 없음")
		if not ok(back.from_dict(old), "옛 저장이 열림"):
			continue
		run(back, 1200)
		ok(back.ledger().ok and back.tick == sim.tick + 1200, "이어서 돌아감")


func test_saved_scenes_are_fresh() -> void:
	for spec: Array in [["truck5", "night_good", 5], ["truck9", "night_good", 9], ["truck9_sick", "night_neglect", 9]]:
		var saved := Scenario.load_state("res://tools/scenarios/%s.save.json" % spec[0])
		if not ok(saved != null, "%s를 읽음. 못 읽으면 make_scenarios.gd를 다시 돌린다" % spec[0]):
			continue
		eq([saved.truck.index + 1, saved.truck.state], [spec[2], &"loading"], "%s는 %d번 트럭이 와 있는 판" % [spec[0], spec[2]])
		var sim := new_sim(true)
		var player := scenario(spec[1])
		while sim.tick < saved.tick:
			player.pump(sim)
			sim.step()
		ok(snapshot(sim) == snapshot(saved), "%s가 %s의 %d틱과 같음" % [spec[0], spec[1], saved.tick])
		balanced(saved)


## 다시 할 것과 트럭 기록도 저장을 건너간다.
func test_keeps_redo_and_records() -> void:
	var sim := Scenario.load_state("res://tools/scenarios/truck5.save.json")
	eq(sim.records.size(), 4, "떠난 트럭 네 대")
	var depth := sim.undo_depth()
	belts(sim, [at(18, 0), at(18, 3)], S)
	sim.undo_to(depth)
	var twin := new_sim(true)
	ok(twin.from_dict(bytes_to_var(var_to_bytes(sim.to_dict()))), "읽음")
	eq([twin.records, twin.redo_depth(), twin.undo_depth()], [sim.records, 4, depth], "그대로")
	eq(twin.redo_to(0).count, 4, "이어 한 판에서 다시 하기")
	ok(twin.building_at(at(18, 3)) != null, "벨트가 돌아옴")
