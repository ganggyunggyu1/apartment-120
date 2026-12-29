extends "res://tests/kit.gd"
## 공장 맥박. 상황마다 모자란 것 하나를 맞게 말하는지, 예상 대수가 실제와 가까운지

const Pulse := preload("res://src/sim/pulse.gd")


func _dive(sim: Sim, x: int, y: int, dir: int, reach: int) -> void:
	var r := sim.place(&"tunnel", at(x, y), dir, reach)
	ok(r.ok, "지하 (%d,%d): %s" % [x, y, r.reason])


## 새 자리의 첫 줄에 조립기 n대
func _line(n := 1) -> Sim:
	var data: Dictionary = Scenario.load_balance("res://data/night1.json").duplicate(true)
	data["trucks"][0]["quota"] = 999
	var sim := Sim.new(data, 1994, false)
	give(sim, &"assembler", 4)
	give(sim, &"molder", 2)
	give(sim, &"winder", 2)
	give(sim, &"filter", 3)
	belts(sim, [at(1, 3), at(5, 3)], E)
	belts(sim, [at(1, 8), at(5, 8)], E)
	put(sim, &"winder", 6, 7, E)
	belts(sim, [at(8, 3), at(8, 3)], E)
	belts(sim, [at(8, 8), at(9, 8)], E)
	var spots := [9, 12, 15, 17].slice(0, n)
	for i in n:
		var x: int = spots[i]
		put(sim, &"assembler", x, 5, S)
		belts(sim, [at(x, 4), at(x, 4)], S)
		belts(sim, [at(x + 1, 7), at(x + 1, 7)], N)
		_dive(sim, x, 7, S, 2)
		if i + 1 < n:
			put(sim, &"splitter", x, 3, E)
			put(sim, &"splitter", x + 1, 8, E)
			belts(sim, [at(x + 1, 3), at(spots[i + 1] - 1, 3)], E)
			if x + 2 <= spots[i + 1]:
				belts(sim, [at(x + 2, 8), at(spots[i + 1], 8)], E)
		else:
			put(sim, &"belt", x, 3, S)
			put(sim, &"belt", x + 1, 8, N)
	belts(sim, [at(9, 10), at(17, 10)], E)
	put(sim, &"tester", 18, 10, E)
	belts(sim, [at(19, 10), at(19, 6)], N)
	return sim


func _watch(sim: Sim, seconds: int) -> Dictionary:
	var pulse := Pulse.new(sim)
	for i in seconds:
		for t in 20:
			sim.step()
		pulse.sample()
	balanced(sim)
	return pulse.neck()


func test_each_shortage() -> void:
	eq(_watch(_line(1), 120).get("what"), &"assembler", "사출기 1, 권선기 1, 조립기 1")
	var got := _watch(_line(3), 150)
	ok(got.get("what") in [&"molder", &"winder"] and got.why == "busy", "조립기 3대에 부품 기계 하나씩: %s" % got)
	var sim := _line(1)
	sim.remove_at(at(3, 3))
	eq(_watch(sim, 120), {"what": "raw", "kind": P.PELLET, "why": "raw"}, "알갱이 줄이 끊김")
	sim = _line(1)
	sim.remove_at(at(9, 8))
	eq(_watch(sim, 120), {"what": "line", "kind": P.SPEAKER, "why": "line"}, "스피커 줄이 끊김")
	sim = _line(2)
	for i in 3:
		sim._gauge_up(sim.building_at(at(6, 7)))
	eq(_watch(sim, 30).get("why"), "tainted", "물든 권선기가 앞에 있음")
	eq(_watch(sim, 90), {"what": &"winder", "why": "tainted", "id": sim.building_at(at(6, 7)).id}, "조립기까지 다 물든 뒤에도 앞의 권선기부터")
	sim = _line(3)
	for x: int in [9, 12]:
		for i in 3:
			sim._gauge_up(sim.building_at(at(x, 5)))
	eq(_watch(sim, 270).get("what"), &"tester", "말하는 것이 몰려 시험대가 밀림")
	# 3번 줄: 조립기만 다 물들었고 앞은 멀쩡함
	sim = _line(1)
	for i in 3:
		sim._gauge_up(sim.building_at(at(9, 5)))
	eq(_watch(sim, 30), {"what": &"assembler", "why": "tainted", "id": sim.building_at(at(9, 5)).id}, "조립기가 다 물듦")
	# 8번 줄: 인터폰이 나갈 데가 없음
	sim = _line(1)
	sim.remove_at(at(12, 10))
	eq(_watch(sim, 240), {"what": "ahead", "why": "full"}, "인터폰이 앞에서 막힘")


## 이상한 것이 나온 적이 없으면 빈 판별기를 나무라지 않는다. 가르칠 것이 없기 때문이다.
func test_blank_filter() -> void:
	var sim := _line(1)
	sim.remove_at(at(17, 10))
	put(sim, &"filter", 17, 10, E)
	ok(_watch(sim, 30).get("why") != "blank", "아직 가르칠 것이 없음")
	put(sim, &"belt", 2, 1, E)
	sim._note_odd(feed(sim, at(2, 1), W, P.WIRE, Sim.TALK))
	eq(_watch(sim, 30), {"what": &"filter", "why": "blank", "id": sim.building_at(at(17, 10)).id}, "안 가르친 판별기")
	sim.building_at(at(17, 10)).taught = Sim.TALK
	ok(_watch(sim, 1).get("why") != "blank", "가르치면 말하지 않음")


func test_forecast() -> void:
	var sim := _line(1)
	run(sim, 1800)
	sim.truck.quota = 60
	sim.truck.ticks_left = 3000
	var pulse := Pulse.new(sim)
	for i in 60:
		for t in 20:
			sim.step()
		pulse.sample()
	var guess := pulse.forecast()
	while sim.truck.ticks_left > 1:
		sim.step()
	ok(absi(guess - sim.truck.loaded) <= 2, "예상 %d, 실제 %d" % [guess, sim.truck.loaded])
	notes.append("예상 %d, 실제 %d" % [guess, sim.truck.loaded])


## 판별기가 골라낸 인터폰은 트럭에 안 실리니 예상에서 뺀다.
func test_forecast_skips_diverted() -> void:
	var sim := _line(1)
	sim.truck.ticks_left = 2000
	give(sim, &"filter")
	sim.remove_at(at(14, 10))
	put(sim, &"filter", 14, 10, E).taught = Sim.TALK
	belts(sim, [at(14, 11), at(17, 11)], E)
	var pulse := Pulse.new(sim)
	var before := pulse.forecast()
	feed(sim, at(12, 10), W, P.PHONE)
	eq(pulse.forecast(), before + 1, "멀쩡한 것은 셈")
	feed(sim, at(13, 10), W, P.PHONE, Sim.TALK)
	run(sim, 30)
	eq(pulse.forecast(), before + 1, "옆길로 빠진 것은 안 셈")
