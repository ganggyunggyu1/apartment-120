class_name AudioDirector extends Node
## 소리 전부: 음악 층, 환경음, 기계음, 목소리. 파일과 음량은 data/sounds.json, 글은 data/lines.json.
##
## - 묶음(버스): Music, Machine(Env와 좌우 자리 Pan0~4가 여기로), Voice. 모두 Master로 모인다.
## - 기계음은 음악과 같은 0.5초 격자에 붙인다. 격자는 실제 시간이라 2배, 3배에서도 박자가 그대로이고
##   같은 칸에 몰린 같은 소리는 한 번만 난다. 멈추면 격자, 음악, 환경음이 함께 멈춘다.
## - 시간은 _advance()에서만 흐른다. 소리를 꺼도 자막과 대사 순서는 그대로 돈다.

signal subtitle(speaker: String, text: String, seconds: float)
## 실제로 재생을 시작한 소리 이름. 검사용이에요.
signal sound_started(sound: StringName)

const AUDIO_DIR := "res://assets/audio/"
const LINES_PATH := "res://data/lines.json"
const SOUNDS_PATH := "res://data/sounds.json"

const MACHINES: Array[StringName] = [&"molder", &"winder", &"assembler", &"tester", &"filter"]
const PLACE_TIPS := {&"winder": &"chief_winder", &"assembler": &"chief_assembler",
	&"tester": &"chief_tester", &"filter": &"chief_filter"}
## 트럭이 들어올 때 하는 말. 트럭 번호(0부터) -> 대사
const ARRIVALS := {5: &"chief_sixth", 6: &"chief_dawn", 7: &"chief_pellet_talk", 8: &"chief_last_truck", 10: &"chief_over_second", 12: &"chief_over_late"}
const WAIT_LINES: Array[StringName] = [&"chief_wait_ramen", &"chief_wait_back", &"chief_wait_light", &"chief_wait_truck"]
const TALK_BIT := 1
const TAINT_LIMIT := 3
const TICKS := 20
const BEAT := 0.5
const LATE := 0.25
const MACHINE_VOICES := 10
const UI_VOICES := 5
const SAME_LIMIT := 2  # 같은 소리(변주 묶음)는 동시에 2개까지
const SAME_GAP := 0.07
const LINE_GAP := 0.4
const SUBTITLE_TAIL := 0.6
const BELL_TO_VOICE := 0.55
## 급하지 않은 말은 앞에 두 줄이 밀려 있으면 다음 기회로 넘기고, 이만큼 기다리면 버린다
const TIP_QUEUE := 2
const TIP_STALE := 20.0
## 방금 한 일을 두고 하는 말은 이만큼만 늦어도 버린다. 다음 일을 하고 있는데 지난 일을 말하면 헷갈린다
const TIP_LATE := 6.0
const WAIT_GAP := 90.0
const BLOCKED_TICKS := 8 * TICKS
## 결말 화면(ending_stage.gd의 BELL_AT)에서 우리 집 벨이 눌리는 때
const BELL_AT := 6.8

const DUCK_DB := -6.0
const SILENT := 0.0001
const PANS: Array[float] = [-0.6, -0.3, 0.0, 0.3, 0.6]
## 음악 층. 앞 다섯이 본편곡, 뒤 셋이 어긋난 판. 순서가 AudioStreamSynchronized의 자리다.
const LAYERS: Array[StringName] = [&"music_1_pad", &"music_2_pulse", &"music_3_bass", &"music_4_keys",
	&"music_5_melody", &"music_1_pad_off", &"music_2_pulse_off", &"music_5_melody_off"]
const LAYER_FADE := 2.0
const SWAP_FADE := 4.0
## 환경음이 켜지고 꺼지는 데 걸리는 시간(초)
const LOOPS := {&"ambient": 1.5, &"light_hum": 1.5, &"belt_loop": 0.5, &"truck_idle": 0.8, &"basement_rumble": 3.0}

enum Mode { IDLE, TITLE, PLAY, ENDED }

var _sim: FactorySim
var _mode := Mode.IDLE
var _paused := false
var _muted := false
var _speed := 1.0
var _real := 0.0    # 항상 흐르는 시간(목소리, 화면 조작음)
var _music_t := 0.0  # 박자 시계. 멈추면 선다

var _streams: Dictionary = {}
var _volume: Dictionary = {}         # 이름 -> 파일마다의 dB
var _groups: Dictionary = {}         # 묶음 이름 -> [변주 이름]
var _last_variant: Dictionary = {}
var _lines: Dictionary = {}
var _speakers: Dictionary = {}
var _rng := RandomNumberGenerator.new()

var _machine: Array[Dictionary] = []  # {player, sound, end}
var _ui: Array[Dictionary] = []
var _loops: Dictionary = {}           # 이름 -> {player, gain, to, db}
var _music: AudioStreamPlayer
var _sync: AudioStreamSynchronized
var _layer_gain := PackedFloat32Array()
var _layer_to := PackedFloat32Array()
var _layer_fade := LAYER_FADE
var _title: AudioStreamPlayer
var _ending: AudioStreamPlayer
var _music_gain := 0.0                # 층 전체(결말에서 서서히 내림)
var _chief: AudioStreamPlayer
var _product: AudioStreamPlayer

var _user := {&"master": 1.0, &"machine": 1.0, &"voice": 1.0, &"music": 1.0}
var _duck := 0.0

