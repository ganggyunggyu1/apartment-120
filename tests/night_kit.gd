extends "res://tests/kit.gd"
## tools/scenarios의 첫 밤 기록을 끝까지 다시 튼다. 화면이 재생하는 것과 같은 파일이다.
## 기대값은 재설계 문서 4절의 표다. 숫자를 바꿨으면 make_scenarios.gd로 기록부터 다시 만든다.


## 끝까지 돌리고 본 것을 돌려준다. 개수 합은 1초마다 본다. until이 true를 주면 거기서 멈춘다.
func _play(name: String, anomalies := true, seed_value := 1994, until := Callable()) -> Dictionary:
	var sim := new_sim(anomalies, seed_value)
	var player := scenario(name)
	var tainted := 0
	while sim.ending() == &"" and sim.tick < 40000:
		if until.is_valid() and until.call(sim, player):
			break
		player.pump(sim)
		sim.step()
		if sim.tick % 20 == 0 and not balanced(sim):
			break
		tainted += only(sim.take_events(), &"tainted").size()
	var trucks: Array = sim.records.map(func(r: Dictionary) -> int: return r.loaded)
	notes.append("%s, 이상 %s, 시드 %d: 트럭 %s, 마지막 %d초, 이상한 집 %d, 빈집 %d, 물든 기계 %d, 뒷문 %d대, 결말 %s" % [
		name, "켬" if anomalies else "끔", seed_value, trucks, sim.records[-1].ticks / 20 if not sim.records.is_empty() else 0,
		sim.weird_houses(), sim.houses.count(Sim.HOUSE_EMPTY), tainted, sim.back.paid, sim.ending()])
	return {"sim": sim, "trucks": trucks, "tainted": tainted, "refused": player.refused, "done": player.is_done()}


## 기록이 지금 숫자와 맞는지. 명령이 하나라도 거절되면 기록이 낡은 것이다.
func _fresh(r: Dictionary) -> void:
	eq([r.refused, r.done, r.sim.ending() != &""], [[] as Array[Dictionary], true, true], "명령이 다 먹고 끝까지 감")
	var sim: Sim = r.sim
	eq(sim.records.size(), 9, "트럭 기록 아홉 줄")
	eq(sim.records.map(func(t: Dictionary) -> int: return t.weird).reduce(func(a: int, b: int) -> int: return a + b), sim.weird_houses(), "트럭마다 적은 이상한 집의 합")
	eq(r.trucks.reduce(func(a: int, b: int) -> int: return a + b) + sim.houses.count(Sim.HOUSE_EMPTY), 360, "실은 집과 빈집을 합쳐 360")
