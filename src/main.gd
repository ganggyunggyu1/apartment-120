class_name Main
extends Node
## 게임 뼈대. 계산(sim), 화면(view), 글자(hud), 소리(audio)를 만들어 잇고 판의 시작과 끝을 정한다.
## 실제 일은 src/play에 나눠 두었다: hands(손), history(되돌리기), clock(시계), watch(맥박), follow(따라가기), store(저장), settings(설정).
##
## 실행 인자(-- 뒤): --auto=<이름> tools/scenarios의 명령 재생, --speed=<배>, --no-anomalies, --easy, --mute, --keep(검사용 실행에서도 저장)

enum Screen { TITLE, PLAY, SCENE, RESULT }

const Hands := preload("res://src/play/hands.gd")
const BeltPath := Hands.BeltPath
const Clock := preload("res://src/play/clock.gd")
const History := preload("res://src/play/history.gd")
const Watch := preload("res://src/play/watch.gd")
const Follow := preload("res://src/play/follow.gd")
const Store := preload("res://src/play/store.gd")
const Settings := preload("res://src/play/settings.gd")
const Stage := preload("res://src/view/scenes/stage.gd")
const TitleStage := preload("res://src/view/scenes/title_stage.gd")
const BlockStage := preload("res://src/view/scenes/block_stage.gd")
const Icons := preload("res://src/ui/icons.gd")
const MACHINES := Hands.MACHINES
const TOOLS := Hands.Keys.TOOLS
## 처음 화면의 공장이 적어도 이만큼은 돌아 있다(검사가 본다)
const DEMO_TICKS := 2400
## 완공 장면을 틀기 전에 이만큼 아무것도 안 눌렀어야 한다. 이만큼 기다려도 바쁘면 안 튼다(초)
const BLOCK_QUIET := 0.7
const BLOCK_PATIENCE := 6.0
## 비추는 장면을 넘기기만 하는 자판
const SKIPS: Array[Key] = [KEY_ESCAPE, KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]
const SLOWED := "1배속으로 바꿨어요"
## 물든 기계를 비추기 전에 손이 비기를 이만큼 기다린다(초). 넘으면 이번에는 안 비추고 다음에 물들 때 비춘다
const TAINT_PATIENCE := 5.0
## 창으로 막 돌아온 뒤 이만큼은 마우스 누르기를 버린다. 창을 고르려고 누른 것이 공장에 들어가지 않게 한다(초)
const WAKE := 0.2
const ITEM_MIDDLE := Vector3(0, .07, 0)   # 물건의 바닥에서 한가운데까지
## 판이 열리고 이만큼은 두 번 누르기의 둘째를 버린다(초)
const FRESH := 0.5

var sim: FactorySim
var view: FactoryView
var hud := Hud.new()
var audio := AudioDirector.new()
var screen := Screen.TITLE

var settings := Settings.new()
var store := Store.new()
var clock := Clock.new()
var history := History.new()
var watch := Watch.new()
var follow := Follow.new()
var hands := Hands.new(self)

var _easy := false               # 이 판이 "쉬움"인지
var _scenario: SimScenario
var _trucks: Array[Dictionary] = []   # {index, loaded, quota, ticks}
var _ending_kind: StringName = &""
var _leaving := false
var _saved_ago := 0.0
var _saved_at := Vector2i(-1, -1)     # 마지막으로 저장한 때의 [틱, 명령 수]. 그대로면 또 쓰지 않는다
var _save_failed := false
var _told_broken := false             # 이어 할 수 없는 까닭은 켤 때마다 한 번만 말한다
var _full_seen: Variant = null        # 창에 마지막으로 넣은 전체 화면 여부
var _safe_seen := Rect2()
var _stage: Stage = null              # 카메라를 잡고 트는 장면(제목, 완공). 없으면 null
var _block: Dictionary = {}           # 다 찬 동(block_done 이벤트). 손이 빌 때를 기다린다
var _block_wait := 0.0
var _sick := -1                       # 막 물든 기계의 번호. 손이 비면 비춘다
var _sick_wait := 0.0
var _since_wake := 1.0                # 창으로 돌아온 뒤, 판이 열린 뒤 흐른 시간(초)
var _since_open := 1.0

