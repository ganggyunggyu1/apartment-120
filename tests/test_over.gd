extends "res://tests/kit.gd"
## 야근. 정상 납품 뒤에 트럭이 80대부터 8대씩 늘며 계속 온다. 이상한 집과 빈집은 야근부터 새로 세고, 첫 밤과 같은 수에서 끝난다.

const HouseGrid := preload("res://src/ui/house_grid.gd")
const LAST := 8                ## 첫 밤의 마지막 트럭(0부터)


## 첫 밤이 kind로 끝난 판. 집은 바로 채우고 마지막 트럭만 떠나보낸다.
func _ended(kind := &"clean", anomalies := true, easy := false) -> Sim:
	var sim := Sim.new(Scenario.load_balance(Scenario.BALANCE_PATH, easy), 1994, anomalies)
	put(sim, &"belt", 18, 5, E)
	sim.houses.fill(Sim.HOUSE_OK)
	for i in {&"clean": 0, &"tainted": 60, &"short": 0}[kind]:
		sim.houses[i] = Sim.HOUSE_WEIRD
	for i in {&"clean": 0, &"tainted": 0, &"short": 20}[kind]:
		sim.houses[i] = Sim.HOUSE_EMPTY
	sim._shipped[P.PHONE] = sim.houses.count(Sim.HOUSE_OK) + sim.houses.count(Sim.HOUSE_WEIRD)  # 장부를 집에 맞춘다
	sim._created[P.PHONE] = sim._shipped[P.PHONE]
	sim._conjured[P.PHONE] = sim._shipped[P.PHONE]
	sim._house_base = sim.houses.size() - 72
	sim.truck.index = LAST
	sim.truck.quota = 72
	sim.truck.loaded = 72
	sim._truck_leaves()
	eq(sim.ending(), kind, "첫 밤의 결말")
	sim.take_events()
	return sim


func _working(anomalies := true, easy := false) -> Sim:
	var sim := _ended(&"clean", anomalies, easy)
	ok(sim.start_overtime().ok, "야근 시작")
	return sim


## 온 트럭에 이상한 것 weird대와 정상 honest대를 싣고 떠나보낸다. 덜 실었으면 시간을 다 쓴 것으로 친다.
func _truck(sim: Sim, weird: int, honest: int) -> void:
	while sim.truck.state == &"away":
		sim.step()
	for i in weird + honest:
		var it := Sim.Item.new()
		it.kind = P.PHONE
		it.mask = Sim.TALK if i < weird else 0
		it.tested = true
		sim._created[P.PHONE] += 1
		sim._conjured[P.PHONE] += 1
		sim._ship(it)
	if sim.truck.loaded < sim.truck.quota:
		sim.truck.ticks_left = 1
	sim.step()


func test_only_after_a_clean_night() -> void:
	var fresh := new_sim(true)
	eq([fresh.can_overtime(), fresh.start_overtime().ok, fresh.is_overtime()], [false, false, false], "밤이 끝나기 전")
	for kind: StringName in [&"tainted", &"short"]:
		var bad := _ended(kind)
		var before := snapshot(bad)
		eq([bad.can_overtime(), bad.start_overtime().ok, bad.is_overtime(), snapshot(bad) == before], [false, false, false, true], "%s 뒤에는 못 함" % kind)
	var sim := _ended()
	var commands := sim.command_log.size()
	ok(sim.can_overtime(), "정상 납품 뒤에는 됨")
	ok(sim.start_overtime().ok, "시작")
	eq([sim.is_overtime(), sim.can_overtime(), sim.start_overtime().ok, sim.ending()], [true, false, false, &""], "두 번은 못 함. 결말은 다시 비어 있음")
	var started := only(sim.take_events(), &"overtime_started")
	eq([started.size(), started[0].index, started[0].quota], [1, 9, 80], "시작 이벤트")
	eq([sim.command_log.size(), sim.command_log.back().cmd], [commands + 1, "start_overtime"], "명령 기록에 남음")


