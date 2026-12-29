extends "res://tests/kit.gd"


## 조립기 (3,9)에서 동쪽으로 벨트가 이어진 판. 첫 칸은 (5,10).
func _line(last_x: int) -> Sim:
	var sim := new_sim()
	give(sim, &"filter", 2)
	give(sim, &"trash", 2)
	put(sim, &"assembler", 3, 9, E)
	belts(sim, [at(5, 10), at(last_x, 10)], E)
	return sim


func _ticks_until(sim: Sim, limit: int, done: Callable) -> int:
	for i in limit:
		if done.call():
			return i
		run(sim, 1)
	return -1


func test_mask_is_inherited_and_merged() -> void:
	var sim := new_sim()
	var b := put(sim, &"assembler", 12, 5, E)
	put(sim, &"belt", 14, 6, E)
	put(sim, &"tester", 15, 6, E)
	belts(sim, [at(16, 6), at(18, 6), at(18, 5)], E)
	feed(sim, at(12, 5), N, P.CASE, Sim.NOSHADOW)
	feed(sim, at(12, 6), S, P.SPEAKER, Sim.TALK)
	eq(b.taint, 2, "이상한 재료 두 개면 눈금 2칸")
	run(sim, 640)
	var events := sim.take_events()
	eq(only(events, &"made")[0].item_mask, Sim.NOSHADOW | Sim.TALK, "두 종류가 겹침")
	eq(only(events, &"tested")[0].said, true, "겹친 것도 말함")
	var shipped := only(events, &"shipped")
	eq([shipped[0].counted, shipped[0].house], [false, -1], "그림자가 없으면 대수에 안 잡힘")
	eq([sim.truck.loaded, sim.houses.count(0)], [0, 360], "트럭과 집에 안 잡힘")
	eq(sim.ledger().uncounted[P.PHONE], 1, "안 잡힌 출하로 셈")


func test_molder_keeps_mask_of_any_pellet() -> void:
	var sim := new_sim()
	feed(sim, at(7, 2), W, P.PELLET)
	feed(sim, at(7, 2), W, P.PELLET, Sim.NOSHADOW)
	feed(sim, at(7, 2), W, P.PELLET)
	feed(sim, at(7, 2), W, P.PELLET)
	put(sim, &"belt", 8, 3, E)
	run(sim, 170)
	var masks := only(sim.take_events(), &"made").map(func(e: Dictionary) -> int: return e.item_mask)
	eq(masks, [Sim.NOSHADOW, 0], "둘 가운데 하나만 이상해도 케이스가 이상함. 다음 것은 정상")


func test_gauge_and_taint_trashes_buffer() -> void:
	var sim := new_sim()
	var b := sim.building_at(at(6, 2))
	feed(sim, at(7, 2), W, P.PELLET)
	for i in 3:
		feed(sim, at(7, 2), W, P.PELLET, Sim.NOSHADOW)
	var events := sim.take_events()
	eq(only(events, &"gauge").map(func(e: Dictionary) -> int: return e.taint), [1, 2, 3], "눈금이 한 칸씩")
	eq(only(events, &"tainted")[0].id, b.id, "물든 기계")
	eq(sim.ledger().trashed[P.PELLET], 4, "재료 칸에 있던 네 개를 버린 것으로 셈")
	ok(balanced(sim), "합이 맞음")


func _bag_masks(sim: Sim, kind: int, count: int) -> Array:
	var bag: Sim.Bag = sim._bags[kind]
	return range(count).map(func(_i: int) -> int: return bag.draw())


