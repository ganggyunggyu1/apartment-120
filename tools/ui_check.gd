extends Node
## 글자 화면을 여러 상황으로 꾸며 shots/ui_*.png로 저장한다. 한 번에 장면 서너 개씩 나눠 돌린다.
## python3 tools/render.py 55 res://tools/ui_check.tscn --size=1280x720 --only=desk,menu [--big] [--measure]
## --big은 글자 크기 "크게". --measure는 그림 없이 글자가 잘리거나 겹치는지만 본다.
## 글자가 잘리거나 창 밖으로 나가거나 늘 있는 판끼리 겹치면 종료 코드 1.

const GOOD := "night_good"
const ROUGH := "night_rough"
const SHOTS: Array[String] = [
	"title", "ask", "broken", "settings", "chapters", "start", "off", "guide", "drag", "play", "short", "grow", "desk", "card", "filter", "odd",
	"choice", "door", "menu", "keys", "freeze", "scene", "ending", "clean",
	"over", "over_card", "over_desk", "over_home", "over_weird", "over_empty", "over_tall", "over_points",
]

var main: Main
var failed := 0
var checked := 0
var suffix := ""
var measure := false
## 창 크기를 흉내 내는 구역. 내장 창은 크기가 안 바뀌어서 창 늘리기(canvas_items, expand)와 같은 셈으로 그린다.
var stage := SubViewport.new()


func _ready() -> void:
	RenderingServer.render_loop_enabled = false
	var extent := Vector2i(1600, 900)
	var only := SHOTS.duplicate()
	var times := 1.0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--size="):
			var parts := arg.trim_prefix("--size=").split("x")
			extent = Vector2i(int(parts[0]), int(parts[1]))
		elif arg.begins_with("--only="):
			only.assign(arg.trim_prefix("--only=").split(","))
		elif arg == "--big":
			times = 1.25
		elif arg == "--measure":
			measure = true
	suffix = ("" if extent == Vector2i(1600, 900) else "_%d" % extent.x) + ("_big" if times > 1.0 else "")
	var scale := minf(extent.x / 1600.0, extent.y / 900.0) * times
	stage.size = extent
	stage.size_2d_override = Vector2i((Vector2(extent) / scale).round())
	stage.size_2d_override_stretch = true
	stage.msaa_2d = Viewport.MSAA_4X
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(stage)
	main = load("res://main.tscn").instantiate()
	stage.add_child(main)
	main.set_process(false)
	await get_tree().process_frame
	print("창 ", stage.size, " 글자 좌표 ", stage.get_visible_rect().size)
	for name in SHOTS:
		if only.has(name):
			await call("_shot_" + name)
	_check_truck()
	print("본 글자 %d, 어긋남 %d" % [checked, failed])
	get_tree().quit(1 if failed > 0 else 0)


func save(name: String, told := false) -> void:
	if not told:  # 첫머리에 나오는 반장 말이 찍을 말을 가리지 않게 한다.
		main.hud._said_left = 0.0
	for i in 4:
		main.advance(1.0 / 60.0)
		await get_tree().process_frame
	_check_text(main.hud, name)
	_check_overlap(name)
	if measure:
		return
	RenderingServer.force_draw(false)
	RenderingServer.force_draw(false)
	var path := "res://shots/ui_%s%s.png" % [name, suffix]
	stage.get_texture().get_image().save_png(path)
	print(path)


## 줄임 없이 그려야 할 글자가 자리보다 넓거나 창 밖으로 나갔는지 본다.
func _check_text(node: Node, shot: String) -> void:
	if node is CanvasItem and not (node as CanvasItem).is_visible_in_tree():
		return
	if node is Label or node is BaseButton or node is Hud.Sheet.Pick:
		checked += 1
		var control := node as Control
		var need := control.get_combined_minimum_size()
		var rect := control.get_global_rect()
		var window := stage.get_visible_rect().grow(1)
		if need.x > rect.size.x + 1 or need.y > rect.size.y + 1 or not window.encloses(rect):
			_fail("글자가 자리를 넘어요 [%s] %s %s 필요 %s" % [shot, control.get("text") if control.get("text") != null else control.name, rect, need])
	for child in node.get_children():
		_check_text(child, shot)


