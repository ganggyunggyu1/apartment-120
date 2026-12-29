extends Node
## 진짜 게임(main.tscn)을 재생하며 사진과 영상 프레임을 남긴다. 창은 안 뜬다.
## tools/render.py 58 res://tools/final_shots.tscn <할 일> [--out=<폴더>] [--size=1600x900] [--bare]
##   title running odd tainted ending_clean ending_tainted   shots/final_<이름>.png
##   scene <장면> <초,초,...>  장면을 그 초마다 한 장씩. 장면은 title block block_odd clean tainted short. 파일은 scene_<장면>_<초>.png
##   pace <장면>          그 장면을 처음부터 끝까지 그리며 한 장에 걸리는 시간을 잰다
##   speed               글자판까지 다 켠 진짜 게임 화면 한 장에 걸리는 시간
##   signs, reverse      이상품 셋을 기본 확대에서 잘라 --out 폴더에. 거꾸로 가는 것은 따로 돌린다(1분 안에 끝나게)
##   flow                처음 10분. 안내나 큰 일이 바뀔 때마다 한 장씩 --out 폴더에
##   frames <영상> <몇째>  영상 프레임 한 토막을 --out 폴더에. 영상과 토막은 CLIPS. 묶기는 tools/make_clips.py
##   check_replay        그림 없이(--headless) 물든 결말이 어떤 손놀림도 똑같이 다시 짓는지 견준다
##   check_scenes, check_tainted  그림 없이(--headless) 장면마다 끝 신호, 넘기기, 다시 하기가 멀쩡한지 본다. Main이 장면을 안 부르면 틀렸다고 나온다
##   make_title          처음 화면 뒤에서 도는 판(src/view/scenes/title_factory.json)을 다시 만든다. 숫자 파일이 바뀌면 한 번 돌린다(--headless도 된다)
## --bare는 글자판을 걷고 3D만 남긴다. 재생할 판은 tools/scenarios의 night_*.json과 truck*.save.json이다.

const TitleStage := preload("res://src/view/scenes/title_stage.gd")
const Ending := preload("res://src/view/ending_stage.gd")
const FPS := 30
const PARTS := 3  # 한 토막이 1분 안에 끝나게 나눈다.
## 영상마다 [시나리오, 무슨 일, 몇 번째, 그 몇 초 전부터, 찍을 길이(초), 확대, 가운데 둘 칸]을 이어 붙인다. 합치면 15초.
const CLIPS := {
	"running": [
		["night_good", &"truck_left", 2, 6.0, 15.0, 0, Vector2i(10, 6)],  # 3번 트럭이 떠나고 창밖에 불이 켜진다.
	],
	"tainting": [
		["night_rough", &"tainted", 0, 2.6, 5.0, 1, Vector2i(13, 6)],
		["night_rough", &"tainted", 1, 2.0, 4.0, 1, Vector2i(7, 3)],
		["night_rough", &"tainted", 2, 1.5, 6.0, 0, Vector2i(10, 6)],
	],
}

var main: Main
var stage := SubViewport.new()
var out := "res://shots"
var bare := false
var wrong := 0


func _ready() -> void:
	RenderingServer.render_loop_enabled = false
	var jobs: Array[String] = []
	var extent := Vector2i(1600, 900)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		elif arg.begins_with("--size="):
			var p := arg.trim_prefix("--size=").split("x")
			extent = Vector2i(int(p[0]), int(p[1]))
		elif arg == "--bare":
			bare = true
		else:
			jobs.append(arg)
	if jobs[0] == "make_title":
		_make_title()
		get_tree().quit()
		return
	if jobs[0] == "frames":
		extent = Vector2i(1280, 720)
	stage.size = extent
	stage.size_2d_override = Vector2i(1600, 900)
	stage.size_2d_override_stretch = true
	stage.msaa_2d = Viewport.MSAA_4X
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(stage)
	main = load("res://main.tscn").instantiate()
	stage.add_child(main)
	main.set_process(false)
	main.audio.set_process(false)
	await get_tree().process_frame
	if jobs[0] == "frames":
		await _frames(jobs[1], int(jobs[2]))
	elif jobs[0] == "scene":
		await _scene(jobs[1], jobs[2])
	elif jobs[0] == "pace":
		await _pace(jobs[1])
	else:
		for job in jobs:
			await call("_shot_" + job)
	main.audio.hush()
	await get_tree().create_timer(.15).timeout
	get_tree().quit(mini(wrong, 1))


# ---------------------------------------------------------------- 돌리기와 저장