func test_bags_are_exact() -> void:
	var expect := {P.WIRE: [10, 1, Sim.TALK], P.PELLET: [30, 3, Sim.NOSHADOW], P.PHONE: [12, 5, Sim.REVERSE]}
	var slots := {}
	for seed_value: int in [1, 2, 3, 1994]:
		for kind: int in expect:
			var sim := new_sim(true, seed_value)
			var size: int = expect[kind][0]
			ok(_bag_masks(sim, kind, size * 2).all(func(m: int) -> bool: return m == 0), "시작 전에는 안 나옴")
			sim._truck_arrives(expect[kind][1] - 1)
			ok(_bag_masks(sim, kind, size).all(func(m: int) -> bool: return m == 0), "한 트럭 앞에서는 안 나옴")
			sim._truck_arrives(expect[kind][1])
			for bag in 5:
				var masks := _bag_masks(sim, kind, size)
				eq(masks.count(expect[kind][2]), 1, "%d개마다 하나" % size)
				slots[[kind, masks.find(expect[kind][2])]] = true
	ok(slots.size() > 20, "자리가 섞임 (%d가지)" % slots.size())


## 줄이 밀려 있어도 새 종류의 첫 이상품은 그 트럭이 와 있는 동안 조립기에 닿는다.
## 조립기까지 이어진 줄에서 가장 가까운 부품 하나가 바뀐다.
func test_first_odd_part_is_near() -> void:
	for spec: Array in [[1, P.SPEAKER, Sim.TALK], [3, P.CASE, Sim.NOSHADOW]]:
		var sim := new_sim(true)
		belts(sim, [at(3, 10), at(9, 10)], E)
		put(sim, &"assembler", 10, 9, E)
		var near := feed(sim, at(3, 10), W, spec[1])
		run(sim, 12)
		var other := feed(sim, at(8, 10), N, P.WIRE)
		run(sim, 12)
		var fresh := feed(sim, at(3, 10), W, spec[1])
		sim._truck_arrives(spec[0] - 1)
		eq(near.mask, 0, "한 트럭 앞에서는 그대로")
		sim._truck_arrives(spec[0])
		eq([near.mask, fresh.mask, other.mask], [spec[2], 0, 0], "조립기에 가까운 부품 하나만 바뀐다")
		var from: int = P.WIRE if spec[1] == P.SPEAKER else P.PELLET
		var size: int = sim._bags[from].size
		eq(_bag_masks(sim, from, size).count(spec[2]), 0, "첫 묶음의 하나를 앞당긴 것이라 첫 묶음에는 더 없다")
		eq(_bag_masks(sim, from, size).count(spec[2]), 1, "다음 묶음부터는 하나씩")
		sim._truck_arrives(spec[0])
		eq(fresh.mask, 0, "한 번만 바뀐다")
	var calm := new_sim(false)
	put(calm, &"belt", 9, 10, E)
	put(calm, &"assembler", 10, 9, E)
	var it := feed(calm, at(9, 10), W, P.SPEAKER)
	calm._truck_arrives(1)
	eq(it.mask, 0, "이상 현상을 끄면 안 바뀐다")


## 잘못 끌다 남긴 토막이나 시험대로 가는 줄에 걸린 부품은 조립기에 안 닿으니 건너뛴다.
func test_first_odd_part_skips_dead_ends() -> void:
	for with_line: bool in [true, false]:
		var sim := new_sim(true)
		belts(sim, [at(2, 10), at(4, 10)], E)          # 끊긴 토막
		belts(sim, [at(14, 1), at(16, 1)], E)          # 시험대로 가는 줄
		put(sim, &"tester", 17, 1, E)
		belts(sim, [at(10, 0), at(12, 0), at(12, 1), at(10, 1)], N)  # 빙빙 도는 고리
		var stuck: Array[Sim.Item] = [
			feed(sim, at(2, 10), W, P.SPEAKER), feed(sim, at(14, 1), W, P.SPEAKER), feed(sim, at(10, 0), N, P.SPEAKER)]
		run(sim, 40)
		give(sim, &"splitter")
		put(sim, &"assembler", 12, 6, E)
		belts(sim, [at(5, 6), at(8, 6)], E)
		put(sim, &"splitter", 9, 6, E)
		belts(sim, [at(10, 6), at(11, 6)], E)
		var good: Sim.Item = null
		if with_line:
			good = feed(sim, at(5, 6), W, P.SPEAKER)
			run(sim, 6)
			feed(sim, at(5, 6), W, P.SPEAKER)
		sim._truck_arrives(1)
		eq(stuck.map(func(it: Sim.Item) -> int: return it.mask), [0, 0, 0], "조립기에 못 닿는 것은 그대로")
		var size: int = sim._bags[P.WIRE].size
		if with_line:
			eq(good.mask, Sim.TALK, "조립기로 가는 줄에서 앞선 것이 바뀜")
			eq(_bag_masks(sim, P.WIRE, size).count(Sim.TALK), 0, "첫 묶음에는 더 없음")
		else:
			eq(_bag_masks(sim, P.WIRE, size).count(Sim.TALK), 1, "앞당길 것이 없으면 첫 묶음에서 하나 나옴")