# 검사 도구가 부르는 이름
var options: Dictionary:
	get: return settings.values
var tool: StringName:
	get: return hands.tool
	set(value): hands.tool = value
var dir: int:
	get: return hands.dir
	set(value): hands.dir = value
var selected: int:
	get: return hands.selected
	set(value): hands.selected = value
var teaching: bool:
	get: return hands.teaching
	set(value): hands.teaching = value
var paused: bool:
	get: return clock.paused
	set(value): clock.paused = value
var _speed: float:
	get: return clock.speed
	set(value): clock.speed = value
var _freeze: float:
	get: return clock.freeze
	set(value): clock.freeze = value
var _belt: BeltPath:
	get: return hands._belt
	set(value): hands._belt = value
var _pointer: Vector2:
	get: return hands._pointer
	set(value): hands._pointer = value
var _ghost: Array[Dictionary]:
	get: return hands._ghost
var _zoom_rest := 0.0


func _ready() -> void:
	add_child(hud)
	add_child(audio)
	hud.acted.connect(act)
	hud.list_chapters = store.chapters
	audio.subtitle.connect(hud.subtitle)
	audio.is_catching = func(id: int) -> bool: return sim != null and hud.guide.is_catching(sim, id)
	get_tree().auto_accept_quit = false
	var args := OS.get_cmdline_user_args()
	settings.keeps = not _is_check() or args.has("--keep")
	store.keeps = settings.keeps
	settings.load_file()
	var auto := ""
	for arg in args:
		if arg.begins_with("--auto="):
			auto = arg.trim_prefix("--auto=")
		elif arg.begins_with("--speed="):
			clock.speed = maxf(arg.trim_prefix("--speed=").to_float(), 0.1)
		elif arg == "--no-anomalies":
			options[&"anomalies"] = false
		elif arg == "--mute":
			options[&"sound"] = false
	_apply_settings()
	if auto == "":
		show_title()
		return
	start(args.has("--easy"))
	_scenario = SimScenario.load_file("res://tools/scenarios/%s.json" % auto)
	if _scenario == null:
		push_error("시나리오를 못 읽었어요: " + auto)


## 검사용 실행(headless, embedded)인지. 창과 사용자 파일을 건드리지 않는다.
static func _is_check() -> bool:
	return DisplayServer.get_name() in ["headless", "embedded"] or Engine.is_embedded_in_editor()


func _process(delta: float) -> void:
	advance(delta)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_quit()
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_since_wake = 0.0
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT and screen == Screen.PLAY and sim != null:
		hands.let_go()
		if options[&"stop_away"]:  # 안 보는 사이에 트럭이 떠나지 않게 멈춰 둔다.
			clock.paused = true
		save_now()


## 나던 소리를 먼저 멈추고 끈다. 재생 중에 바로 끄면 소리 자원이 덜 풀린다.
func _quit() -> void:
	if _leaving:
		return
	_leaving = true
	save_now()
	audio.hush()
	await get_tree().create_timer(.15).timeout
	get_tree().quit()


# ---------------------------------------------------------------- 판 시작과 끝

func show_title() -> void:
	save_now()
	_clear_game()
	screen = Screen.TITLE
	var saved := store.now_head()
	var why := store.why
	store.run = (saved if not saved.is_empty() else store.last_chapter().get("head", {})).get("run", 0)
	hud.show_title(options, saved)
	_start_demo()
	if why != "" and not _told_broken:
		_told_broken = true
		_offer_new(why)