## 화면 한 장만큼. 카메라, 소리, 글자가 모두 같은 시간으로 간다.
func tick(delta: float) -> void:
	main.view.set_process(false)
	main.view.advance(delta)
	main.audio._advance(delta)
	main.advance(delta)
	if bare:
		main.hud._root.visible = false
	main.hud.overlay._process(delta)
	for slot: Node in main.hud.tools.slots.values():
		if slot.has_method(&"_process"):
			slot._process(delta)


## 지금 걸려 있는 장면. Main이 장면을 안 부르는 판이면 늘 null이다.
func playing() -> Node:
	return main.get(&"_stage")


func play(name: String) -> void:
	main.start()
	main.choose_tool(&"")
	main._scenario = SimScenario.load_file("res://tools/scenarios/%s.json" % name)
	await get_tree().process_frame


func seconds() -> float:
	return main.sim.tick / 20.0


## 조건이 될 때까지 빨리 돌린다. 끝 몇 초는 제 속도로 돌려 움직임을 자연스럽게 맞춘다.
func until(done: Callable) -> void:
	var guard := 0
	while main.screen == Main.Screen.PLAY and not done.call():
		tick(.05)
		guard += 1
		if guard % 60 == 0:
			await get_tree().process_frame


func skip_to(second: float) -> void:
	main._speed = 4.0
	await until(func() -> bool: return seconds() >= second - 6.0)
	main._speed = 1.0
	await until(func() -> bool: return seconds() >= second)


func grab() -> Image:
	await get_tree().process_frame
	RenderingServer.force_draw(false)
	return stage.get_texture().get_image()


func save(name: String) -> void:
	await grab()
	var image := await grab()
	image.save_png("%s/%s.png" % [out, name])
	print("%s/%s.png %s초 %s" % [out, name, seconds(), image.get_size()])


# ---------------------------------------------------------------- 장면

## 처음 화면 뒤에서 도는 판. 5번 트럭이 반쯤 찼을 때까지 돌려 둔다. 이상 현상은 없다.
func _make_title() -> void:
	var sim := FactorySim.new(SimScenario.load_balance(), 1994, false)
	var hands := SimScenario.load_file(TitleStage.HANDS)
	while sim.truck.index < 4 or int(sim.truck.loaded) < 14:
		hands.pump(sim)
		sim.step()
	sim.take_events()
	var right := SimScenario.write_state(sim, TitleStage.FACTORY, false, "처음 화면 뒤에서 도는 판. tools/final_shots.gd make_title이 만든다")
	print("%s %s 틱 %d, 거절 %d" % [TitleStage.FACTORY, right, sim.tick, hands.refused.size()])


## 저장해 둔 판을 놀이 화면에 연다. 이어지는 손놀림은 hands의 기록이다.
func open(state: String, hands: String) -> void:
	main._clear_game()
	main.sim = SimScenario.load_state("res://tools/scenarios/%s.save.json" % state)
	main._enter_play()
	main.choose_tool(&"")
	main.hud.guide.done = true
	var played := SimScenario.load_file("res://tools/scenarios/%s.json" % hands)
	while not played.is_done() and int(played.commands[played.cursor]["tick"]) < main.sim.tick:
		played.cursor += 1
	main._scenario = played


## 트럭이 떠나기 바로 앞까지 화면 없이 돌린다.
func to_leave(index: int) -> void:
	var sim := main.sim
	while sim.truck.index < index or sim.truck.state != &"loading" or (sim.truck.loaded < sim.truck.quota - 1 and sim.truck.ticks_left != 6):
		main._scenario.pump(sim)
		sim.step()
	sim.take_events()
	main.view.setup(sim)
	main.audio.setup(sim)


## 장면이 시작되는 순간까지 간다.
func set_scene(name: String) -> void:
	match name:
		"title":
			main.show_title()
		"block", "block_odd":
			open("truck5", "night_good")
			to_leave(4)
			if name == "block_odd":
				for i: int in [37, 58, 59, 75, 77, 84, 90, 99, 106]:
					main.sim.houses[i] = FactorySim.HOUSE_WEIRD
				main.view.setup(main.sim)
			while main.sim.truck.index < 5 and playing() == null:
				tick(1.0 / 30.0)
		"clean":
			open("truck9", "night_good")
			to_leave(8)
		"tainted":
			open("truck9_sick", "night_neglect")
			to_leave(8)
		"short":  # 다 채운 판에서 102동 스물다섯 집을 비워 모자란 납품으로 만든다.
			open("truck9", "night_good")
			to_leave(8)
			for i in range(150, 175):
				main.sim.houses[i] = FactorySim.HOUSE_EMPTY
	while name in ["clean", "tainted", "short"] and main.screen == Main.Screen.PLAY:
		tick(1.0 / 30.0)