func test_quotas_and_times() -> void:
	for easy: bool in [false, true]:
		var sim := _working(true, easy)
		eq([sim.truck.state, sim.truck.ticks_to_next], [&"away", 1800], "첫 트럭 전에는 90초")
		for want: Array in [[9, 80], [10, 88], [11, 96], [12, 104]]:
			while sim.truck.state == &"away":
				sim.step()
			eq([sim.truck.index, sim.truck.quota, sim.truck.loaded, sim.truck.ticks_left], [want[0], want[1], 0, 3000 if easy else 2400], "%d번 트럭, 처음이에요 %s" % [want[0] + 1, easy])
			_truck(sim, 0, want[1])
			eq([sim.truck.state, sim.truck.ticks_to_next], [&"away", 800], "다음 트럭은 40초 뒤")
			ok(balanced(sim), "장부")
		eq(sim.houses.size(), 360 + 80 + 88 + 96 + 104, "집은 온 트럭만큼 늘어남")


## 이상한 집과 빈집은 야근부터 다시 센다. 첫 밤의 집은 그대로 남는다.
func test_counts_start_over() -> void:
	var sim := _ended()
	for i in 40:
		sim.houses[i] = Sim.HOUSE_WEIRD
	for i in 19:
		sim.houses[100 + i] = Sim.HOUSE_EMPTY
	eq([sim.weird_houses(), sim.empty_houses()], [40, 19], "첫 밤")
	sim.start_overtime()
	eq([sim.weird_houses(), sim.empty_houses()], [0, 0], "야근 시작")
	_truck(sim, 7, 70)
	eq([sim.weird_houses(), sim.empty_houses(), sim.ending()], [7, 3, &""], "10번 트럭 뒤")
	eq(sim.houses.slice(0, 360).count(Sim.HOUSE_WEIRD), 40, "첫 밤의 집은 그대로")
	eq(sim.records.back(), {"index": 9, "loaded": 77, "quota": 80, "ticks": sim.records.back().ticks, "weird": 7, "tick": sim.tick}, "기록")


## [트럭마다 [이상한 것, 정상], 끝, 마지막 트럭]
func test_how_it_ends() -> void:
	for spec: Array in [
			[[[0, 61]], &"", 9],                              # 빈집 19
			[[[0, 60]], &"over_short", 9],                    # 빈집 20
			[[[0, 70], [0, 78]], &"over_short", 10],          # 빈집 10과 10
			[[[30, 50], [29, 59]], &"", 10],                  # 이상한 집 59
			[[[30, 50], [30, 58]], &"over_tainted", 10],      # 이상한 집 60
			[[[60, 0]], &"over_tainted", 9]]:                 # 둘 다 넘으면 이상한 집이 먼저
		var sim := _working()
		for load: Array in spec[0]:
			_truck(sim, load[0], load[1])
		eq([sim.ending(), sim.truck.index], [spec[1], spec[2]], "실은 것 %s" % [spec[0]])
		var events := sim.take_events()
		var ended := only(events, &"ended")
		if spec[1] == &"":
			eq([ended.size(), sim.truck.state], [0, &"away"], "계속")
			continue
		eq([ended.size(), ended[0].kind if ended else null, sim.truck.state], [1, spec[1], &"done"], "끝 이벤트 하나")
		eq(only(events, &"choice_offered").size(), spec[0].size() - 1, "끝난 트럭은 보상을 안 줌")
		eq(sim.can_overtime(), false, "야근 뒤에 또 야근은 없음")
		var before := sim.houses.size()
		for i in 4000:
			sim.step()
		eq([sim.houses.size(), sim.truck.state], [before, &"done"], "트럭이 더 안 옴")


## 이상 현상을 끈 판은 빈집으로만 끝난다.
func test_without_anomalies() -> void:
	var sim := _working(false)
	eq([sim.inventory[&"assembler"], sim.inventory[&"tester"]], [[0, 0], [0, 0]], "물든 것 대신 새 조립기가 보관함에 있음")
	_truck(sim, 0, 80)
	_truck(sim, 0, 68)
	eq(sim.ending(), &"over_short", "빈집 20")