var _beats: Dictionary = {}           # "이름@시각" -> {sound, at, spot, db}
var is_catching := Callable()          # 가르친 판별기(번호)가 제 줄에 있는지. 엉뚱한 줄에 둔 것을 칭찬하지 않게 Main이 안내의 것을 이어 준다
var _later: Array[Dictionary] = []    # {at, call: Callable}
var _queue: Array[Dictionary] = []    # 반장 말 줄 {key, at, tip}
var _chief_end := 0.0
var _chief_key := &""
var _product_end := 0.0
var _product_key := &""

var _said: Dictionary = {}
var _odd_next := 0
var _odd_last := &"odd_time"
var _listens := 0
var _undos := 0
var _cased := false                   # 첫 케이스가 나왔다(음악 2층)
var _taint: Dictionary = {}           # 건물 번호 -> 눈금
var _planned: Dictionary = {}         # 잡아 둔 칸
var _blocked: Dictionary = {}         # 건물 번호 -> 막힌 틱
var _seen_tick := 0
var _wait_next := 0.0
var _held_mask := 0                   # 마지막으로 손에 들었던 것

# 듣는 자리(카메라)
var _ear_at := Vector3.ZERO
var _ear_far := 0.0                   # 0이면 자리를 안 따진다
var _ear_yaw := 0.0
var _ear_home := 0.0


func _init() -> void:
	_ensure_buses()
	_load_lines()
	_load_sounds()
	for i in MACHINE_VOICES:
		_machine.append({"player": _new_player(&"Pan2"), "sound": &"", "end": 0.0})
	for i in UI_VOICES:
		_ui.append({"player": _new_player(&"Machine"), "sound": &"", "end": 0.0})
	for name: StringName in LOOPS:
		var player := _new_player(&"Env")
		player.stream = _streams.get(name)
		_loops[name] = {"player": player, "gain": 0.0, "to": 0.0, "db": float(_volume.get(name, 0.0))}
	_sync = AudioStreamSynchronized.new()
	_sync.stream_count = LAYERS.size()
	_layer_gain.resize(LAYERS.size())
	_layer_to.resize(LAYERS.size())
	for i in LAYERS.size():
		_sync.set_sync_stream(i, _streams.get(LAYERS[i]))
		_sync.set_sync_stream_volume(i, -80.0)
	_music = _new_player(&"Music")
	_music.stream = _sync
	_title = _new_player(&"Music")
	_title.stream = _streams.get(&"music_title")
	_ending = _new_player(&"Music")
	_chief = _new_player(&"Voice")
	_product = _new_player(&"Voice")


func _process(delta: float) -> void:
	_watch_host()
	_advance(delta)
	_sync_clock()


## 재생 중에 치워지면(검사 도구가 바로 끌 때) 먼저 멈춘다
func _exit_tree() -> void:
	for child in get_children():
		(child as AudioStreamPlayer).stop()


# ---------------------------------------------------------------- 바깥에서 부르는 것

func setup(sim: FactorySim) -> void:
	_stop_all()
	_sim = sim
	_mode = Mode.PLAY
	_paused = false
	_music_t = 0.0
	_said.clear()
	_odd_next = 0
	_odd_last = &"odd_time"
	_listens = 0
	_undos = 0
	_cased = false
	_held_mask = 0
	_wait_next = 0.0
	_taint.clear()
	_planned.clear()
	_blocked.clear()
	_seen_tick = 0
	if sim != null:
		_seen_tick = sim.tick
		for b: Object in sim.buildings.values():
			if int(b.get("taint")) > 0:
				_taint[b.get("id")] = int(b.get("taint"))
		for p: Dictionary in _read(&"plans", []):
			_planned[p.cell] = true
		var truck: Dictionary = _read(&"truck", {})
		if truck.get("state", &"") == &"loading" and int(truck.get("ticks_left", -1)) != -1:
			_loops[&"truck_idle"].to = 1.0
	_say_once(&"chief_intro", 0.8)


func on_events(events: Array[Dictionary]) -> void:
	# 자리에 저절로 놓인 것(집게가 내려놓음)은 보상 바로 뒤에 온다
	var rewarded := false
	for ev: Dictionary in events:
		if _mode == Mode.ENDED:  # 끝나는 틱에 같이 일어난 일은 끝 장면에 끼어들지 않는다.
			break
		if ev.get("type") == &"reward":
			rewarded = true
		_on_event(ev, rewarded)
	_run_beats()


## speed는 1, 2, 3배. 빨라도 소리 높이와 박자는 그대로이고, 겹치는 만큼 솎인다.
func on_frame(sim: FactorySim, paused: bool, speed := 1.0) -> void:
	_sim = sim
	_speed = speed
	_set_paused(paused)
	if sim == null or _mode != Mode.PLAY:
		return
	var hand: Object = _read(&"hand", null)
	if hand != null:
		_held_mask = int(hand.get("mask"))
	if int(sim.tick) - _seen_tick >= TICKS:
		_watch_blocked(int(sim.tick) - _seen_tick)
		_seen_tick = int(sim.tick)


## 책상에서 물건을 들을 때. 듣던 제품 소리는 끊고 다시 들려준다.
func speak_item(mask: int) -> void:
	if mask & TALK_BIT:
		_speak_product(_odd_last)
		return
	_listens += 1
	_speak_product(&"product_wait" if _listens == 2 else &"product_who")


## 소리 네 가지의 크기 {master, machine, voice, music} 0~100
func set_volumes(volumes: Dictionary) -> void:
	for key: StringName in _user:
		_user[key] = clampf(float(volumes.get(key, 100)) / 100.0, 0.0, 1.0)
	_apply_buses()