## 처음 가르치면 그 판별기를 곧 지나갈 하나가 앞당겨 이상해진다. 다 만든 인터폰, 스피커, 재료 순서로 찾는다.
func test_first_lesson_shows_soon() -> void:
	for want: int in [P.PHONE, P.SPEAKER, P.WIRE]:
		var sim := new_sim(true)
		give(sim, &"filter", 2)
		belts(sim, [at(3, 10), at(9, 10)], E)
		put(sim, &"assembler", 10, 9, E)
		var out := sim.out_cell(sim.building_at(at(10, 9)))
		put(sim, &"belt", out.x, out.y, E)
		put(sim, &"filter", out.x + 1, out.y, E)
		put(sim, &"belt", out.x + 2, out.y, E)
		belts(sim, [at(3, 5), at(9, 5)], E)
		put(sim, &"filter", 10, 5, E)
		put(sim, &"belt", 11, 5, E)
		sim._truck_arrives(1)
		var near := feed(sim, at(3, 10), W, P.SPEAKER)
		var wire := feed(sim, at(3, 5), W, P.WIRE)
		run(sim, 12)
		var far := feed(sim, at(3, 10), W, P.SPEAKER)
		var phone := feed(sim, out, W, P.PHONE) if want == P.PHONE else null
		var all: Array[Sim.Item] = [phone, near, wire, far]
		var masks := func() -> Array: return all.map(func(it: Sim.Item) -> int: return 0 if it == null else it.mask)
		var wipe := func() -> void:
			for it in all:
				if it != null:
					it.mask = 0
		wipe.call()
		var spots := [at(10, 5), at(out.x + 1, out.y)]
		if want != P.WIRE:
			spots.reverse()
		_hold_odd(sim)
		ok(sim.teach(spots[0]).ok, "가르친다")
		eq(masks.call(), {P.PHONE: [1, 0, 0, 0], P.SPEAKER: [0, 1, 0, 0], P.WIRE: [0, 0, 1, 0]}[want], "그 판별기로 갈 것 하나만 바뀐다")
		wipe.call()
		_hold_odd(sim)
		ok(sim.teach(spots[1]).ok, "하나 더 가르친다")
		eq(masks.call(), [0, 0, 0, 0], "이미 아는 종류면 안 바뀐다")


func _hold_odd(sim: Sim) -> void:
	sim.hand = Sim.Item.new()
	sim.hand.kind = P.PHONE
	sim.hand.mask = Sim.TALK


func test_filter_every_kind() -> void:
	for kind: int in [P.PELLET, P.WIRE, P.CASE, P.SPEAKER, P.PHONE]:
		for flipped: bool in [false, true]:
			var sim := new_sim()
			give(sim, &"filter")
			give(sim, &"trash")
			var filter := put(sim, &"filter", 5, 9, E)
			put(sim, &"belt", 6, 9, E)
			put(sim, &"belt", 5, 10, S)
			put(sim, &"belt", 5, 8, N)
			if flipped:
				ok(sim.flip_filter(at(5, 9)).ok, "뒤집기")
			feed(sim, at(5, 9), W, kind, Sim.TALK)
			run(sim, 12)
			eq(sim.building_at(at(6, 9)).lane.size(), 1, "안 배웠으면 앞으로")
			filter.taught = Sim.TALK
			var side := at(5, 8) if flipped else at(5, 10)
			for mask: int in [Sim.TALK, Sim.TALK | Sim.NOSHADOW]:
				var before := sim.building_at(side).lane.size()
				feed(sim, at(5, 9), W, kind, mask)
				run(sim, 12)
				eq(sim.building_at(side).lane.size(), before + 1, "종류 %d 비트 %d를 옆길로" % [kind, mask])
			var it := feed(sim, at(5, 9), W, kind, Sim.NOSHADOW)
			run(sim, 12)
			ok(it != null and it.cell == at(6, 9), "안 배운 종류는 앞으로")