## 구석에 물든 조립기가 놓여 있다. 이으면 재료 없이 두 배로 만들고, 잇기 전에는 하나만 물고 멈춘다.
func test_machine_in_the_corner() -> void:
	var sim := _ended()
	var stock := (sim.inventory[&"assembler"] as Array).duplicate()
	sim.start_overtime()
	var events := sim.take_events()
	var started: Dictionary = only(events, &"overtime_started")[0]
	eq(only(events, &"placed").size(), 0, "사람이 놓은 것이 아니라 놓는 소리와 귀띔이 안 나옴")
	var b: Sim.Building = sim.buildings.get(started.machine)
	if not ok(b != null, "바닥에 놓여 있음"):
		return
	eq([b.type, b.cell, b.dir, b.taint, sim.out_cell(b)], [&"assembler", at(18, 0), S, 3, at(18, 2)], "오른쪽 위 구석, 아래로 나옴")
	eq([sim.inventory[&"assembler"], sim.inventory[&"tester"].size()], [stock, 2], "보관함에는 시험대만 하나 더")
	eq(sim.undo_depth(), 0, "야근 앞의 일은 못 되돌림")
	var made := sim._created[P.PHONE]
	for i in 400:
		sim.step()
	eq(sim._created[P.PHONE] - made, 1, "안 이으면 하나 만들고 멈춤")
	ok(sim.place(&"tester", at(18, 2), S).ok, "시험대")
	put(sim, &"belt", 18, 3, E)
	put(sim, &"belt", 19, 3, S)
	put(sim, &"belt", 19, 4, S)
	while sim.truck.state == &"away":
		sim.step()
	run(sim, 200)
	made = sim._created[P.PHONE]
	run(sim, 800)
	eq(sim._created[P.PHONE] - made, 10, "트럭이 있으면 40초에 열 대. 재료는 없음")
	ok(sim.truck.loaded > 10 and sim.weird_houses() == sim.truck.loaded, "실린 것은 모두 이상한 집이 됨")
	ok(balanced(sim), "장부")


## 구석이 차 있으면 옆으로 가고, 나오는 칸에 벨트가 있으면 저절로 이어지지 않게 비킨다. 잡아 둔 자리도 피한다.
func test_corner_is_taken() -> void:
	var sim := _ended()
	put(sim, &"belt", 19, 0, S)
	put(sim, &"belt", 17, 2, E)
	sim.start_overtime()
	var b: Sim.Building = sim.buildings[only(sim.take_events(), &"overtime_started")[0].machine]
	eq([b.cell, sim.out_cell(b)], [at(16, 0), at(16, 2)], "막힌 데와 벨트를 피함")
	var full := _ended()
	for x in Sim.COLS:
		for y in Sim.ROWS:
			if full.building_at(at(x, y)) == null:
				full.place(&"belt", at(x, y), E)
	full.start_overtime()
	eq([only(full.take_events(), &"overtime_started")[0].machine, full.inventory[&"assembler"].back()], [0, 3], "자리가 없으면 보관함으로")


## 야근 트럭은 떠날 때마다 하나씩 고르게 한다.
func test_rewards() -> void:
	var sim := _working()
	sim.take_events()
	for quota: int in [80, 88]:
		_truck(sim, 0, quota)
		eq([only(sim.take_events(), &"choice_offered").size(), sim.pending_choice], [1, true], "%d대 뒤에 고르기" % quota)
		ok(sim.choose_reward(&"assembler").ok, "고름")