func set_muted(muted: bool) -> void:
	if muted == _muted:
		return
	_muted = muted
	if muted:
		for child in get_children():
			(child as AudioStreamPlayer).stop()


## 카메라가 보는 바닥 자리, 거리, 돌린 각, 제자리 거리. 안 부르면 Main의 view.rig를 읽는다.
func set_listener(at: Vector3, far: float, yaw: float, home_far: float) -> void:
	_ear_at = at
	_ear_far = far
	_ear_yaw = yaw
	_ear_home = home_far


## 처음 화면. 제목 곡만 남긴다. 안 불러도 Main.screen을 보고 스스로 바꾼다.
func show_title() -> void:
	_stop_all()
	_sim = null
	_mode = Mode.TITLE
	_paused = false
	_ear_far = 0.0


## 이미 한 말. 이어 할 때 같은 말을 또 하지 않는다. setup() 뒤에 from_dict()를 부른다.
func to_dict() -> Dictionary:
	return {"said": _said.keys(), "odd_next": _odd_next, "cased": _cased, "undos": _undos, "listens": _listens}


func from_dict(d: Dictionary) -> void:
	_queue.clear()
	for key: Variant in d.get("said", []):
		_said[StringName(key)] = true
	_odd_next = d.get("odd_next", 0)
	_cased = d.get("cased", false)
	_undos = d.get("undos", 0)
	_listens = d.get("listens", 0)


## 게임을 끄기 직전에 부른다. 나던 소리를 모두 멈춘다.
func hush() -> void:
	set_process(false)
	for child in get_children():
		(child as AudioStreamPlayer).stop()


## 이벤트가 없는 조작음: &"deny"(놓을 수 없음), &"menu"(메뉴 누름), &"discard"(손에 든 것 버리기), &"place"
func play_ui(sound: StringName) -> void:
	_play(_ui, sound)
	if sound == &"discard" and _held_mask != 0:
		_held_mask = 0
		_say_once(&"chief_discard", 0.6, false, true)


# ---------------------------------------------------------------- 이벤트

func _on_event(ev: Dictionary, rewarded: bool) -> void:
	var what := StringName(ev.get("what", &""))
	match StringName(ev.get("type", &"")):
		&"placed": _on_placed(ev, what, rewarded)
		&"removed":
			_play(_ui, &"tunnel_remove" if what == &"tunnel" else &"remove")
			_taint.erase(ev.get("id"))
		&"moved": _play(_ui, &"move")
		&"planned":
			_planned[ev.get("cell")] = true
			_play(_ui, &"plan")
		&"unplanned":
			_planned.erase(ev.get("cell"))
			_play(_ui, &"remove", null, -6.0)
		&"scrapped":
			_play(_ui, &"discard")
			var taint: int = _taint.get(ev.get("id"), 0)
			_taint.erase(ev.get("id"))
			if taint >= TAINT_LIMIT:
				_say_once(&"chief_scrapped")
			elif taint == 0 and what in MACHINES:
				_say_once(&"chief_scrap_good", 0.4, false, true)
		&"consumed":
			if _type_of(ev.get("id")) == &"molder":
				_say_once(&"chief_first_belt", 0.8, false, true, _soon.bind(_real + 0.8))
		&"made": _on_made(ev.get("id", -1))
		&"gauge":
			var taint := int(ev.get("taint", 1))
			_taint[ev.get("id")] = taint
			_play(_machine, &"gauge", _spot(ev.get("id")))
			if taint >= 2 and taint < TAINT_LIMIT:
				_say_once(&"chief_gauge", 0.8, false, true)
		&"tainted":
			_taint[ev.get("id")] = TAINT_LIMIT
			_play(_machine, &"tainted", _spot(ev.get("id")))
			_say_once(&"chief_tainted", 0.3, true)
		&"tested":
			_on_tested(int(ev.get("item_id", -1)), int(ev.get("mask", 0)), bool(ev.get("said", false)))
		&"shipped":
			_play_on_grid(&"ship", _fixture(&"gate"), BEAT * 0.5)
			if ev.get("counted", false):
				_say_once(&"chief_first_ship")
			else:
				_say_once(&"chief_noshadow", 0.8)
		&"reversed": _say_once(&"chief_reverse", 0.8)
		&"gave_back": _play(_machine, &"give_back", _fixture(&"back_door"))
		&"back_opened":
			_play(_machine, &"door_open", _fixture(&"back_door"))
			_say_once(&"chief_back_open", 1.8)
		&"truck_arrived": _on_truck_arrived(int(ev.get("index", -1)))
		&"truck_left": _on_truck_left(ev)
		&"block_done":
			if int(ev.get("block", -1)) == 0:
				_say_once(&"chief_block_full" if int(ev.get("empty", 0)) == 0 else &"chief_block_empty", 2.2)
		&"short_forecast":
			# 트럭마다 한 번. 때를 고르는 것은 watch다.
			_say(&"chief_short", 0.0)
		&"taught":
			_play(_ui, &"teach")
			_say_once(&"chief_taught", 0.5, false, false, is_catching.bind(int(ev.get("id", -1))) if is_catching.is_valid() else Callable())
		&"undone":
			_undos += 1
			if _undos >= 3:
				_say_once(&"chief_undo", 0.3, false, true)
		&"speed": _play(_ui, &"speed")
		&"idle": _on_idle()
		&"overtime_started":
			_say_once(&"chief_overtime", 1.0)
			if int(ev.get("machine", 0)) > 0:  # 구석에 저 혼자 도는 조립기가 있다
				_say_once(&"chief_corner", 8.2)
		&"ended": _on_ended(StringName(ev.get("kind", &"")))


