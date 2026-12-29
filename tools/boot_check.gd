extends Node
## 뼈대 검사. 게임이 켜지고, 새 판과 저장, 되돌리기, 조작 이름이 오류 없이 도는지 본다. 그림이 되는 실행이면 shots/boot_*.png도 남긴다.
##
## 규칙만: Godot --headless --audio-driver Dummy --path . res://tools/boot_check.tscn -- --only=steps
## 첫 밤을 끝까지: 같은 명령에 --only=night (30초쯤)
## 그림: python3 tools/render.py 55 res://tools/boot_check.tscn --only=title,play,late,far
## 손놀림 그림: 같은 명령에 --only=hands  메뉴와 못 여는 저장: --only=menu  따라가서 창의 불까지: --only=home

const NIGHT := "res://tools/scenarios/night_good.json"
const SAVE := "user://save_check"

var main: Main
var stage := SubViewport.new()
var failed := 0


func _ready() -> void:
	RenderingServer.render_loop_enabled = false
	var only: PackedStringArray = ["steps"]
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=").split(",")
	stage.size = Vector2i(1600, 900)
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(stage)
	main = load("res://main.tscn").instantiate()
	stage.add_child(main)
	main.set_process(false)
	await get_tree().process_frame
	for name in only:
		await call("_job_" + name)
	print("뼈대 검사 %s" % ("통과" if failed == 0 else "실패 %d개" % failed))
	main.audio.hush()  # 나던 소리를 멈추고 자원이 풀릴 틈을 준다.
	await get_tree().create_timer(.2).timeout
	get_tree().quit(1 if failed > 0 else 0)


func ok(right: bool, what: String) -> void:
	if not right:
		failed += 1
	print("%s %s" % ["  " if right else "X ", what])


func run(seconds: float) -> void:
	for i in int(seconds * 60.0):
		main.view.advance(1.0 / 60.0)
		main.advance(1.0 / 60.0)


func save(name: String) -> void:
	run(0.1)
	await get_tree().process_frame
	if DisplayServer.get_name() == "headless":
		print("그림 없음(headless)")
		return
	RenderingServer.force_draw(false)
	RenderingServer.force_draw(false)
	var image := stage.get_texture().get_image()
	image.save_png("res://shots/boot_%s.png" % name)
	print("저장 shots/boot_%s.png" % name)


## 기록을 그 틱까지 틀고 그 모습으로 화면을 다시 붙인다.
func play_night(until: int) -> void:
	main.start()
	var hands := SimScenario.load_file(NIGHT)
	while main.sim.tick < until and main.sim.ending() == &"":
		hands.pump(main.sim)
		main.sim.step()
	main.sim.take_events()
	main.view.setup(main.sim)
	main._scenario = hands
	main.choose_tool(&"")
	run(1.0)


func _job_steps() -> void:
	ok(main.screen == Main.Screen.TITLE and main.sim.tick >= Main.DEMO_TICKS, "제목이 뜨고 뒤에서 공장이 돈다")
	run(1.0)
	main.act(&"start")
	run(0.5)
	var sim := main.sim
	ok(main.screen == Main.Screen.PLAY and sim.houses.size() == 360, "새 판, 360집")
	ok(main.hud.tools.slots.size() == 13, "도구 아홉과 단추 넷")
	ok(sim.place(&"tunnel", Vector2i(3, 6), 0, 3).ok and sim.building_at(Vector2i(6, 6)) != null, "지하 벨트를 놓는다")
	ok(sim.plan(&"assembler", Vector2i(9, 9), 0).ok or not sim.plans.is_empty() or sim.building_at(Vector2i(9, 9)) != null, "자리를 잡는다")
	run(0.2)
	main.history.begin()
	sim.place(&"belt", Vector2i(12, 2), 0)
	sim.place(&"belt", Vector2i(13, 2), 0)
	main.history.end()
	ok(main.history.undo() and sim.building_at(Vector2i(12, 2)) == null and sim.building_at(Vector2i(13, 2)) == null, "한 손놀림을 한 번에 되돌린다")
	ok(main.history.redo() and sim.building_at(Vector2i(13, 2)) != null, "다시 한다")
	for row in Main.Hands.Keys.TABLE:
		if not row[0] in [&"fullscreen", &"pause", &"escape"]:
			main.act(row[0], row[1])
			run(0.05)
	main.act(&"look_at", sim.building_at(Vector2i(3, 6)).id)
	run(0.3)
	ok(main.screen == Main.Screen.PLAY and main.view.is_focusing(), "조작 이름을 모두 불러도 멀쩡하고, 말한 기계로 간다")
	run(2.0)
	main.hud.hide_text(true)
	run(0.1)
	var wide := main.view.rig.safe().size
	main.hud.hide_text(false)
	run(0.1)
	ok(wide.y > main.view.rig.safe().size.y, "글자를 숨기면 안전 영역이 넓어진다 %s > %s" % [wide, main.view.rig.safe().size])
	main.store.keeps = true
	main.store.folder = SAVE
	main.save_now(1)
	var at := sim.tick
	ok(main.store.chapters().size() == 1 and main.resume("now") and main.sim.tick == at and main.paused, "저장하고 이어 한다")
	main.store.keeps = false
	_sweep()
	main.paused = false
	run(2.0)
	ok(main.sim.tick > at, "이어서 돈다")


