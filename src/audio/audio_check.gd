extends SceneTree
## 소리 검사. FactorySim 없이 이벤트 사전과 흉내 sim으로만 돌린다.
## Godot --headless --audio-driver Dummy --path . --script src/audio/audio_check.gd
## 다 돌리면 짧은 사이에 소리를 너무 많이 틀어서 끝나고도 한참 안 꺼진다. 바쁘면 뒤에 -- --only=ending,overtime처럼 나눠 돌린다.
## 나눌 이름: files events new tips beats voices music mix ending overtime twice skipped

const SOURCE := "res://src/audio/audio_director.gd"
const EndingStage := "res://src/view/ending_stage.gd"
const EndingOver := "res://src/view/scenes/ending_over.gd"

class FakeBuilding:
	var id := 0
	var type: StringName
	var taint := 0
	var taught := 0
	var cell := Vector2i.ZERO
	var size := Vector2i(2, 2)
	func _init(i: int, t: StringName, v: int = 0, at := Vector2i.ZERO) -> void:
		id = i
		type = t
		taint = v
		cell = at

## 소리는 어미의 screen만 읽는다. 3이면 결과 화면
class FakeHost:
	extends Node
	var screen := 2

class FakeSim:
	var tick := 0
	var buildings: Dictionary = {}
	var items: Dictionary = {}
	var plans: Array = []
	var inventory: Dictionary = {}
	var hand: Object = null
	var truck := {"index": 0, "state": &"loading", "ticks_left": -1}
	var blocked := 0   # status가 blocked라고 할 건물 번호
	func status(b: Object) -> Dictionary:
		return {"state": &"blocked" if b.id == blocked else &"run", "reason": ""}

var fails := 0
var checks := 0
var script_copy: GDScript
var director: Node
var subs: Array = []    # [시각, 화자, 글, 초]
var sounds: Array = []  # [박자 시각, 이름, 실제 시각]


func _initialize() -> void:
	_run.call_deferred()


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("실패: ", what)


## FactorySim 형 표시만 RefCounted로 바꾼 사본. 행동은 원본과 같다.
func _make_copy() -> GDScript:
	var code := FileAccess.get_file_as_string(SOURCE)
	code = code.replace("class_name AudioDirector extends Node", "extends Node").replace("FactorySim", "RefCounted")
	var s := GDScript.new()
	s.source_code = code
	var err := s.reload()
	ok(err == OK, "audio_director.gd 컴파일")
	return s


func _new_director(sim: FakeSim) -> void:
	if director != null:
		director.free()
	subs.clear()
	sounds.clear()
	director = script_copy.new()
	director.subtitle.connect(func(who: String, text: String, sec: float) -> void:
		subs.append([director._real, who, text, sec]))
	director.sound_started.connect(func(sound: StringName) -> void:
		sounds.append([director._music_t, sound, director._real]))
	root.add_child(director)
	director.set_process(false)
	director.setup(sim)


func _run_for(sec: float, sim: FakeSim = null, paused := false, speed := 1.0) -> void:
	for i in int(round(sec * 20)):
		if sim != null:
			if not paused:
				sim.tick += int(speed)
			director.on_frame(sim, paused, speed)
		director._advance(0.05)


func _ev(list: Array) -> void:
	var typed: Array[Dictionary] = []
	typed.assign(list)
	director.on_events(typed)


## 그 묶음(변주 포함)의 소리가 난 박자 시각
func _times(group: StringName) -> Array:
	var names: Array = director._groups.get(group, [group])
	return sounds.filter(func(s: Array) -> bool: return s[1] in names).map(func(s: Array) -> float: return snappedf(s[0], 0.01))


func _texts() -> Array:
	return subs.map(func(s: Array) -> String: return s[2])


func _line(key: String) -> String:
	return director._lines[key].text


func _heard(key: String) -> int:
	return _texts().count(_line(key))