func _on_placed(ev: Dictionary, what: StringName, rewarded: bool) -> void:
	var cell: Variant = ev.get("cell")
	var filled: bool = _planned.erase(cell) and rewarded and what in MACHINES
	if filled:
		_play(_machine, &"plan_fill", _spot(ev.get("id")))
	else:
		_play(_ui, &"tunnel_place" if what == &"tunnel" else &"place")
	if PLACE_TIPS.has(what):
		_say_once(PLACE_TIPS[what], 0.5, false, true, _has_blank_filter if what == &"filter" else _soon.bind(_real + 0.5))


func _on_truck_arrived(index: int) -> void:
	_play(_machine, &"truck_in", _fixture(&"gate"))
	_after(2.8, func() -> void:
		# 그새 떠난 트럭이면 _aim_mix가 바로 끈다
		if _mode == Mode.PLAY:
			_loops[&"truck_idle"].to = 1.0)
	if index == 2 and _stock(&"assembler") > 0:
		_say_once(&"chief_need_more", 1.2)
	elif ARRIVALS.has(index):
		_say_once(ARRIVALS[index], 1.2)


func _on_truck_left(ev: Dictionary) -> void:
	_loops[&"truck_idle"].to = 0.0
	_play(_machine, &"truck_out", _fixture(&"gate"))
	if int(ev.get("loaded", 0)) > 0:
		_after(1.0, _play.bind(_machine, &"lights"))
	if not ev.get("full", false):
		_say_once(&"chief_timeout", 1.4)
	elif not _said.has(&"chief_first_full"):
		_say_once(&"chief_first_full", 1.4)
	elif int(ev.get("index", -1)) == 1:
		_say_once(&"chief_second_full", 1.4)


func _on_idle() -> void:
	if _real < _wait_next or not _queue.is_empty() or _real < _chief_end:
		return
	var truck: Dictionary = _read(&"truck", {})
	var left := int(truck.get("ticks_left", -1))
	if truck.get("state", &"") == &"loading" and left >= 0 and left < 45 * TICKS:
		return
	var choices: Array = WAIT_LINES.filter(func(k: StringName) -> bool: return not _said.has(k))
	if choices.is_empty():
		return
	var key: StringName = choices[_rng.randi() % choices.size()]
	if int(truck.get("index", -1)) == 0 and &"chief_wait_truck" in choices:
		key = &"chief_wait_truck"
	_wait_next = _real + WAIT_GAP
	_say_once(key, 0.2, false, true)


func _on_made(id: int) -> void:
	var type := _type_of(id)
	if type == &"molder":
		_cased = true
	if not _groups.has(type):
		return
	var late: bool = int(_sim.buildings.get(id).get("taint")) >= TAINT_LIMIT
	_play_on_grid(type, _spot(id), BEAT, LATE if late else 0.0)


func _on_tested(item_id: int, mask: int, said: bool) -> void:
	var spot: Variant = null
	var items: Dictionary = _read(&"items", {})
	if items.has(item_id):
		spot = Vector2(items[item_id].cell) + Vector2(0.5, 0.5)
	_play(_machine, &"dingdong", spot)
	if not said:
		return
	var odd := mask & TALK_BIT != 0
	if odd:
		_say_once(&"chief_first_odd", 2.4, false, false, _is_on_floor.bind(item_id))  # 그새 실려 나갔으면 다음 것에 말한다
	_after(BELL_TO_VOICE, _hear.bind(odd))


## 시험대에서 나는 말. 이상한 말은 정상 말을 끊고, 다른 말끼리는 겹치지 않게 버린다.
func _hear(odd: bool) -> void:
	if _real < _product_end and not (odd and _product_key in [&"product_who", &"product_wait"]):
		return
	if not odd:
		_speak_product(&"product_who")
		return
	_odd_last = _next_odd()
	_speak_product(_odd_last)


func _next_odd() -> StringName:
	# 반장 말 바로 뒤라면, 밥 이야기를 들은 뒤라면 그것을 받아 말한다(한 번씩)
	if _chief_key != &"" and _real >= _chief_end and _real < _chief_end + 3.0 \
			and _chief_key != &"chief_first_odd" and not _said.has(&"odd_heard"):
		_said[&"odd_heard"] = true
		return &"odd_heard"
	if _said.has(&"chief_wait_ramen") and not _said.has(&"odd_meal"):
		_said[&"odd_meal"] = true
		return &"odd_meal"
	var pool: Array[StringName] = [&"odd_time", &"odd_chief", &"odd_still"]
	var index := int(_read(&"truck", {}).get("index", 0))
	if index >= 2:
		pool.append(&"odd_floor")
	if index >= 3:
		pool.append(&"odd_door")
	_odd_next += 1
	return pool[(_odd_next - 1) % pool.size()]