## 늘 있는 판과 말 자리, 책상, 선반이 서로 겹치지 않아야 한다.
func _check_overlap(shot: String) -> void:
	var hud := main.hud
	var parts := {"트럭": hud.truck, "구석": hud.corner, "도구": hud.tools, "말": hud.message, "카드": hud.side._card, "책상": hud.side._desk, "선반": hud.side._shelf}
	var names := parts.keys()
	for i in names.size():
		for j in range(i + 1, names.size()):
			var a: Control = parts[names[i]]
			var b: Control = parts[names[j]]
			if a.is_visible_in_tree() and b.is_visible_in_tree() and a.get_global_rect().grow(-1).intersects(b.get_global_rect().grow(-1)):
				_fail("판이 겹쳐요 [%s] %s %s / %s %s" % [shot, names[i], a.get_global_rect(), names[j], b.get_global_rect()])


## 트럭 판 첫 줄은 직접 그려서 따로 잰다. 트럭마다 이름과 받을 것이 한 줄에 들어가야 한다.
func _check_truck() -> void:
	var kit := Hud.Kit
	var sim := main.sim
	for i in 99 if sim.is_overtime() else sim.night_trucks():
		var gift: String = Hud.Words.reward(sim, i)
		if gift == "":
			continue
		var need := kit.width_of("%d번 트럭" % (i + 1), 17, true) + 16.0 + kit.width_of("보상: " + gift, 15)
		checked += 1
		if need > Hud.TruckPlate.WIDTH - Hud.TruckPlate.PAD * 2:
			_fail("트럭 판 첫 줄이 넘쳐요 %d번 '%s' %.0f" % [i + 1, gift, need])


func _fail(what: String) -> void:
	failed += 1
	print("    ", what)


func run(seconds: float) -> void:
	var left := seconds
	while left > 0.0:
		main.advance(.1)
		main.audio._advance(.1)
		for slot: Node in main.hud.tools.get_children():
			slot._process(.1)
		left -= .1


## 기록한 판을 그 틱까지 그림 없이 돌린 다음 화면을 새로 단다.
func jump(name: String, until: Callable) -> void:
	main.start()
	main._scenario = SimScenario.load_file("res://tools/scenarios/%s.json" % name)
	main.choose_tool(&"")
	while main.sim.ending() == &"" and not until.call():
		main._scenario.pump(main.sim)
		main.sim.step()
		main.watch.after_tick()
		for e in main.sim.take_events():
			main.hud.guide.on_events([e] as Array[Dictionary])
			if e.type == &"truck_left":
				main._trucks.append({"index": e.index, "loaded": e.loaded, "quota": e.quota, "ticks": e.ticks})
	main.hud.guide._tips.clear()
	main.view.queue_free()
	main._show_view()
	main.audio.setup(main.sim)
	main.hud._said_left = 0.0
	await get_tree().process_frame


## 야근 중인 판(tools/scenarios/<이름>.save.json)을 단다. 떠난 트럭은 판의 기록에서 옮긴다.
func open_over(name: String) -> void:
	main._clear_game()
	main.sim = SimScenario.load_state("res://tools/scenarios/%s.save.json" % name)
	main._enter_play()
	main.hud.guide.done = true
	for r: Dictionary in main.sim.records:
		main._trucks.append({"index": r.index, "loaded": r.loaded, "quota": r.quota, "ticks": r.ticks})
	main.hud.list_chapters = saves
	await get_tree().process_frame


## 끝 장면을 이만큼 흘린다. 장면의 시간은 화면(view)이 센다.
func run_scene(seconds: float, fps := 30.0) -> void:
	for i in roundi(seconds * fps):
		main.advance(1.0 / fps)
		main.view.advance(1.0 / fps)
		main.audio._advance(1.0 / fps)