func test_filter_side_blocked() -> void:
	var sim := new_sim()
	give(sim, &"filter")
	var filter := put(sim, &"filter", 5, 9, E)
	belts(sim, [at(3, 9), at(4, 9)], E)
	put(sim, &"belt", 6, 9, E)
	filter.taught = Sim.TALK
	feed(sim, at(5, 9), W, P.WIRE, Sim.TALK)
	feed(sim, at(4, 9), W, P.WIRE)
	run(sim, 60)
	eq(filter.lane.size(), 1, "옆길이 없으면 들고 기다림")
	eq(sim.status(filter).state, &"blocked", "막힘 상태")
	eq(sim.building_at(at(6, 9)).lane.size(), 0, "앞으로 새지 않음")
	put(sim, &"belt", 5, 10, S)
	run(sim, 30)
	eq([sim.building_at(at(5, 10)).lane.size(), sim.building_at(at(6, 9)).lane.size()], [1, 1], "옆길이 생기면 다시 흐름")


func test_teach_rules() -> void:
	var sim := new_sim()
	give(sim, &"filter", 2)
	put(sim, &"filter", 5, 9, E)
	put(sim, &"filter", 5, 11, E)
	put(sim, &"belt", 3, 9, E)
	eq(sim.teach(at(5, 9)).ok, false, "빈손으로는 못 가르침")
	var plain := feed(sim, at(3, 9), W, P.WIRE)
	sim.grab(plain.id)
	eq(sim.teach(at(5, 9)).ok, false, "정상품은 안 됨")
	sim.discard_hand()
	sim.grab(feed(sim, at(3, 9), W, P.WIRE, Sim.TALK).id)
	eq(sim.teach(at(3, 9)).ok, false, "판별기에만")
	sim.take_events()
	eq(sim.teach(at(5, 9)).mask, Sim.TALK, "말하는 것을 배움")
	eq(only(sim.take_events(), &"taught")[0].mask, Sim.TALK, "배운 이벤트")
	eq(sim.shelf[0].mask, Sim.TALK, "가르친 것은 선반으로")
	sim.grab(feed(sim, at(3, 9), W, P.PHONE, Sim.TALK | Sim.NOSHADOW).id)
	eq(sim.teach(at(5, 11)).mask, Sim.NOSHADOW, "겹친 것은 아직 안 배운 종류부터")
	for i in 5:
		sim.grab(feed(sim, at(3, 9), W, P.WIRE, Sim.TALK).id)
		sim.teach(at(5, 9))
	eq(sim.shelf.count(null), 0, "선반 여섯 칸이 참")
	eq(sim.ledger().trashed[P.WIRE], 1 + 1, "자리가 없으면 버린 것으로")
	balanced(sim)