## 저장한 판을 못 여는 까닭을 말하고 어떻게 할지 묻는다. 멀쩡한 저장점이 남아 있으면 가장 나중 것을 먼저 권한다.
func _offer_new(why: String) -> void:
	var ways: Array[Array] = [["새로 하기", &"start", false], ["쉬움으로 새로 하기", &"start", true, "트럭이 조금 더 기다려요"]]
	var ask := "새로 할까요?"
	var last := store.last_chapter()
	if not last.is_empty():
		ways.push_front(["%s부터 다시 하기" % hud.Words.chapter(last.chapter), &"resume", "truck_%d" % last.chapter])
		ask = "어디부터 할까요?"
	hud.ask.open("%s. %s" % [why, ask], ways)


## 처음 화면 뒤에서 도는 공장. 이상 현상도 소리도 없다.
func _start_demo() -> void:
	sim = TitleStage.make_sim()
	_scenario = TitleStage.make_hands(sim)
	_show_view()
	_play_stage(TitleStage.new())


## 카메라를 잡고 트는 장면을 하나 건다. 앞의 것은 치운다. 시간은 advance()가 매 장 넘긴다.
func _play_stage(stage: Stage, arg: Variant = null) -> void:
	_drop_stage()
	_stage = stage
	view.add_child(stage)
	stage.finished.connect(_drop_stage)
	stage.start(view, arg)


## 완공 장면은 카메라를 가져간다. 멈추고 짓거나, 무엇을 끌고 있거나, 방금 누른 사람은 기다려 주고, 계속 바쁘면 안 튼다.
func _show_block(delta: float) -> void:
	if _block.is_empty():
		return
	if not is_stopped():
		_block_wait += delta
	if _block_wait > BLOCK_PATIENCE:
		_block = {}
	elif not is_stopped() and not hands.is_holding() and watch.quiet() >= BLOCK_QUIET:
		_play_stage(BlockStage.new(), _block)
		_block = {}


## 처음 물든 기계를 비춘다. 끌거나 누르고 있으면 카메라를 가져가지 않고 손이 빌 때까지 기다린다.
func _show_tainted(delta: float) -> void:
	if _sick < 0:
		return
	if not is_stopped():
		_sick_wait += delta
	if not sim.buildings.has(_sick) or _sick_wait > TAINT_PATIENCE:
		_sick = -1
	elif not hands.is_holding() and not is_stopped() and not view.is_focusing() and clock.freeze_once():
		view.focus_cell(sim.buildings[_sick].cell, Clock.FREEZE_SECONDS)
		_sick = -1


func _drop_stage() -> void:
	if _stage != null:
		_stage.queue_free()
	_stage = null


## 새 판을 시작한다. easy는 "처음이에요"
func start(easy := false) -> void:
	_clear_game()
	_easy = easy
	# 처음 하는 판과 검사는 늘 같은 밤이고, 다음 판부터는 이상한 것이 나오는 차례가 달라진다.
	var night := 1994 if not store.keeps or store.chapters().is_empty() else randi_range(1, 99999)
	sim = FactorySim.new(SimScenario.load_balance(SimScenario.BALANCE_PATH, easy), night, options[&"anomalies"])
	store.new_run()
	_enter_play()
	hands.choose_tool(&"belt")
	hud.notice("인터폰 %d대를 만들어 트럭에 실으세요" % sim.truck.quota, 5.0)
	save_now(1)


## 저장한 판을 잇는다. name은 "now"나 "truck_1"~"truck_10". 불러오면 멈춘 채로 시작한다. 결말 장면에서 끈 판이면 결말부터 다시 본다.
## truck_10은 정상 납품으로 끝난 판이라 바로 야근을 시작한다.
func resume(name: String) -> bool:
	var data: Dictionary = store.read(name)
	var old := store.revive(data) if not data.is_empty() else null
	if old == null:
		var why := store.why if store.why != "" else "저장된 판이 없어요"
		if screen == Screen.TITLE:
			_offer_new(why)
		else:
			hud.notice(why, 4.0)
		return false
	_clear_game()
	_easy = data.head.easy
	sim = old
	store.run = data.head.get("run", 0)
	if name == "truck_%d" % Store.OVERTIME and sim.can_overtime():
		_begin_overtime(data.play)
		clock.paused = true
		return true
	_enter_play()
	_read_play(data.play)
	_saved_at = _mark()
	if sim.ending() != &"":
		_tell([{"type": &"ended", "kind": sim.ending(), "weird": sim.weird_houses()}] as Array[Dictionary])
		_play_out(sim.ending())
	else:
		clock.paused = true
	return true