## 손대지 않고 끝날 때까지 돌린다. 끝 장면이 시작된 데서 멈춘다.
func let_end() -> void:
	while main.screen == Main.Screen.PLAY:
		for i in 40:
			main.sim.step()
			main.watch.after_tick()
		main.advance(0.0)


func truck_is(index: int, after := 0) -> Callable:
	return func() -> bool: return main.sim.truck.index >= index and main.sim.truck.state == &"loading" and main.sim.tick - int(main.sim.truck.since) >= after


func spot(x: float, y: float) -> Vector2:
	return main.hud.overlay.global_position + main.hud.overlay.spot(Vector2(x, y))


## 마우스를 칸으로 옮긴다. 진짜 입력과 같은 길로 들어간다.
func point(x: float, y: float) -> void:
	main.advance(0.0)
	var move := InputEventMouseMotion.new()
	move.position = spot(x, y)
	move.global_position = move.position
	stage.push_input(move, true)


func press(x: float, y: float, down: bool) -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = down
	click.position = spot(x, y)
	click.global_position = click.position
	stage.push_input(click, true)
	main.advance(0.0)


## 칸들을 누른 채 지나간다.
func drag(cells: Array, let_go := true) -> void:
	point(cells[0].x, cells[0].y)
	press(cells[0].x, cells[0].y, true)
	for cell: Vector2i in cells.slice(1):
		point(cell.x, cell.y)
		main.advance(0.0)
	if let_go:
		press(cells[-1].x, cells[-1].y, false)


func click(x: float, y: float) -> void:
	point(x, y)
	press(x, y, true)
	press(x, y, false)


## 안내가 시키는 일을 count번 따라 한다.
func obey(count: int) -> void:
	for i in count:
		var guide: RefCounted = main.hud.guide
		guide.look(main.sim)
		main.choose_tool(guide.tool)
		main.hud._look_left = 0.0
		if guide.tool == &"belt":
			drag(guide.route.duplicate())
		else:
			click(guide.marks[0].cell.x, guide.marks[0].cell.y)


func saves() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var houses := 0
	for i in 9:
		out.append({"chapter": i + 1, "mine": true, "head": {"truck": i + 1, "houses": houses, "weird": [0, 0, 1, 2, 2, 4, 9, 11, 14][i]}})
		houses += 8 * (i + 1)
	out.append({"chapter": 10, "mine": true, "head": {"truck": 9, "houses": houses, "weird": 15, "easy": false}})
	return out


# ---------------------------------------------------------------- 상황

func _title(with_save: bool) -> void:
	main.show_title()
	if with_save:
		main.hud.list_chapters = saves
		main.hud.show_title(main.options, {"truck": 7, "houses": 158})


func _shot_title() -> void:
	_title(true)
	run_logo()
	await save("title")


## 제목 창에 불이 다 켜진 뒤를 찍는다.
func run_logo() -> void:
	for node: Node in main.hud.title.column.get_children():
		if node is Hud.TitleScreen.Logo:
			node._age = 3.0


func _shot_ask() -> void:
	_title(true)
	main.hud.open_page(&"new_game")
	await save("ask")


## 옛 판을 못 여는 까닭을 말할 때. Main이 처음 화면 위에 바로 연다.
func _shot_broken() -> void:
	_title(true)
	var picks: Array[Array] = [["새로 하기", &"start", false], ["쉬움으로 새로 하기", &"start", true, "트럭이 조금 더 기다려요"]]
	main.hud.ask.open("버전이 달라서 이 판은 이어할 수 없어요. 새로 할까요?", picks)
	await save("broken")


func _shot_settings() -> void:
	_title(false)
	main.hud.open_page(&"settings")
	await save("settings")


func _shot_chapters() -> void:
	_title(true)
	for i in 6:
		main.hud.records._last[i] = {"loaded": 8 * (i + 1), "quota": 8 * (i + 1), "ticks": 1180 + i * 170}
	main.hud.open_page(&"chapters")
	await save("chapters")


