extends "res://tests/kit.gd"
## 뒷문과 일찍 시작하는 이상 현상


func _data() -> Dictionary:
	var data := balance()
	data["back_door"] = {"from_truck": 1, "price": 3, "step": 2}
	(data["fixed"] as Array).append({"type": "back_door", "cell": [10, 11], "dir": 0})
	return data


func test_only_odd_things() -> void:
	var sim := Sim.new(_data(), 1994, true)
	put(sim, &"belt", 9, 11, E)
	feed(sim, at(9, 11), W, P.PELLET)
	run(sim, 30)
	eq([sim.back.total, sim.status(sim.building_at(at(9, 11))).reason], [0, "멀쩡한 건 안 받아요"], "정상품")
	sim.remove_at(at(9, 11))
	put(sim, &"belt", 9, 11, E)
	var picks := []
	for i in 9:
		feed(sim, at(9, 11), W, [P.PELLET, P.SPEAKER, P.PHONE][i % 3], 1 << (i % 3) if i % 3 == 2 else 1)
		run(sim, 30)
		if sim.pending_choice:
			picks.append(i + 1)
			ok(sim.choose_reward(&"molder").ok, "하나 고름")
	eq([sim.back.total, picks, sim.back.price], [9, [3, 8], 7], "3개, 그다음 5개마다 하나")
	balanced(sim)


func test_closed_without_anomalies() -> void:
	var sim := Sim.new(_data(), 1994, false)
	ok(not sim.back.open, "이상 현상을 끄면 뒷문은 잠겨 있음")
	var door := sim.building_at(at(10, 11))
	eq(sim.status(door), {"state": &"idle", "reason": "뒷문이 아직 잠겨 있어요"}, "뒷문을 눌러 보면")
	put(sim, &"belt", 9, 11, E)
	feed(sim, at(9, 11), W, P.PHONE, Sim.TALK)
	run(sim, 60)
	eq(sim.back.total, 0, "잠긴 문은 안 받음")


## 3번 트럭이 오면 열리고, 열릴 때 한 번 알린다.
func test_opens_with_third_truck() -> void:
	var sim := new_sim(true)
	var opened := []
	for index in range(0, 5):
		if index > 0:
			sim._truck_arrives(index)
		opened.append(only(sim.take_events(), &"back_opened").size())
	eq(opened, [0, 0, 1, 0, 0], "3번 트럭 때 한 번")
	eq(sim.status(sim.building_at(at(19, 11))).reason, "", "열린 뒤")
