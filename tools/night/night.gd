extends SceneTree
## 첫 밤을 여러 솜씨로 끝까지 돌려 본다. 사람 손이 할 수 있는 명령만 쓴다.
## Godot --headless --audio-driver Dummy --path . --script tools/night/night.gd -- --policy=good --seed=1994
##
## 솜씨: good 잘함 · avg 보통(--slow=틱, 처음 400) · neglect 늘리기만 함 · one 첫 줄만 깔고 구경 · taint 마지막 차에만 물든 조립기를 씀(--at=트럭)
##       farm 권선기를 일부러 물들여 뒷문에 댐 · trash 뒷문을 안 씀 · hoard 1번 트럭을 막고 쌓음. 앞에 off_를 붙이면 이상 현상을 끈다.
## --easy=1 "처음이에요" · --save=<이름> tools/scenarios/<이름>.json에 명령 기록 · --snap=5:40:truck5 5번 트럭이 오고 40초 뒤의 판을 truck5.save.json에
## --verbose=1 일지 · --map=1 바닥 그림 · --guess=1 예상 대수 · --gaps=1 빈틈 · --replay=1 기록을 다시 돌려 같은지 · --set=trucks.2.limit:2000 숫자 바꾸기
##
## 밤 하나에 한가한 컴퓨터로 10초쯤 걸린다. 한 번에 하나씩 돌린다.

const Sim := preload("res://src/sim/factory_sim.gd")
const Scenario := preload("res://src/sim/scenario.gd")
const Pulse := preload("res://src/sim/pulse.gd")
const E := 0
const S := 1
const W := 2
const N := 3

var sim: Sim
var pulse: Pulse
var smart := false
var said := {}
var guess: Array[String] = []
var last_neck := ""
var policy := ""
var bal: Dictionary
var rows: Array[String] = []
var log_: Array[String] = []
var arrive := 0
var weird0 := 0
var picks := 0
var first := {}
var taints := 0
var swaps := 0
var ops := 0
var verbose := false
var teach_jobs: Array[Dictionary] = []   # {kind, bit, cell}
var wants: Array[StringName] = []
var replace_tainted := true
var farm_spots: Array = []
var farm_line := false
var mixing := false
var mixed := {}
var deeds: Array[int] = []               # 손을 쓴 시각(초)
var easy := false
var save_as := ""                        # 명령 기록을 남길 이름
var snaps: Array[PackedStringArray] = []  # [트럭 번호, 온 뒤 초, 이름]