func _on_ended(kind: StringName) -> void:
	_queue.clear()
	_later.clear()
	_beats.clear()
	_chief.stop()
	_chief_end = _real
	_mode = Mode.ENDED
	var key := StringName("ending_" + String(kind))
	_said.erase(key)  # 장면 도중에 껐다 켜면 결말부터 다시 보니 말도 다시 한다.
	var tainted := kind == &"tainted"
	_loops[&"belt_loop"].to = 0.0
	_loops[&"truck_idle"].to = 0.0
	if String(kind).begins_with("over_"):
		_end_overtime(key)
		return
	if kind != &"short":  # 모자란 납품은 곡이 없다. 발소리뿐인 복도에서 벨도 안 울린다.
		_ending.stream = _streams.get(&"music_ending_tainted" if tainted else &"music_ending_clean")
		_ending.volume_db = float(_volume.get(&"music_ending_tainted" if tainted else &"music_ending_clean", -9.0))
		_start(_ending, &"music_ending_tainted" if tainted else &"music_ending_clean")
	if tainted:
		_say_once(key, 1.0)
		return
	# 반장 말은 벨이 눌리기 전에 끝난다. 퇴근해서 우리 집 벨을 누르면 같은 목소리가 나온다.
	_say_once(key, clampf(BELL_AT - _length(key) - 0.2, 0.3, 1.0))
	if kind == &"short":
		_after(BELL_AT, _leave_factory)
		return
	_after(BELL_AT, _go_home)
	_after(BELL_AT + 0.9, _speak_product.bind(&"product_who"))


## 야근 끝. 곡 없이 반장이 한마디 한다. 이상한 집이 많았으면 불 꺼진 공장에서 이상한 인터폰이 먼저 말한다.
## 물든 기계를 다 치운 판은 비출 것이 없어 장면이 짧다(ending_over.gd). 그때는 반장 말만 한다.
func _end_overtime(key: StringName) -> void:
	if key == &"ending_over_tainted" and _read(&"buildings", {}).values().any(func(b: Object) -> bool: return int(b.get("taint")) >= 3):
		_after(2.4, _speak_product.bind(&"odd_still"))
		_say_once(key, 4.7)
		_after(5.5, _leave_factory)
	else:
		_say_once(key, 1.4)
		_after(3.0, _leave_factory)


func _go_home() -> void:
	_leave_factory()
	_play(_ui, &"dingdong")


func _leave_factory() -> void:
	for name: StringName in _loops:
		_loops[name].to = 0.0


# ---------------------------------------------------------------- 지켜보기

## Main을 읽기만 한다: 처음 화면인지, 결과 화면인지, 카메라가 어디 있는지
func _watch_host() -> void:
	var host := get_parent()
	if host == null or not ("screen" in host):
		return
	match int(host.get("screen")):
		0:  # Main.Screen.TITLE
			if _mode != Mode.TITLE:
				show_title()
			return
		3:  # Main.Screen.RESULT. 결말을 건너뛰었으면 남은 말도 벨도 없이 공장 소리만 잦아든다
			_queue.clear()
			if not _later.is_empty():
				_later.clear()
				_leave_factory()
	var view: Variant = host.get("view")
	if not is_instance_valid(view):
		return
	var rig: Variant = view.get("rig")
	if rig != null and rig.has_method("shown"):
		var shown: Object = rig.shown()
		set_listener(shown.at, shown.far, shown.yaw, rig.home().far)


func _watch_blocked(ticks: int) -> void:
	if _said.has(&"chief_blocked") or not _sim.has_method("status"):
		return
	if not _said.has(&"chief_first_ship"):  # 첫 줄을 잇는 동안에는 뒤가 없어서 막히는 것이 당연하다.
		return
	for b: Object in _sim.buildings.values():
		if not (b.get("type") in MACHINES):
			continue
		var id: int = b.get("id")
		if String(_sim.status(b).get("state", "")) != "blocked":
			_blocked.erase(id)
			continue
		_blocked[id] = int(_blocked.get(id, 0)) + ticks
		if _blocked[id] >= BLOCKED_TICKS:
			_say_once(&"chief_blocked", 0.0, false, true)
			return


## 음악, 환경음이 지금 어때야 하는지
func _aim_mix() -> void:
	if _mode == Mode.TITLE:
		return
	if _mode != Mode.PLAY or _sim == null:
		if _mode == Mode.ENDED:
			_layer_to.fill(0.0)
			_layer_fade = 1.5
		return
	var truck: Dictionary = _read(&"truck", {})
	var left := 0
	if not truck.is_empty():
		left = int(truck.get("index", 0)) + (0 if truck.get("state", &"loading") == &"loading" else 1)
	var tainted := 0
	for b: Object in _sim.buildings.values():
		if int(b.get("taint")) >= TAINT_LIMIT:
			tainted += 1
	var pulse := 1.0 if _cased or left >= 1 else 0.0
	var melody := 1.0 if left >= 3 else 0.0
	var to := PackedFloat32Array([1.0, pulse, 1.0 if left >= 1 else 0.0, 1.0 if left >= 2 else 0.0, melody, 0.0, 0.0, 0.0])
	if left >= 8:  # 마지막 차. 박자와 저음이 빠져 새벽처럼 비었다가 1분 남으면 다 돌아온다.
		if int(truck.get("ticks_left", -1)) > 60 * TICKS or truck.get("state", &"") != &"loading":
			to[1] = 0.0
			to[2] = 0.0
	elif left >= 5:  # 6번부터 건반이 쉬고, 트럭이 없는 동안에는 박자도 쉰다.
		to[3] = 0.0
		if truck.get("state", &"") != &"loading":
			to[1] = 0.0
	if tainted >= 1:
		to[4] = 0.0
		to[7] = 1.0 if melody > 0.0 else 0.5  # 아직 5층이 없으면 -6dB 더 작게
	if tainted >= 2:
		to[1] = 0.0
		to[6] = 1.0
	if tainted >= 3:
		to[0] = 0.0
		to[5] = 1.0
	var swapped := (_layer_to[5] + _layer_to[6] + _layer_to[7] > 0.0) != (tainted > 0) \
			or (_layer_to[5] > 0.0) != (tainted >= 3) or (_layer_to[6] > 0.0) != (tainted >= 2)
	if swapped:
		_layer_fade = SWAP_FADE
	elif to != _layer_to and _layer_gain == _layer_to:
		_layer_fade = LAYER_FADE
	_layer_to = to

	var moving: bool = not _read(&"items", {}).is_empty()
	_loops[&"ambient"].to = 1.0
	_loops[&"light_hum"].to = 1.0
	_loops[&"belt_loop"].to = 1.0 if moving else 0.0
	if truck.get("state", &"") != &"loading":
		_loops[&"truck_idle"].to = 0.0
	var rumble: Dictionary = _loops[&"basement_rumble"]
	rumble.to = 1.0 if tainted > 0 else 0.0
	if tainted > 0:
		rumble.db = -14.0 if tainted == 1 else -10.0 if tainted == 2 else -7.0


