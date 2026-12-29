extends "res://tools/night/night.gd"
## 야근을 여러 솜씨로 끝까지 해 본다. 첫 밤은 night.gd의 솜씨로 하거나, --from=truck9처럼 중간 판에서 이어 짧게 끝낸다.
## Godot --headless --audio-driver Dummy --path . --script tools/night/over.gd -- --late=plain,open,part --from=truck9
##
## 솜씨(--late): plain 정상 기계만 · open 구석의 물든 조립기를 늘 이어 둠 · part 모자란 만큼만 이음 · late 11번이 올 때까지 안 이음
## --policy=avg --seed=2 첫 밤을 다른 솜씨로 처음부터 · --set=overtime.step:12 숫자 바꾸기 · 나머지는 night.gd와 같다
## --late=open,part --from=truck9 --save=1  화면 확인에 쓰는 야근 판(over12, over13)을 tools/scenarios에 다시 남긴다

## 정상 기계만으로 트럭 한 대 사이(2분 40초)에 만드는 대수. part가 이만큼은 정상 기계에 맡긴다
const HONEST := 66
## 구석에 놓인 조립기(18,0)에서 시험대를 거쳐 출하구 위로 들어가는 줄. 여닫는 칸은 VALVE
const CORNER := Vector2i(18, 0)
const VALVE := Vector2i(18, 3)
## 솜씨 -> [트럭 번호, 온 뒤 초, 이름]. over12는 이상한 집이, over13은 빈집이 곧 차서 끝날 판이다
const SAVES := {"open": ["12", "60", "over12"], "part": ["13", "60", "over13"]}

var late := ""
var turn := 0                    # 여닫은 횟수


func _initialize() -> void:
	verbose = arg("verbose", "") != ""
	mixing = arg("map", "") != ""
	easy = arg("easy", "") != ""
	_slow = arg("slow", "400").to_int()
	bal = Scenario.load_balance(Scenario.BALANCE_PATH, easy)
	for key in arg("set", "").split(";", false):
		var parts := key.split(":")
		_patch(parts[0].split("."), parts[1].to_int())
	for one in arg("late", "part").split(","):
		for sd in arg("seed", "1994").split(","):
			late = one
			_shift(arg("policy", "good"), sd.to_int())
	quit()


func _shift(p: String, sd: int) -> void:
	policy = p
	turn = 0
	guess = []; said = {}; rows = []; log_ = []; picks = 0; first = {}; taints = 0; swaps = 0; ops = 0
	teach_jobs = []; farm_spots = []; replace_tainted = true; deeds = []; wants = []
	if arg("from", "") != "":
		sim = Scenario.load_state("res://tools/scenarios/%s.save.json" % arg("from", ""))
		sim._balance = bal
		pulse = Pulse.new(sim)
		smart = true
		var player: Scenario = Scenario.load_file("res://tools/scenarios/night_%s.json" % p)
		player.commands = player.commands.filter(func(c: Dictionary) -> bool: return int(c.tick) >= sim.tick)
		while sim.ending() == &"":
			player.pump(sim)
			sim.step()
			sim.take_events()
	else:
		sim = Sim.new(bal, sd, not p.begins_with("off_"))
		pulse = Pulse.new(sim)
		smart = true
		call("_p_" + p.trim_prefix("off_"))
	var night := "첫 밤 9번 트럭 %d대, 이상 %d 빈집 %d → %s" % [sim.records.back().loaded, sim.weird_houses(), sim.empty_houses(), sim.ending()]
	if not sim.can_overtime():
		print("%s 시드%d | %s | 야근 못 함" % [p, sd, night])
		return
	rows = []
	weird0 = 0
	hooks = []
	wants = [&"tester", &"assembler", &"assembler", &"assembler"]
	var from := sim.tick
	sim.start_overtime()
	snaps.clear()
	if arg("save", "") != "" and SAVES.has(late):
		snaps.append(PackedStringArray(SAVES[late]))
	farm_spots = [CORNER]  # 구석의 것은 물든 채로 쓴다. 다른 줄에서 물든 것은 갈아 끼운다
	call("_late_" + late)
	var loaded := 0
	var full := 0
	for r in sim.records:
		if r.index >= sim.night_trucks():
			loaded += r.loaded
			full += int(r.loaded >= r.quota)
	print("%s 시드%d %s | %s | %s | 꽉 채운 트럭 %d, 모두 %d대 | 이상 %d 빈집 %d → %s | 여닫음 %d | 야근 %d:%02d | 장부 %s" % [
		p, sd, late, night, " ".join(rows), full, loaded, sim.weird_houses(), sim.empty_houses(), sim.ending(), turn,
		(sim.tick - from) / 1200, (sim.tick - from) / 20 % 60, "맞음" if sim.ledger().ok else str(sim.ledger().problems)])
	if verbose:
		print("    ", "\n    ".join(log_))
	if mixing:
		_map(sim.truck.index)


func _over() -> bool:
	return sim.ending() != &"" or sim.tick > 90000


## 정상 기계만. 물든 것은 갈아 끼운다.
func _late_plain() -> void:
	while not _over():
		_wait(20)
		_swap_tainted()


func _late_open() -> void:
	_connect()
	_set_valve(true)
	while not _over():
		_wait(20)
		_swap_tainted()


## 이번 트럭에 모자랄 만큼만 물든 것을 싣고 닫는다.
func _late_part() -> void:
	_connect()
	_mix()


func _late_late() -> void:
	while not _over() and sim.truck.index < 10:
		_wait(20)
		_swap_tainted()
	_connect()
	_mix()


## 구석의 조립기를 시험대와 함께 출하구에 잇는다. 여닫는 칸은 비워 둔다.
func _connect() -> void:
	_place(&"tester", 18, 2, S)
	_drag([[19, 3], [19, 4]], S)
	note("구석의 조립기를 이음")


func _set_valve(on: bool) -> void:
	if (sim.building_at(VALVE) != null) == on:
		return
	turn += 1
	if on:
		_must(sim.place(&"belt", VALVE, E))  # 시험대 밑에서 옆 벨트로
	else:
		_must(sim.remove_at(VALVE))
	note("%s, 이번 트럭 이상 %d, 모두 이상 %d 빈집 %d" % ["엶" if on else "닫음", _weird_now(), sim.weird_houses(), sim.empty_houses()])


func _weird_now() -> int:
	return sim.houses.slice(sim._house_base).count(Sim.HOUSE_WEIRD)


func _mix() -> void:
	var most := sim.weird_limit() - 1
	while not _over():
		_wait(10)
		_swap_tainted()
		var t := sim.truck
		if t.state != &"loading":
			_set_valve(false)
			continue
		var on_way := 0
		for it: Sim.Item in sim.items.values():
			on_way += int(it.kind == 4 and it.mask != 0 and it.cell.y in [3, 4] and it.cell.x >= VALVE.x)
		var room := most - sim.weird_houses() - on_way
		var need: int = t.quota - HONEST - _weird_now() - on_way
		_set_valve(room > 0 and need > 0)