## 잘하는 손의 기록을 게임 안에서 결말 화면까지 튼다.
func _job_night() -> void:
	main.start()
	main._scenario = SimScenario.load_file(NIGHT)
	var refused: Array = main._scenario.refused
	main.choose_tool(&"")
	main._speed = 8.0
	var seen := {}
	var guard := 0
	while main.screen != Main.Screen.RESULT and guard < 6000:
		main.view.advance(0.1)
		main.advance(0.1)
		main.audio._advance(0.1)
		seen[main.screen] = true
		guard += 1
		if guard % 60 == 0:
			await get_tree().process_frame
	ok(refused.is_empty(), "기록의 명령이 모두 통한다 %s" % [refused])
	ok(seen.has(Main.Screen.SCENE) and main.screen == Main.Screen.RESULT, "결말 장면을 지나 결말 화면까지 간다")
	ok(main._ending_kind == &"clean" and main._trucks.size() == 9, "아홉 대를 채운 정상 납품 %s" % [main._trucks.map(func(t: Dictionary) -> int: return t.loaded)])
	await save("result")


func _job_title() -> void:
	await save("title")


func _job_play() -> void:
	main.start()
	run(1.5)
	await save("play")


func _job_late() -> void:
	play_night(19000)
	await save("late")


func _job_far() -> void:
	play_night(19000)
	main.view.look_from(Vector3(10.0, 7.0, -4.0), 24.0, 14.0, 62.0)
	await save("far")
	main.hud.hide_text(true)
	main.view.look_from(Vector3(12.5, 0.5, 6.5), 0.0, 40.0, 11.0)
	await save("near")


# ---------------------------------------------------------------- 손놀림 그림

func spot(x: float, y: float) -> Vector2:
	return main.hud.overlay.global_position + main.hud.overlay.spot(Vector2(x, y))


func move(x: float, y: float) -> void:
	var e := InputEventMouseMotion.new()
	e.position = spot(x, y)
	e.global_position = e.position
	stage.push_input(e)
	run(.05)


func press(down: bool, shift := false) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.shift_pressed = shift
	e.position = stage.get_mouse_position()
	stage.push_input(e)
	run(.05)


func pull(from: Vector2, to: Vector2, shift := false) -> void:
	move(from.x, from.y)
	press(true, shift)
	move(lerpf(from.x, to.x, .5), lerpf(from.y, to.y, .5))
	move(to.x, to.y)


## 끄는 중의 미리보기, 막힌 까닭, 상자, 붙이기, 잡아 둔 자리, 따라가기
func _job_hands() -> void:
	play_night(4590)
	main._scenario = null
	main.paused = true
	main.hud.guide.done = true
	main.choose_tool(&"belt")
	pull(Vector2(12, 1), Vector2(12, 11))
	await save("drag")
	main.act(&"escape")
	press(false)
	main.choose_tool(&"")
	pull(Vector2(6.5, 7.5), Vector2(10.5, 6.5))
	await save("move")
	main.act(&"escape")
	press(false)
	pull(Vector2(5, 4), Vector2(11, 9), true)
	await save("box")
	press(false)
	main.act(&"copy")
	main.act(&"paste")
	move(15, 3)
	await save("paste")
	main.act(&"escape")
	main.act(&"tool", &"winder")
	move(14.5, 2.5)
	press(true)
	press(false)
	move(17.5, 2.5)
	await save("plan")
	main.act(&"escape")
	main.paused = false
	for it: FactorySim.Item in main.sim.items.values():
		if it.kind == FactorySim.Kind.PHONE:
			main.follow.start(main.view, it.id)
			break
	run(1.5)
	await save("follow")


## 메뉴의 자판 목록이 넘치지 않는지, 못 여는 저장을 첫 화면에서 어떻게 말하는지
func _job_menu() -> void:
	main.start()
	run(.5)
	main.act(&"menu")
	run(.5)
	await save("menu")
	main.act(&"menu")
	main.store.keeps = true
	main.store.folder = SAVE
	main.save_now(3)
	var file := FileAccess.open(SAVE + "/now.sav", FileAccess.WRITE)
	file.store_string("깨진 판")
	file.close()
	main.screen = Main.Screen.SCENE  # 하던 판을 저장하지 않고 나간다.
	main.show_title()
	run(.5)
	await save("broken")
	_sweep()
	main.store.keeps = false


## 인터폰 하나를 트럭과 창의 불까지 따라간다.
func _job_home() -> void:
	play_night(9000)
	main._scenario = null
	main.hud.guide.done = true
	var phones := main.sim.items.values().filter(func(it: FactorySim.Item) -> bool: return it.kind == FactorySim.Kind.PHONE and it.mask == 0)
	ok(not phones.is_empty(), "따라갈 인터폰이 있다")
	if phones.is_empty():
		return
	main.follow.start(main.view, phones[0].id)
	var stage_was := -1
	for i in 1500:
		run(.1)
		if main.follow.stage != stage_was:
			stage_was = main.follow.stage
			run(1.6)
			await save("home_%s" % Main.Follow.Stage.keys()[stage_was].to_lower())
			if not main.follow.is_on():
				break
	ok(stage_was == Main.Follow.Stage.OFF and main.follow.said == "", "창까지 가서 끝난다")


## 검사하며 쓴 저장만 치운다.
func _sweep() -> void:
	for name in DirAccess.get_files_at(SAVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE + "/" + name))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