## 결과 화면에서 야근을 이어 한다. 공장도, 화면과 소리가 기억하는 것도 그대로 둔다.
func start_overtime() -> void:
	if screen != Screen.RESULT or not sim.can_overtime():
		return
	var play := _play_dict()
	var same := sim
	_clear_game()
	sim = same
	_begin_overtime(play)


func _begin_overtime(play: Dictionary) -> void:
	sim.start_overtime()
	clock.slow_down()
	_enter_play()
	_read_play(play)
	_block = {}  # 첫 밤의 마지막 동이 찬 장면은 여기까지 따라오지 않는다.
	history.setup(sim)  # 야근 앞에 한 일은 되돌릴 수 없다.
	_share_events()
	hud.notice(hud.Words.overtime(sim), 8.0, true)
	save_now()


func _enter_play() -> void:
	screen = Screen.PLAY
	_since_open = 0.0
	hud.show_play(sim)
	_show_view()
	audio.setup(sim)
	history.setup(sim)
	watch.setup(sim)


func _show_view() -> void:
	view = FactoryView.new()
	hud.world.viewport.add_child(view)
	view.setup(sim)
	view.shaking = options[&"shake"]
	_safe_seen = Rect2()
	_share_safe_area()
	view.settle_camera()
	hands._update_ground()


func _clear_game() -> void:
	_block = {}
	_sick = -1
	follow.stop()
	hands.clear()
	_drop_stage()
	if view != null:
		view.queue_free()
	view = null
	sim = null
	_scenario = null
	var speed := clock.speed
	clock = Clock.new()
	clock.speed = speed
	_trucks.clear()
	_saved_ago = 0.0
	_saved_at = Vector2i(-1, -1)


## 결말 장면을 튼다. 이어 하기는 결과 화면이 뜬 다음에 지운다. 장면 도중에 꺼도 이어 하면 결말부터 볼 수 있다.
func _play_out(kind: StringName) -> void:
	_ending_kind = kind
	screen = Screen.SCENE
	hands.drop_all()
	follow.stop()
	_drop_stage()
	hud.show_ending_scene()
	view.ending_finished.connect(_finish_scene, CONNECT_ONE_SHOT)
	view.play_ending(kind)


func _finish_scene() -> void:
	if screen != Screen.SCENE:
		return
	screen = Screen.RESULT
	if _scenario == null:
		store.finish()
	view.skip_ending()
	hud.show_result(_ending_kind, sim, _trucks, _easy)


# ---------------------------------------------------------------- 저장

## 이어 하기 파일을 쓴다. 판 중일 때만. chapter는 막 들어온 트럭(1~9)이나 야근을 시작할 수 있는 때(10)
func save_now(chapter := 0) -> void:
	_saved_ago = 0.0
	if screen != Screen.PLAY or sim == null or _scenario != null or not store.keeps:
		return
	if chapter == 0 and _mark() == _saved_at:
		return
	if store.save(sim, _play_dict(), _easy, chapter):
		_saved_at = _mark()
		_save_failed = false
	elif not _save_failed:
		_save_failed = true
		hud.notice("저장하지 못했어요. 디스크 여유 공간을 확인하세요", 6.0)


func _mark() -> Vector2i:
	return Vector2i(sim.tick, sim.command_log.size())


## 계산 밖에서 기억할 것. 화면과 소리가 되살아날 때 같은 말을 또 하지 않게 한다.
func _play_dict() -> Dictionary:
	return {
		"trucks": _trucks.duplicate(true), "frozen_once": clock.frozen_once, "slowed_once": clock.slowed_once,
		"history": history.to_dict(), "told": hands.placing.told.duplicate(), "watch": watch.to_dict(),
		"guide": hud.guide.to_dict(), "audio": audio.to_dict(), "block": _block.duplicate(),
	}