func arg(name: String, other: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.get_slice("=", 1)
	return other


func _initialize() -> void:
	verbose = arg("verbose", "") != ""
	mixing = arg("map", "") != ""
	easy = arg("easy", "") != ""
	save_as = arg("save", "")
	_slow = arg("slow", "400").to_int()
	bal = Scenario.load_balance(Scenario.BALANCE_PATH, easy)
	for one in arg("snap", "").split(",", false):
		snaps.append(one.split(":"))
	for key in arg("set", "").split(";", false):
		var parts := key.split(":")
		_patch(parts[0].split("."), parts[1].to_int())
	for p in arg("policy", "good").split(","):
		for sd in arg("seed", "1994").split(","):
			_play(p, sd.to_int())
	quit()


func _patch(path: PackedStringArray, value: int) -> void:
	var at: Variant = bal
	for i in path.size() - 1:
		at = at[path[i].to_int()] if at is Array else at[path[i]]
	at[path[-1]] = value


func _play(p: String, sd: int) -> void:
	policy = p
	sim = Sim.new(bal, sd, not p.begins_with("off_"))
	pulse = Pulse.new(sim)
	smart = arg("smart", "1") == "1"
	guess = []; last_neck = ""; said = {}
	rows = []; log_ = []; arrive = 0; weird0 = 0; picks = 0; first = {}; taints = 0; swaps = 0; ops = 0
	teach_jobs = []; farm_spots = []; farm_line = false; replace_tainted = true; deeds = []; wants = []
	call("_p_" + p.trim_prefix("off_"))
	while sim.ending() == &"" and sim.tick < 40000:
		_tick()
	var book := sim.ledger()
	print("%s 시드%d | %s | 이상 %d 빈집 %d → %s | 물듦 %d 갈아끼움 %d | 뒷문 %d개로 %d대 | 공장 시계 %d:%02d | 손놀림 %d | 장부 %s" % [
		p, sd, " ".join(rows), sim.weird_houses(), sim.houses.count(3), sim.ending(), taints, swaps, sim.back.total, sim.back.paid,
		sim.tick / 1200, sim.tick / 20 % 60, ops, "맞음" if book.ok else str(book.problems)])
	if save_as != "":
		var file := FileAccess.open("res://tools/scenarios/%s.json" % save_as, FileAccess.WRITE)
		file.store_string(Scenario.to_text(sim.command_log))
		file.close()
	if arg("replay", "") != "":
		_replay(sd)
	if arg("gaps", "") != "":
		_print_gaps()
	if arg("guess", "") != "":
		print("    예상(초:대)→실제 ", guess)
	if verbose:
		print("   ", "\n    ".join(log_))
		var machines := []
		for b: Sim.Building in sim.buildings.values():
			if b.role == 1:
				machines.append("%s%s 눈금%d %s" % [b.type, b.cell, b.taint, sim.status(b).reason])
		print("    기계: ", machines)
		for b: Sim.Building in sim.buildings.values():
			var st := sim.status(b)
			if b.role != 1 and st.state == &"blocked" and st.reason != "앞이 꽉 찼어요":
				print("    막힘: ", b.type, b.cell, " ", st.reason)


func note(what: String) -> void:
	log_.append("%d:%02d %s" % [sim.tick / 1200, sim.tick / 20 % 60, what])


# ------------------------------------------------ 한 틱, 저절로 하는 일

func _tick() -> void:
	if sim.pending_choice:
		_pick()
	sim.step()
	for shot in snaps:
		if sim.truck.state == &"loading" and sim.truck.index == shot[0].to_int() - 1 and sim.tick - sim.truck.since == shot[1].to_int() * 20:
			Scenario.write_state(sim, "res://tools/scenarios/%s.save.json" % shot[2], easy, "%s번 트럭이 오고 %s초 뒤. 솜씨 %s" % [shot[0], shot[1], policy])
	if sim.tick % 20 == 0:
		pulse.sample()
		var at := (sim.tick - arrive) / 20
		if sim.truck.state == &"loading" and sim.truck.index > 0 and at in [20, 40, 60, 90] :
			said[at] = pulse.forecast()
		var n := str(pulse.neck(false))
		if n != last_neck and sim.tick % 200 == 0:
			last_neck = n
			note("맥박 분당 %.1f, 예상 %d, 모자란 것 %s" % [pulse.per_minute(), pulse.forecast(), n])
	if mixing:
		for it: Sim.Item in sim.items.values():
			var seen: Dictionary = mixed.get_or_add(it.cell, {})
			seen[it.kind] = true
	for e in sim.take_events():
		match e.type:
			&"truck_arrived":
				arrive = sim.tick
				note("%d번 트럭 %d대" % [e.index + 1, e.quota])
			&"truck_left":
				if e.index > 0:
					guess.append("%d번 %s→%d" % [e.index + 1, str(said).replace(" ", ""), e.loaded])
				said = {}
				rows.append("%d/%d(%d초,이상%d)" % [e.loaded, e.quota, (sim.tick - arrive) / 20, sim.weird_houses() - weird0])
				weird0 = sim.weird_houses()
				if mixing and e.index in [4, 8]:
					_map(e.index)
			&"tainted":
				taints += 1
				note("%s 물듦" % sim.buildings[e.id].type)
			&"gauge":
				note("%s 눈금 %d" % [sim.buildings[e.id].type, e.taint])
			&"back_opened", &"early_odd", &"choice_offered":
				note(str(e.type))
			&"tested":
				if e.mask and not first.has(e.mask):
					first[e.mask] = sim.tick
					note("첫 이상한 말/물건 시험대에 mask %d" % e.mask)
			&"shipped":
				if not e.counted and not first.has(&"ghost"):
					first[&"ghost"] = 1
					note("대수에 안 잡힌 한 대")
			&"reversed":
				if not first.has(&"rev"):
					first[&"rev"] = 1
					note("처음 돌아섬")


## 고르기. 자리가 잡힌 것부터.
func _pick() -> void:
	var type: StringName = &"assembler"
	if not wants.is_empty():
		type = wants.pop_front()
	elif policy.ends_with("avg"):
		for b: Sim.Building in sim.buildings.values():
			if b.role == 1 and b.taint >= 3 and not _has(b.type):
				type = b.type
				break
		var n := pulse.neck(false)
		if smart and n.get("what") is StringName:
			type = n["what"]
	if sim.choose_reward(type).ok:
		picks += 1
		note("골라 받음 %s" % type)
	else:
		sim.choose_reward(&"filter")


func _wait(ticks: int) -> void:
	for i in ticks:
		_tick()


func _until(done: Callable, limit := 40000) -> bool:
	while not done.call():
		if sim.tick > limit or sim.ending() != &"":
			return false
		_tick()
	return true


func _must(r: Dictionary) -> void:
	if not r.ok:
		note("못 함: %s" % r.reason)


func _deed(what := "") -> void:
	ops += 1
	deeds.append(sim.tick / 20)
	if what != "":
		note(what)


func _place(type: StringName, x: int, y: int, dir: int, reach := 0) -> void:
	_wait(12)
	var cell := Vector2i(x, y)
	var b := sim.building_at(cell)
	if b != null and b.type == &"belt":
		sim.remove_at(cell)
	_deed()
	_must(sim.place(type, cell, dir, reach))


## 꺾이는 점을 따라 끈다. 이미 있는 벨트를 곧게 가로지르면 저절로 지하로 지난다.
func _drag(points: Array, last_dir: int) -> void:
	_wait(16)
	_deed()
	var path: Array[Vector2i] = [Vector2i(points[0][0], points[0][1])]
	for p: Array in points.slice(1):
		var goal := Vector2i(p[0], p[1])
		var step := (goal - path[-1]).sign()
		while path[-1] != goal:
			path.append(path[-1] + step)
	var i := 0
	while i < path.size():
		_wait(1)
		var dir: int = Sim.DIRS.find(path[i + 1] - path[i]) if i + 1 < path.size() else last_dir
		var k := i + 1
		while k < path.size() and sim.building_at(path[k]) != null:
			k += 1
		if k > i + 1 and k < path.size() and Sim.DIRS.find(path[k] - path[k - 1]) == dir:
			_must(sim.place(&"tunnel", path[i], dir, k - i))
			i = k + 1
			continue
		if sim.building_at(path[i]) == null:
			_must(sim.place(&"belt", path[i], dir))
		else:
			sim.rotate_at(path[i], dir)
		i += 1


func _gone(index: int) -> bool:
	return sim.truck.index > index or (sim.truck.index == index and sim.truck.state != &"loading")


## 이상한 것이 벨트에 보이면 3초쯤 뒤 집어서 가르친다.
func _teach(kinds: Array, bit: int, x: int, y: int, only_seen := false) -> void:
	if not sim.anomalies_on():  # 가르칠 것이 안 나온다.
		return
	var found := {}
	if not _until(func() -> bool:
		for it: Sim.Item in sim.items.values():
			if kinds.has(it.kind) and it.mask & bit and (not only_seen or it.tested):
				found["it"] = it
				return true
		return false, sim.tick + (800 if policy.ends_with("avg") else 40000)):
		# 그 물건이 안 보이면 하던 일로 돌아갔다가 보일 때 다시 온다.
		if policy.ends_with("avg"):
			_hook(func() -> bool: return sim.items.values().any(func(it: Sim.Item) -> bool: return kinds.has(it.kind) and it.mask & bit and (not only_seen or it.tested)),
				func() -> void: _teach(kinds, bit, x, y, only_seen))
			if y == 3:  # 무엇을 찾는지 알게 됐으니 알갱이나 케이스에서도 찾는다
				hooks.pop_back()
				_hook(func() -> bool: return sim.items.values().any(func(it: Sim.Item) -> bool: return it.kind in [0, 2, 4] and it.mask & bit),
					func() -> void: _teach([0, 2, 4], bit, x, y))
		return
	_wait(30)
	if sim.building_at(Vector2i(x, y)) == null or sim.building_at(Vector2i(x, y)).type != &"filter":
		return
	var it: Sim.Item = found["it"]
	if not sim.items.has(it.id) or not sim.grab(it.id).ok:  # 사라졌거나 땅속으로 들어갔다.
		_teach(kinds, bit, x, y, only_seen)
		return
	_wait(60)
	_deed("판별기 %d,%d에 종류 %d 가르침" % [x, y, bit])
	_must(sim.teach(Vector2i(x, y)))
	if sim.hand != null:
		sim.discard_hand()


# ------------------------------------------------ 배치. 케이스 줄 y=3, 스피커 줄 y=8, 인터폰 줄 y=10, 이상한 것 줄 y=11

const ASM := [9, 12, 15, 17]

func _first_line() -> void:
	_wait(100)
	_drag([[1, 3], [5, 3]], E)
	_wait(60)
	_place(&"winder", 6, 7, E)
	_drag([[1, 8], [5, 8]], E)
	_wait(60)
	_place(&"assembler", 9, 5, S)
	_drag([[8, 3], [9, 3], [9, 4]], S)
	_drag([[8, 8], [10, 8], [10, 7]], N)
	_drag([[9, 7], [9, 10], [17, 10]], E)
	_place(&"tester", 18, 10, E)
	_drag([[19, 10], [19, 6]], N)


## 조립기 하나 더. 앞 조립기로 꺾이던 칸을 분배기로 바꾸고 두 줄을 늘인다.
func _grow(n: int) -> void:
	var a: int = ASM[n - 1]
	var x: int = ASM[n]
	if not _until(func() -> bool: return not (sim.inventory[&"assembler"] as Array).is_empty()):
		return
	_place(&"assembler", x, 5, S)
	_place(&"splitter", a, 3, E)
	_drag([[a + 1, 3], [x, 3], [x, 4]], S)
	_place(&"splitter", a + 1, 8, E)
	_drag([[a + 2, 8], [x + 1, 8], [x + 1, 7]], N)
	_wait(16)
	_deed("조립기 %d대째" % (n + 1))
	_must(sim.place(&"tunnel", Vector2i(x, 7), S, 2))


func _second_molder() -> void:
	if not _until(func() -> bool: return not (sim.inventory[&"molder"] as Array).is_empty()):
		return
	_place(&"molder", 6, 0, E)
	_place(&"splitter", 4, 3, E)
	_drag([[4, 2], [4, 1], [5, 1]], E)
	_drag([[8, 1], [8, 2]], S)
	note("사출기 2대째")


func _second_winder() -> void:
	if not _until(func() -> bool: return not (sim.inventory[&"winder"] as Array).is_empty()):
		return
	_place(&"winder", 6, 9, E)
	_place(&"splitter", 4, 8, E)
	_drag([[4, 9], [5, 9]], E)
	_drag([[8, 10], [8, 9]], N)
	note("권선기 2대째")


func _wire_filter(door: bool) -> void:
	if not _until(func() -> bool: return not (sim.inventory[&"filter"] as Array).is_empty()):
		return
	_place(&"filter", 3, 8, E)
	if door:
		_drag([[3, 9], [3, 11], [18, 11]], E)
	else:
		_place(&"trash", 3, 9, S)


func _pellet_filter(door: bool) -> void:
	if not _until(func() -> bool: return not (sim.inventory[&"filter"] as Array).is_empty()):
		return
	_place(&"filter", 2, 3, E)
	if door:
		_drag([[2, 4], [2, 11]], E)
	else:
		_place(&"trash", 2, 4, S)


## 8번 트럭부터는 알갱이에도 말하는 것이 섞인다. 그림자 없는 것을 거르는 판별기 바로 뒤에 하나 더 놓는다.
func _pellet_talk_filter(door: bool) -> void:
	if not sim.anomalies_on() or not _until(func() -> bool: return _has(&"filter")):
		return
	_place(&"filter", 3, 3, E)
	if door and sim.building_at(Vector2i(2, 4)) != null:
		_drag([[3, 4], [2, 4]], S)
	else:
		_place(&"trash", 3, 4, S)
	for i in sim.shelf.size():
		if sim.shelf[i] != null and sim.shelf[i].mask & Sim.TALK and sim.hand == null:
			_deed("판별기 3,3에 선반의 것으로 가르침")
			sim.shelf_to_hand(i)
			_must(sim.teach(Vector2i(3, 3)))
			sim.discard_hand()
			return
	_teach([0, 2, 4], Sim.TALK, 3, 3)


func _phone_filter(x: int, door: bool) -> void:
	if not _until(func() -> bool: return not (sim.inventory[&"filter"] as Array).is_empty()):
		return
	_place(&"filter", x, 10, E)
	if not door:
		_place(&"trash", x, 11, S)


# ------------------------------------------------ 물든 기계를 새것으로

func _swap_tainted() -> void:
	for b: Sim.Building in sim.buildings.values().duplicate():
		if b.role == 1 and b.taint >= 3 and not farm_spots.has(b.cell):
			if (sim.inventory[b.type] as Array).is_empty() or (sim.inventory[b.type] as Array)[0] >= 2:
				continue
			var spot := b.cell
			var d := b.dir
			_wait(40)
			_must(sim.scrap_at(spot))
			_must(sim.place(b.type, spot, d))
			swaps += 1
			_deed("물든 %s 갈아 끼움" % b.type)


func _mind(until_: Callable) -> void:
	while sim.ending() == &"" and not until_.call():
		_wait(20)
		if replace_tainted:
			_swap_tainted()


# ------------------------------------------------ 솜씨

func _p_one() -> void:
	_first_line()


## 늘리기는 제때 하지만 이상한 것은 그냥 둔다.
func _p_neglect() -> void:
	_first_line()
	_until(_gone.bind(1))
	_grow(1)
	_until(_gone.bind(2))
	_second_molder()
	_second_winder()
	_until(_gone.bind(3))
	_grow(2)
	_until(_gone.bind(5))
	_grow(3)


## 제때 늘리고 재료 쪽에서 거른다. door면 뒷문으로 모은다.
func _good(door: bool) -> void:
	_first_line()
	_until(_gone.bind(0))
	_wire_filter(false)
	_teach([4], Sim.TALK, 3, 8, true)
	_until(_gone.bind(1))
	_grow(1)
	if door:
		_wait(20)
		sim.remove_at(Vector2i(3, 9))
		_drag([[3, 9], [3, 11], [18, 11]], E)
	_until(_gone.bind(2))
	_second_molder()
	_second_winder()
	_pellet_filter(door)
	_teach([4], Sim.NOSHADOW, 2, 3, true)
	_until(_gone.bind(3))
	_grow(2)
	_until(_gone.bind(4))
	_catch_reverse(door)
	if not (sim.inventory[&"assembler"] as Array).is_empty():
		_grow(3)
	_mind(_gone.bind(6))
	_pellet_talk_filter(door)
	_mind(func() -> bool: return false)


## 인터폰 줄의 판별기. 하나를 가르친 다음 나머지는 선반에 남은 것으로 가르친다.
func _catch_reverse(door: bool) -> void:
	_phone_filter(9, door)
	_until(func() -> bool: return sim.truck.index >= 5 and sim.truck.state == &"loading")
	_teach([4], Sim.REVERSE, 9, 10)
	var x := 1
	while x < 3 and sim.ending() == &"":
		if (sim.inventory[&"filter"] as Array).is_empty():
			break
		_phone_filter(ASM[x], door)
		if sim.shelf.any(func(it: Variant) -> bool: return it != null and it.mask & Sim.REVERSE):
			for i in 6:
				if sim.shelf[i] != null and sim.shelf[i].mask & Sim.REVERSE:
					sim.shelf_to_hand(i)
					break
			_must(sim.teach(Vector2i(ASM[x], 10)))
			if sim.hand != null:
				sim.discard_hand()
		x += 1


## 구리선을 늦게 걸러 하나뿐인 조립기가 물들게 둔 다음 빈 데로 치워 둔다. 마지막 차(--at)가 오면 4번 조립기 자리에 옮겨 넣는다.
func _p_taint() -> void:
	wants = [&"assembler", &"filter", &"filter", &"assembler", &"tester"]
	_first_line()
	replace_tainted = false
	_until(func() -> bool: return sim.building_at(Vector2i(9, 5)).taint >= 3)
	_deed("물든 조립기를 치워 둠")
	_must(sim.move([Vector2i(9, 5)] as Array[Vector2i], Vector2i(7, -5)))
	_place(&"assembler", 9, 5, S)
	_wire_filter(true)
	_teach([1, 3, 4], Sim.TALK, 3, 8)
	_until(_gone.bind(2))
	_second_molder()
	_second_winder()
	_pellet_filter(true)
	_teach([0, 2, 4], Sim.NOSHADOW, 2, 3)
	for n: int in [1, 2]:
		_until(func() -> bool: return _has(&"assembler"))
		_grow(n)
	_until(_gone.bind(4))
	_catch_reverse(true)
	_until(func() -> bool: return _has(&"assembler"))
	_grow(3)
	_place(&"tester", 16, 10, E)
	replace_tainted = true
	farm_spots = [Vector2i(16, 0)]
	_mind(_gone.bind(6))
	_pellet_talk_filter(true)
	var last := arg("at", "9").to_int() - 1
	_mind(func() -> bool: return sim.truck.index == last and sim.truck.state == &"loading")
	replace_tainted = false
	_must(sim.move([Vector2i(17, 5)] as Array[Vector2i], Vector2i(-4, -5)))
	_must(sim.move([Vector2i(16, 0)] as Array[Vector2i], Vector2i(1, 5)))
	_deed("물든 조립기를 출하 줄에 넣음")
	_mind(func() -> bool: return false)


## 1번 트럭에 안 싣고 정상품을 벨트에 쌓는다. 200초 쌓은 뒤 이어서 싣는다.
func _p_hoard() -> void:
	replace_tainted = false
	_first_line()
	sim.remove_at(Vector2i(19, 6))
	_wait(arg("hoard", "400").to_int() * 20)
	note("쌓은 인터폰 %d" % sim._created[4])
	_drag([[19, 6], [19, 6]], N)


func _p_trash() -> void:
	wants = [&"assembler", &"assembler"]
	_good(false)


func _p_good() -> void:
	wants = [&"assembler", &"filter", &"filter", &"assembler", &"assembler"]
	_good(true)


func _p_farm() -> void:
	wants = [&"winder", &"assembler", &"assembler", &"filter", &"filter", &"assembler", &"filter", &"assembler", &"assembler"]
	_first_line()
	_until(_gone.bind(0))
	_wire_filter(false)
	_teach([4], Sim.TALK, 3, 8, true)
	_until(_gone.bind(1))
	_grow(1)
	_until(_gone.bind(2))
	# 이상한 구리선 줄 끝에 새 권선기를 단다. 세 개를 삼키면 물들어 혼자 돈다.
	sim.remove_at(Vector2i(3, 9))
	_place(&"belt", 3, 9, S)
	_place(&"winder", 3, 10, E)
	farm_spots = [Vector2i(3, 10)]
	_drag([[5, 11], [18, 11]], E)
	note("농장")
	_second_molder()
	_pellet_filter(false)
	_teach([4], Sim.NOSHADOW, 2, 3, true)
	_second_winder()
	_until(_gone.bind(3))
	_grow(2)
	_grow(3)
	_phone_filter(9, true)
	_until(func() -> bool: return sim.truck.index == 5 and sim.truck.state == &"loading")
	_teach([4], Sim.REVERSE, 9, 10)
	_mind(_gone.bind(6))
	_pellet_talk_filter(false)
	_mind(func() -> bool: return false)


## 보통 솜씨. 한 박자씩 늦고, 판별기를 완제품 쪽에 먼저 둔다. 뒷문은 처음 물든 뒤에 잇는다.
var _slow := 400

func _hook(when: Callable, what: Callable) -> void:
	hooks.append([when, what])


func _run_hooks() -> void:
	while sim.ending() == &"":
		for h: Array in hooks.duplicate():
			if (h[0] as Callable).call():
				hooks.erase(h)
				_wait(_slow)
				(h[1] as Callable).call()
				break
		_wait(20)
		if replace_tainted:
			_swap_tainted()


var hooks: Array = []
var _door_on := false


func _has(type: StringName) -> bool:
	return not (sim.inventory[type] as Array).is_empty() and (sim.inventory[type] as Array)[0] < 2


func _p_avg() -> void:
	hooks = []
	wants = []  # 급한 것부터 고른다.
	_first_line()
	_hook(func() -> bool: return first.has(Sim.TALK) and _has(&"filter"), func() -> void:
		_place(&"filter", 17, 10, E)
		_place(&"trash", 17, 11, S)
		_teach([4], Sim.TALK, 17, 10, true))
	_hook(func() -> bool: return _has(&"assembler"), func() -> void: _grow(1))
	_hook(func() -> bool: return (sim.building_at(Vector2i(6, 7)).taint >= 2 or _gone(2)) and _has(&"filter"), func() -> void:
		_wire_filter(false)
		_teach([1, 3, 4], Sim.TALK, 3, 8))
	_hook(func() -> bool: return _has(&"molder") and sim.building_at(Vector2i(6, 0)) == null, func() -> void: _second_molder())
	_hook(func() -> bool: return _has(&"winder") and sim.building_at(Vector2i(6, 9)) == null, func() -> void: _second_winder())
	_hook(func() -> bool: return first.has(&"ghost") and _has(&"filter"), func() -> void:
		_pellet_filter(false)
		_teach([4], Sim.NOSHADOW, 2, 3, true))
	_hook(func() -> bool: return _has(&"assembler") and sim.building_at(Vector2i(12, 5)) != null and sim.truck.index >= 3, func() -> void: _grow(2))
	_hook(func() -> bool: return taints > 0 and sim.back.open and sim.building_at(Vector2i(3, 9)) != null, func() -> void:
		sim.remove_at(Vector2i(17, 11))
		sim.remove_at(Vector2i(3, 9))
		_drag([[3, 9], [3, 11], [18, 11]], E)
		note("뒷문에 이음"))
	_hook(func() -> bool: return first.has(&"rev") and _has(&"filter"), func() -> void:
		_phone_filter(9, true)
		_teach([4], Sim.REVERSE, 9, 10))
	_hook(func() -> bool: return _has(&"assembler") and sim.building_at(Vector2i(15, 5)) != null and sim.truck.index >= 5, func() -> void: _grow(3))
	_hook(func() -> bool: return _gone(6) and _has(&"filter"), func() -> void: _pellet_talk_filter(false))
	_run_hooks()


## 눈길을 끄는 일(기록에 남은 일) 사이가 얼마나 비는지
func _print_gaps() -> void:
	var at: Array[int] = []
	for l in log_:
		if l.contains("맥박"):
			continue
		var c := l.get_slice(" ", 0).split(":")
		at.append(c[0].to_int() * 60 + c[1].to_int())
	at.append_array(deeds)
	at.append(sim.tick / 20)
	at.sort()
	var gaps: Array[int] = []
	for i in range(1, at.size()):
		gaps.append(at[i] - at[i - 1])
	gaps.sort()
	var per := {}
	for t in at:
		per[t / 60] = per.get(t / 60, 0) + 1
	print("    일 %d가지, 가장 긴 빈틈 %s초, 30초 넘는 빈틈 %d번, 분마다 %s" % [at.size(), gaps.slice(-3), gaps.filter(func(g: int) -> bool: return g > 30).size(), str(per.values())])


## 저장은 명령 기록이면 된다. 처음부터 다시 돌려 같은 상태가 되는지, 얼마나 걸리는지 잰다.
func _replay(sd: int) -> void:
	var kit: RefCounted = load("res://tests/kit.gd").new()
	var text := Scenario.to_text(sim.command_log)
	var start := Time.get_ticks_msec()
	var again := Sim.new(bal, sd, sim.anomalies_on())
	var player := Scenario.new()
	player.commands = JSON.parse_string(text)
	var slow := 0
	while again.tick < sim.tick:
		player.pump(again)
		var t := Time.get_ticks_usec()
		again.step()
		slow = maxi(slow, Time.get_ticks_usec() - t)
		again.take_events()
	player.pump(again)
	var took := Time.get_ticks_msec() - start
	print("    다시 돌리기 %dms(틱 %d, 명령 %d개, 글 %dKB), 거절 %d, 끝 상태 같음 %s, 한 틱 평균 %.0fus 최대 %dus" % [took, sim.tick, player.commands.size(), text.length() / 1024,
		player.refused.size(), kit.snapshot(sim) == kit.snapshot(again), took * 1000.0 / sim.tick, slow])
	if arg("early", "") != "":
		print("    일찍 시작한 이상: ", log_.filter(func(l: String) -> bool: return l.contains("early")))


func _map(index: int) -> void:
	if arg("map", "") == "0":
		return
	print("  %d번 트럭 뒤 바닥, 누적 %d대, 두 종류 넘게 섞인 칸 %s" % [index + 1, sim._shipped[4],
		mixed.keys().filter(func(c: Vector2i) -> bool: return mixed[c].size() > 1 and c.y != 11 and not (c.x == 3 and c.y > 8) and c.x != 2)])
	var arrows := ["→", "↓", "←", "↑"]
	for y in 12:
		var line := ""
		for x in 20:
			var b := sim.building_at(Vector2i(x, y))
			if b == null:
				line += "·"
				continue
			match b.type:
				&"belt": line += arrows[b.dir]
				&"tunnel": line += "⊔" if b.cell == Vector2i(x, y) else "⊓"
				&"splitter": line += "Y"
				&"filter": line += "F"
				&"tester": line += "T"
				&"trash": line += "x"
				&"molder": line += "사"
				&"winder": line += "권"
				&"assembler": line += "조"
				&"source_pellet": line += "알"
				&"source_wire": line += "선"
				&"gate": line += "출"
				&"back_door": line += "뒤"
		print("  %02d %s" % [y, line])
