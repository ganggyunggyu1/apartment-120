extends "res://tests/kit.gd"
## 아무렇게나 만져도 개수가 맞고, 저장했다 이어 하거나 기록을 다시 틀어도 똑같은지. 한 시드에 명령 2,000번씩

const TYPES: Array[StringName] = [&"belt", &"belt", &"belt", &"tunnel", &"splitter", &"trash", &"molder", &"winder", &"assembler", &"tester", &"filter"]
const TRIES := 2000


## 기계가 많고, 이상한 것이 자주 나오고, 트럭이 빨리 도는 판이라야 구석이 많이 나온다.
func _data() -> Dictionary:
	var data := balance()
	data["start_inventory"] = {"molder": 2, "winder": 3, "assembler": 4, "tester": 2, "filter": 4}
	for key: String in data["anomalies"]:
		data["anomalies"][key]["one_in"] = 3
		data["anomalies"][key]["from_truck"] = 1
	data["anomalies"]["reverse"]["one_in"] = 2
	data["back_door"]["from_truck"] = 1
	for spec: Dictionary in data["trucks"]:
		spec["limit"] = 900
	return data


func _first_line(sim: Sim) -> void:
	belts(sim, [at(1, 3), at(5, 3)], E)
	belts(sim, [at(1, 8), at(5, 8)], E)
	put(sim, &"winder", 6, 7, E)
	put(sim, &"assembler", 9, 5, S)
	belts(sim, [at(8, 3), at(9, 3), at(9, 4)], S)
	belts(sim, [at(8, 8), at(10, 8), at(10, 7)], N)
	ok(sim.place(&"tunnel", at(9, 7), S, 2).ok, "지하")
	belts(sim, [at(9, 10), at(17, 10)], E)
	put(sim, &"tester", 18, 10, E)
	belts(sim, [at(19, 10), at(19, 6)], N)


## 손놀림 하나. 거절돼도 된다. [이름, 됐는지]
func _poke(sim: Sim, rng: RandomNumberGenerator, held: Dictionary) -> Array:
	var c := at(rng.randi_range(0, 19), rng.randi_range(0, 11))
	var area := Rect2i(c, at(rng.randi_range(1, 5), rng.randi_range(1, 4)))
	var dir := rng.randi_range(0, 3)
	var what: String = ["place", "place", "place", "remove", "rotate", "flip", "undo", "redo", "redo", "move", "turn", "copy", "paste",
		"plan", "unplan", "many", "grab", "grab", "teach", "teach", "shelf", "scrap", "undo_to", "redo_to", "redo_to"][rng.randi_range(0, 24)]
	var r := {"ok": false}
	match what:
		"place":
			r = sim.place(TYPES[rng.randi_range(0, TYPES.size() - 1)], c, dir, rng.randi_range(2, 5))
		"remove":
			r = sim.remove_at(c)
		"rotate":
			r = sim.rotate_at(c, dir)
		"flip":
			for b: Sim.Building in sim.buildings.values():
				if b.type == &"filter":
					r = sim.flip_filter(b.cell)
		"undo":
			r = sim.undo()
		"redo":
			r = sim.redo()
		"undo_to":
			if rng.randi_range(0, 2) == 0:
				r = sim.undo_to(sim.undo_depth() - rng.randi_range(1, 6))
		"redo_to":
			r = sim.redo_to(sim.redo_depth() - rng.randi_range(1, 6))
		"move":
			r = sim.move(sim.cells_in(area), at(rng.randi_range(-3, 3), rng.randi_range(-3, 3)))
		"turn":
			r = sim.turn(sim.cells_in(area), rng.randi_range(1, 3))
		"copy":
			held.clip = sim.copy(sim.cells_in(area))
			r = {"ok": not (held.clip as Array).is_empty()}
		"paste":
			var clip: Array[Dictionary] = held.get("clip", [] as Array[Dictionary])
			for i in rng.randi_range(0, 3):
				clip = Sim.turn_clip(clip)
			r = sim.paste(clip, c)
		"plan":
			r = sim.plan(TYPES[rng.randi_range(6, 10)], c, dir, rng.randi_range(0, 1) == 1)
		"unplan":
			r = sim.unplan(sim.plans[rng.randi_range(0, sim.plans.size() - 1)].cell if not sim.plans.is_empty() else c)
		"many":
			if rng.randi_range(0, 2) == 0:
				r = sim.remove_many(sim.cells_in(area))
		"grab":
			if not sim.items.is_empty():
				r = sim.grab(sim.items.keys()[rng.randi_range(0, sim.items.size() - 1)])
		"teach":
			for b: Sim.Building in sim.buildings.values():
				if b.type == &"filter" and sim.hand != null:
					r = sim.teach(b.cell)
		"shelf":
			r = [sim.hand_to_shelf, sim.discard_hand, sim.shelf_to_hand.bind(rng.randi_range(0, 5))][rng.randi_range(0, 2)].call()
		"scrap":
			if rng.randi_range(0, 2) == 0:
				r = sim.scrap_at(c)
	if sim.pending_choice:
		sim.choose_reward(TYPES[rng.randi_range(6, 10)])
	return [what, r.ok]