func _read_play(d: Dictionary) -> void:
	_trucks.assign(d.get("trucks", []))
	clock.frozen_once = d.get("frozen_once", false)
	clock.slowed_once = d.get("slowed_once", false)
	history.from_dict(d.get("history", {}))
	hands.placing.told = d.get("told", {})
	watch.from_dict(d.get("watch", {}))
	hud.guide.from_dict(d.get("guide", {}))
	audio.from_dict(d.get("audio", {}))
	_block = d.get("block", {})  # 완공 장면을 기다리다 껐다.
	_block_wait = 0.0


# ---------------------------------------------------------------- 시간

## 화면 한 장만큼 진행한다. 검사에서는 _process를 끄고 직접 부른다.
func advance(delta: float) -> void:
	if screen == Screen.RESULT:
		return
	_since_wake += delta
	_since_open += delta
	_share_safe_area()
	_show_block(delta)
	if _stage != null:
		if _stage is BlockStage:
			(_stage as BlockStage).busy = hands.is_holding()
		_stage.advance(delta)
	if screen == Screen.TITLE:
		_run_demo(delta)
		return
	if screen == Screen.PLAY:
		clock.feed(delta, is_stopped())
		if not is_stopped():
			watch.advance(delta)
		while clock.take():
			if _scenario != null:
				_scenario.pump(sim)
			sim.step()
			watch.after_tick()
			_share_events()
			if screen != Screen.PLAY:
				break
		_share_events()
		if screen == Screen.PLAY:
			_show_tainted(delta)
		_saved_ago += delta
		if _saved_ago >= Store.EVERY:
			save_now()
		_go_along(delta)
	view.render(clock.alpha())
	audio.on_frame(sim, is_stopped(), clock.speed)
	hud.advance(delta)
	if screen != Screen.PLAY:
		return
	hands.advance(delta)
	hud.refresh(sim, _look(), delta)


## 물건을 따라간다. 놓쳤으면 왜 놓쳤는지 한 번 말한다.
func _go_along(delta: float) -> void:
	follow.busy = hands.is_holding()
	view.rig.held = hands.is_working()
	follow.advance(delta)
	if follow.said != "":
		hud.notice(follow.said, 3.0)
		follow.said = ""


## 글자판이 매 장 읽는 것.
func _look() -> Dictionary:
	return {
		"tool": hands.tool, "paused": is_stopped(), "speed": clock.speed, "focusing": view.is_focusing(),
		"clear": _stage is BlockStage and view.is_focusing(),
		"card": hands.selected_building(), "picked": hands.picks.count(), "following": follow.is_on(),
		"pulse": watch.read(), "easy": _easy, "make_model": view.make_item_model,
		"label_at": func(cell: Vector2i) -> Vector2: return hud.world.to_outside(view.label_to_screen(cell)),
		"item_at": func(id: int) -> Vector2:  # 화면에서 그 물건에 덮이는 바닥 자리. 벨트나 시험대 높이만큼 뒤로 물린다. 없으면 INF
			var at := view.things.item_place(id)
			return view.screen_to_floor(view.place_to_screen(at + ITEM_MIDDLE)) - Vector2(.5, .5) if at.is_finite() else Vector2.INF,
	}


## 글자판이 가린 폭이 달라졌으면 카메라에 알린다.
func _share_safe_area() -> void:
	if view == null:
		return
	var area := hud.safe_area()
	area = Rect2(hud.world.to_inside(area.position), area.size * hud.world.pixels)
	if area != _safe_seen:
		_safe_seen = area
		view.set_safe_area(area)


func _run_demo(delta: float) -> void:
	clock.feed(delta, false)
	while clock.take():
		if _scenario != null:
			_scenario.pump(sim)
		sim.step()
	view.on_events(sim.take_events())
	view.render(clock.alpha())
	if sim.ending() != &"":  # 트럭이 다 떠났으면 처음부터 다시 보여 준다.
		_clear_game()
		_start_demo()