func test_reverse_walks_back() -> void:
	var sim := _line(14)
	var b := sim.building_at(at(3, 9))
	var it := feed(sim, at(5, 10), W, P.PHONE, Sim.REVERSE)
	eq(_ticks_until(sim, 100, func() -> bool: return it.reversing), 40, "40단위 뒤 돌아섬")
	eq(only(sim.take_events(), &"reversed")[0].item_id, it.id, "돌아선 이벤트")
	eq(sim.item_point(it), at(90, 105), "네 칸 끝에서 돌아섬")
	for i in 200:
		feed(sim, at(5, 10), W, P.CASE)  # 뒤에 줄이 이어져 와도 부딪히지 않는다.
		if i % 2 == 1 and sim.items.has(it.id):
			eq(sim.item_point(it).x, 90 - (i + 1) / 2 + 1, "두 틱에 1단위")
		run(sim, 1)
		if not sim.items.has(it.id):
			eq(i + 1, 82, "80단위를 돌아와 닿음")
			break
	var events := sim.take_events()
	eq(only(events, &"swallowed")[0].id, b.id, "조립기가 되삼킴")
	eq([b.taint, sim.ledger().swallowed[P.PHONE]], [1, 1], "눈금 1칸, 되삼킴 1대")


func test_reverse_path_removed() -> void:
	var sim := _line(14)
	var it := feed(sim, at(5, 10), W, P.PHONE, Sim.REVERSE)
	_ticks_until(sim, 100, func() -> bool: return it.reversing)
	sim.remove_at(at(6, 10))
	run(sim, 70)
	ok(not sim.items.has(it.id), "빈 칸에 닿으면 떨어짐")
	eq([sim.ledger().trashed[P.PHONE], sim.building_at(at(3, 9)).taint], [1, 0], "버린 것으로 세고 눈금은 그대로")
	# 밟고 있는 벨트를 치운 경우
	sim = _line(14)
	it = feed(sim, at(5, 10), W, P.PHONE, Sim.REVERSE)
	_ticks_until(sim, 100, func() -> bool: return it.reversing)
	run(sim, 10)
	sim.remove_at(it.cell)
	eq(sim.ledger().trashed[P.PHONE], 1, "밟은 벨트를 치우면 바로 떨어짐")
	balanced(sim)
	# 조립기를 치운 경우
	sim = _line(14)
	it = feed(sim, at(5, 10), W, P.PHONE, Sim.REVERSE)
	_ticks_until(sim, 100, func() -> bool: return it.reversing)
	sim.remove_at(at(3, 9))
	run(sim, 100)
	eq([sim.ledger().trashed[P.PHONE], sim.ledger().swallowed[P.PHONE]], [1, 0], "조립기가 없으면 떨어짐")


func test_reverse_rotated_path_still_works() -> void:
	var sim := _line(14)
	var it := feed(sim, at(5, 10), W, P.PHONE, Sim.REVERSE)
	_ticks_until(sim, 100, func() -> bool: return it.reversing)
	sim.rotate_at(at(6, 10), N)
	run(sim, 100)
	eq(sim.building_at(at(3, 9)).taint, 1, "벨트 방향이 바뀌어도 지나온 길로 돌아감")


func test_reverse_filtered_or_shipped() -> void:
	var sim := _line(7)
	var filter := put(sim, &"filter", 8, 10, E)
	belts(sim, [at(9, 10), at(12, 10)], E)
	belts(sim, [at(8, 11), at(12, 11)], E)
	filter.taught = Sim.REVERSE
	var it := feed(sim, at(5, 10), W, P.PHONE, Sim.REVERSE)
	run(sim, 200)
	eq([it.cell, it.reversing], [at(12, 11), false], "넷째 칸의 판별기가 골라내면 더는 돌아서지 않음")
	# 다섯째 칸이면 늦다.
	sim = _line(8)
	filter = put(sim, &"filter", 9, 10, E)
	filter.taught = Sim.REVERSE
	it = feed(sim, at(5, 10), W, P.PHONE, Sim.REVERSE)
	run(sim, 60)
	eq(it.reversing, true, "다섯째 칸이면 이미 돌아섬")
	# 네 칸 안에 실으면 이상한 집이 된다.
	sim = new_sim()
	put(sim, &"belt", 16, 5, E)
	put(sim, &"tester", 17, 5, E)
	put(sim, &"belt", 18, 5, E)
	feed(sim, at(16, 5), W, P.PHONE, Sim.REVERSE)
	run(sim, 80)
	eq([sim.truck.loaded, sim.houses[0]], [1, Sim.HOUSE_WEIRD], "대수에는 들어가고 이상한 집")