## 칸 표, 건물 목록, 물건 목록, 보관함, 자리가 서로 맞는지
func _sound(sim: Sim) -> bool:
	var seen := 0
	for b: Sim.Building in sim.buildings.values():
		for c in sim.cells_of(b):
			seen += 1
			if sim.building_at(c) != b:
				return ok(false, "%d틱: %s의 칸 %s가 어긋남" % [sim.tick, b.type, c])
		for it in b.lane:
			if sim.items.get(it.id) != it or it.cell != b.cell:
				return ok(false, "%d틱: %s 위의 물건이 어긋남" % [sim.tick, b.type])
	if sim._grid.size() - sim._grid.count(null) != seen:
		return ok(false, "%d틱: 주인 없는 칸이 있음" % sim.tick)
	if (sim.inventory[&"filter"] as Array).size() != sim.stored_filters.size():
		return ok(false, "%d틱: 판별기 수와 기억 칸 수가 다름" % sim.tick)
	for i in sim.plans.size():
		var p: Dictionary = sim.plans[i]
		if sim._floor_reason(p.cell, Sim._size_of(p.type)) != "" or sim._plan_over(Rect2i(p.cell, Sim._size_of(p.type))) != p:
			return ok(false, "%d틱: 자리가 겹침 %s" % [sim.tick, p])
	return balanced(sim)


func _machines(sim: Sim) -> Dictionary:
	var out := {}
	for type: StringName in sim.inventory:
		out[type] = sim._count_of(type)
	return out


func _wander(seed_value: int) -> void:
	var data := _data()
	var sim := Sim.new(data, seed_value, true)
	_first_line(sim)
	run(sim, 400)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var held := {}
	var done := {}
	var owned := _machines(sim)
	var twins: Array = []
	for i in TRIES:
		var got := _poke(sim, rng, held)
		done[got[0]] = done.get(got[0], 0) + int(got[1])
		if got[0] in ["undo", "redo", "undo_to", "redo_to", "paste", "move", "turn", "plan", "unplan", "many"] and not sim.pending_choice:
			for type: StringName in owned:  # 되돌리기와 붙이기로 기계가 늘거나 줄지 않는다.
				if sim._count_of(type) != owned[type] and only(sim._events, &"reward").is_empty():
					ok(false, "%d번째 %s 뒤 %s가 %d대에서 %d대로" % [i, got[0], type, owned[type], sim._count_of(type)])
		if not _sound(sim):
			return
		if i % 250 == 125:
			var twin := Sim.new(data, seed_value, true)
			ok(twin.from_dict(bytes_to_var(var_to_bytes(sim.to_dict()))), "저장한 것을 읽음")
			ok(snapshot(sim) == snapshot(twin), "%d틱: 불러온 상태가 같음" % sim.tick)
			twins.append([twin, sim.command_log.size(), i + 200])
		for t in 3:
			sim.step()
		sim.take_events()
		owned = _machines(sim)
		for t: Array in twins.duplicate():
			var player := Scenario.new()
			player.commands = sim.command_log.slice(t[1])
			while t[0].tick < sim.tick:
				player.pump(t[0])
				t[0].step()
			t[1] += player.cursor
			if i >= t[2] or not player.refused.is_empty():
				ok(player.refused.is_empty() and snapshot(sim) == snapshot(t[0]), "%d틱: 이어 한 판도 똑같이 감 %s" % [sim.tick, player.refused.slice(0, 1)])
				twins.erase(t)
	var again := Sim.new(data, seed_value, true)
	eq(replay(sim, again, true), [] as Array[Dictionary], "시드 %d: 다시 틀 때 거절 없음" % seed_value)
	ok(snapshot(sim) == snapshot(again), "시드 %d: 기록을 다시 틀면 같음" % seed_value)
	ok(done.values().all(func(n: int) -> bool: return n > 0), "모든 손놀림이 한 번은 통함 %s" % done)
	notes.append("시드 %d: 통한 것 %s, 되삼킴 %d, 뒷문 %d, 인터폰 %d" % [seed_value, done, sim._swallowed[P.PHONE], sim.back.total, sim._created[P.PHONE]])


func test_seed_1() -> void:
	_wander(1)


func test_seed_2() -> void:
	_wander(2)


func test_seed_3() -> void:
	_wander(3)


func test_seed_4() -> void:
	_wander(4)


func test_seed_5() -> void:
	_wander(5)


## 되돌리기와 다시 하기를 50번 섞어도 장부가 맞고, 끝까지 다시 하면 되돌리기 전 바닥이다.
## 이상 현상을 켜면 다시 놓을 때 눈금이 적은 기계부터 나와서 눈금은 달라질 수 있다. 그래서 끄고 본다.
func test_undo_redo_fifty_times() -> void:
	var sim := Sim.new(_data(), 7, false)
	_first_line(sim)
	run(sim, 300)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var number := RegEx.create_from_string("\\[\\d+, &")
	var shape := func() -> String:
		var ids: Array = Array(number.sub(snapshot(sim, false), "[&", true).split("[&"))
		ids.sort()
		return str(ids)
	var before: String = shape.call()
	var depth := sim.undo_depth()
	for i in 50:
		if rng.randi_range(0, 1) == 0:
			sim.undo_to(sim.undo_depth() - rng.randi_range(1, 8))
		else:
			sim.redo_to(sim.redo_depth() - rng.randi_range(1, 8))
		run(sim, 10)
		if not _sound(sim):
			return
	sim.redo_to(0)
	eq(sim.undo_depth(), depth, "기록 수가 처음과 같음")
	ok(shape.call() == before, "바닥이 처음과 같음")