# ---------------------------------------------------------------- 시간

func _advance(delta: float) -> void:
	_real += delta
	if _paused:
		for slot: Dictionary in _machine:
			if slot.end > _real - delta:
				slot.end += delta
	else:
		_music_t += delta
		_run_beats()
	var due: Array[Dictionary] = []
	for job: Dictionary in _later.duplicate():
		if job.at <= _real:
			_later.erase(job)
			due.append(job)
	for job in due:
		(job.call as Callable).call()
	_run_queue()
	_aim_mix()
	_mix(delta)


func _run_queue() -> void:
	while not _queue.is_empty() and _queue[0].tip and _real - _queue[0].at > TIP_STALE:
		_queue.pop_front()
	if _queue.is_empty() or _real < _queue[0].at \
			or _real < _chief_end + (LINE_GAP if _chief_key != &"" else 0.0):
		return
	var next: Dictionary = _queue.pop_front()
	var key: StringName = next.key
	if (next.still as Callable).is_valid() and not next.still.call():
		_said.erase(key)
		return
	_chief_key = key
	_chief_end = _real + _voice(_chief, key)


## 크기를 움직여 재생기에 옮긴다
func _mix(delta: float) -> void:
	var talking := _real < maxf(_chief_end, _product_end)
	var duck := move_toward(_duck, DUCK_DB if talking else 0.0, delta * (40.0 if talking else 12.0))
	if duck != _duck:
		_duck = duck
		_apply_buses()

	var still := _paused
	var playing := _mode == Mode.PLAY or _mode == Mode.ENDED
	# 음악 층
	for i in LAYERS.size():
		if not still:
			_layer_gain[i] = move_toward(_layer_gain[i], _layer_to[i], delta / _layer_fade)
		_sync.set_sync_stream_volume(i, float(_volume.get(LAYERS[i], -8.0)) + linear_to_db(maxf(_layer_gain[i], SILENT)))
	var layers_on := false
	for i in LAYERS.size():
		layers_on = layers_on or _layer_gain[i] > 0.0 or _layer_to[i] > 0.0
	_keep(_music, &"music", playing and layers_on, still)
	# 제목 곡
	var title_to := 1.0 if _mode == Mode.TITLE else 0.0
	_music_gain = move_toward(_music_gain, title_to, delta)
	_title.volume_db = float(_volume.get(&"music_title", -6.0)) + linear_to_db(maxf(_music_gain, SILENT))
	_keep(_title, &"music_title", _music_gain > 0.0 or title_to > 0.0, false)
	_ending.stream_paused = still
	# 환경음
	var near := _near(null)
	for name: StringName in _loops:
		var loop: Dictionary = _loops[name]
		if not still:
			loop.gain = move_toward(loop.gain, loop.to, delta / float(LOOPS[name]))
		var player: AudioStreamPlayer = loop.player
		var db: float = loop.db + linear_to_db(maxf(loop.gain, SILENT))
		if name in [&"belt_loop", &"truck_idle"]:
			db += near.x
		player.volume_db = db
		_keep(player, name, playing and (loop.gain > 0.0 or loop.to > 0.0), still)


## 이어지는 소리: 있어야 하면 틀고, 아니면 멈춘다. still이면 그 자리에 세워 둔다.
func _keep(player: AudioStreamPlayer, name: StringName, wanted: bool, still: bool) -> void:
	if not wanted or _muted:
		if player.playing or player.stream_paused:
			player.stop()
			player.stream_paused = false
		return
	if still:
		player.stream_paused = true
		return
	player.stream_paused = false
	if not player.playing:
		_start(player, name)


func _start(player: AudioStreamPlayer, name: StringName) -> void:
	if _muted or player.stream == null or not player.is_inside_tree():
		return
	player.stream_paused = false
	player.play()
	sound_started.emit(name)


func _set_paused(paused: bool) -> void:
	if paused == _paused:
		return
	_paused = paused
	for slot: Dictionary in _machine:
		(slot.player as AudioStreamPlayer).stream_paused = paused
	_music.stream_paused = paused
	_ending.stream_paused = paused
	for name: StringName in _loops:
		(_loops[name].player as AudioStreamPlayer).stream_paused = paused


## 게임에서는 박자 시계를 실제로 나오는 음악에 조금씩 맞춘다
func _sync_clock() -> void:
	if _paused or not _music.playing:
		return
	var at := _music.get_playback_position() + AudioServer.get_time_since_last_mix()
	var off := fposmod(at - _music_t + BEAT * 0.5, BEAT) - BEAT * 0.5
	_music_t += off * 0.05