func _shot_start() -> void:
	main.start()
	await get_tree().process_frame
	run(1.2)
	point(1, 3)
	await save("start", true)


## 권한 자리가 아닌 데에 권선기를 놓았다.
func _shot_off() -> void:
	main.start()
	await get_tree().process_frame
	obey(1)
	main.sim.place(&"winder", Vector2i(10, 6), 0)
	main.choose_tool(&"belt")
	run(1.0)
	main.hud._said_left = 0.0
	point(12, 9)
	await save("off")


## 안내가 시키는 대로 여섯 걸음 간 뒤의 모습. 지하 벨트를 처음 쓸 차례다.
func _shot_guide() -> void:
	main.start()
	await get_tree().process_frame
	obey(6)
	main.choose_tool(&"belt")
	run(12.0)
	point(9, 7)
	await save("guide")


func _shot_drag() -> void:
	main.start()
	await get_tree().process_frame
	obey(6)
	run(9.0)
	main.choose_tool(&"belt")
	drag([Vector2i(9, 7), Vector2i(9, 8), Vector2i(9, 9), Vector2i(9, 10), Vector2i(10, 10), Vector2i(11, 10), Vector2i(12, 10), Vector2i(13, 10)], false)
	await save("drag")


## 가장 오래 보는 화면. 5번 트럭
func _shot_play() -> void:
	await jump(GOOD, truck_is(4, 1000))
	run(2.0)
	point(13, 1)
	await save("play")


## 이대로면 모자란 때
func _shot_short() -> void:
	await jump(ROUGH, func() -> bool:
		var told: Dictionary = main.watch.read()
		return main.sim.truck.index >= 5 and main.sim.truck.state == &"loading" and main.sim.truck.ticks_left < 900 and int(told.forecast) >= 0 and int(told.forecast) < int(main.sim.truck.quota))
	run(1.0)
	main.choose_tool(&"molder")
	point(14, 0)
	await save("short")


func _shot_grow() -> void:
	main.start()
	await get_tree().process_frame
	obey(9)
	main.choose_tool(&"")
	for i in 5000:
		main.sim.step()
		for e in main.sim.take_events():
			main.hud.guide.on_events([e] as Array[Dictionary])
		if main.sim.truck.index == 1 and main.sim.truck.state == &"away":
			break
	main.hud.guide._lesson_done = true
	main.hud.guide._tips.clear()
	run(9.0)
	main.view.queue_free()
	main._show_view()
	main.sim.place(&"assembler", Vector2i(12, 5), 1)
	main.sim.remove_at(Vector2i(9, 3))
	main.sim.place(&"splitter", Vector2i(9, 3), 0)
	run(.5)
	await save("grow")


func _hold_phone() -> void:
	for it: FactorySim.Item in main.sim.items.values():
		if it.kind == FactorySim.Kind.PHONE:
			main.sim.grab(it.id)
			return


func _shot_desk() -> void:
	await jump(GOOD, truck_is(3, 900))
	_hold_phone()
	main.sim.hand_to_shelf()
	_hold_phone()
	main.advance(.05)
	main.hud.side.heard("여보세요, 거기 아직 있어요?")
	main.hud._said_left = 0.0
	run(.3)
	main._scenario = null
	await save("desk")


func _shot_card() -> void:
	await jump(ROUGH, func() -> bool: return main.sim.buildings.values().any(func(b: FactorySim.Building) -> bool: return b.taint >= 2))
	for b: FactorySim.Building in main.sim.buildings.values():
		if b.taint >= 2:
			main.selected = b.id
			point(b.cell.x + .5, b.cell.y + .5)
	run(.3)
	await save("card")


func _shot_filter() -> void:
	await jump(GOOD, truck_is(4, 600))
	for b: FactorySim.Building in main.sim.buildings.values():
		if b.type == &"filter":
			main.selected = b.id
	_hold_phone()
	main.sim.hand_to_shelf()
	run(.3)
	await save("filter")


