extends "res://tests/night_kit.gd"
## 여러 솜씨로 한 첫 밤. 기대값은 재설계 문서 4절의 표와 같다.


func test_good() -> void:
	var r := _play("night_good")
	_fresh(r)
	eq(r.trucks, [8, 16, 24, 32, 40, 48, 56, 64, 72], "아홉 대를 다 채움")
	eq(r.sim.ending(), &"clean", "정상 납품")
	ok(r.sim.weird_houses() <= 2 and r.sim.empty_houses() == 0, "이상한 집 %d, 빈집 %d" % [r.sim.weird_houses(), r.sim.empty_houses()])


func test_avg() -> void:
	var r := _play("night_avg")
	_fresh(r)
	eq([r.sim.ending(), r.sim.weird_houses() > 0, r.tainted > 0], [&"clean", true, true], "실수가 있어도 정상 납품")


func test_rough() -> void:
	var r := _play("night_rough")
	_fresh(r)
	eq(r.sim.ending(), &"short", "늦게 움직이면 빈집이 많아 모자란 납품 (이상한 집 %d, 빈집 %d)" % [r.sim.weird_houses(), r.sim.empty_houses()])


func test_neglect() -> void:
	var r := _play("night_neglect")
	_fresh(r)
	eq(r.sim.ending(), &"tainted", "내버려 두면 이상한 집이 많아 물든 납품")
	ok(r.sim.weird_houses() >= 200, "이상한 집 %d" % r.sim.weird_houses())


## 뒷문에 몰아 주면 기계를 많이 받는다.
func test_door() -> void:
	var r := _play("night_door")
	_fresh(r)
	eq(r.sim.ending(), &"clean", "정상 납품")
	ok(r.sim.back.paid >= 10, "뒷문에서 기계 %d대" % r.sim.back.paid)


## 마지막 차에만 물든 조립기를 쓰면 빨리 채우고도 정상 납품이다. 안 쓰면 같은 공장이 더 오래 걸린다.
func test_tainted_on_purpose() -> void:
	var r := _play("night_taint")
	_fresh(r)
	eq([r.trucks[-1], r.sim.ending()], [72, &"clean"], "72대를 다 채우고 정상 납품")
	ok(r.sim.records[-1].weird >= 10, "마지막 트럭에 이상한 집 %d" % r.sim.records[-1].weird)
	ok(r.sim.buildings.values().any(func(b: Sim.Building) -> bool: return b.type == &"assembler" and b.taint == 3), "물든 조립기가 줄에 있음")
	var last := [0]
	var without := _play("night_taint", true, 1994, func(sim: Sim, player: Scenario) -> bool:
		if sim.truck.index == 8 and sim.truck.state == &"loading" and player.cursor < player.commands.size():
			last[0] = player.commands.size() - player.cursor
			player.cursor = player.commands.size()
		return false)
	ok(last[0] >= 2, "마지막 명령 %d개를 뺌" % last[0])
	ok(without.sim.records[-1].ticks > r.sim.records[-1].ticks + 100, "안 쓰면 %d초, 쓰면 %d초" % [without.sim.records[-1].ticks / 20, r.sim.records[-1].ticks / 20])


func test_same_run_twice() -> void:
	var half := func(sim: Sim, _player: Scenario) -> bool: return sim.tick >= 9000
	var a := _play("night_rough", true, 1994, half)
	var b := _play("night_rough", true, 1994, half)
	ok(snapshot(a.sim) == snapshot(b.sim), "같은 시드와 명령이면 상태까지 같음")