func _run() -> void:
	script_copy = _make_copy()
	var parts := {
		"files": _check_files, "events": _check_events, "new": _check_new_events, "tips": _check_tips, "beats": _check_beats, "voices": _check_voices,
		"music": _check_music, "mix": _check_mix, "ending": _check_ending, "overtime": _check_overtime, "twice": _check_ending_twice, "skipped": _check_ending_skipped,
	}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			var only := arg.trim_prefix("--only=").split(",")
			for name: String in parts.keys():
				if not name in only:
					parts.erase(name)
	if script_copy.can_instantiate():
		for name: String in parts:
			var from := Time.get_ticks_msec()
			parts[name].call()
			print("%s %d밀리초" % [name, Time.get_ticks_msec() - from])
	if ResourceLoader.exists("res://src/sim/factory_sim.gd"):
		var real: Variant = load(SOURCE)
		ok(real is GDScript and real.can_instantiate(), "FactorySim이 있을 때 원본 컴파일")
	if director != null:
		director.free()
	await create_timer(0.3).timeout  # 재생 객체가 정리될 시간
	print("검사 %d개, 실패 %d개" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _check_files() -> void:
	_new_director(null)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/sounds.json"))
	var list: Array = data["목록"]
	ok(director._lines.size() == 52, "대사 52줄, 실제 %d" % director._lines.size())
	for key: String in director._lines:
		ok(director._streams.has(StringName(key)), "대사 소리 " + key)
	for entry: Dictionary in list:
		var name := StringName(entry["키"])
		var stream := director._streams.get(name) as AudioStreamWAV
		ok(stream != null, "읽기 " + String(name))
		if stream == null:
			continue
		ok(stream.get_length() > 0.05 and absf(stream.get_length() - float(entry["초"])) < 0.05, "%s 길이" % name)
		ok((stream.loop_mode == AudioStreamWAV.LOOP_FORWARD and stream.loop_end > 0) == bool(entry["반복"]), "%s 반복" % name)
	for i in director.LAYERS.size():
		ok(absf(director._streams[director.LAYERS[i]].get_length() - 32.0) < 0.01, "층 길이 32초 " + String(director.LAYERS[i]))
	for bus: String in ["Music", "Machine", "Env", "Voice", "Pan0", "Pan4"]:
		ok(AudioServer.get_bus_index(bus) >= 0, "묶음 " + bus)
	ok((director._groups[&"molder"] as Array).size() == 4 and (director._groups[&"ship"] as Array).size() == 3, "변주 묶음")
	print("파일 %d개 읽음" % list.size())


func _basic_sim() -> FakeSim:
	var sim := FakeSim.new()
	sim.buildings = {1: FakeBuilding.new(1, &"molder"), 2: FakeBuilding.new(2, &"winder", 3, Vector2i(6, 7)),
		3: FakeBuilding.new(3, &"assembler"), 4: FakeBuilding.new(4, &"molder"),
		5: FakeBuilding.new(5, &"gate", 0, Vector2i(19, 5)), 6: FakeBuilding.new(6, &"back_door", 0, Vector2i(19, 11))}
	return sim


func _check_events() -> void:
	var sim := _basic_sim()
	sim.inventory = {&"assembler": [0]}
	_new_director(sim)
	_run_for(8.0, sim)
	ok(subs.size() == 1 and subs[0][1] == "윤 반장", "시작 안내 자막")
	_ev([{"type": &"placed", "what": &"belt"}, {"type": &"removed", "what": &"belt"}])
	_run_for(0.5, sim)
	ok(_times(&"place").size() == 1 and _times(&"remove").size() == 1, "놓기, 치우기")
	_ev([{"type": &"shipped", "item_id": 1, "mask": 0, "counted": true, "house": 0},
		{"type": &"truck_left", "index": 0, "loaded": 8, "quota": 8, "full": true},
		{"type": &"truck_arrived", "index": 2, "quota": 24},
		{"type": &"taught", "id": 3, "mask": 1},
		{"type": &"tainted", "id": 2},
		{"type": &"scrapped", "id": 2, "what": &"winder"},
		{"type": &"truck_left", "index": 1, "loaded": 10, "quota": 16, "full": false},
		{"type": &"truck_arrived", "index": 8, "quota": 72}])
	_run_for(60.0, sim)
	for key in ["chief_first_ship", "chief_first_full", "chief_need_more", "chief_taught", "chief_tainted",
			"chief_scrapped", "chief_timeout", "chief_last_truck"]:
		ok(_heard(key) == 1, "대사 " + key)
	ok(subs.size() > 1 and subs[1][2] == _line("chief_tainted"), "물듦이 줄 맨 앞")
	for i in range(1, subs.size()):
		ok(subs[i][0] >= subs[i - 1][0] + subs[i - 1][3] - 0.6 + 0.39, "반장 말 %d번 겹침 없음" % i)
	for s: StringName in [&"ship", &"truck_in", &"truck_out", &"lights", &"tainted", &"teach", &"discard", &"ambient", &"light_hum"]:
		ok(not _times(s).is_empty(), "소리 " + String(s))
	var count := subs.size()
	_ev([{"type": &"tainted", "id": 4}])
	_run_for(5.0, sim)
	ok(subs.size() == count, "같은 말은 한 번만")
	for s: StringName in [&"deny", &"menu"]:
		director.play_ui(s)
		ok(not _times(s).is_empty(), "조작음 " + String(s))
	# 저장했다 이어 하면 한 말을 또 하지 않는다
	var kept: Dictionary = bytes_to_var(var_to_bytes(director.to_dict()))
	director.setup(sim)
	director.from_dict(kept)
	subs.clear()
	_ev([{"type": &"tainted", "id": 4}, {"type": &"taught", "id": 3, "mask": 1}])
	_run_for(5.0, sim)
	ok(subs.is_empty(), "이어 한 판에서 되풀이 없음 %s" % [_texts()])
	sim.inventory = {&"assembler": []}
	_new_director(sim)
	_run_for(8.0, sim)
	_ev([{"type": &"truck_arrived", "index": 2, "quota": 24}])
	_run_for(8.0, sim)
	ok(_heard("chief_need_more") == 0, "조립기를 이미 놨으면 더 놓으란 말 없음")


func _check_new_events() -> void:
	var sim := _basic_sim()
	_new_director(sim)
	_run_for(8.0, sim)
	var cell := Vector2i(9, 5)
	var steps := [[{"type": &"placed", "id": 9, "what": &"tunnel", "cell": Vector2i(1, 1)}, &"tunnel_place"],
		[{"type": &"removed", "id": 9, "what": &"tunnel"}, &"tunnel_remove"],
		[{"type": &"moved", "id": 1, "what": &"molder"}, &"move"],
		[{"type": &"planned", "what": &"assembler", "cell": cell}, &"plan"],
		[{"type": &"gave_back", "item_id": 1}, &"give_back"],
		[{"type": &"back_opened"}, &"door_open"],
		[{"type": &"speed", "times": 2.0}, &"speed"]]
	for step: Array in steps:
		_ev([step[0]])
		_run_for(0.5, sim)
		ok(not _times(step[1]).is_empty(), "새 소리 " + String(step[1]))
	sounds.clear()
	_ev([{"type": &"reward", "items": [&"assembler"]}, {"type": &"placed", "id": 3, "what": &"assembler", "cell": cell}])
	_run_for(0.5, sim)
	ok(not _times(&"plan_fill").is_empty() and _times(&"place").is_empty(), "잡은 자리에 놓이는 소리")
	_run_for(30.0, sim)
	ok(_heard("chief_back_open") == 1, "뒷문 대사")
	_ev([{"type": &"block_done", "block": 0, "weird": 0, "empty": 3},
		{"type": &"short_forecast", "index": 6, "forecast": 40, "quota": 56, "neck": {}},
		{"type": &"block_done", "block": 1, "weird": 0, "empty": 0}])
	_run_for(20.0, sim)
	ok(_heard("chief_block_empty") == 1 and _heard("chief_block_full") == 0 and _heard("chief_short") == 1,
		"101동, 모자람 대사 %s" % [_texts()])
	subs.clear()
	_ev([{"type": &"short_forecast", "index": 7, "forecast": 50, "quota": 64, "neck": {}}])
	_run_for(8.0, sim)
	ok(_heard("chief_short") == 1, "모자람은 트럭마다 다시")
	_new_director(sim)
	_ev([{"type": &"block_done", "block": 0, "weird": 2, "empty": 0}])
	_run_for(20.0, sim)
	ok(_heard("chief_block_full") == 1, "101동 가득 대사")


## 처음 놓기, 되돌리기, 막힘, 혼잣말처럼 급하지 않은 말
func _check_tips() -> void:
	var sim := _basic_sim()
	_new_director(sim)
	_run_for(8.0, sim)
	var cases := [[[{"type": &"consumed", "id": 1, "item_id": 1}], "chief_first_belt"],
		[[{"type": &"placed", "id": 2, "what": &"winder"}], "chief_winder"],
		[[{"type": &"placed", "id": 3, "what": &"assembler"}], "chief_assembler"],
		[[{"type": &"placed", "id": 7, "what": &"tester"}], "chief_tester"],
		[[{"type": &"placed", "id": 8, "what": &"filter"}], "chief_filter"],
		[[{"type": &"scrapped", "id": 1, "what": &"molder"}], "chief_scrap_good"],
		[[{"type": &"gauge", "id": 4, "taint": 2}], "chief_gauge"],
		[[{"type": &"reversed", "item_id": 3}], "chief_reverse"],
		[[{"type": &"shipped", "item_id": 4, "counted": false, "house": -1}], "chief_noshadow"],
		[[{"type": &"truck_left", "index": 1, "loaded": 16, "quota": 16, "full": true}], "chief_first_full"],
		[[{"type": &"undone"}, {"type": &"undone"}, {"type": &"undone"}], "chief_undo"],
		[[{"type": &"idle", "seconds": 40}], "chief_wait_truck"]]
	sim.buildings[8] = FakeBuilding.new(8, &"filter")
	for case: Array in cases:
		_ev(case[0])
		_run_for(9.0, sim)
		ok(_heard(case[1]) == 1, "조건 대사 " + case[1])
	_ev([{"type": &"truck_left", "index": 1, "loaded": 16, "quota": 16, "full": true}])
	_run_for(9.0, sim)
	ok(_heard("chief_second_full") == 1, "2번 트럭 가득")
	subs.clear()
	_ev([{"type": &"idle", "seconds": 80}])
	_run_for(9.0, sim)
	ok(subs.is_empty(), "혼잣말은 90초에 한 번")
	sim.blocked = 3
	_run_for(7.0, sim)
	ok(_heard("chief_blocked") == 0, "8초 전에는 조용")
	_run_for(6.0, sim)
	ok(_heard("chief_blocked") == 0, "한 대도 안 실었으면 막혔다고 안 함")
	_ev([{"type": &"shipped", "item_id": 9, "mask": 0, "counted": true, "house": 0}])
	_run_for(16.0, sim)
	ok(_heard("chief_blocked") == 1, "한 대 실은 뒤 8초 넘게 막히면 한마디")
	# 가르친 판별기만 남았으면 가르치라고 하지 않는다
	_new_director(sim)
	_run_for(8.0, sim)
	sim.buildings[8].taught = 1
	_ev([{"type": &"placed", "id": 8, "what": &"filter"}])
	_run_for(9.0, sim)
	ok(_heard("chief_filter") == 0, "다 가르쳤으면 가르치란 말 없음")
	sim.buildings.erase(8)
	var held := FakeBuilding.new(0, &"item")
	_new_director(sim)
	_run_for(8.0, sim)
	sim.hand = Held.new()
	_run_for(0.2, sim)
	sim.hand = null
	director.play_ui(&"discard")
	_run_for(8.0, sim)
	ok(_heard("chief_discard") == 1, "이상품을 버림 " + String(held.type))


class Held:
	var mask := 1


func _check_beats() -> void:
	var sim := _basic_sim()
	_new_director(sim)
	_run_for(0.35, sim)
	_ev([{"type": &"made", "id": 1, "item_mask": 0}, {"type": &"made", "id": 4, "item_mask": 0},
		{"type": &"made", "id": 2, "item_mask": 1}])
	_run_for(1.0, sim)
	ok(_times(&"molder") == [0.5], "사출기는 0.5초 격자, 같은 박자는 한 번 %s" % [_times(&"molder")])
	ok(_times(&"winder") == [0.75], "물든 권선기는 0.25초 늦게 %s" % [_times(&"winder")])
	_run_for(0.7, sim)  # 박자 시계 2.05
	_ev([{"type": &"made", "id": 3, "item_mask": 0}])
	_run_for(3.0, sim, true)
	ok(_times(&"assembler").is_empty(), "멈추면 기계음도 멈춤")
	director.play_ui(&"menu")
	ok(not _times(&"menu").is_empty(), "멈춰도 조작음은 남")
	_run_for(1.0, sim)
	ok(_times(&"assembler") == [2.5], "풀면 다음 박자 %s" % [_times(&"assembler")])
	# 3배: 자주 와도 격자에만, 같은 칸은 한 번
	_run_for(3.0, sim)
	sounds.clear()
	for i in 60:
		_ev([{"type": &"made", "id": 1, "item_mask": 0}])
		_run_for(0.05, sim, false, 3.0)
	_run_for(1.0, sim, false, 3.0)
	var at := _times(&"molder")
	var on_grid := at.all(func(t: float) -> bool: return absf(t / 0.5 - roundf(t / 0.5)) < 0.11)
	ok(at.size() >= 2 and at.size() <= 7 and on_grid, "3배에서도 격자 %s" % [at])
	var last := &""
	var repeated := false
	for s: Array in sounds:
		if String(s[1]).begins_with("molder"):
			repeated = repeated or s[1] == last
			last = s[1]
	ok(not repeated, "직전 변주는 안 고름")
	director.set_muted(true)
	sounds.clear()
	subs.clear()
	_ev([{"type": &"truck_arrived", "index": 8, "quota": 72}])
	_run_for(20.0, sim)
	ok(sounds.is_empty(), "소리 끄면 아무것도 안 틂 %s" % [sounds.slice(0, 3)])
	ok(not subs.is_empty(), "소리 꺼도 자막은 나감")


func held_item() -> FakeBuilding:
	return FakeBuilding.new(3, &"item")


func _check_voices() -> void:
	_new_director(null)
	_run_for(10.0)
	subs.clear()
	sounds.clear()
	var tested := {"type": &"tested", "item_id": 1, "mask": 0, "said": true}
	_ev([tested, tested])
	_run_for(2.0)
	ok(_texts() == ["누구세요?"], "정상품 말은 겹치지 않게 %s" % [_texts()])
	ok(not _times(&"dingdong").is_empty(), "딩동")
	subs.clear()
	_ev([{"type": &"tested", "item_id": 2, "mask": 0, "said": false}])
	_run_for(2.0)
	ok(subs.is_empty(), "말 안 하는 것은 벨만")
	_ev([{"type": &"tested", "item_id": 3, "mask": 1, "said": true}])
	_run_for(10.0)
	ok(_texts() == ["지금 몇 시예요?"], "그새 실려 나간 것을 두고는 말하지 않음 %s" % [_texts()])
	var sim := _basic_sim()
	sim.items = {3: held_item()}
	_new_director(sim)
	_run_for(10.0, sim)
	subs.clear()
	_ev([{"type": &"tested", "item_id": 3, "mask": 1, "said": true}])
	_run_for(10.0, sim)
	ok(_texts().size() == 2 and _texts()[0] == "지금 몇 시예요?" and String(_texts()[1]).begins_with("방금"),
		"첫 이상품 뒤에 반장이 반응 %s" % [_texts()])
	subs.clear()
	director.speak_item(1)
	director.speak_item(0)
	director.speak_item(2)
	ok(_texts() == ["지금 몇 시예요?", "누구세요?", "네, 잠시만요."], "책상에서 듣기 %s" % [_texts()])
	_run_for(10.0)
	subs.clear()
	for i in 3:
		_ev([{"type": &"tested", "item_id": 4 + i, "mask": 5, "said": true}])
		_run_for(3.0)
	ok(_texts() == ["거기 반장님 있어요?", "저 아직 안 나갔어요.", "지금 몇 시예요?"], "이상한 말 돌아가며 %s" % [_texts()])


func _check_music() -> void:
	var sim := _basic_sim()
	sim.buildings[2].taint = 0
	_new_director(sim)
	var level := func() -> Array: return Array(director._layer_gain).map(func(v: float) -> float: return snappedf(v, 0.01))
	_run_for(5.0, sim)
	ok(level.call() == [1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0], "처음은 1층 %s" % [level.call()])
	ok(director._music.playing, "음악 재생")
	_ev([{"type": &"made", "id": 1, "item_mask": 0}])
	_run_for(3.0, sim)
	ok(level.call()[1] == 1.0, "첫 케이스 뒤 2층")
	sim.truck = {"index": 3, "state": &"loading", "ticks_left": 2000}
	_run_for(3.0, sim)
	ok(level.call().slice(0, 5) == [1.0, 1.0, 1.0, 1.0, 1.0], "트럭 셋 뒤 다섯 층 %s" % [level.call()])
	sim.truck = {"index": 5, "state": &"loading", "ticks_left": 2400}
	_run_for(4.0, sim)
	ok(level.call().slice(0, 5) == [1.0, 1.0, 1.0, 0.0, 1.0], "6번 트럭부터 건반이 쉼 %s" % [level.call()])
	sim.truck = {"index": 5, "state": &"away", "ticks_left": 600}
	_run_for(4.0, sim)
	ok(level.call().slice(0, 5) == [1.0, 0.0, 1.0, 0.0, 1.0], "트럭이 없는 동안 박자도 쉼 %s" % [level.call()])
	sim.truck = {"index": 8, "state": &"loading", "ticks_left": 2400}
	_run_for(4.0, sim)
	ok(level.call().slice(0, 5) == [1.0, 0.0, 0.0, 1.0, 1.0], "마지막 차는 비었다가 %s" % [level.call()])
	sim.truck = {"index": 8, "state": &"loading", "ticks_left": 1100}
	_run_for(4.0, sim)
	ok(level.call().slice(0, 5) == [1.0, 1.0, 1.0, 1.0, 1.0], "1분 남으면 다 돌아옴 %s" % [level.call()])
	sim.truck = {"index": 3, "state": &"loading", "ticks_left": 2000}
	_run_for(4.0, sim)
	sim.buildings[2].taint = 3
	_run_for(2.0, sim)
	ok(level.call()[7] > 0.3 and level.call()[7] < 0.7, "어긋난 층은 4초에 걸쳐 %s" % [level.call()])
	_run_for(3.0, sim)
	ok(level.call()[4] == 0.0 and level.call()[7] == 1.0, "물든 기계 1대: 5층 교체")
	ok(director._loops[&"basement_rumble"].gain > 0.9 and director._loops[&"basement_rumble"].db == -14.0, "지하 울림 1대")
	sim.buildings[1].taint = 3
	sim.buildings[3].taint = 3
	_run_for(6.0, sim)
	ok(level.call() == [0.0, 0.0, 1.0, 1.0, 0.0, 1.0, 1.0, 1.0], "3대: 1, 2, 5층 교체 %s" % [level.call()])
	ok(director._loops[&"basement_rumble"].db == -7.0, "지하 울림 3대")
	var before: Array = level.call()
	sim.buildings[1].taint = 0
	_run_for(3.0, sim, true)
	ok(level.call() == before and director._music.stream_paused, "멈추면 음악도 섬")
	_run_for(6.0, sim)
	ok(not director._music.stream_paused and director._music.playing, "풀면 이어 감")
	# 처음 화면
	director.show_title()
	_run_for(2.0)
	ok(director._title.playing and not director._music.playing, "처음 화면은 제목 곡만")
	director.setup(sim)
	_run_for(3.0, sim)
	ok(not director._title.playing and director._music.playing, "시작하면 제목 곡이 빠짐")


func _db(bus: String) -> float:
	return AudioServer.get_bus_volume_db(AudioServer.get_bus_index(bus))


func _check_mix() -> void:
	var sim := _basic_sim()
	_new_director(sim)
	director.set_volumes({&"master": 80, &"machine": 50, &"voice": 100, &"music": 60})
	_run_for(0.3, sim)
	ok(absf(_db("Master") - linear_to_db(0.8)) < 0.01 and absf(_db("Machine") - linear_to_db(0.5)) < 0.01
		and absf(_db("Voice")) < 0.01 and absf(_db("Music") - linear_to_db(0.6)) < 0.01, "네 가지 크기")
	_run_for(2.0, sim)  # 시작 말이 나오는 중
	ok(absf(_db("Music") - (linear_to_db(0.6) - 6.0)) < 0.01 and absf(_db("Env") + 6.0) < 0.01, "말할 때 6dB 낮춤")
	_run_for(10.0, sim)
	ok(absf(_db("Music") - linear_to_db(0.6)) < 0.01 and absf(_db("Env")) < 0.01, "말이 끝나면 되돌림")
	director.set_volumes({&"master": 0, &"machine": 100, &"voice": 100, &"music": 100})
	ok(AudioServer.is_bus_mute(0), "0은 끔")
	director.set_volumes({})
	ok(not AudioServer.is_bus_mute(0), "다시 켬")
	# 카메라
	ok(director._near(Vector2(2, 2)) == Vector2.ZERO, "카메라를 모르면 그대로")
	director.set_listener(Vector3(10, 0, 4), 30.0, 0.0, 30.0)
	var home_right: Vector2 = director._near(Vector2(18, 4))
	ok(absf(home_right.x) < 0.01 and home_right.y > 0.1, "제자리: 크기 그대로, 오른쪽 %s" % home_right)
	director.set_listener(Vector3(3, 0, 3), 6.0, 0.0, 30.0)
	var here: Vector2 = director._near(Vector2(3, 3))
	var there: Vector2 = director._near(Vector2(17, 9))
	ok(here.x > 2.5 and there.x < -8.0 and there.y > 0.4, "다가가면 앞은 커지고 먼 것은 작게 %s %s" % [here, there])
	director.set_listener(Vector3(10, 0, 4), 70.0, 0.0, 30.0)
	ok(director._near(Vector2(10, 4)).x < -6.0, "멀어지면 작게")
	director.set_listener(Vector3(10, 0, 4), 30.0, PI, 30.0)
	ok(director._near(Vector2(18, 4)).y < -0.1, "돌아서 보면 좌우가 바뀜")


## 끝나는 틱에 같이 일어난 일. 끝 장면에서 반장이 말하면 안 된다
const TAIL := {"type": &"reversed", "item_id": 3}


func _check_ending() -> void:
	ok(FileAccess.get_file_as_string(EndingStage).contains("BELL_AT := %s" % script_copy.BELL_AT), "벨 시각이 결말 화면과 같음")
	for kind: StringName in [&"clean", &"tainted"]:
		var sim := _basic_sim()
		_new_director(sim)
		_run_for(10.0, sim)
		subs.clear()
		sounds.clear()
		_ev([{"type": &"ended", "kind": kind, "weird": 0 if kind == &"clean" else 70}, TAIL])
		_run_for(15.0, sim)
		ok(not _times(StringName("music_ending_" + String(kind))).is_empty(), "결말 곡 " + String(kind))
		ok(not director._music.playing, "결말에서 층이 빠짐")
		if kind == &"clean":
			ok(_texts().size() == 2 and _texts()[1] == "누구세요?", "정상 결말 %s" % [_texts()])
			ok(subs.size() == 2 and subs[0][0] + subs[0][3] - 0.6 <= subs[1][0] - 0.9, "벨 전에 반장 말이 끝남")
			ok(not director._loops[&"ambient"].player.playing, "집에 가면 공장 소리가 끝")
		else:
			ok(_texts().size() == 1 and String(_texts()[0]).contains("전화"), "물든 결말 %s" % [_texts()])
	var dark := _basic_sim()
	_new_director(dark)
	_run_for(10.0, dark)
	subs.clear()
	sounds.clear()
	_ev([{"type": &"ended", "kind": &"short", "weird": 1, "empty": 91}, TAIL])
	_run_for(15.0, dark)
	ok(_texts() == [_line("ending_short")], "모자란 결말은 반장 말만 %s" % [_texts()])
	ok(_times(&"dingdong").is_empty() and _times(&"music_ending_clean").is_empty(), "모자란 결말은 벨도 곡도 없음")
	ok(not director._loops[&"ambient"].player.playing, "모자란 결말도 집에 가면 공장 소리가 끝")


## 결말 장면 도중에 껐다 켜면 결말부터 다시 본다. 그때도 같은 말을 한다.
func _check_ending_twice() -> void:
	for kind: StringName in [&"clean", &"tainted", &"short", &"over_short", &"over_tainted"]:
		var sim := _basic_sim()
		var said: Array = []
		var kept := {}
		for round in 2:
			_new_director(sim)
			director.from_dict(kept)
			_run_for(10.0, sim)
			subs.clear()
			_ev([{"type": &"ended", "kind": kind, "weird": 61}])
			kept = director.to_dict()
			_run_for(15.0, sim)
			said.append(_texts())
		ok(said[0] == said[1] and not said[0].is_empty(), "껐다 켜도 %s의 말이 같음 %s" % [kind, said])


## 결말을 바로 넘기면 남은 말은 나오지 않고 공장 소리도 끝난다.
func _check_ending_skipped() -> void:
	for kind: StringName in [&"clean", &"short", &"over_short", &"over_tainted"]:
		var sim := _basic_sim()
		_new_director(sim)
		_run_for(10.0, sim)
		var host := FakeHost.new()
		root.add_child(host)
		director.reparent(host)
		_ev([{"type": &"ended", "kind": kind, "weird": 61}])
		_run_for(0.3, sim)
		subs.clear()
		host.screen = 3
		for i in 24:
			director._watch_host()
			_run_for(0.5, sim)
		ok(subs.is_empty(), "%s: 넘긴 뒤에는 말이 없음 %s" % [kind, _texts()])
		ok(not director._loops[&"ambient"].player.playing, "%s: 넘기면 공장 소리도 끝" % kind)
		director.reparent(root)
		host.free()


func _check_overtime() -> void:
	for machine: int in [0, 90]:
		var sim := _basic_sim()
		_new_director(sim)
		_run_for(10.0, sim)
		subs.clear()
		_ev([{"type": &"overtime_started", "index": 9, "quota": 80, "machine": machine}])
		_run_for(20.0, sim)
		var want := [_line("chief_overtime"), _line("chief_corner")] if machine > 0 else [_line("chief_overtime")]
		ok(_texts() == want, "야근 시작 말 %s" % [_texts()])
	# 이상한 집이 많아서 끝났어도 물든 기계를 다 치운 판이면 끝 장면이 짧다.
	for case: Array in [[&"over_short", false], [&"over_tainted", true], [&"over_tainted", false]]:
		var kind: StringName = case[0]
		var sim := _basic_sim()  # 물든 기계가 하나 있다
		if not case[1]:
			sim.buildings[2].taint = 0
		_new_director(sim)
		_run_for(10.0, sim)
		subs.clear()
		sounds.clear()
		var from: float = director._real
		_ev([{"type": &"ended", "kind": kind, "weird": 5 if kind == &"over_short" else 61}, TAIL])
		_run_for(15.0, sim)
		var said := [_line("ending_over_short")] if kind == &"over_short" else [_line("odd_still"), _line("ending_over_tainted")] if case[1] else [_line("ending_over_tainted")]
		ok(_texts() == said, "야근 끝 말 %s" % [_texts()])
		var length := FileAccess.get_file_as_string(EndingOver).get_slice("const %s := " % ("HAUNTED" if case[1] else "LENGTH"), 1).get_slice("\n", 0).get_slice(" ", 0).to_float()
		ok(length > 5.0 and subs.all(func(s: Array) -> bool: return s[0] + s[3] - 0.6 <= from + length), "%s: 말이 끝 장면 %.1f초 안에 끝남 %s" % [kind, length, subs.map(func(s: Array) -> String: return "%.2f~%.2f" % [s[0] - from, s[0] + s[3] - 0.6 - from])])
		ok(_times(&"dingdong").is_empty() and _times(&"music_ending_clean").is_empty() and _times(&"music_ending_tainted").is_empty(), "야근 끝에는 벨도 곡도 없음")
		ok(not director._loops[&"ambient"].player.playing, "야근이 끝나면 공장 소리도 끝")
	ok(director.ARRIVALS.get(10) == &"chief_over_second" and _line("chief_over_second").contains("여든여덟"), "11번 트럭 말의 대수가 맞음")
	director.free()
	director = null