func _stop_all() -> void:
	_beats.clear()
	_later.clear()
	_queue.clear()
	for child in get_children():
		if child != _title:
			(child as AudioStreamPlayer).stop()
	for slot: Dictionary in _machine + _ui:
		slot.end = 0.0
	for name: StringName in _loops:
		_loops[name].gain = 0.0
		_loops[name].to = 0.0
	_layer_gain.fill(0.0)
	_layer_to.fill(0.0)
	_layer_fade = LAYER_FADE
	_chief_end = _real
	_chief_key = &""
	_product_end = _real


# ---------------------------------------------------------------- 말

## still이 있으면 말하기 바로 앞에 아직 맞는 말인지 물어보고, 아니면 버린다. 버린 말은 다음에 다시 할 수 있다.
func _say_once(key: StringName, delay := 0.0, first := false, tip := false, still := Callable()) -> void:
	if _said.has(key) or not _lines.has(String(key)):
		return
	if tip and _queue.size() >= TIP_QUEUE:
		return  # 다음 기회에
	_said[key] = true
	_say(key, delay, first, tip, still)


func _is_on_floor(item_id: int) -> bool:
	return _read(&"items", {}).has(item_id)


func _has_blank_filter() -> bool:
	return _read(&"buildings", {}).values().any(func(b: Object) -> bool: return b.get("type") == &"filter" and int(b.get("taught")) == 0)


func _soon(at: float) -> bool:
	return _real - at < TIP_LATE


func _say(key: StringName, delay: float, first := false, tip := false, still := Callable()) -> void:
	var entry := {"key": key, "at": _real + delay, "tip": tip, "still": still}
	if first:
		_queue.push_front(entry)
	else:
		_queue.push_back(entry)


func _speak_product(key: StringName) -> void:
	_product_key = key
	_product_end = _real + _voice(_product, key)


## 목소리를 틀고 자막을 보낸다. 길이(초)를 돌려준다.
func _voice(player: AudioStreamPlayer, key: StringName) -> float:
	var line: Dictionary = _lines.get(String(key), {})
	if line.is_empty():
		return 0.0
	var seconds := _length(key)
	player.stop()
	player.stream = _streams.get(key)
	_start(player, key)
	subtitle.emit(_speakers.get(line.speaker, ""), line.text, seconds + SUBTITLE_TAIL)
	return seconds


func _length(key: StringName) -> float:
	var stream: AudioStream = _streams.get(key)
	if stream != null:
		return stream.get_length()
	return String(_lines.get(String(key), {}).get("text", "")).length() * 0.18


# ---------------------------------------------------------------- 효과음

## 다음 격자에 붙인다. 같은 격자의 같은 소리는 하나만(가까운 것) 남는다.
func _play_on_grid(sound: StringName, spot: Variant, grid: float, late := 0.0) -> void:
	var at := ceilf(_music_t / grid - 0.001) * grid + late
	var key := "%s@%.2f" % [sound, at]
	if _beats.has(key) and _near(_beats[key].spot).x >= _near(spot).x:
		return
	_beats[key] = {"sound": sound, "at": at, "spot": spot}


func _run_beats() -> void:
	if _paused:
		return
	for id: String in _beats.keys():
		var beat: Dictionary = _beats[id]
		if beat.at <= _music_t + 0.001:
			_beats.erase(id)
			_play(_machine, beat.sound, beat.spot)


## 그 자리의 소리가 지금 카메라에서 어떻게 들리는지 (dB, 좌우 -1~1). spot은 바닥 Vector2(x, z) 또는 null
func _near(spot: Variant) -> Vector2:
	if _ear_far <= 0.0 or _ear_home <= 0.0:
		return Vector2.ZERO
	# 제자리보다 멀어지면 작아진다(-9dB까지)
	var db := clampf(-20.0 * log(maxf(_ear_far / _ear_home, 1.0)) / log(10.0), -9.0, 0.0)
	var close := clampf((_ear_home - _ear_far) / maxf(_ear_home - 3.2, 1.0), 0.0, 1.0)
	if spot == null:
		return Vector2(db + close * 2.0, 0.0)
	var rel: Vector2 = (spot as Vector2) - Vector2(_ear_at.x, _ear_at.z)
	# 다가갈수록 보고 있는 것은 커지고 벗어난 것은 작아진다
	db += close * (4.0 - clampf((rel.length() - 2.5) * 1.1, 0.0, 18.0))
	var side := rel.dot(Vector2(cos(_ear_yaw), -sin(_ear_yaw)))
	var pan := clampf(side / lerpf(14.0, 5.0, close), -1.0, 1.0) * lerpf(0.3, 0.6, close)
	return Vector2(db, pan)


func _play(pool: Array[Dictionary], group: StringName, spot: Variant = null, gain_db := 0.0) -> void:
	if _muted or not is_inside_tree():
		return
	var names: Array = _groups.get(group, [])
	if names.is_empty():
		return
	var limit := 1 if _speed >= 1.5 and pool == _machine else SAME_LIMIT
	var free_slot: Dictionary = {}
	var same := 0
	for slot: Dictionary in pool:
		if slot.end <= _real:
			if free_slot.is_empty():
				free_slot = slot
		elif slot.sound == group:
			same += 1
			if _real - slot.begin < SAME_GAP:
				return
	if same >= limit or free_slot.is_empty():
		return
	var choices: Array = names.filter(func(n: StringName) -> bool: return n != _last_variant.get(group)) \
			if names.size() > 1 else names
	var sound: StringName = choices[_rng.randi() % choices.size()]
	var stream: AudioStream = _streams.get(sound)
	if stream == null:
		return
	_last_variant[group] = sound
	var player: AudioStreamPlayer = free_slot.player
	free_slot.sound = group
	free_slot.begin = _real
	free_slot.end = _real + stream.get_length()
	player.stream = stream
	player.volume_db = float(_volume.get(sound, 0.0)) + gain_db
	if pool == _machine:
		var heard := _near(spot)
		player.volume_db += heard.x
		player.bus = &"Pan%d" % clampi(roundi(heard.y / 0.3) + 2, 0, 4)
	player.stream_paused = false
	player.play()
	if _paused and pool == _machine:
		player.stream_paused = true
	sound_started.emit(sound)