func test_reverse_grab_and_tainted_target() -> void:
	var sim := _line(14)
	var b := sim.building_at(at(3, 9))
	var it := feed(sim, at(5, 10), W, P.PHONE, Sim.REVERSE)
	_ticks_until(sim, 100, func() -> bool: return it.reversing)
	run(sim, 15)
	ok(sim.grab(it.id).ok, "기어오는 것을 집음")
	eq([sim.hand.id, sim.hand.reversing], [it.id, false], "손에 들면 멈춤")
	run(sim, 100)
	eq(b.taint, 0, "집었으면 눈금이 안 오름")
	sim.discard_hand()
	b.taint = 3
	it = feed(sim, at(5, 10), W, P.PHONE, Sim.REVERSE)
	run(sim, 140)
	eq([b.taint, sim.ledger().swallowed[P.PHONE]], [3, 1], "물든 조립기도 되삼키고 눈금은 3칸 그대로")


func test_reverse_through_devices() -> void:
	var sim := new_sim()
	give(sim, &"splitter")
	give(sim, &"filter")
	put(sim, &"assembler", 3, 9, E)
	put(sim, &"splitter", 5, 10, E)
	put(sim, &"filter", 6, 10, E)
	put(sim, &"tester", 7, 10, E)
	belts(sim, [at(8, 10), at(12, 10)], E)
	var it := feed(sim, at(5, 10), W, P.PHONE, Sim.REVERSE)
	var ticks := _ticks_until(sim, 200, func() -> bool: return it.reversing)
	ok(ticks > 40, "시험 시간만큼 늦게 돌아섬 (%d틱)" % ticks)
	run(sim, 100)
	eq(sim.building_at(at(3, 9)).taint, 1, "분배기, 판별기, 시험대를 지나 돌아옴")


func test_reverse_in_queue() -> void:
	var sim := _line(8)  # 네 칸에서 끊긴 벨트
	var it := feed(sim, at(5, 10), W, P.PHONE, Sim.REVERSE)
	run(sim, 100)
	eq([it.cell, it.pos, it.reversing], [at(8, 10), 9, false], "39단위에서 막히면 기다림")
	put(sim, &"belt", 9, 10, E)
	run(sim, 1)
	eq([it.reversing, it.cell], [true, at(9, 10)], "한 단위 더 가면 돌아섬")


func test_reverse_only_from_clean_assembler() -> void:
	var sim := new_sim(true)
	sim._truck_arrives(5)
	var b := put(sim, &"assembler", 3, 9, E)
	give(sim, &"trash")
	put(sim, &"trash", 5, 10, E)
	for i in 24:
		feed(sim, b.cell, W, P.CASE)
		feed(sim, b.cell, W, P.SPEAKER)
		run(sim, 160)
	var masks := only(sim.take_events(), &"made").filter(func(e: Dictionary) -> bool: return e.id == b.id).map(func(e: Dictionary) -> int: return e.item_mask)
	eq([masks.size(), masks.count(Sim.REVERSE)], [24, 2], "정상 조립기 24대에 2대")
	b.taint = 2
	sim._gauge_up(b)
	run(sim, 24 * 80)
	masks = only(sim.take_events(), &"made").filter(func(e: Dictionary) -> bool: return e.id == b.id).map(func(e: Dictionary) -> int: return e.item_mask)
	eq([masks.size(), masks.count(Sim.TALK)], [24, 24], "물든 조립기는 말하는 것만")


