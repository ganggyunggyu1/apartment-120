extends "res://tests/kit.gd"
## step() 한 번에 걸리는 시간. 약속은 가장 큰 공장에서 가운데값 1ms 안이다. 컴퓨터가 바쁘면 흔들리니 세 번 재서 가장 빠른 것을 본다.

const LIMIT := 1000  ## μs


## 바닥 240칸을 뱀처럼 벨트로 채운 판. 마지막 칸은 폐기구거나 끊긴 벨트다.
func _snake(open_end: bool) -> Sim:
	var data := balance()
	data["fixed"] = []
	data["start_buildings"] = []
	data["start_inventory"] = {"trash": 1}
	var sim := Sim.new(data, 1994, true)
	for y in Sim.ROWS:
		for i in Sim.COLS:
			var x := i if y % 2 == 0 else Sim.COLS - 1 - i
			var last := i == Sim.COLS - 1
			if last and y == Sim.ROWS - 1 and open_end:
				sim.place(&"trash", at(x, y), E)
			else:
				sim.place(&"belt", at(x, y), S if last else (E if y % 2 == 0 else W))
	return sim


func _measure(sim: Sim, ticks: int, before: Callable) -> Array[int]:
	var best: Array[int] = []
	for round in 3:
		var times: Array[int] = []
		for i in ticks:
			before.call()
			var start := Time.get_ticks_usec()
			sim.step()
			times.append(Time.get_ticks_usec() - start)
			sim.take_events()
		times.sort()
		if best.is_empty() or times[ticks / 2] < best[ticks / 2]:
			best = times
	return best


func _report(name: String, sim: Sim, times: Array[int]) -> void:
	var middle := times[times.size() / 2]
	notes.append("%s: 물건 %d개, 가운데값 %dμs, 느린 1%% %dμs, 최대 %dμs" % [
		name, sim.items.size(), middle, times[times.size() * 99 / 100], times[-1]])
	ok(middle < LIMIT, "%s: 가운데값 %dμs, 약속은 %dμs" % [name, middle, LIMIT])


func test_480_items() -> void:
	for open_end: bool in [false, true]:
		var sim := _snake(open_end)
		var fill := func() -> void: feed(sim, at(0, 0), W, P.CASE)
		for i in 3000:
			fill.call()
			sim.step()
		ok(sim.items.size() >= 470, "바닥이 꽉 참 (%d개)" % sim.items.size())
		balanced(sim)
		_report("모두 움직임" if open_end else "모두 멈춤", sim, _measure(sim, 1000, fill))


## 잘하는 판의 9번 트럭. 기계 여덟 대에 벨트가 이어진, 사람이 짓는 가장 큰 공장이다.
func test_real_factory() -> void:
	for name: String in ["truck5", "truck9", "truck9_sick"]:
		var sim := Scenario.load_state("res://tools/scenarios/%s.save.json" % name)
		if ok(sim != null, "%s를 읽음" % name):
			_report(name, sim, _measure(sim, 700, func() -> void: pass))


## 바닥을 기계와 장치로 빈틈없이 채운 판. 이만큼은 못 짓지만 여기서도 약속을 지키는지 본다.
func test_crammed_floor() -> void:
	var data := balance()
	data["start_inventory"] = {"molder": 10, "winder": 10, "assembler": 20, "tester": 6, "filter": 20}
	var sim := Sim.new(data, 1994, false)
	belts(sim, [at(1, 3), at(5, 3)], E)
	belts(sim, [at(1, 8), at(5, 8)], E)
	var i := 0
	for type: StringName in [&"winder", &"molder", &"assembler", &"tester", &"filter"]:
		while not (sim.inventory[type] as Array).is_empty() and i < 2000:
			sim.place(type, at((i * 7 + i / 20) % 20, (i * 5 + i / 12) % 12), i % 4)
			i += 1
	for n in 240:
		var c := at(n % 20, n / 20)
		if n % 5 == 0:
			sim.place(&"splitter", c, E)
		else:
			sim.place(&"belt", c, (n / 3) % 4)
	eq(sim._grid.count(null), 0, "빈칸이 없음")
	run(sim, 600)
	var kinds := [P.CASE, P.SPEAKER, P.PHONE, P.PELLET, P.WIRE]
	var fill := func() -> void:
		for k in 8:
			feed(sim, at((sim.tick * 3 + k * 7) % 20, (sim.tick + k * 5) % 12), W, kinds[(sim.tick + k) % 5])
	for t in 600:
		fill.call()
		sim.step()
	balanced(sim)
	_report("빈틈없는 바닥, 놓인 것 %d개" % sim.buildings.size(), sim, _measure(sim, 700, fill))


## 저장은 60초마다 하던 도중에 일어나니 한 장(16ms)을 많이 넘기면 화면이 끊긴다.
func test_save_time() -> void:
	var sim := Scenario.load_state("res://tools/scenarios/truck9.save.json")
	var write: Array[int] = []
	var read: Array[int] = []
	var size := 0
	for i in 15:
		var start := Time.get_ticks_usec()
		var bytes := var_to_bytes(sim.to_dict())
		write.append(Time.get_ticks_usec() - start)
		size = bytes.size()
		start = Time.get_ticks_usec()
		var twin := new_sim(true)
		ok(twin.from_dict(bytes_to_var(bytes)), "읽음")
		read.append(Time.get_ticks_usec() - start)
	write.sort()
	read.sort()
	notes.append("저장 %dμs, 읽기 %dμs, %dKB" % [write[7], read[7], size / 1024])
	ok(write[7] < 16000, "저장이 한 장 안에 끝남 (%dμs)" % write[7])