func _scene(name: String, times: String) -> void:
	set_scene(name)
	var now := 0.0
	for mark in times.split_floats(","):
		while now < mark:
			tick(1.0 / 30.0)
			now += 1.0 / 30.0
		await save("scene_%s_%04.1f" % [name, mark])


# ---------------------------------------------------------------- 확인

func ok(right: bool, what: String) -> void:
	print("   " if right else "틀림 ", what)
	wrong += int(not right)


func run(length: float) -> void:
	for i in ceili(length * 30.0):
		tick(1.0 / 30.0)


func _shot_check_scenes() -> void:
	await _check_title_and_block()
	await _check_ending("clean")
	await _check_ending("short")


func _shot_check_tainted() -> void:
	await _check_ending("tainted")


## 옮기기, 돌리기, 자리 잡기, 지하 벨트, 되돌리기까지 마구 섞은 판을 결말에서 다시 지어 견준다.
func _shot_check_replay() -> void:
	var poke: Object = load("res://tests/test_random.gd").new()
	var seen := {}
	var off := 0
	var copied := 0
	for seed in 24:
		var rng := RandomNumberGenerator.new()
		rng.seed = seed
		var sim := FactorySim.new(poke._data(), seed, true)
		poke._first_line(sim)
		var held := {}
		for i in 500:
			poke._poke(sim, rng, held)
			for n in rng.randi_range(0, 6):
				sim.step()
			if sim.ending() != &"":
				break
		sim.take_events()
		for c in sim.command_log:
			seen[c.cmd] = seen.get(c.cmd, 0) + 1
		main._clear_game()
		main.sim = sim
		main._enter_play()
		var ending := Ending.new()
		main.view.add_child(ending)
		ending.start(main.view, &"tainted")
		var scene: Node = ending.get_child(0)
		for i in ceili((scene.WAKE_FROM + 0.2) * 20.0):
			ending.advance(0.05)
		copied += int(scene._copied)
		off += int(not scene._is_same())
		ending.free()
	ok(off == 0, "마구 만진 판 24벌을 다시 지음. 실제와 다른 판 %d, 번호가 어긋나 끝에 그대로 옮겨 온 판 %d. 명령 %s" % [off, copied, seen])


func _check_title_and_block() -> void:
	main.show_title()
	run(1.0)
	ok(playing() != null and main.sim.houses.size() > 0, "제목 장면이 돈다")
	main.start()
	await get_tree().process_frame
	run(0.2)
	ok(playing() == null and main.view.camera.is_current() and not main.view.is_focusing(), "새 판을 열면 제목 장면이 치워진다")
	set_scene("block")
	run(7.0)
	ok(playing() == null and not main.view.is_focusing() and main.screen == Main.Screen.PLAY, "완공 장면이 스스로 끝나고 하던 자리로 온다")
	set_scene("block")
	run(2.4)
	var going := main.view.is_focusing()
	main.view.skip_focus()
	run(1.0)
	ok(going and playing() == null and not main.view.is_focusing(), "완공 장면을 넘긴다")


func _check_ending(name: String) -> void:
	for at: float in [0.3, 1.6, 5.0, 9.0, 60.0]:
		set_scene(name)
		var ended := [0]
		main.view.ending_finished.connect(func() -> void: ended[0] += 1)
		var length := 0.0
		while length < at and main.screen == Main.Screen.SCENE:
			tick(1.0 / 30.0)
			length += 1.0 / 30.0
		var right := String(main._ending_kind) == name
		if main.screen == Main.Screen.SCENE:
			main.act(&"skip_ending")
		run(3.0)
		ok(right and ended[0] == 1 and main.screen == Main.Screen.RESULT and main.view.camera.is_current() and main.view.things.visible,
			"%s 결말 %.1f초에 %s, 끝 신호 %d번" % [name, length, "끝남" if at > 50.0 else "넘김", ended[0]])
		main.start()
		await get_tree().process_frame
		run(0.5)
		ok(main.screen == Main.Screen.PLAY and main.view._ending == null and main.sim.buildings.size() < 8, "이어서 새 판이 열린다")