## 이상한 말을 한 것을 집으라는 안내
func _shot_odd() -> void:
	main.start()
	await get_tree().process_frame
	obey(9)
	main.choose_tool(&"")
	var found := false
	for i in 9000:
		main.sim.step()
		for e in main.sim.take_events():
			main.hud.guide.on_events([e] as Array[Dictionary])
			found = found or (e.type == &"tested" and e.said)
		if found:
			break
	main.hud.guide._tips.clear()
	run(9.0)
	main.view.queue_free()
	main._show_view()
	main.hud.overlay.speak(Vector2i(18, 10), "아직 안 끊었어요", 4.0)
	run(.5)
	await save("odd")


func _shot_choice() -> void:
	await jump(GOOD, func() -> bool: return main.sim.pending_choice)
	main._scenario = null
	run(.4)
	await save("choice")


func _shot_door() -> void:
	await jump(GOOD, func() -> bool: return main.sim.back.held >= 3)
	run(.3)
	await save("door")


func _shot_menu() -> void:
	await jump(GOOD, truck_is(2, 600))
	main.hud.list_chapters = saves
	main.act(&"menu")
	await save("menu")


## 멈춤 메뉴에서 연 설정을 Esc로 닫고 다시 메뉴, 한 번 더 누르면 판으로.
func _shot_keys() -> void:
	main.start()
	await get_tree().process_frame
	main.act(&"menu")
	main.hud.open_page(&"settings")
	var seen: Array = [main.hud.settings.visible, main.hud.menu.visible]
	main.act(&"escape")
	seen.append_array([main.hud.settings.visible, main.hud.menu.visible and main.hud.menu.column.visible])
	main.act(&"escape")
	seen.append(main.hud.menu.visible)
	if seen != [true, true, false, true, false]:
		_fail("Esc 차례가 달라요 %s" % [seen])
	else:
		print("Esc 차례가 맞아요")


func _shot_freeze() -> void:
	await jump(ROUGH, func() -> bool: return main.sim.buildings.values().any(func(b: FactorySim.Building) -> bool: return b.taint >= 3))
	for b: FactorySim.Building in main.sim.buildings.values():
		if b.taint >= 3:
			main._on_tainted({"id": b.id})
	run(.6)
	await save("freeze")


func _shot_scene() -> void:
	await jump(GOOD, func() -> bool: return main.sim.truck.index == 8 and main.sim.truck.quota - main.sim.truck.loaded <= 1)
	run(8.0)
	main.hud.subtitle("윤 반장", "고생했어요. 불 끄고 올라와요.", 4.0)
	run(.4)
	await save("scene", true)


func _shot_ending() -> void:
	await jump(ROUGH, func() -> bool: return main.sim.truck.index == 8 and main.sim.truck.ticks_left < 40)
	main.hud._before = {2: {"loaded": 22, "quota": 24, "ticks": 3000}, 3: {"loaded": 32, "quota": 32, "ticks": 1900}}
	run(7.0)
	main.hud.list_chapters = saves
	main._finish_scene()
	await save("ending")


## 정상 납품 결과에서 야근을 눌러 시작하고, 구석의 조립기를 가리키는 안내까지 본다.
func _shot_clean() -> void:
	await jump(GOOD, func() -> bool: return main.sim.truck.index == 8 and main.sim.truck.quota - main.sim.truck.loaded <= 1)
	run(8.0)
	main.hud.list_chapters = saves
	main._finish_scene()
	await save("clean")
	main.hud.ending._over.pressed.emit()
	if not main.sim.is_overtime() or main.screen != Main.Screen.PLAY:
		_fail("야근 하기를 눌러도 야근이 시작되지 않아요")
		return
	run(2.6)
	await save("over_start", true)
	run(14.0)
	await save("over_corner")


func _shot_over() -> void:
	await open_over("over12")
	run(2.0)
	await save("over")


## 야근의 트럭 판은 한 줄이 더 길다. 명판과 책상이 그 밑에 와야 한다.
func _shot_over_card() -> void:
	await open_over("over12")
	for b: FactorySim.Building in main.sim.buildings.values():
		if b.type == &"assembler" and b.taint >= 3:
			main.selected = b.id
	run(.3)
	await save("over_card")