func is_stopped() -> bool:
	return clock.paused or hud.is_blocking()


## 이벤트를 한 번 꺼내 화면, 글자, 소리에 똑같이 넘긴다.
func _share_events() -> void:
	var events := sim.take_events()
	events.append_array(watch.take_events())
	if events.is_empty():
		return
	_tell(events)
	for e in events:
		match e.type:
			&"tainted":
				_on_tainted(e)
			&"first_odd", &"choice_offered":
				_slow_down()
			&"block_done":
				_block = e
				_block_wait = 0.0
			&"truck_arrived":
				_block = {}
				save_now(e.index + 1 if e.index < Store.TRUCKS else 0)
			&"ended":
				save_now(Store.OVERTIME if sim.can_overtime() else 0)
				_play_out(e.kind)


func _tell(events: Array[Dictionary]) -> void:
	for e in events:
		match e.type:
			&"tested":
				hud.voice_cell = sim.items[e.item_id].cell if sim.items.has(e.item_id) else FactorySim.NOWHERE
				hud.voice_item = e.item_id
			&"truck_left":
				_trucks.append({"index": e.index, "loaded": e.loaded, "quota": e.quota, "ticks": e.ticks})
	view.on_events(events)
	follow.on_events(events)
	hud.on_events(events)
	audio.on_events(events)
	hands.picks.on_events(events)


func _on_tainted(e: Dictionary) -> void:
	if not sim.buildings.has(e.id):
		return
	var b: FactorySim.Building = sim.buildings[e.id]
	var line := "%s 물들었어요" % subject(Icons.TOOL_NAMES[b.type])
	if not clock.slowed_once:
		clock.slowed_once = true
		if _slow_down(false):
			line += ". %s" % SLOWED
	if options[&"freeze"] and not clock.frozen_once:
		_sick = e.id
		_sick_wait = 0.0
		_show_tainted(0.0)
	elif not line.ends_with(SLOWED):
		return
	hud.notice(line, 4.0)


## 볼 것이 생겼다. 빨리 돌리던 중이면 1배로 돌린다.
func _slow_down(tell := true) -> bool:
	if not options[&"slow_on_odd"] or _scenario != null or not clock.slow_down():
		return false
	_tell([{"type": &"speed", "times": 1.0}] as Array[Dictionary])
	if tell:
		hud.notice(SLOWED, 3.0)
	return true


func subject(word: String) -> String:
	return word + ("이" if (word.unicode_at(word.length() - 1) - 0xAC00) % 28 != 0 else "가")


# ---------------------------------------------------------------- 단추와 자판

## 단추와 자판이 모두 여기로 온다. 판 밖의 일은 여기서, 판 안의 일은 hands.act()가 한다.
func act(what: StringName, arg: Variant = null) -> void:
	match what:
		&"start":  # 값은 easy
			audio.play_ui(&"menu")
			start(arg == true)
		&"resume":  # 값은 "now"나 "truck_3"
			audio.play_ui(&"menu")
			resume(arg)
		&"overtime":
			audio.play_ui(&"menu")
			start_overtime()
		&"title":
			show_title()
		&"quit":
			_quit()
		&"option":  # 켜고 끄는 설정
			set_option(arg, not options[arg])
		&"set_option":  # 값은 [이름, 값]
			set_option(arg[0], arg[1])
		&"fullscreen":
			set_option(&"fullscreen", not options[&"fullscreen"])
		&"skip_ending":
			_finish_scene()
		_:
			if screen == Screen.PLAY:
				_act_in_play(what, arg)


func _act_in_play(what: StringName, arg: Variant) -> void:
	match what:
		&"pause":
			if hud.is_blocking():
				toggle_menu()
				clock.paused = false
			else:
				clock.paused = not clock.paused
			audio.play_ui(&"menu")
		&"speed":
			_tell([{"type": &"speed", "times": clock.next_speed()}] as Array[Dictionary])
		&"menu":
			toggle_menu()
			audio.play_ui(&"menu")
		&"hide_text":
			hud.hide_text(not hud.is_text_hidden())
		_:
			hands.act(what, arg)