func _pace(name: String) -> void:
	set_scene(name)
	var cpu: Array[float] = []
	var whole: Array[float] = []
	var length := 12.0 if name == "title" else (6.5 if name.begins_with("block") else 19.0)
	for i in int(length * 30.0):
		var from := Time.get_ticks_usec()
		tick(1.0 / 30.0)
		cpu.append((Time.get_ticks_usec() - from) / 1000.0)
		RenderingServer.force_draw(false)
		RenderingServer.force_sync()
		whole.append((Time.get_ticks_usec() - from) / 1000.0)
		if i % 60 == 0:
			await get_tree().process_frame
	var order := range(whole.size())
	order.sort_custom(func(a: int, b: int) -> bool: return whole[a] > whole[b])
	var slow := order.slice(0, 5).map(func(i: int) -> String: return "%.1f초 %.0f(계산 %.0f)" % [i / 30.0, whole[i], cpu[i]])
	cpu.sort()
	whole.sort()
	print("%s %d장: 계산 가운데값 %.2fms, 그리기까지 가운데값 %.2fms 느린 5%% %.2fms. 가장 느린 다섯 장(ms): %s" % [name, whole.size(), cpu[cpu.size() / 2], whole[whole.size() / 2], whole[int(whole.size() * 0.95)], ", ".join(slow)])


# ---------------------------------------------------------------- 사진

func _shot_title() -> void:
	main.show_title()
	for i in 90:
		tick(1.0 / 60.0)
	await save("final_title")


func _shot_running() -> void:
	await play("night_good")
	await skip_to(_when("night_good", &"truck_arrived", 4) + 40.0)
	await save("final_running")


## 처음 이상한 말을 한 인터폰을 집어 책상에서 다시 들어 보는 순간.
func _shot_odd() -> void:
	await play("night_good")
	main._speed = 4.0
	await until(func() -> bool: return main.hud.guide._odd_heard)
	main._speed = 1.0
	main._scenario = null
	for i in 30:
		tick(.05)
	main.paused = true
	for it: FactorySim.Item in main.sim.items.values():
		if it.kind == FactorySim.Kind.PHONE and it.mask & FactorySim.TALK:
			main._grab(it.id)
			break
	for i in 60:
		tick(.05)
	main.act(&"listen")
	for i in 8:
		tick(.05)
	await save("final_odd")


func _shot_tainted() -> void:
	await play("night_neglect")
	main._speed = 4.0
	await until(func() -> bool: return main._freeze > 0.0)
	main._speed = 1.0
	for i in 8:
		tick(.05)
	await save("final_tainted")


func _shot_ending_clean() -> void:
	await _ending("night_good", 8.2, "final_ending_clean")


func _shot_ending_tainted() -> void:
	await _ending("night_neglect", 11.0, "final_ending_tainted")


func _ending(scenario: String, wait: float, name: String) -> void:
	await play(scenario)
	main._speed = 4.0
	await until(func() -> bool: return false)
	main._speed = 1.0
	while wait > 0.0:
		tick(.05)
		wait -= .05
	await save(name)
	while main.screen == Main.Screen.SCENE:
		tick(.05)
	await save(name + "_result")


## 처음 하는 사람이 보는 순서대로. 안내 글이 바뀔 때와 큰 일이 있을 때 한 장씩.
func _shot_flow() -> void:
	await play("night_good")
	var seen := {}
	var count := 0
	var last := 420.0
	while main.screen == Main.Screen.PLAY and seconds() < last:
		tick(.05)
		var text: String = main.hud.guide.text
		var key := text
		if key == "":
			key = "%d번 트럭 %s" % [main.sim.truck.index + 1, main.sim.truck.state]
		if main._freeze > 0.0:
			key = "멈춤"
		if not seen.has(key):
			seen[key] = true
			for i in 6:
				tick(.05)
			count += 1
			print("    ", key)
			await save("flow_%02d" % count)


## 5번 트럭 때 공장, 글자판, 책상을 모두 켜고 600장을 그린다. 끝에서 GPU를 기다리니 실제 게임보다 느리게 나온다.
func _shot_speed() -> void:
	await play("night_good")
	await skip_to(_when("night_good", &"truck_arrived", 4) + 40.0)
	var cpu: Array[float] = []
	var whole: Array[float] = []
	for i in 600:
		await get_tree().process_frame
		var from := Time.get_ticks_usec()
		tick(1.0 / 60.0)
		cpu.append((Time.get_ticks_usec() - from) / 1000.0)
		RenderingServer.force_draw(false)
		RenderingServer.force_sync()
		whole.append((Time.get_ticks_usec() - from) / 1000.0)
	cpu.sort()
	whole.sort()
	print("물건 %d개, 창 %s" % [main.sim.items.size(), stage.size])
	print("게임 쪽 계산: 가운데값 %.2fms, 느린 5%% %.2fms" % [cpu[300], cpu[570]])
	print("그리기까지: 가운데값 %.2fms, 느린 5%% %.2fms, 최대 %.2fms" % [whole[300], whole[570], whole[599]])