func _shot_over_desk() -> void:
	await open_over("over12")
	_hold_phone()
	main.sim.hand_to_shelf()
	_hold_phone()
	main.advance(.05)
	main.hud.side.heard("여보세요, 거기 아직 있어요?")
	run(.3)
	await save("over_desk")


## 열일곱 번째 트럭(136대)까지 간 결과. 열다섯 층보다 높은 동이 섞여도 글과 안 겹쳐야 한다.
func _shot_over_tall() -> void:
	await open_over("over13")
	var sim := main.sim
	main._trucks.resize(sim.night_trucks())
	sim.houses.resize(sim.shift_start())
	for index in range(sim.night_trucks(), 17):
		var quota: int = sim.truck_spec(index).quota
		main._trucks.append({"index": index, "loaded": quota - 2, "quota": quota, "ticks": 3000})
		for i in quota:
			sim.houses.append(FactorySim.HOUSE_WEIRD if i % 23 == 5 else FactorySim.HOUSE_EMPTY if i >= quota - 2 else FactorySim.HOUSE_OK)
	sim.truck.index = 16
	main.hud.show_result(&"over_short", sim, main._trucks)
	await save("over_tall")


## 실린 인터폰을 따라가면 트럭이 떠난 뒤 이웃 단지를 비춘다.
func _shot_over_home() -> void:
	await open_over("over12")
	main.clock.frozen_once = true
	while main.sim.truck.quota - main.sim.truck.loaded > 2:
		main.sim.step()
		main.watch.after_tick()
	main.advance(0.0)
	for i in 120:  # 이상한 집을 덜어 그 트럭에서 안 끝나게 한다
		main.sim.houses[360 + i] = FactorySim.HOUSE_OK
	main.follow.stage = main.follow.Stage.TRUCK
	main.follow.view = main.view
	main.follow.house = 360 + 168 + 40
	main.follow._truck = main.sim.truck.index
	main.view.rig.follow(func() -> Vector3: return main.view.room.truck.position)
	for i in 200:
		run_scene(.1)
		if main.follow.stage == main.follow.Stage.HOME:
			break
	run_scene(2.4)
	await save("over_home")
	# 나머지 동도 앞 동에 가리지 않는지 한 장씩
	for nth in 6:
		main.follow.stage = main.follow.Stage.TRUCK
		main.follow.house = 400
		main.follow._truck = main.sim.night_trucks() + nth
		main.follow._go_home()
		run_scene(2.4, 10.0)
		await save("over_home%d" % (nth + 1))


func _shot_over_weird() -> void:
	await open_over("over12")
	let_end()
	run_scene(3.2)
	await save("over_scene_weird")
	run_scene(4.4)
	await save("over_scene_weird2")
	main.hud.records._over["normal"] = {"loaded": 210, "truck": 11}
	run_scene(3.4)
	await save("over_weird")


func _shot_over_empty() -> void:
	await open_over("over13")
	main.clock.frozen_once = true  # 물든 기계를 비추느라 카메라가 다가가지 않게
	main.sim.remove_at(Vector2i(18, 3))  # 구석의 조립기를 끊는다
	for i in 30:  # 빈집이 먼저 차게 이상한 집을 조금 덜어 놓는다
		main.sim.houses[main.sim.houses.find(FactorySim.HOUSE_WEIRD, 360)] = FactorySim.HOUSE_OK
	run(30.0)
	await save("over_short")
	let_end()
	run_scene(3.4)
	await save("over_scene_empty")
	main.hud.records._over["normal"] = {"loaded": 512, "truck": 14}
	run_scene(4.0)
	await save("over_empty")


## 저장점 목록의 맨 끝에 야근이 있다.
func _shot_over_points() -> void:
	_title(true)
	main.hud.records._over["normal"] = {"loaded": 323, "truck": 13}
	main.hud.open_page(&"chapters")
	await save("over_points")
