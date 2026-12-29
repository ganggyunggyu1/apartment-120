extends "res://tests/night_kit.gd"
## 첫 줄만 깔고 구경하는 판. 이상 현상을 켰을 때와 껐을 때, 다른 시드에서


func test_one_line_left_alone() -> void:
	var r := _play("one_left_alone")
	_fresh(r)
	eq([r.trucks[0], r.trucks[1], r.sim.ending()], [8, 16, &"tainted"], "첫 줄만으로는 물든 납품")
	r = _play("one_left_alone", false)
	eq([r.sim.weird_houses(), r.sim.ending()], [0, &"short"], "이상 현상을 꺼도 많이 비면 모자란 납품 (빈집 %d)" % r.sim.empty_houses())
	# 끄면 트럭이 늦게 차서, 켠 판의 시각에 넣은 보상 고르기 하나가 이르다.
	eq(r.refused.map(func(c: Dictionary) -> String: return c.cmd.cmd), ["choose_reward"], "거절된 것은 때 이른 보상 고르기뿐")


func test_left_alone_on_other_seeds() -> void:
	var floors := {}
	for seed_value: int in [1, 2, 3]:
		var r := _play("one_left_alone", true, seed_value)
		floors[snapshot(r.sim)] = true
		eq(r.sim.ending(), &"tainted", "시드 %d도 물든 납품 (이상한 집 %d)" % [seed_value, r.sim.weird_houses()])
	eq(floors.size(), 3, "시드마다 이상한 것이 나오는 때가 다름")


## 이상한 게 안 나오게 1번 트럭 뒤로 아무것도 안 실으면 정상 납품이 아니다.
func test_shipping_nothing_is_not_clean() -> void:
	var r := _play("one_left_alone", true, 1994, func(sim: Sim, _player: Scenario) -> bool:
		if sim.truck.state == &"away" and sim.building_at(at(18, 10)) != null:
			ok(sim.remove_at(at(18, 10)).ok, "시험대를 치움")
		return false)
	eq([r.sim.weird_houses(), r.sim.houses.count(Sim.HOUSE_EMPTY)], [0, 352], "이상한 집은 없고 빈집만 352")
	eq(r.sim.ending(), &"short", "모자란 납품")