## 화면에 띄울 값. 첫 밤과 야근 모두 같은 함수로 묻는다.
func test_specs() -> void:
	var sim := new_sim(true)
	eq([sim.night_trucks(), sim.truck_spec(0).quota, sim.truck_spec(8).quota], [9, 8, 72], "첫 밤")
	eq([sim.truck_spec(9).quota, sim.truck_spec(10).quota, sim.truck_spec(14).quota], [80, 88, 120], "야근")
	eq([sim.truck_spec(0).limit, sim.truck_spec(9).limit, sim.truck_spec(4).gap, sim.truck_spec(9).gap], [-1, 2400, 1800, 800], "시간")
	eq([int(sim.reward_spec(4).choices), int(sim.reward_spec(9).choices), int(sim.reward_spec(30).choices)], [1, 1, 1], "보상")


## 완공 장면은 창밖의 세 동에만 있다. 야근 집은 이웃 동이라 완공 이벤트가 없다.
func test_no_block_scene() -> void:
	var sim := _working()
	for quota: int in [80, 88, 96, 104]:
		_truck(sim, 0, quota)
	eq(only(sim.take_events(), &"block_done").size(), 0, "완공 이벤트 없음")


## 야근 도중에 저장했다 불러도 뒤가 같다. 명령 기록만으로 다시 해도 같다. 밤을 처음부터 돌리면 오래 걸려서 9번 트럭이 와 있는 판에서 시작한다.
func test_save_and_replay() -> void:
	const PATH := "res://tools/scenarios/truck9.save.json"
	var sim: Sim = Scenario.load_state(PATH)
	if not ok(sim != null, "truck9를 읽음"):
		return
	var from := sim.tick
	var player := scenario("night_good")
	player.commands = player.commands.filter(func(c: Dictionary) -> bool: return int(c.tick) >= from)
	while sim.ending() == &"" and sim.tick < from + 3000:
		player.pump(sim)
		sim.step()
	eq(sim.ending(), &"clean", "잘하는 판")
	eq(sim.start_overtime().ok, true, "야근")
	for i in 2600:
		sim.step()
	eq([sim.is_overtime(), sim.truck.index, sim.truck.state], [true, 9, &"loading"], "10번 트럭이 와 있음")
	var twin := new_sim(true)
	ok(twin.from_dict(bytes_to_var(var_to_bytes(sim.to_dict()))), "불러옴")
	ok(snapshot(sim) == snapshot(twin), "그대로")
	for i in 1500:
		sim.step()
		twin.step()
	ok(snapshot(sim) == snapshot(twin), "1500틱 뒤에도 같음")
	eq([twin.weird_houses(), twin.empty_houses(), twin.is_overtime()], [sim.weird_houses(), sim.empty_houses(), true], "야근 셈도 같음")
	var again: Sim = Scenario.load_state(PATH)
	var hands := Scenario.new()
	hands.commands = JSON.parse_string(Scenario.to_text(sim.command_log.filter(func(c: Dictionary) -> bool: return int(c.tick) >= from)))
	while again.tick < sim.tick:
		hands.pump(again)
		again.step()
	eq(hands.refused, [] as Array[Dictionary], "명령을 다시 넣어도 거절이 없음")
	ok(snapshot(sim) == snapshot(again), "다시 해도 같음")


## 결과 화면의 동 그림은 뒤로 갈수록 높아지는데, 자리 밖으로 넘치지 않는다.
func test_house_picture_fits() -> void:
	var sim := _working()
	var grid := HouseGrid.new()
	var trucks: Array[Dictionary] = []
	for index in range(LAST + 1, LAST + 19):
		trucks.append({"index": index, "quota": int(sim.truck_spec(index).quota)})
		grid.show_overtime(sim.houses, 360, trucks)
		var tall := ceili(int(trucks.back().quota) / float(HouseGrid.COLS)) * HouseGrid.PITCH.y * grid.shrink()
		var wide := ((HouseGrid.BLOCK_WIDTH + HouseGrid.GAP) * mini(trucks.size(), HouseGrid.SHOWN) - HouseGrid.GAP) * grid.shrink()
		ok(tall <= HouseGrid.PITCH.y * HouseGrid.FLOORS + .01 and wide <= grid.custom_minimum_size.x + .01, "%d번 트럭까지: 높이 %.0f, 폭 %.0f" % [index + 1, tall, wide])
	grid.free()