## 8번 트럭부터는 알갱이에도 말하는 것이 섞인다. 구리선 쪽 판별기만으로는 케이스를 타고 온 것을 못 막는다.
func test_pellets_talk_from_eighth_truck() -> void:
	var talkers := func(index: int, anomalies: bool) -> Array:
		var sim := new_sim(anomalies)
		give(sim, &"trash", 2)
		for y: int in [3, 8]:
			belts(sim, [at(1, y), at(3, y)], E)
			put(sim, &"trash", 4, y, E)
		sim._truck_arrives(index)
		var seen := {}
		for i in 160 * 20:
			sim.step()
			for it: Sim.Item in sim.items.values():
				seen[it.id] = [it.kind, it.mask & Sim.TALK]
		var all := seen.values()
		return [all.count([P.PELLET, Sim.TALK]), all.count([P.WIRE, Sim.TALK]), all.count([P.PELLET, Sim.TALK]) + all.count([P.PELLET, 0])]
	var before: Array = talkers.call(6, true)
	var after: Array = talkers.call(7, true)
	eq([before[0], before[1] > 0], [0, true], "7번 트럭까지는 구리선에만 %s" % [before])
	ok(after[0] >= after[2] / 20 - 1 and after[0] <= after[2] / 20 + 1 and after[0] > 0, "8번부터 알갱이 스무 개에 하나 %s" % [after])
	eq(talkers.call(7, false).slice(0, 2), [0, 0], "이상 현상을 끄면 없음")


## 처음 말하는 것 셋은 시험대가 12초씩 붙잡아 집어 들 틈을 준다. 한 번이라도 가르쳤으면 바로 지나간다.
func test_first_talkers_wait_on_tester() -> void:
	for taught: bool in [false, true]:
		var sim := new_sim()
		give(sim, &"trash")
		give(sim, &"filter")
		put(sim, &"tester", 5, 9, E)
		put(sim, &"trash", 6, 9, E)
		if taught:
			put(sim, &"filter", 9, 11, E).taught = Sim.TALK
		var waits: Array[int] = []
		for mask: int in [0, Sim.TALK, Sim.TALK, 0, Sim.TALK, Sim.TALK]:
			sim.take_events()
			feed(sim, at(5, 9), W, P.PHONE, mask)
			waits.append(_ticks_until(sim, 400, func() -> bool: return not only(sim.take_events(), &"trashed").is_empty()))
		var short: int = waits[0]
		var held: Array = waits.map(func(t: int) -> bool: return t >= 240)
		eq(held, [false, not taught, not taught, false, not taught, false], "처음 셋만 오래: %s" % [waits])
		ok(short < 100, "정상품은 바로 지나감: %d" % short)
		var copy := new_sim()
		copy.from_dict(sim.to_dict())
		eq(copy._lessons, sim._lessons, "저장해도 센 것이 남음")


func test_voice() -> void:
	var sim := new_sim()
	sim._lessons = sim._lesson_count
	give(sim, &"trash")
	put(sim, &"tester", 5, 9, E)
	put(sim, &"trash", 6, 9, E)
	var said := func(mask: int) -> bool:
		feed(sim, at(5, 9), W, P.PHONE, mask)
		run(sim, 61)
		return only(sim.take_events(), &"tested")[0].said
	for i in 10:
		eq(said.call(0), true, "1번 트럭의 정상품은 다 말함")
	sim._truck_leaves()
	sim._truck_arrives(1)
	var spoken := 0
	for i in 16:
		spoken += int(said.call(0))
		eq(said.call(Sim.TALK), true, "말하는 것은 늘 말함")
	eq(spoken, 2, "그 뒤 정상품은 8대에 1대")


func test_anomaly_switch() -> void:
	var on := new_sim(true)
	var off := new_sim(false)
	for sim: Sim in [on, off]:
		belts(sim, [at(1, 8), at(6, 8)], E)
		put(sim, &"winder", 7, 7, E)
	run(on, 500)
	run(off, 500)
	eq(snapshot(on), snapshot(off), "2번 트럭 전에는 켠 판과 끈 판이 같음")
	off._truck_arrives(8)
	belts(off, [at(9, 8), at(15, 8)], E)
	run(off, 1500)
	ok(off.items.values().all(func(it: Sim.Item) -> bool: return it.mask == 0), "끄면 끝까지 이상품이 없음")