## 이상품 셋이 기본 확대에서 알아볼 만한지. 물건 둘레를 잘라 이어 붙인다. 윗줄이 이상품, 아랫줄이 같은 종류의 정상품.
func _shot_signs() -> void:
	await _strip("talk_part", FactorySim.Kind.WIRE, FactorySim.TALK, "night_neglect")
	await _strip("noshadow_part", FactorySim.Kind.PELLET, FactorySim.NOSHADOW, "night_neglect")
	await _strip("noshadow_phone", FactorySim.Kind.PHONE, FactorySim.NOSHADOW, "night_neglect")


func _shot_reverse() -> void:
	await _strip("reverse_phone", FactorySim.Kind.PHONE, FactorySim.REVERSE, "night_rough")


func _strip(name: String, kind: int, bit: int, scenario: String) -> void:
	await play(scenario)
	main._speed = 4.0
	var odd := func() -> FactorySim.Item:
		for it: FactorySim.Item in main.sim.items.values():
			if it.kind == kind and it.mask & bit and it.cell.x > 1 and it.cell.x < 18 and it.cell.y != 9 and (bit != FactorySim.REVERSE or it.reversing):
				return it
		return null
	await until(func() -> bool: return odd.call() != null)
	main._speed = 1.0
	var it: FactorySim.Item = odd.call()
	if it == null:
		print(name, " 못 찾음")
		return
	var sheet := Image.create(4 * 400, 2 * 264, false, Image.FORMAT_RGBA8)
	for i in 8:
		var image := await grab()
		image.convert(Image.FORMAT_RGBA8)
		if main.view.items.tracks.has(it.id):
			var p: Vector2 = main.hud.world.to_outside(main.view.camera.unproject_position(main.view.items.tracks[it.id].shown))
			var crop := image.get_region(Rect2i(Vector2i(p) - Vector2i(50, 32), Vector2i(99, 65)))
			crop.resize(396, 260, Image.INTERPOLATE_NEAREST)
			sheet.blit_rect(crop, Rect2i(0, 0, 396, 260), Vector2i(i % 4 * 400, i / 4 * 264))
		if i == 2:
			image.save_png("%s/%s_whole.png" % [out, name])
		tick(.05 if bit == FactorySim.TALK else .2)
	sheet.save_png("%s/%s.png" % [out, name])
	print(name, " ", seconds(), "초 칸 ", it.cell)


# ---------------------------------------------------------------- 영상 프레임

func _frames(clip: String, part: int) -> void:
	var total := 0
	for shot: Array in CLIPS[clip]:
		total += roundi(shot[4] * FPS)
	var from := roundi(total * part / float(PARTS))
	var to := roundi(total * (part + 1) / float(PARTS))
	var index := 0
	for shot: Array in CLIPS[clip]:
		var count := roundi(shot[4] * FPS)
		if index < to and index + count > from:
			await play(shot[0])
			await skip_to(_when(shot[0], shot[1], shot[2]) - shot[3])
			main._set_zoom(shot[5], main.hud.overlay.global_position + main.hud.overlay.spot(Vector2(shot[6])))
			main.view.settle_camera()
			main._zoom_rest = 0.0
			for i in mini(count, to - index):
				tick(1.0 / FPS)
				if index + i >= from:
					(await grab()).save_jpg("%s/%s_%04d.jpg" % [out, clip, index + i], .95)
		index += count
	print("%s 토막 %d 끝, 공장 시간 %.1f초" % [clip, part, seconds()])


## 그 판을 화면 없이 먼저 돌려 무슨 일이 몇 초에 일어나는지 찾는다.
func _when(scenario: String, what: StringName, nth: int) -> float:
	var sim := FactorySim.new(SimScenario.load_balance(), 1994, true)
	var hands := SimScenario.load_file("res://tools/scenarios/%s.json" % scenario)
	while sim.ending() == &"":
		hands.pump(sim)
		sim.step()
		for e in sim.take_events():
			if e.type == what:
				if nth == 0:
					return sim.tick / 20.0
				nth -= 1
	push_error("%s에 %s이 모자라요" % [scenario, what])
	return 0.0
