extends Node
## 게임을 진짜 마우스와 자판 이벤트로 해 보면서 이어지는 그림을 남긴다. 창은 안 뜬다.
## python3 tools/render.py 58 res://tools/tour.tscn <할 일> [--out=<폴더>] [--size=1920x1080] [--from=<걸음>]
##   first    처음 화면에서 새로 하기를 누르고 안내만 따라 첫 인터폰이 실릴 때까지
##   odd      이상한 말을 듣고, 집고, 판별기에 가르치고, 옆길을 낼 때까지
##   cross    도는 공장에서 벨트를 끌어 줄 여럿을 지하로 가로지르고 되돌리기
##   leave    저장하고 처음 화면을 지나 끄기 직전까지. 다음에 come을 따로 돌리면 새로 켠 게임이 된다
##   come     켜자마자 보이는 처음 화면에서 이어 하기를 눌러 다시 돌리기
##   play     잘하는 판을 5번 트럭까지 틀어 둔 기본 화면 한 장
##   over     첫 밤을 정상 납품으로 끝내고 야근을 눌러, 구석의 조립기를 안내대로 잇고 실린 인터폰을 이웃 단지까지 따라간다
##   overend  곧 끝날 야근의 끝 장면과 결과, 야근 다시 하기
##   speed    글자판까지 다 켠 화면에서 한 장에 걸리는 시간과, 놓기·저장·트럭 떠나기·이어 하기의 가장 느린 한 장
## 그림은 <폴더>/<할 일>_<차례>.jpg. 저장은 user://tour 에만 하고 come이 끝나면 치운다.

const LEFT := MOUSE_BUTTON_LEFT
const RIGHT := MOUSE_BUTTON_RIGHT
const SAVE := "user://tour"
const NUMBERS: Array[Key] = [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9]

var main: Main
var stage := SubViewport.new()
var cursor := Polygon2D.new()       ## 그림에 마우스가 보이게
var out := "res://shots"
var job := ""
var shots := 0
var at := Vector2(800, 450)
var held := 0
var shift := false
var bad := 0
var _logic := 0.0
var sim: FactorySim:
	get: return main.sim


func _ready() -> void:
	RenderingServer.render_loop_enabled = false
	var extent := Vector2i(1920, 1080)
	var jobs: Array[String] = []
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		elif arg.begins_with("--size="):
			var p := arg.trim_prefix("--size=").split("x")
			extent = Vector2i(int(p[0]), int(p[1]))
		else:
			jobs.append(arg)
	stage.size = extent
	stage.size_2d_override = Vector2i((Vector2(extent) / minf(extent.x / 1600.0, extent.y / 900.0)).round())
	stage.size_2d_override_stretch = true
	stage.msaa_2d = Viewport.MSAA_4X
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(stage)
	main = load("res://main.tscn").instantiate()
	main.set_process(false)
	main.store.keeps = true  # 첫 화면을 띄우기 전에 정해야 이어 하기가 보인다.
	main.store.folder = SAVE
	stage.add_child(main)
	main.set_process(false)
	main.audio.set_process(false)
	main.store.keeps = true
	var layer := CanvasLayer.new()
	layer.layer = 100
	cursor.polygon = PackedVector2Array([Vector2(0, 0), Vector2(0, 21), Vector2(5, 16.5), Vector2(8.6, 24.4), Vector2(12, 23), Vector2(8.4, 15.2), Vector2(15, 14.6)])
	cursor.color = Color.WHITE
	var edge := Line2D.new()
	edge.points = cursor.polygon
	edge.closed = true
	edge.width = 1.6
	edge.default_color = Color.BLACK
	edge.antialiased = true
	cursor.add_child(edge)
	layer.add_child(cursor)
	stage.add_child(layer)
	await get_tree().process_frame
	for name in jobs:
		job = name
		shots = 0
		await call("_do_" + name)
	print("어긋남 %d" % bad)
	main.audio.hush()
	await get_tree().create_timer(.2).timeout
	get_tree().quit(1 if bad > 0 else 0)


func ok(right: bool, what: String) -> bool:
	if not right:
		bad += 1
	print("%s %s" % ["  " if right else "X ", what])
	return right


# ---------------------------------------------------------------- 손