func _after(delay: float, what: Callable) -> void:
	_later.append({"at": _real + delay, "call": what})


# ---------------------------------------------------------------- sim 읽기

## 검사에서는 흉내 sim에 없는 값이 있다
func _read(name: StringName, fallback: Variant) -> Variant:
	if _sim == null:
		return fallback
	var value: Variant = _sim.get(name)
	return fallback if value == null else value


func _type_of(id: Variant) -> StringName:
	var b: Variant = _read(&"buildings", {}).get(id)
	return &"" if b == null else StringName(b.get("type"))


func _spot(id: Variant) -> Variant:
	var b: Variant = _read(&"buildings", {}).get(id)
	if b == null or b.get("cell") == null:
		return null
	var size: Variant = b.get("size")
	return Vector2(b.get("cell")) + (Vector2(0.5, 0.5) if size == null else Vector2(size) * 0.5)


## 붙박이(출하구, 뒷문)의 자리
func _fixture(type: StringName) -> Variant:
	for b: Object in _read(&"buildings", {}).values():
		if b.get("type") == type and b.get("cell") != null:
			return Vector2(b.get("cell")) + Vector2(0.5, 0.5)
	return null


func _stock(type: StringName) -> int:
	# 보관함은 종류마다 눈금이 적힌 배열이다
	var held: Variant = _read(&"inventory", {}).get(type, [])
	return (held as Array).size() if held is Array else int(held)


# ---------------------------------------------------------------- 준비

## 묶음은 한 번만 만든다. 뒤에 만든 것은 앞의 것으로만 보낼 수 있어서 차례가 중요하다.
static func _ensure_buses() -> void:
	if AudioServer.get_bus_index(&"Music") >= 0:
		return
	for pair: Array in [[&"Music", &"Master"], [&"Machine", &"Master"], [&"Env", &"Machine"], [&"Voice", &"Master"]]:
		_add_bus(pair[0], pair[1])
	for i in PANS.size():
		var index := _add_bus(&"Pan%d" % i, &"Machine")
		var panner := AudioEffectPanner.new()
		panner.pan = PANS[i]
		AudioServer.add_bus_effect(index, panner)
	# 모두 겹쳐도 넘치지 않게
	var limiter := AudioEffectHardLimiter.new()
	limiter.ceiling_db = -1.0
	AudioServer.add_bus_effect(0, limiter)


static func _add_bus(name: StringName, send: StringName) -> int:
	AudioServer.add_bus()
	var index := AudioServer.bus_count - 1
	AudioServer.set_bus_name(index, name)
	AudioServer.set_bus_send(index, send)
	return index


func _apply_buses() -> void:
	for key: StringName in _user:
		var bus := AudioServer.get_bus_index(&"Master" if key == &"master" else StringName(String(key).capitalize()))
		var db := linear_to_db(maxf(_user[key], SILENT))
		if key == &"music":
			db += _duck
		AudioServer.set_bus_volume_db(bus, db)
		AudioServer.set_bus_mute(bus, _user[key] <= 0.0)
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index(&"Env"), _duck)


func _new_player(bus: StringName) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.bus = bus
	add_child(player)
	return player


func _load_lines() -> void:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(LINES_PATH))
	if data is Dictionary:
		_lines = data.get("lines", {})
		_speakers = data.get("speakers", {})
	else:
		push_error("대사를 읽지 못했어요: " + LINES_PATH)


func _load_sounds() -> void:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(SOUNDS_PATH))
	if not (data is Dictionary):
		push_error("소리 목록을 읽지 못했어요: " + SOUNDS_PATH)
		return
	for entry: Dictionary in data.get("목록", []):
		var name := StringName(entry["키"])
		var stream := _load_stream(name)
		if stream == null:
			continue
		if entry.get("반복", false):
			stream = _looped(stream)
		_streams[name] = stream
		_volume[name] = float(entry.get("음량", 0.0))
		var group := StringName(entry.get("group", entry["키"]))
		if not _groups.has(group):
			_groups[group] = [] as Array[StringName]
		(_groups[group] as Array[StringName]).append(name)


## 가져오기(import)를 한 프로젝트는 load, 아직이면 wav 파일을 바로 읽는다.
func _load_stream(sound: StringName) -> AudioStream:
	var path := AUDIO_DIR + String(sound) + ".wav"
	var stream: AudioStream = null
	if ResourceLoader.exists(path):
		stream = load(path) as AudioStream
	if stream == null and FileAccess.file_exists(path):
		stream = AudioStreamWAV.load_from_file(path)
	if stream == null:
		push_error("소리 파일이 없어요: " + path)
	return stream


static func _looped(source: AudioStream) -> AudioStream:
	var wav: AudioStreamWAV = (source as AudioStreamWAV).duplicate()
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = int(round(wav.get_length() * wav.mix_rate))
	return wav