## 메뉴를 열 때 저장한다.
func toggle_menu() -> void:
	hands.let_go()
	hud.toggle_menu(options)
	if hud.menu.visible:
		save_now()


func set_option(key: StringName, value: Variant) -> void:
	settings.put(key, value)
	_apply_settings()
	audio.play_ui(&"menu")
	hud.menu.refresh(options)
	if screen == Screen.TITLE:
		hud.title.open(options)


## 설정을 소리, 창, 글자, 그리기에 나눠 준다.
func _apply_settings() -> void:
	audio.set_muted(not options[&"sound"])
	audio.set_volumes({&"master": options[&"master"], &"machine": options[&"machine"], &"voice": options[&"voice"], &"music": options[&"music"]})
	hud.set_text_scale(options[&"ui_scale"] / 100.0)
	hud.world.quality = options[&"render_scale"] / 100.0
	hud.world.fit()
	if view != null:
		view.shaking = options[&"shake"]
	if _is_check():
		return
	if _full_seen == options[&"fullscreen"]:  # 소리만 바꿔도 창 크기가 돌아가면 안 된다.
		return
	_full_seen = options[&"fullscreen"]
	var window := get_window()
	window.min_size = Vector2i(1280, 720)
	window.mode = Window.MODE_FULLSCREEN if _full_seen else Window.MODE_MAXIMIZED


func choose_tool(type: StringName) -> void:
	hands.choose_tool(type)


func selected_building() -> FactorySim.Building:
	return hands.selected_building()


## 되돌렸다. 반장이 세 번 이상이면 한마디 한다.
func undone() -> void:
	_tell([{"type": &"undone"}] as Array[Dictionary])


## T. 가리킨 물건을 따라간다. 따라가는 중이면 그만둔다.
func follow_under(item: int) -> void:
	if follow.is_on():
		follow.stop()
	elif item < 0:
		hands.deny("따라갈 물건을 가리키고 T를 누르세요")
	else:
		follow.start(view, item)
		hud.notice("따라가는 중이에요. T를 누르면 해제돼요", 4.0)


# 검사 도구가 부르는 옛 이름
func _grab(item_id: int) -> void:
	hands._grab(item_id)


func _set_zoom(level: int, around: Vector2) -> void:
	view.set_zoom_level(clampi(level, 0, 2), hud.world.to_inside(around))


# ---------------------------------------------------------------- 입력

func _input(event: InputEvent) -> void:
	if screen == Screen.PLAY:
		hands.input(event)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and (_since_wake < WAKE or event.double_click and _since_open < FRESH):
		return
	if screen == Screen.SCENE:
		if event is InputEventKey and event.pressed and Hands.Keys.key_of(event) == KEY_ESCAPE:
			_finish_scene()
	elif screen == Screen.PLAY and hud.is_blocking():
		_input_in_menu(event)
	elif screen == Screen.PLAY:
		if view.is_focusing() and (event is InputEventKey or event is InputEventMouseButton) and event.pressed and not event.is_echo():
			var showing := _stage != null or clock.freeze > 0.0
			view.skip_focus()
			clock.freeze = 0.0
			# 넘기려고 누른 것이 카메라 밑에 있던 칸을 건드리거나 메뉴를 열지 않게 한다.
			if event is InputEventMouseButton or showing and Hands.Keys.key_of(event) in SKIPS:
				return
		hands.unhandled(event)


## 판이 열려 있으면 공장은 만지지 못하고 닫는 자판만 듣는다. 판이 스스로 닫는 것은 글자판이 먼저 가져간다.
func _input_in_menu(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var said := Hands.Keys.read(event)
	if not said.is_empty() and said[0] in [&"escape", &"pause", &"fullscreen"]:
		act(said[0], said[1])