func frame(seconds := 1.0 / 60.0, step := 1.0 / 60.0) -> void:
	for i in maxi(roundi(seconds / step), 1):
		if main.view != null:
			main.view.set_process(false)
			main.view.advance(step)
		main.audio._advance(step)
		main.advance(step)
		main.hud.overlay._process(step)
		for slot: Node in main.hud.tools.slots.values():
			if slot.has_method(&"_process"):
				slot._process(step)


func move(to: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = to
	e.global_position = to
	e.relative = to - at
	e.button_mask = held
	e.shift_pressed = shift
	at = to
	cursor.position = to
	stage.push_input(e, true)


func glide(to: Vector2, steps := 6) -> void:
	var from := at
	for i in steps:
		move(from.lerp(to, float(i + 1) / steps))
		frame()


func press(down: bool, button := LEFT) -> void:
	var bit := 1 << (button - 1)
	held = held | bit if down else held & ~bit
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = down
	e.position = at
	e.global_position = at
	e.button_mask = held
	e.shift_pressed = shift
	stage.push_input(e, true)
	frame()


func click(to: Vector2, button := LEFT) -> void:
	glide(to)
	press(true, button)
	press(false, button)


func tap(code: Key, command := false) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = down
		e.meta_pressed = command and OS.get_name() == "macOS"
		e.ctrl_pressed = command and OS.get_name() != "macOS"
		stage.push_input(e, true)
		frame()


func spot(x: float, y: float) -> Vector2:
	return main.hud.overlay.global_position + main.hud.overlay.spot(Vector2(x, y))


## 글자가 이 말로 시작하는 고르는 줄을 찾아 누른다.
func choose(title: String) -> void:
	await get_tree().process_frame
	for node: Node in main.hud.find_children("*", "BaseButton", true, false):
		var words: Variant = node.get("title") if node.get("title") != null else node.get("text")
		if words != null and String(words).begins_with(title) and (node as Control).is_visible_in_tree():
			click((node as Control).get_global_rect().get_center())
			return
	ok(false, "'%s' 단추를 못 찾음" % title)


func pick(type: StringName) -> void:
	if main.tool != type:
		tap(NUMBERS[Main.TOOLS.find(type)])


func drag(points: Array, let_go := true) -> void:
	glide(spot(points[0].x, points[0].y))
	press(true)
	for p: Variant in points.slice(1):
		glide(spot(p.x, p.y), 5)
	if let_go:
		press(false)


func shoot(note := "") -> void:
	frame(.1)
	for i in 2:
		await get_tree().process_frame
	RenderingServer.force_draw(false)
	RenderingServer.force_draw(false)
	shots += 1
	var path := "%s/%s_%02d.jpg" % [out, job, shots]
	stage.get_texture().get_image().save_jpg(path, .9)
	print("%s_%02d %5.1f초 | %s | 말: %s" % [job, shots, sim.tick / 20.0 if sim != null else 0.0, note, main.hud.message.text if main.hud.message.visible else ""])


func until(done: Callable, seconds: float, step := .05) -> bool:
	var left := seconds
	while left > 0.0 and not done.call():
		frame(step, step)
		left -= step
	return done.call()


# ---------------------------------------------------------------- 할 일

## 안내가 지금 시키는 것 하나를 한다. 시키는 게 없으면 false
func obey(watch := false) -> bool:
	frame(.3)
	var guide: RefCounted = main.hud.guide
	if guide.tool == &"" or not guide.tool in Main.TOOLS or guide.marks.is_empty():
		return false
	var tool: StringName = guide.tool
	pick(tool)
	frame(.25)
	var marks: Array = guide.marks.duplicate(true)
	if tool != &"belt":
		var extent: Vector2i = marks[0].size
		glide(spot(marks[0].cell.x + (extent.x - 1) * .5, marks[0].cell.y + (extent.y - 1) * .5))
		if watch:
			await shoot("놓기 전 " + tool)
		press(true)
		press(false)
	else:
		var way: Array = guide.route.duplicate()
		if way.is_empty():
			return false
		if marks.size() > 1 and not Rect2i(marks[1].cell, marks[1].size).has_point(way[-1]):  # 표시한 칸 안까지 끌고 들어간다.
			for d: Vector2i in FactorySim.DIRS:
				if Rect2i(marks[1].cell, marks[1].size).has_point(way[-1] + d):
					way.append(way[-1] + d)
					break
		drag(way, false)
		if watch:
			await shoot("끄는 중")
		press(false)
	frame(.4)
	return true


## 제목의 창에 불이 다 켜진 때로 넘긴다. 제목은 화면 시계로 움직여서 여기서는 안 켜진다.
func _light_logo() -> void:
	for node: Node in main.hud.title.find_children("*", "Control", true, false):
		if node.get("_age") != null:
			node.set("_age", 5.0)
			node.queue_redraw()


func new_game(easy := true) -> void:
	frame(1.0)
	await choose("새로 하기")
	frame(.3)
	await choose("쉬움" if easy else "보통")
	frame(.2)
	ok(main.screen == Main.Screen.PLAY, "새 판이 열린다")


func _do_first() -> void:
	_sweep()
	main.show_title()
	_light_logo()
	frame(2.0)
	await shoot("처음 화면")
	await choose("새로 하기")
	frame(.3)
	await shoot("새로 하기")
	await choose("쉬움")
	frame(.8)
	ok(main.screen == Main.Screen.PLAY, "새 판이 열린다")
	await shoot("첫 장")
	for i in 12:
		var said: String = main.hud.guide.text
		if not await obey(true):
			break
		ok(main.hud.guide.text != said, "다음 말로 넘어간다: " + main.hud.guide.text)
	await shoot("다 이었다")
	ok(until(func() -> bool: return int(sim.truck.loaded) > 0, 90.0), "첫 인터폰이 실린다")
	frame(.6)
	await shoot("첫 출하")
	tap(KEY_TAB)
	ok(until(func() -> bool: return sim.truck.state != &"loading", 120.0), "첫 트럭이 떠난다")
	frame(2.5)
	await shoot("첫 트럭이 떠난 뒤")
	print("공장 시계 %.0f초, 손놀림 %d번" % [sim.tick / 20.0, sim.command_log.size()])


## 안내대로 첫 줄을 다 깔아 둔 판까지 그림 없이 간다.
func _lay_first_line() -> void:
	_sweep()
	main.show_title()
	await new_game()
	for i in 12:
		if not await obey():
			break


func _do_odd() -> void:
	await _lay_first_line()
	tap(KEY_TAB)
	tap(KEY_TAB)
	var heard := [false]
	ok(until(func() -> bool: return main.hud.guide._odd_heard, 300.0), "이상한 말을 듣는다")
	frame(.5)
	await shoot("이상한 말이 들린다")
	tap(KEY_SPACE)
	ok(main.paused, "멈춘다")
	var odd: FactorySim.Item = null
	for it: FactorySim.Item in sim.items.values():
		if it.kind == FactorySim.Kind.PHONE and it.mask & FactorySim.TALK:
			odd = it
	if not ok(odd != null, "말한 인터폰이 바닥에 있다"):
		return
	var tr: Object = main.view.items.tracks[odd.id]
	glide(main.hud.world.to_outside(main.view.camera.unproject_position(tr.shown + Vector3(0, .07, 0))))
	await shoot("가리킨다")
	press(true)
	press(false)
	ok(sim.hand == odd, "집었다")
	frame(.8)
	await shoot("책상에 놓고 본다")
	await choose("들어 보기")
	frame(.8)
	await shoot("들어 본다")
	# 판별기를 재료 줄에 놓고 가르친다. 안내가 시키는 말만 보고 한다.
	pick(&"filter")
	glide(spot(14, 10))
	await shoot("판별기를 벨트 위에")
	press(true)
	press(false)
	frame(.3)
	await shoot("놓았다")
	glide(spot(14, 10))
	press(true)
	press(false)
	frame(.5)
	ok(sim.building_at(Vector2i(14, 10)).taught != 0, "가르쳤다")
	await shoot("가르쳤다")
	frame(4.0)
	if await obey(true):
		frame(.5)
	tap(KEY_SPACE)
	frame(3.0)
	await shoot("옆길을 냈다")
	tap(KEY_TAB)
	tap(KEY_TAB)
	ok(until(func() -> bool: return sim._trashed[FactorySim.Kind.PHONE] > 0, 60.0, .1), "이상한 것이 옆길로 빠진다")
	frame(.4)
	await shoot("골라낸다")


## 잘하는 판의 3번 트럭까지 틀어 두고 그 위에 손으로 짓는다.
func _do_cross() -> void:
	main.start()
	main._scenario = SimScenario.load_file("res://tools/scenarios/night_good.json")
	while sim.tick < 9300:
		main._scenario.pump(sim)
		sim.step()
	sim.take_events()
	main._scenario = null
	main.view.setup(sim)
	main.hud.guide.done = true
	main.hud.guide._tips.clear()
	main.choose_tool(&"")
	frame(8.0, .05)
	if sim.hand != null:
		await choose("선반에 두기")
		frame(.5)
	await shoot("도는 공장")
	pick(&"belt")
	glide(spot(0, 5))
	await shoot("벨트를 든다")
	drag([Vector2(0, 4), Vector2(6, 4)], false)
	await shoot("첫 줄 밑으로")
	glide(spot(15, 4), 10)
	glide(spot(15, 7))
	await shoot("세 줄을 가로지른다")
	press(false)
	frame(.5)
	await shoot("놓았다")
	ok(sim.building_at(Vector2i(1, 4)).type == &"tunnel" and sim.building_at(Vector2i(8, 4)).type == &"tunnel" and sim.building_at(Vector2i(11, 4)).type == &"tunnel", "세 줄 밑으로 지난다")
	frame(3.0)
	await shoot("줄은 그대로 돈다")
	tap(KEY_Z, true)
	frame(.8)
	ok(sim.building_at(Vector2i(1, 4)) == null and sim.building_at(Vector2i(2, 4)).type == &"belt", "한 번에 되돌린다")
	await shoot("한 번에 되돌린다")


func _do_leave() -> void:
	await _lay_first_line()
	frame(20.0, .05)
	pick(&"belt")
	drag([Vector2(3, 6), Vector2(3, 10), Vector2(6, 10)])
	frame(.3)
	await shoot("하던 판")
	tap(KEY_ESCAPE)
	tap(KEY_ESCAPE)
	frame(.4)
	await shoot("메뉴")
	await choose("저장하고")
	_light_logo()
	frame(2.0)
	await shoot("처음 화면")
	print("남긴 판: %s" % [main.store.now_head()])


func _do_come() -> void:
	main.hud.title.visible = false  # 검사로 켜면 저장을 안 읽고 뜬다. 진짜로 켰을 때처럼 저장을 읽어 다시 띄운다.
	main.show_title()
	_light_logo()
	frame(2.5)
	await shoot("새로 켠 처음 화면")
	await choose("이어하기")
	frame(.8)
	ok(main.screen == Main.Screen.PLAY and main.paused, "멈춘 채로 이어진다")
	await shoot("이어진 판")
	var tick := sim.tick
	tap(KEY_SPACE)
	frame(3.0)
	ok(sim.tick > tick, "스페이스로 다시 돈다")
	await shoot("다시 돈다")
	tap(KEY_Z)
	frame(.6)
	await shoot("켜기 전에 한 일을 되돌린다")
	_sweep()


## 잘하는 손의 기록을 tick까지 틀어 둔 판을 연다.
func _open_at(tick: int, record := "night_good") -> void:
	main.start()
	main._scenario = SimScenario.load_file("res://tools/scenarios/%s.json" % record)
	while sim.tick < tick:
		main._scenario.pump(sim)
		sim.step()
	sim.take_events()
	main._scenario = null
	main.view.queue_free()
	main._show_view()
	main.hud.guide.done = true
	main.hud.guide._told = {&"grow": true, &"door": true, &"gauge": true, &"speed": true}
	main.choose_tool(&"")
	await get_tree().process_frame  # 앞의 화면이 치워진다. 안 기다리면 공장을 둘 그린다.
	await get_tree().process_frame


func _do_play() -> void:
	await _open_at(12400)
	move(Vector2(1130, 250))
	frame(16.0, .05)
	until(func() -> bool: return not main.hud.message.visible, 40.0)  # 앞을 건너뛰고 열어서 첫 트럭 때의 말이 나온다. 지나간 뒤에 찍는다.
	frame(1.0, .05)
	await shoot("기본 화면")


## 저장해 둔 판(tools/scenarios/<이름>.save.json)을 연다.
func _open_saved(name: String) -> void:
	main._clear_game()
	main.sim = SimScenario.load_state("res://tools/scenarios/%s.save.json" % name)
	main._enter_play()
	main.hud.guide.done = true
	for r: Dictionary in sim.records:
		main._trucks.append({"index": r.index, "loaded": r.loaded, "quota": r.quota, "ticks": r.ticks})


## 9번 트럭이 와 있는 판을 기록대로 채워 정상 납품으로 끝낸다. 야근 저장점이 생긴다.
func _end_night() -> void:
	_sweep()
	_open_saved("truck9")
	var night := SimScenario.load_file("res://tools/scenarios/night_good.json")
	night.commands = night.commands.filter(func(c: Dictionary) -> bool: return int(c.tick) >= sim.tick)
	while sim.truck.quota - sim.truck.loaded > 1:
		night.pump(sim)
		sim.step()
		main.watch.after_tick()
	sim.take_events()
	main.view.setup(sim)
	ok(until(func() -> bool: return main.screen == Main.Screen.SCENE, 40.0), "첫 밤이 정상 납품으로 끝난다")


func _do_over() -> void:
	_end_night()
	ok(until(func() -> bool: return main.screen == Main.Screen.RESULT, 40.0), "결과 화면")
	frame(.6)
	await shoot("첫 밤의 결과")
	await choose("야근하기")
	frame(1.8)
	ok(sim.is_overtime() and main.screen == Main.Screen.PLAY, "야근이 시작된다")
	await shoot("야근 시작")
	ok(until(func() -> bool: return main.hud.guide.tool == &"tester", 30.0), "구석 조립기 앞에 시험대를 놓으라고 한다")
	for i in 2:
		await obey(true)
	frame(1.0)
	await shoot("다 이었다")
	tap(KEY_TAB)
	tap(KEY_TAB)
	ok(until(func() -> bool: return sim.truck.state == &"loading" and sim.truck.loaded >= 30, 120.0), "10번 트럭에 실린다")  # 고를 것이 생기면 1배로 돌아온다.
	await shoot("10번 트럭")
	tap(KEY_TAB)
	# 출하구로 가는 인터폰 하나를 가리키고 따라간다.
	var one := {"id": -1}
	until(func() -> bool:
		for it: FactorySim.Item in sim.items.values():
			if it.kind == FactorySim.Kind.PHONE and it.tested and it.cell.x >= 17 and it.cell.y <= 6 and main.view.items.tracks.has(it.id):
				one.id = it.id
		return one.id >= 0, 30.0)
	if not ok(one.id >= 0, "출하구로 가는 인터폰이 있다"):
		return
	glide(main.hud.world.to_outside(main.view.camera.unproject_position(main.view.items.tracks[one.id].shown + Vector3(0, .07, 0))), 1)
	tap(KEY_T)
	frame(1.4)
	ok(main.follow.is_on(), "따라간다: " + main.follow.said)
	await shoot("인터폰을 따라간다")
	ok(until(func() -> bool: return main.follow.stage == main.follow.Stage.HOME, 150.0), "트럭이 떠나면 이웃 단지로")
	frame(2.4)
	await shoot("이웃 단지")
	until(func() -> bool: return not main.follow.is_on(), 10.0)
	frame(2.0)
	await shoot("트럭이 떠난 뒤")
	_sweep()


func _do_overend() -> void:
	_end_night()
	_open_saved("over12")
	frame(1.0)
	await shoot("곧 끝날 야근")
	tap(KEY_TAB)
	tap(KEY_TAB)
	ok(until(func() -> bool: return main.screen == Main.Screen.SCENE, 90.0), "이상한 집이 다 차서 끝난다")
	for wait: float in [1.3, 1.7, 2.4, 3.0]:
		frame(wait)
		await shoot("끝 장면")
	ok(until(func() -> bool: return main.screen == Main.Screen.RESULT, 30.0), "결과 화면")
	frame(.6)
	await shoot("야근 결과")
	await choose("야근 다시 하기")
	frame(1.2)
	ok(sim.is_overtime() and sim.truck.index == 8 and main.paused, "야근 처음으로 돌아가 멈춰 있다")
	await shoot("야근 처음으로")
	_sweep()


## 한 장을 그리는 데 걸린 시간(밀리초). 계산, 화면 맞추기, 글자, 그리기를 모두 넣는다.
func _one_frame(step := 1.0 / 60.0) -> float:
	var t0 := Time.get_ticks_usec()
	frame(step, step)
	_logic = (Time.get_ticks_usec() - t0) / 1000.0
	RenderingServer.force_draw(false, step)
	RenderingServer.force_sync()
	return (Time.get_ticks_usec() - t0) / 1000.0


## what을 하고 이어지는 count장 가운데 가장 느린 것과 그 순서를 적는다.
func _slowest(name: String, what: Callable, count := 60) -> void:
	var t0 := Time.get_ticks_usec()
	what.call()
	var call_ms := (Time.get_ticks_usec() - t0) / 1000.0
	var took := PackedFloat64Array()
	var logic := PackedFloat64Array()
	for i in count:
		took.append(_one_frame())
		logic.append(_logic)
	took[0] += call_ms
	var worst := took.duplicate()
	worst.sort()
	var peaks: Array[String] = []  # 다시 돌려도 같은 때에 튀면 게임 탓이고, 옮겨 다니면 컴퓨터가 바쁜 탓이다.
	for i in count:
		if logic[i] > 12.0:
			peaks.append("%d번째 %.0fms" % [i + 1, logic[i]])
	var book := FileAccess.open("%s/speed.txt" % out, FileAccess.READ_WRITE if FileAccess.file_exists("%s/speed.txt" % out) else FileAccess.WRITE)
	book.seek_end()  # 여러 번 돌려 장마다 가장 빠른 것을 보면 컴퓨터가 바빠서 튄 것이 걸러진다.
	book.store_line("%s,%.2f,%s" % [name, call_ms, ",".join(Array(took).map(func(ms: float) -> String: return "%.1f" % ms))])
	book.close()
	logic.sort()
	print("%s: 하는 데 %.1fms, 가장 느린 한 장 %.1fms(%d번째), 가운데 %.1fms | 그리기를 뺀 가장 느린 한 장 %.1fms %s" % [name, call_ms, worst[-1], took.find(worst[-1]) + 1, worst[count / 2], logic[-1], ", ".join(peaks.slice(0, 8))])


func _do_speed() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	RenderingServer.viewport_set_measure_render_time(main.hud.world.viewport.get_viewport_rid(), true)
	await _open_at(20600)
	main.store.keeps = false
	for i in 40:
		_one_frame()
	var took := PackedFloat64Array()
	var gpu := PackedFloat64Array()
	var logic := PackedFloat64Array()
	for i in 200:
		var t0 := Time.get_ticks_usec()
		frame()
		logic.append((Time.get_ticks_usec() - t0) / 1000.0)
		RenderingServer.force_draw(false, 1.0 / 60.0)
		RenderingServer.force_sync()
		took.append((Time.get_ticks_usec() - t0) / 1000.0)
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(main.hud.world.viewport.get_viewport_rid()))
	for a: PackedFloat64Array in [took, gpu, logic]:
		a.sort()
	var port: SubViewport = main.hud.world.viewport
	print("공장 화면 %s, 배율 %.2f, MSAA %d, 다듬기 %d" % [port.size, port.scaling_3d_scale, port.msaa_3d, port.screen_space_aa])
	print("9번 트럭 기본 화면 %s: 한 장 가운데 %.1fms, 빠른 10%% %.1f, 느린 5%% %.1f, 가장 느린 %.1f | 공장 GPU 가운데 %.1f | 계산과 글자 가운데 %.1f, 느린 5%% %.1f" % [
		stage.size, took[100], took[20], took[190], took[199], gpu[100], logic[100], logic[190]])
	sim.inventory[&"assembler"] = [0]
	main.choose_tool(&"assembler")
	move(spot(4.5, 5.5))
	frame()
	press(true)
	_slowest("기계 놓기", func() -> void: press(false))
	ok(sim.building_at(Vector2i(4, 5)) != null, "놓였다")
	main.choose_tool(&"belt")
	move(spot(3, 4))
	drag([Vector2(3, 4), Vector2(8, 4), Vector2(8, 7)], false)
	_slowest("벨트 놓기", func() -> void: press(false))
	main.choose_tool(&"")
	main.store.keeps = true
	main.store.folder = SAVE
	main._saved_at = Vector2i(-1, -1)
	_slowest("저장", func() -> void: main.save_now(9))
	_slowest("이어하기", func() -> void: main.resume("now"), 1)
	main.paused = false
	await _open_at(9330)
	ok(until(func() -> bool: return sim.truck.state != &"loading" or sim.truck.loaded >= sim.truck.quota - 1, 40.0), "네 번째 트럭이 거의 찼다")
	while sim.truck.state == &"loading":
		_one_frame()
	_slowest("트럭 떠나기", func() -> void: pass, 240)
	_sweep()


func _sweep() -> void:
	if not DirAccess.dir_exists_absolute(SAVE):
		return
	for name in DirAccess.get_files_at(SAVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE + "/" + name))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
