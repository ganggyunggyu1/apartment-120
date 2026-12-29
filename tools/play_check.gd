extends SceneTree
## 진짜 마우스, 트랙패드, 자판 이벤트를 넣어 게임을 해 보는 검사. 창 없이 돈다. 실패가 있으면 종료 코드 1.
## Godot --headless --path . --script tools/play_check.gd -- --group=belts
##
## 묶음: first(첫 줄을 손으로 이어 1번 트럭까지) guide(안내만 따라 하기) belts(벨트 끌기) tunnel(지하 벨트) place(놓기, 바꿔 끼우기, 같은 도구)
##       plan(자리 잡기) move(옮기기) box(여러 개 고르기) copy(복사와 붙이기) undo(되돌리기와 다시 하기) desk(집기와 가르치기)
##       camera(화면 옮기기와 돌리기) hide(글자 숨기기, Esc, 메뉴) follow(물건 따라가기) save(저장과 깨진 파일) settings(설정)
##       speed(빠르기) again(판을 거듭해도 새지 않는지)
##       over1 over2(정상 납품 뒤의 야근. 시작해서 첫 트럭을 보내고, 껐다 켜서 끝까지 가고, 다시 한다)
##       good1 good2 good3 / avg1 avg2 avg3 / idle1 idle2 idle3(잘하는 판, 보통 판, 내버려 둔 판을 처음부터 결말까지 마우스와 자판으로)
## 묶음 하나는 60초 안에 끝난다. 한 판은 셋으로, 야근은 둘로 나눠 저장 파일로 이어 한다. 1부터 차례로 돌린다. 따로 켜서 돌리면 껐다 켜고 이어 하는 것이 된다.

const LEFT := MOUSE_BUTTON_LEFT
const RIGHT := MOUSE_BUTTON_RIGHT
const MIDDLE := MOUSE_BUTTON_MIDDLE
const E := 0
const S := 1
const W := 2
const N := 3
const SHIFT := KEY_MASK_SHIFT
const CMD := KEY_MASK_CMD_OR_CTRL
const ALT := KEY_MASK_ALT
const NIGHT := "res://tools/scenarios/night_good.json"
const SAVE := "user://check_play"
const OVER_SAVE := "user://check_over"
const NIGHT_SAVE := "user://check_night_"
## 끝까지 손으로 해 보는 판. 기록, 트럭마다 실은 대수, [이상한 집, 빈집], 결말
const NIGHTS := {
	"good": ["night_good", [8, 16, 24, 32, 40, 48, 56, 64, 72], [1, 0], &"clean"],
	"avg": ["night_avg", [8, 16, 24, 32, 40, 48, 56, 62, 61], [1, 13], &"clean"],
	"idle": ["night_neglect", [8, 16, 24, 32, 40, 48, 50, 50, 50], [238, 42], &"tainted"],
}
const GROUPS := ["first", "guide", "belts", "tunnel", "place", "plan", "move", "box", "copy", "undo", "desk", "camera", "hide",
	"follow", "save", "settings", "speed", "over1", "over2", "again",
	"good1", "good2", "good3", "avg1", "avg2", "avg3", "idle1", "idle2", "idle3"]
const NUMBERS: Array[Key] = [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9]


class ErrorCatcher:
	extends Logger
	var errors: Array[String] = []
	var expected: Array[String] = []   ## 일부러 내는 오류에 들어 있는 글자

	func _log_error(_function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		if error_type != ERROR_TYPE_WARNING and not expected.any(func(part: String) -> bool: return part in code + rationale):
			errors.append("%s:%d %s %s" % [file, line, code, rationale])


var main: Main
var at := Vector2.ZERO
var held := 0
var mods := 0                 ## 누르고 있는 Shift, Cmd(Ctrl), Alt
var checks := 0
var fails: Array[String] = []
var catcher := ErrorCatcher.new()
var sim: FactorySim:
	get: return main.sim


func _initialize() -> void:
	OS.add_logger(catcher)
	_go()


func _go() -> void:
	await process_frame
	root.size = Vector2i(1600, 900)  # headless 창은 첫 장이 지나야 크기가 바뀐다.
	var groups: Array = GROUPS
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--group="):
			groups = arg.trim_prefix("--group=").split(",")
	for group: String in groups:
		if not has_method("_group_" + group):
			fails.append("모르는 묶음: " + group)
			continue
		var before := fails.size()
		var start := Time.get_ticks_msec()
		main = load("res://main.tscn").instantiate()
		root.add_child(main)
		main.set_process(false)
		main.audio.set_process(false)
		held = 0
		mods = 0
		await process_frame
		await call("_group_" + group)
		main.audio.hush()
		for i in 3:  # 오래 붙잡고 있던 시간이 타이머에 한꺼번에 들어가지 않게 몇 장 넘긴다.
			await process_frame
		await create_timer(.15).timeout  # 소리 자원이 풀릴 틈
		main.queue_free()
		await process_frame
		print("%s %s (%dms)" % ["통과" if fails.size() == before else "실패", group, Time.get_ticks_msec() - start])
	fails.append_array(catcher.errors)
	for fail in fails.slice(0, 40):
		print("    - ", fail)
	print("확인 %d개, 실패 %d개" % [checks, fails.size()])
	quit(1 if not fails.is_empty() or checks == 0 else 0)


func ok(condition: bool, what: String) -> bool:
	checks += 1
	if not condition:
		fails.append(what)
	return condition


func eq(got: Variant, want: Variant, what: String) -> bool:
	return ok(got == want, "%s: %s여야 하는데 %s" % [what, want, got])


# ---------------------------------------------------------------- 손

func send(event: InputEvent) -> void:
	if event is InputEventWithModifiers:
		event.shift_pressed = mods & SHIFT != 0
		event.alt_pressed = mods & ALT != 0
		if mods & CMD != 0:
			if OS.get_name() == "macOS":
				event.meta_pressed = true
			else:
				event.ctrl_pressed = true
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func move(to: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = root.get_final_transform() * to
	e.global_position = e.position
	e.relative = root.get_final_transform().basis_xform(to - at)
	e.button_mask = held
	at = to
	send(e)


func press(button: MouseButton, down := true, factor := 1.0) -> void:
	var bit := 1 << (button - 1)
	held = held | bit if down else held & ~bit
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = down
	e.factor = factor
	e.position = root.get_final_transform() * at
	e.global_position = e.position
	e.button_mask = held
	send(e)


func click(to: Vector2, button := LEFT) -> void:
	move(to)
	frame()
	press(button)
	frame()
	press(button, false)
	frame()


func key(code: Key, down := true) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.pressed = down
	send(e)


func tap(code: Key, with := 0) -> void:
	mods = with
	key(code)
	frame()
	key(code, false)
	mods = 0
	frame()


## 글자판은 다음 장에서야 자리를 다시 잡으니 한 장 기다렸다 누른다.
func click_on(control: Control) -> void:
	await process_frame
	ok(control.is_visible_in_tree(), "누르려는 단추가 안 보여요: %s" % control)
	click(control.get_global_rect().get_center())


func frame(count := 1, delta := 1.0 / 60.0) -> void:
	for i in count:
		if main.view != null:
			main.view.set_process(false)  # 카메라도 검사 시간으로 움직인다.
			main.view.advance(delta)
			main.audio._advance(delta)
		main.advance(delta)


## 칸 중심의 화면 위치. 소수도 된다.
func spot(x: float, y: float) -> Vector2:
	return main.hud.overlay.global_position + main.hud.overlay.spot(Vector2(x, y))


## 벨트 위에 얹힌 물건이 화면에서 보이는 자리
func spot_of(it: FactorySim.Item) -> Vector2:
	var tr: Object = main.view.items.tracks[it.id]
	return main.hud.world.to_outside(main.view.camera.unproject_position(tr.shown + Vector3(0, .07, 0)))


## 다른 물건이 앞을 가렸으면 그 물건이 보이는 데를 찾아 가리킨다. 사람도 그렇게 누른다.
func open_spot(it: FactorySim.Item) -> Vector2:
	var middle := spot_of(it)
	for far: float in [0.0, 6.0, 10.0, 14.0]:
		for way in 8:
			var p := middle + Vector2.from_angle(way * TAU / 8.0) * far
			if main.view.item_at(main.hud.world.to_inside(p)) == it.id:
				return p
	return middle


## 점들을 이어 끈다. steps는 한 구간에 들어가는 마우스 이벤트 수. 적을수록 빠르게 끈 것이다.
func drag(points: Array, steps := 3, button := LEFT, let_go := true, with := 0) -> void:
	move(spot(points[0][0], points[0][1]))
	frame()
	mods = with
	press(button)
	for i in range(1, points.size()):
		var from := spot(points[i - 1][0], points[i - 1][1])
		var to := spot(points[i][0], points[i][1])
		for k in steps:
			move(from.lerp(to, float(k + 1) / steps))
			frame()
	if let_go:
		press(button, false)
		mods = 0
		frame()


func let_go(button := LEFT) -> void:
	press(button, false)
	mods = 0
	frame()


# ---------------------------------------------------------------- 보기

func dirs_at(cells: Array) -> Array:
	return cells.map(func(c: Array) -> int:
		var b := sim.building_at(Vector2i(c[0], c[1]))
		return b.dir if b != null and b.type == &"belt" else -1)


func type_at(x: int, y: int) -> StringName:
	var b := sim.building_at(Vector2i(x, y))
	return b.type if b != null else &""


func b_at(x: int, y: int) -> FactorySim.Building:
	return sim.building_at(Vector2i(x, y))


## 바닥의 모양. 번호와 물건은 빼고 놓인 것과 잡아 둔 자리만
func shape() -> Array:
	var out: Array = []
	for b: FactorySim.Building in sim.buildings.values():
		out.append([String(b.type), b.cell.x, b.cell.y, b.dir, b.reach, b.flipped, b.taught, b.taint])
	for p: Dictionary in sim.plans:
		out.append(["자리 " + p.type, p.cell.x, p.cell.y, p.dir, 0, false, 0, 0])
	out.sort()
	return out


## 마우스 옆에 뜬 말
func said() -> String:
	return main.hud.overlay.pointer_text


## 마우스 옆이든 아래쪽 한 줄이든 방금 알린 말
func told() -> String:
	return said() + main.hud._notice


## 미리보기 [[종류, 칸, 방향, 길이]]
func ghost() -> Array:
	return main._ghost.map(func(g: Dictionary) -> Array: return [String(g.type), g.cell.x, g.cell.y, g.dir, g.reach])


func ghost_ok() -> bool:
	return not main._ghost.is_empty() and main._ghost.all(func(g: Dictionary) -> bool: return g.ok)


func wait_until(done: Callable, seconds: float, delta := .05) -> bool:
	var left := seconds
	while left > 0.0 and not done.call():
		frame(1, delta)
		left -= delta
	return done.call()


func begin(easy := false) -> void:
	main.act(&"start", easy)
	eq(main.screen, Main.Screen.PLAY, "놀이 화면")
	await process_frame
	frame(2)


## 검사할 만큼 기계를 넣어 준다.
func give(type: StringName, count := 1, taint := 0) -> void:
	for i in count:
		sim._stock_add(type, taint, 0)


func pick(type: StringName) -> void:
	if main.tool != type:
		tap(NUMBERS[Main.TOOLS.find(type)])
	eq(main.tool, type, "숫자키로 고른다")


func bare() -> void:
	main.hud.guide.done = true  # 안내가 가리키는 자리로 끌려가지 않게 한다.
	if main.tool != &"":
		tap(KEY_ESCAPE)
	eq(main.tool, &"", "빈손")


# ---------------------------------------------------------------- 묶음: 짓기

## 재설계 3-2의 여섯 걸음. 벨트는 끌고 기계는 눌러 놓는다. 1번 트럭이 3분 안에 떠나야 한다.
func _group_first() -> void:
	await begin()
	eq(main.tool, &"belt", "처음에는 벨트를 들고 있다")
	main.hud.guide.done = true  # 안내가 가리키는 자리로 끌려가지 않게 한다. 안내를 따르는 것은 guide 묶음이 본다.
	drag([[0, 3], [6, 3]], 2)
	eq(dirs_at([[1, 3], [5, 3]]), [E, E], "알갱이 줄")
	pick(&"winder")
	click(spot(6.5, 7.5))
	eq(type_at(6, 7), &"winder", "권선기")
	pick(&"belt")
	drag([[0, 8], [6, 8]], 2)
	pick(&"assembler")
	move(spot(9.5, 5.5))
	frame()
	while main._ghost[0].dir != S:
		tap(KEY_R)
	click(spot(9.5, 5.5))
	eq([type_at(9, 5), b_at(9, 5).dir], [&"assembler", S], "조립기")
	pick(&"belt")
	drag([[7, 3], [9, 3], [9, 5]], 3)
	eq(dirs_at([[8, 3], [9, 3], [9, 4]]), [E, S, S], "케이스가 꺾여 들어간다")
	drag([[7, 8], [10, 8], [10, 6]], 3)
	eq(dirs_at([[8, 8], [9, 8], [10, 8], [10, 7]]), [E, E, N, N], "스피커가 돌아 들어간다")
	pick(&"tester")
	click(spot(18, 10))
	eq(type_at(18, 10), &"tester", "시험대")
	pick(&"belt")
	drag([[9, 6], [9, 10], [18, 10]], 4)  # 스피커 줄을 가로지르니 저절로 지하로 간다.
	eq([type_at(9, 7), b_at(9, 7).reach if b_at(9, 7) != null else 0], [&"tunnel", 2], "저절로 지하 벨트")
	eq(dirs_at([[8, 8], [9, 8], [10, 8]]), [E, E, N], "가로지른 줄은 그대로다")
	eq(dirs_at([[9, 10], [17, 10]]), [E, E], "시험대까지")
	drag([[18, 10], [19, 10], [19, 5]], 3)
	eq(dirs_at([[19, 10], [19, 6]]), [N, N], "출하구까지")
	var worked := sim.tick
	main._speed = 3.0
	ok(wait_until(func() -> bool: return sim.truck.state != &"loading", 200.0, .1), "1번 트럭이 떠난다")
	ok(sim.tick < 3600, "3분 안에 떠난다: %.0f초(잇는 데 %.0f초)" % [sim.tick / 20.0, worked / 20.0])
	eq(main._trucks.size(), 1, "트럭 기록 한 줄")
	eq(main._trucks[0].loaded, 8, "여덟 대")
	ok(sim.ledger().ok, "개수 합")


## 화면에 나온 안내(글, 테두리, 점)만 따라 첫 인터폰을 싣는다.
func _group_guide() -> void:
	await begin()
	var steps := 0
	while steps < 30 and obey():
		steps += 1
	ok(steps >= 5, "안내를 %d번 따랐다" % steps)
	main._speed = 3.0
	ok(wait_until(func() -> bool: return int(sim.truck.loaded) > 0, 120.0, .1), "안내만 따라도 첫 인터폰이 실린다: 마지막 안내 '%s'" % main.hud.guide.text)


## 안내가 지금 시키는 것 하나를 마우스로 한다. 시키는 게 없으면 false.
func obey() -> bool:
	frame(15)
	var guide: RefCounted = main.hud.guide
	if guide.tool == &"" or guide.marks.is_empty():
		return false
	var tool: StringName = guide.tool
	var line: String = guide.text
	var marks: Array = guide.marks.duplicate()
	var route: Array = guide.route.duplicate()
	pick(tool)
	if tool != &"belt":
		var extent: Vector2i = marks[0].size
		click(spot(marks[0].cell.x + (extent.x - 1) * .5, marks[0].cell.y + (extent.y - 1) * .5))
		eq(type_at(marks[0].cell.x, marks[0].cell.y), tool, "안내대로 놓인다: " + line)
	else:
		if not ok(not route.is_empty(), "이을 길이 보인다: " + line):
			return false
		var points := route.map(func(c: Vector2i) -> Array: return [c.x, c.y])
		if marks.size() > 1 and type_at(marks[1].cell.x, marks[1].cell.y) != &"":  # 목표 기계가 놓여 있으면 그 안까지 끌고 들어간다.
			for d: Vector2i in FactorySim.DIRS:
				if Rect2i(marks[1].cell, marks[1].size).has_point(route[-1] + d):
					points.append([route[-1].x + d.x, route[-1].y + d.y])
					break
		if points.size() == 1:
			points.append([points[0][0], points[0][1]])
		drag(points, 1)
	frame(15)
	return ok(guide.text != line or guide.route != route, "하고 나면 다음 말로 넘어간다: " + line)


func _group_belts() -> void:
	await begin()
	main.hud.guide.done = true
	# 한 번에 뛰어도 사이가 채워지고, 미리보기가 그 장에 따라온다.
	drag([[3, 6], [11, 6]], 1, LEFT, false)
	eq(main._ghost.size(), 9, "마우스가 한 번에 여덟 칸을 뛰어도 미리보기는 아홉 칸")
	move(spot(5, 6))
	frame()
	eq(main._ghost.size(), 3, "되짚으면 그 장에 줄어든다")
	move(spot(11, 6))
	let_go()
	eq(dirs_at([[3, 6], [7, 6], [11, 6], [12, 6]]), [E, E, E, -1], "아홉 칸")
	tap(KEY_Z)
	eq(dirs_at([[3, 6], [11, 6]]), [-1, -1], "되돌리기 한 번에 다 없어진다")
	tap(KEY_Z, SHIFT | CMD)
	eq(dirs_at([[3, 6], [11, 6]]), [E, E], "다시 하기 한 번에 다 돌아온다")

	# 가로지르면 저절로 지하. 처음 한 번은 왜 그런지 말한다.
	drag([[7, 4], [7, 8]], 4, LEFT, false)
	eq(ghost(), [["belt", 7, 4, S, 0], ["tunnel", 7, 5, S, 2], ["belt", 7, 8, S, 0]], "입구와 출구가 미리 보인다")
	ok(ghost_ok() and said().contains("저절로 밑으로"), "처음 한 번 말한다: " + said())
	let_go()
	eq([type_at(7, 5), type_at(7, 7), b_at(7, 5).reach], [&"tunnel", &"tunnel", 2], "지하 벨트")
	eq(dirs_at([[7, 4], [7, 6], [7, 8]]), [S, E, S], "가로지른 줄은 안 꺾인다")
	tap(KEY_Z)
	eq([type_at(7, 4), type_at(7, 5), type_at(7, 8)], [&"", &"", &""], "지하까지 한 번에 되돌린다")
	drag([[9, 4], [9, 8]], 4, LEFT, false)
	eq(said(), "", "두 번째부터는 말하지 않는다")
	# 끌던 것만 그만두는 세 길
	press(RIGHT)
	press(RIGHT, false)
	let_go()
	eq(type_at(9, 4), &"", "오른쪽 단추로 그만둔다")
	eq(dirs_at([[9, 6]]), [E], "그만둘 때 밑의 벨트를 치우지 않는다")
	for cancel: Key in [KEY_ESCAPE, KEY_Z]:
		drag([[9, 1], [9, 4]], 3, LEFT, false)
		tap(cancel)
		eq(main._ghost.size() <= 1 and main.tool == &"belt", true, "끌기만 그만두고 벨트는 들고 있다")
		let_go()
		eq([type_at(9, 1), type_at(9, 4)], [&"", &""], "놓이지 않는다")
	eq(dirs_at([[3, 6]]), [E], "끌다가 누른 Z는 앞의 일을 되돌리지 않는다")

	# 다섯 줄은 못 건넌다. 있던 줄은 그대로 두고 까닭을 말한다.
	for y: int in [5, 7, 8, 9]:
		drag([[3, y], [11, y]], 2)
	var before := shape()
	drag([[6, 3], [6, 11]], 8, LEFT, false)
	ok(said().contains("네 칸까지"), "까닭이 그 자리에서 보인다: " + said())
	let_go()
	ok(said().contains("네 칸까지"), "놓은 뒤에도 잠깐 남는다")
	eq(shape().filter(func(row: Array) -> bool: return row[2] >= 5), before.filter(func(row: Array) -> bool: return row[2] >= 5), "있던 다섯 줄은 그대로다")
	wait_until(func() -> bool: return said() == "", 3.0)
	eq(said(), "", "까닭은 저절로 사라진다")
	# 네 줄은 한 번에 건넌다.
	drag([[11, 9], [3, 9]], 2, RIGHT)
	eq(type_at(5, 9), &"", "오른쪽으로 끌어 한 줄을 치운다")
	drag([[10, 3], [10, 11]], 8)
	eq([type_at(10, 4), b_at(10, 4).reach if b_at(10, 4) != null else 0], [&"tunnel", 5], "네 줄은 한 번에")

	# 기계 밑은 Shift를 눌러야 지난다. 끄는 중에 눌러도 된다.
	give(&"winder", 2)
	pick(&"winder")
	click(spot(15.5, 6.5))
	pick(&"belt")
	drag([[13, 6], [18, 6]], 5, LEFT, false)
	ok(said().contains("Shift"), "기계를 지나려 하면 Shift를 알려 준다: " + said())
	mods = SHIFT
	key(KEY_SHIFT)
	frame()
	ok(ghost().any(func(g: Array) -> bool: return g[0] == "tunnel" and g[4] == 3), "Shift를 누르는 순간 지하로 바뀐다: %s" % [ghost()])
	let_go()
	key(KEY_SHIFT, false)
	eq([type_at(14, 6), type_at(17, 6), type_at(15, 6)], [&"tunnel", &"tunnel", &"winder"], "기계 밑으로 지난다")

	# 나오자마자 꺾으면 나온 데까지만 놓고 까닭을 말한다. 거기서 곧게 이어 끌면 된다.
	drag([[19, 9], [16, 9]], 3)
	drag([[17, 11], [17, 10], [17, 8], [18, 8]], 2)
	ok(said().contains("한 칸은 직진"), "까닭: " + said())
	eq([b_at(17, 10).reach if b_at(17, 10) != null else 0, type_at(18, 8)], [2, &""], "나온 데까지 놓인다")
	tap(KEY_Z)
	tap(KEY_Z)

	# Shift를 누르면 마주 오는 벨트 밑으로도 지난다. 안 누르면 그 벨트를 돌린다.
	drag([[18, 1], [16, 1]], 2)
	drag([[15, 1], [19, 1]], 4, LEFT, false, SHIFT)
	eq(ghost(), [["tunnel", 15, 1, E, 4]], "마주 오는 세 칸 밑으로 지난다")
	press(RIGHT)
	press(RIGHT, false)
	let_go()
	tap(KEY_Z)

	# 나오는 구멍을 보면 말해 준다.
	drag([[17, 9], [17, 7]], 2)
	ok(said().contains("출구예요"), "막힌 구멍으로 들어가면 말한다: " + said())

	# 끄는 동안 자판으로 화면을 옮겨도 마우스 자리까지 이어진다.
	drag([[2, 0], [4, 0]], 2, LEFT, false)
	var had := main._belt.cells.size()
	key(KEY_D)
	frame(40)
	key(KEY_D, false)
	frame(30)
	ok(main._belt.cells.size() > had, "화면을 옮기면 끌던 벨트도 따라 길어진다: %d에서 %d" % [had, main._belt.cells.size()])
	let_go()
	ok(sim.ledger().ok, "개수 합")


func _group_tunnel() -> void:
	await begin()
	main.hud.guide.done = true
	pick(&"tunnel")
	move(spot(4, 6))
	frame()
	eq(ghost(), [["tunnel", 4, 6, E, 3]], "누르기 전에도 입구와 출구가 보인다")
	drag([[4, 6], [8, 6.3]], 3)
	eq([b_at(4, 6).reach, b_at(4, 6).dir], [4, E], "끈 만큼 건너간다")
	drag([[4, 8], [13, 8]], 4, LEFT, false)
	ok(said().contains("네 칸까지") and ghost()[0][4] == 5, "더 끌면 끝에서 멈추고 까닭을 말한다: " + said())
	let_go()
	eq(b_at(4, 8).reach, 5, "다섯 칸으로 놓인다")
	click(spot(12, 3))
	eq(b_at(12, 3).reach, 3, "끌지 않으면 세 칸")
	drag([[14, 9], [14, 6]], 3)
	eq([b_at(14, 9).reach, b_at(14, 9).dir], [3, N], "위로도 끈다")
	# 벨트 위에 놓으면 그 칸만 바뀌고, 되돌리면 벨트가 돌아온다.
	pick(&"belt")
	drag([[2, 1], [10, 1]], 2)
	pick(&"tunnel")
	drag([[4, 1], [7, 1]], 3)
	eq([type_at(4, 1), type_at(7, 1), type_at(5, 1)], [&"tunnel", &"tunnel", &"belt"], "입구와 출구만 바뀐다")
	tap(KEY_Z)
	eq(dirs_at([[4, 1], [7, 1]]), [E, E], "되돌리면 벨트가 돌아온다")
	# 나오는 쪽이 막히면 안 놓인다.
	move(spot(5, 2))
	var before := shape()
	drag([[4, 2], [6, 2]], 2)
	eq(shape(), before, "기계가 있으면 안 놓인다")
	ok(said().contains("다른 게"), "까닭: " + said())
	tap(KEY_ESCAPE)
	click(spot(4, 6), RIGHT)
	eq(type_at(8, 6), &"", "입구를 치우면 출구도 없어진다")
	ok(sim.ledger().ok, "개수 합")


func _group_place() -> void:
	await begin()
	main.hud.guide.done = true
	give(&"tester", 1)
	pick(&"winder")
	move(spot(19, 11))
	frame()
	eq(ghost()[0].slice(1, 3), [18, 10], "벽 가까이에서는 안쪽으로 붙는다")
	ok(not ghost_ok() and said().contains("다른 게"), "뒷문 위에는 못 놓는다: " + said())
	click(spot(6.5, 2.5))
	eq((sim.inventory[&"winder"] as Array).size(), 1, "사출기 위에는 안 놓인다")
	move(spot(12.5, 5.5))
	frame()
	var way: int = main._ghost[0].dir
	tap(KEY_R)
	eq(main._ghost[0].dir, (way + 1) & 3, "R은 보이던 쪽에서 돈다")
	tap(KEY_R, SHIFT)
	eq(main._ghost[0].dir, way, "Shift+R은 거꾸로")
	tap(KEY_R)
	click(spot(12.5, 5.5))
	eq([type_at(12, 5), b_at(12, 5).dir], [&"winder", (way + 1) & 3], "보이는 대로 놓인다")
	eq(main.tool, &"", "마지막 한 대를 놓으면 도구를 내려놓는다")

	# 장치는 벨트 위에 바로. 방향은 벨트를 따른다.
	pick(&"belt")
	drag([[2, 9], [10, 9]], 2)
	pick(&"tester")
	click(spot(5, 9))
	eq([type_at(5, 9), b_at(5, 9).dir], [&"tester", E], "벨트 위에 바로 놓인다")
	tap(KEY_Z)
	eq(dirs_at([[5, 9]]), [E], "되돌리면 벨트가 돌아온다")

	# 물든 기계 위에 새 기계를 대면 바꿔 끼운다.
	b_at(12, 5).taint = 3
	give(&"winder", 1)
	pick(&"winder")
	move(spot(13, 6))
	frame()
	ok(ghost_ok() and said().contains("바꿔요"), "바꿔 끼운다고 알린다: " + said())
	click(spot(13, 6))
	eq([b_at(12, 5).taint, b_at(12, 5).dir], [0, (way + 1) & 3], "그 자리, 그 방향에 새 기계")
	eq(sim.inventory[&"winder"], [3], "물든 것은 보관함으로")
	tap(KEY_Z)
	eq(b_at(12, 5).taint, 3, "한 번에 되돌린다")

	# Q는 가리킨 것과 같은 도구를 같은 방향으로.
	bare()
	move(spot(12.5, 5.5))
	tap(KEY_Q)
	eq([main.tool, main.dir], [&"winder", (way + 1) & 3], "같은 도구, 같은 방향")
	move(spot(16, 2))
	tap(KEY_Q)
	eq(main.tool, &"", "빈 바닥이면 내려놓는다")
	sim.place(&"tunnel", Vector2i(2, 11), E, 5)
	move(spot(2, 11))
	tap(KEY_Q)
	move(spot(10, 11))
	frame()
	eq(ghost(), [["tunnel", 10, 11, E, 5]], "지하 벨트는 길이도 같다")
	# 도구 칸을 눌러도 되고, 또 누르면 내려놓는다.
	await click_on(main.hud.tools.slots[&"splitter"])
	eq(main.tool, &"splitter", "도구 칸")
	await click_on(main.hud.tools.slots[&"splitter"])
	eq(main.tool, &"", "또 누르면 내려놓는다")
	# 치우기: X를 누른 채 움직이면 이어서, 기계는 하나만.
	move(spot(2, 9))
	key(KEY_X)
	move(spot(6, 9))
	frame()
	key(KEY_X, false)
	move(spot(9, 9))
	frame()
	eq(dirs_at([[2, 9], [6, 9], [7, 9]]), [-1, -1, E], "X를 누른 채 지나간 데만 치운다")
	tap(KEY_Z)
	eq(dirs_at([[2, 9], [6, 9]]), [E, E], "한 번에 되돌린다")
	drag([[7, 9], [7, 2]], 6, RIGHT)
	eq([type_at(7, 9), type_at(7, 2)], [&"", &"molder"], "끌다가 기계를 지나도 기계는 안 치운다")
	ok(sim.ledger().ok, "개수 합")


func _group_plan() -> void:
	await begin()
	main.hud.guide.done = true
	give(&"assembler", 0)
	sim.inventory[&"assembler"] = []
	tap(KEY_6)
	eq(main.tool, &"assembler", "없는 기계도 든다")
	move(spot(10.5, 5.5))
	frame()
	ok(ghost_ok() and said().contains("자리만"), "자리만 잡힌다고 미리 말한다: " + said())
	click(spot(10.5, 5.5))
	eq(sim.plans.size(), 1, "자리 하나")
	eq(type_at(10, 5), &"", "기계는 아직 없다")
	ok(main.hud._notice.contains("조립기가 오면"), "말: " + main.hud._notice)
	click(spot(11.5, 6.5))
	eq(sim.plans.size(), 1, "겹쳐 잡지 않는다")
	ok(said().contains("이미"), "까닭: " + said())
	click(spot(14.5, 5.5))
	eq(sim.plans.size(), 2, "이어서 또 잡는다")
	tap(KEY_Z)
	eq(sim.plans.size(), 1, "되돌리면 없어진다")
	tap(KEY_Z, SHIFT | CMD)
	eq(sim.plans.size(), 2, "다시 하면 돌아온다")
	# 자리를 끌어 옮기고, Q로 같은 도구를 들고, X로 지운다.
	bare()
	drag([[14.5, 5.5], [14.5, 8.5]], 3)
	ok(not sim.plan_at(Vector2i(14, 8)).is_empty() and sim.plan_at(Vector2i(14, 5)).is_empty(), "자리도 끌어 옮긴다: %s" % [sim.plans])
	move(spot(14, 8))
	tap(KEY_Q)
	eq(main.tool, &"assembler", "자리에서 Q")
	tap(KEY_ESCAPE)
	move(spot(15, 9))
	tap(KEY_X)
	eq(sim.plans.size(), 1, "X로 자리를 지운다")
	# 한 대가 오면 저절로 놓이고, 손놀림 기록은 그대로 쓸 수 있다.
	sim._stock_add(&"assembler", 0, 0)
	if sim.plans.size() > 0:
		sim._fill_plans()
	frame(2)
	eq([type_at(10, 5), sim.plans.size()], [&"assembler", 0], "기계가 오면 그 자리에 놓인다")
	# 자리 위에 벨트를 놓으면 자리가 없어진다.
	tap(KEY_6)
	click(spot(14.5, 2.5))
	eq(sim.plans.size(), 1, "또 자리")
	pick(&"belt")
	drag([[13, 2], [17, 2]], 2)
	frame(2)
	eq(sim.plans.size(), 0, "다른 것을 놓으면 없어진다")
	ok(sim.ledger().ok, "개수 합")


func _group_move() -> void:
	await begin()
	bare()
	b_at(6, 2).taint = 2
	drag([[6.5, 2.5], [10.5, 5.5]], 4, LEFT, false)
	eq(ghost(), [["molder", 10, 5, E, 0]], "옮길 자리가 따라온다")
	eq(type_at(6, 2), &"molder", "놓기 전에는 그대로 돌아간다")
	let_go()
	eq([type_at(6, 2), type_at(10, 5), b_at(10, 5).taint], [&"", &"molder", 2], "눈금을 지니고 간다")
	eq(main.selected, -1, "옮기고 나서 카드가 안 뜬다")
	tap(KEY_Z)
	eq([type_at(6, 2), b_at(6, 2).taint], [&"molder", 2], "한 번에 되돌린다")
	tap(KEY_Z, SHIFT | CMD)
	eq(type_at(10, 5), &"molder", "다시 한다")
	# 돌리면서 옮긴다. 한 손놀림이다.
	drag([[10.5, 5.5], [13.5, 8.5]], 3, LEFT, false)
	tap(KEY_R)
	eq(ghost()[0][3], S, "옮기는 중에 R")
	let_go()
	eq([type_at(13, 8), b_at(13, 8).dir], [&"molder", S], "돌아간 채 놓인다")
	tap(KEY_Z)
	eq([type_at(10, 5), b_at(10, 5).dir], [&"molder", E], "자리와 방향이 함께 돌아온다")
	# 바닥 밖으로 끌면 벽에 붙는다.
	drag([[10.5, 5.5], [10.5, -3]], 3)
	eq(type_at(10, 0), &"molder", "벽에 붙는다")
	# 막힌 자리
	pick(&"winder")
	click(spot(14.5, 4.5))
	bare()
	drag([[10.5, .5], [13.5, 3.5]], 3, LEFT, false)
	ok(not ghost_ok() and said().contains("다른 게"), "까닭이 그 자리에서 보인다: " + said())
	let_go()
	eq([type_at(10, 0), type_at(14, 4)], [&"molder", &"winder"], "막히면 제자리")
	# 끌다가 그만두기
	drag([[10.5, .5], [10.5, 6.5]], 3, LEFT, false)
	tap(KEY_ESCAPE)
	let_go()
	eq(type_at(10, 0), &"molder", "Esc로 그만둔다")
	# 고정된 것
	drag([[19, 5], [15, 5]], 3)
	eq(type_at(19, 5), &"gate", "출하구는 안 움직인다")
	ok(said().contains("옮길 수 없어요"), "까닭: " + said())
	# 누르다 조금 떨린 것은 누른 것이다.
	move(spot(10.5, .5))
	press(LEFT)
	move(at + Vector2(4, 2))
	press(LEFT, false)
	frame()
	eq(main.selected_building().type if main.selected_building() != null else &"", &"molder", "카드가 열린다")
	eq(type_at(10, 0), &"molder", "안 옮겨진다")
	tap(KEY_ESCAPE)
	eq(main.selected, -1, "Esc로 카드를 닫는다")
	# 고르지 않은 벨트를 끌면 화면이 움직인다.
	pick(&"belt")
	drag([[3, 10], [8, 10]], 2)
	bare()
	var origin := spot(5, 5)
	drag([[5, 10], [5, 9]], 2)
	eq(dirs_at([[5, 10]]), [E], "벨트는 그대로")
	frame(30)
	ok(spot(5, 5).distance_to(origin) > 10.0, "화면이 따라온다")
	ok(sim.ledger().ok, "개수 합")


## 상자로 고르고, 한꺼번에 옮기고, 치운다.
func _group_box() -> void:
	await begin()
	pick(&"winder")
	click(spot(10.5, 5.5))
	pick(&"belt")
	drag([[8, 8], [13, 8]], 2)
	bare()
	var picks: RefCounted = main.hands.picks
	drag([[9, 4], [13, 9]], 4, LEFT, false, SHIFT)
	ok(main.hud.overlay.targets.any(func(t: Dictionary) -> bool: return t.cell == Vector2i(9, 4) and t.size == Vector2i(5, 6)), "상자가 보인다: %s" % [main.hud.overlay.targets])
	eq(picks.ids.size(), 0, "끄는 동안에는 아직 안 골라졌다")
	let_go()
	eq(picks.count(), 6, "권선기와 벨트 다섯 칸")
	# 반만 걸친 기계도 골라진다. 빈 바닥을 누르면 놓는다.
	click(spot(16, 2))
	eq(picks.count(), 0, "빈 바닥을 누르면 놓는다")
	drag([[11, 4], [11, 5]], 2, LEFT, true, SHIFT)
	eq(picks.count(), 1, "반만 걸쳐도 골라진다")
	mods = SHIFT
	click(spot(9, 8))
	mods = SHIFT
	click(spot(10, 8))
	eq(picks.count(), 3, "Shift+누르기로 더한다")
	mods = SHIFT
	click(spot(10, 8))
	eq(picks.count(), 2, "또 누르면 뺀다")
	mods = SHIFT
	click(spot(6.5, 2.5))
	mods = SHIFT
	click(spot(0, 3))
	mods = 0
	eq(picks.count(), 3, "투입구는 못 고른다")
	ok(said().contains("옮길 수 없어요"), "까닭: " + said())
	# 끌어서 한꺼번에 옮긴다.
	var before := shape()
	var log := sim.command_log.size()
	drag([[6.5, 2.5], [7.5, 3.5]], 3)
	eq([type_at(7, 3), type_at(11, 6), type_at(10, 9), type_at(8, 8)], [&"molder", &"winder", &"belt", &"belt"], "셋이 함께 간다")
	eq(sim.command_log.size(), log + 1, "명령은 하나")
	eq(picks.count(), 3, "옮긴 뒤에도 골라져 있다")
	tap(KEY_Z)
	eq(shape(), before, "한 번에 되돌린다")
	# 고른 것을 덩어리째 돌린다.
	move(spot(17, 3))
	tap(KEY_R)
	ok(shape() != before and picks.count() == 3, "R로 덩어리째 돈다")
	tap(KEY_Z)
	eq(shape(), before, "한 번에 되돌린다")
	# 치우기
	tap(KEY_X)
	eq([type_at(6, 2), type_at(10, 5), type_at(9, 8), type_at(8, 8)], [&"", &"", &"", &"belt"], "X로 고른 것만 치운다")
	eq(picks.count(), 0, "고른 것도 비었다")
	tap(KEY_Z)
	eq(shape(), before, "한 번에 되돌린다")
	drag([[2, 0], [18, 11]], 3, LEFT, true, SHIFT)
	tap(KEY_DELETE)
	eq(shape().size(), 4, "Delete로 모두 치우면 고정된 넷만 남는다")
	tap(KEY_Z)
	eq(shape(), before, "모두 돌아온다")
	# 자리도 함께
	sim.inventory[&"assembler"] = []
	tap(KEY_6)
	click(spot(14.5, 5.5))
	tap(KEY_ESCAPE)
	drag([[9, 4], [16, 7]], 3, LEFT, true, SHIFT)
	eq(picks.count(), 2, "권선기와 자리")
	drag([[10.5, 5.5], [10.5, 3.5]], 3)
	ok(type_at(10, 3) == &"winder" and not sim.plan_at(Vector2i(14, 3)).is_empty(), "자리도 함께 옮긴다")
	tap(KEY_Z)
	ok(type_at(10, 5) == &"winder" and not sim.plan_at(Vector2i(14, 5)).is_empty() and sim.plans.size() == 1, "함께 되돌린다")
	drag([[9, 4], [16, 7]], 3, LEFT, true, SHIFT)
	drag([[10.5, 5.5], [10.5, 3.5]], 3)  # 돌 자리를 비운다. 아래 줄에는 벨트가 있다.
	move(spot(17, 1))
	before = shape()
	tap(KEY_R)
	ok(shape() != before and picks.count() == 2 and sim.plans.size() == 1 and picks.spots == [sim.plans[0].cell], "자리도 덩어리째 돈다: %s" % [picks.spots])
	tap(KEY_R, SHIFT)
	eq(shape(), before, "거꾸로 돌리면 제자리")
	tap(KEY_Z)
	tap(KEY_Z)
	eq(shape(), before, "되돌리기 두 번에도 그대로다")
	ok(sim.ledger().ok, "개수 합")


func _group_copy() -> void:
	await begin()
	bare()
	tap(KEY_C, CMD)
	ok(told().contains("부터 고르세요"), "고른 것이 없으면 알린다")
	give(&"filter", 1)
	give(&"assembler", 1)
	# 한 벌: 벨트, 지하, 가르친 판별기, 조립기
	sim.place(&"belt", Vector2i(8, 6), E)
	sim.place(&"tunnel", Vector2i(9, 6), E, 2)
	sim.place(&"filter", Vector2i(12, 6), E)
	sim.place(&"assembler", Vector2i(13, 6), E)
	b_at(12, 6).taught = FactorySim.TALK
	sim.flip_filter(Vector2i(12, 6))
	give(&"filter", 1)
	sim.inventory[&"assembler"] = []
	main.history.setup(sim)
	var before := shape()
	drag([[8, 5], [15, 7]], 3, LEFT, true, SHIFT)
	eq(main.hands.picks.count(), 4, "네 개를 골랐다")
	tap(KEY_C, CMD)
	tap(KEY_V, CMD)
	move(spot(11, 9))
	frame()
	eq(main._ghost.size(), 4, "붙일 것이 보인다")
	ok(said().contains("조립기 1대가 모자라요"), "모자란 것을 말한다: " + said())
	click(spot(11, 9.5))
	eq([type_at(8, 9), type_at(9, 9), b_at(9, 9).reach, type_at(12, 9)], [&"belt", &"tunnel", 2, &"filter"], "같은 모양으로 놓인다")
	eq([b_at(12, 9).taught, b_at(12, 9).flipped], [0, true], "배운 것은 안 따라오고 뒤집은 것은 따라온다")
	ok(not sim.plan_at(Vector2i(13, 9)).is_empty(), "모자란 조립기는 자리만")
	ok(main.hud._notice.contains("자리만 잡아 뒀어요"), "말: " + main.hud._notice)
	eq(main.hands.picks.pasting, false, "한 번 붙이면 손이 빈다")
	tap(KEY_Z)
	eq(shape(), before, "한 번에 되돌린다")
	# 막힌 데는 아무것도 안 놓인다.
	tap(KEY_V, CMD)
	move(spot(11, 6.5))
	frame()
	ok(not ghost_ok() and said().contains("이미"), "제자리에 겹치면: " + said())
	move(spot(10, 7.5))
	frame()
	ok(not ghost_ok() and said().contains("다른 게"), "막힌 까닭: " + said())
	click(spot(10, 7.5))
	eq(shape(), before, "하나도 안 놓인다")
	ok(main.hands.picks.pasting, "막혔으면 계속 들고 있다")
	# 돌려 붙이기. 네 번 돌리면 처음 모양.
	var first := main.hands.picks.clip.duplicate(true)
	for i in 4:
		tap(KEY_R)
	eq(main.hands.picks.clip, first, "네 번 돌리면 처음 모양")
	tap(KEY_R)
	click(spot(16.5, 6))
	eq([type_at(17, 3), b_at(17, 3).dir if b_at(17, 3) != null else -1], [&"belt", S], "90도 돌아 세로로 놓인다: %s" % [shape().filter(func(r: Array) -> bool: return r[1] >= 16)])
	eq([type_at(17, 4), b_at(17, 4).dir if b_at(17, 4) != null else -1, type_at(17, 7)], [&"tunnel", S, &"filter"], "지하와 판별기도 함께 돈다")
	tap(KEY_ESCAPE)
	tap(KEY_V, CMD)
	press(RIGHT)
	press(RIGHT, false)
	frame()
	eq(main.hands.picks.pasting, false, "오른쪽 단추로 그만둔다")
	ok(sim.ledger().ok, "개수 합")

	# 줄을 통째로 복사해 치우고 그 자리에 붙이면 같은 대수를 낸다.
	var rates: Array[int] = []
	for again: bool in [false, true]:
		await begin()
		main.hud.guide.done = true
		var script := SimScenario.load_file(NIGHT)
		for c: Dictionary in script.commands:
			if int(c.tick) < 420:
				sim.run_command(c)
		frame(2)
		if again:
			bare()
			var had := shape()
			drag([[1, 0], [19, 11]], 3, LEFT, true, SHIFT)
			tap(KEY_C, CMD)
			tap(KEY_X)
			eq(shape().size(), 4, "다 치웠다")
			tap(KEY_V, CMD)
			var size := Vector2(FactorySim.clip_size(main.hands.picks.clip))
			click(spot(1 + (size.x - 1) * .5, 2 + (size.y - 1) * .5))
			eq(shape(), had, "치우고 붙이면 같은 공장")
		var at_start := sim.tick
		while sim.tick < at_start + 3000:
			sim.step()
		rates.append(int(sim.truck.loaded) + 100 * int(sim.truck.index))
	eq(rates[1], rates[0], "같은 대수를 싣는다")


func _group_undo() -> void:
	await begin()
	main.hud.guide.done = true
	tap(KEY_Z)
	ok(told().contains("되돌릴 게 없어요"), "되돌릴 것이 없으면: " + told())
	var states := [shape()]
	drag([[1, 3], [5, 3]], 2)
	states.append(shape())
	pick(&"winder")
	click(spot(10.5, 6.5))
	states.append(shape())
	bare()
	drag([[10.5, 6.5], [12.5, 8.5]], 2)
	states.append(shape())
	pick(&"belt")
	drag([[8, 1], [8, 6], [15, 6]], 3)
	states.append(shape())
	drag([[11, 4], [11, 8]], 4)
	states.append(shape())
	move(spot(8, 6))
	tap(KEY_R)
	states.append(shape())
	drag([[8, 3], [8, 1]], 2, RIGHT)
	states.append(shape())
	for i in states.size() - 1:
		tap(KEY_Z)
		eq(shape(), states[states.size() - 2 - i], "되돌리기 %d번째" % (i + 1))
	for i in states.size() - 1:
		tap(KEY_Z, SHIFT | CMD)
		eq(shape(), states[i + 1], "다시 하기 %d번째" % (i + 1))
	tap(KEY_Z, SHIFT | CMD)
	ok(said().contains("다시 실행할 게 없어요"), "다시 할 것이 없으면: " + said())
	# 공장이 도는 동안 쉰 번 섞는다.
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var place := states.size() - 1
	for i in 50:
		if rng.randi() % 2 == 0:
			tap(KEY_Z)
			place = maxi(place - 1, 0)
		else:
			tap(KEY_Z, SHIFT | CMD)
			place = mini(place + 1, states.size() - 1)
		frame(3, .1)
		if shape() != states[place] or not sim.ledger().ok:
			ok(false, "%d번째에 어긋났다: %s" % [i, sim.ledger()])
			return
	ok(true, "쉰 번 섞어도 모양과 개수가 맞는다")
	# 되돌린 뒤 새 일을 하면 다시 하기는 없어진다.
	tap(KEY_Z)
	click(spot(17, 9))
	pick(&"belt")
	click(spot(17, 8))
	tap(KEY_Z, SHIFT | CMD)
	ok(said().contains("다시 실행할 게 없어요"), "새 일을 하면 다시 하기가 없어진다: " + said())
	# 도는 중에 치운 기계의 재료는 돌아오지 않지만 눈금은 돌아온다.
	b_at(6, 2).taint = 1
	click(spot(6.5, 2.5), RIGHT)
	eq(type_at(6, 2), &"", "사출기를 치운다")
	tap(KEY_Z)
	eq(b_at(6, 2).taint, 1, "눈금을 지니고 돌아온다")


func _group_desk() -> void:
	await begin()
	main.hud.guide.done = true
	drag([[1, 3], [5, 3]], 2)
	drag([[1, 8], [16, 8]], 2)
	frame(60, .1)
	bare()
	tap(KEY_SPACE)
	ok(main.paused, "스페이스로 멈춘다")
	var wire: FactorySim.Item = null
	for it: FactorySim.Item in sim.items.values():
		if it.kind == FactorySim.Kind.WIRE and it.cell.x > 3:
			wire = it
	if not ok(wire != null, "벨트에 구리선이 있다"):
		return
	wire.mask = FactorySim.TALK  # 검사용으로 이상품으로 바꾼다.
	frame(2)
	click(spot_of(wire))
	if not ok(sim.hand == wire, "물건을 누르면 집는다"):
		return
	main.act(&"teach")
	frame()
	ok(told().contains("판별기"), "판별기가 없으면 알려 준다")
	give(&"filter", 2)
	pick(&"filter")
	click(spot(4, 8))
	eq([type_at(4, 8), b_at(4, 8).dir], [&"filter", E], "벨트 위에 바로 놓인다")
	click(spot(4, 8))
	eq(b_at(4, 8).taught, FactorySim.TALK, "도구를 든 채로도 눌러서 가르친다")
	ok(sim.hand == null and sim.shelf[0] == wire, "가르친 물건은 선반으로")
	click(spot(7, 8))
	eq(main.tool, &"", "다 놓으면 빈손")
	main.act(&"shelf", 0)
	ok(sim.hand == wire, "선반에서 다시 든다")
	main.act(&"teach")
	frame()
	ok(main.teaching and main.hud.overlay.targets.size() == 2, "판별기가 여럿이면 고르게 한다")
	click(spot(7, 8))
	eq(b_at(7, 8).taught, FactorySim.TALK, "눌러서 고른다")
	click(spot(4, 8))
	eq(main.selected_building().type if main.selected_building() != null else &"", &"filter", "빈손으로 누르면 카드를 연다")
	tap(KEY_F)
	ok(b_at(4, 8).flipped, "F로 뒤집는다")
	tap(KEY_Z)
	ok(not b_at(4, 8).flipped, "뒤집은 것도 되돌린다")
	main.act(&"rotate_card")
	eq(b_at(4, 8).dir, S, "카드에서 돌린다")
	main.act(&"remove_card")
	eq([type_at(4, 8), main.selected], [&"", -1], "카드에서 치운다")
	# 버리면 되돌릴 수 없고, 그 앞을 다시 할 수도 없다.
	click(spot(6.5, 2.5))
	main.act(&"scrap")
	eq(type_at(6, 2), &"molder", "첫 트럭 때 하나뿐인 기계는 못 버린다")
	give(&"molder", 1)
	main.act(&"scrap")
	eq(type_at(6, 2), &"", "하나 더 있으면 버린다")
	tap(KEY_SPACE)
	frame(30)
	ok(sim.ledger().ok or sim._balance.is_empty(), "개수 합")


# ---------------------------------------------------------------- 묶음: 보기

func _group_camera() -> void:
	await begin()
	bare()
	frame(30)
	var goal := func() -> CameraRig.Rig: return main.view._goal
	var width := func() -> float: return spot(10, 6).x - spot(9, 6).x
	# 휠과 두 손가락 벌리기는 마우스 밑을 붙잡고 당긴다.
	var wide: float = width.call()
	move(spot(13, 7))
	var under := main.hands.ground_under()
	for i in 4:
		press(MOUSE_BUTTON_WHEEL_UP)
		press(MOUSE_BUTTON_WHEEL_UP, false)
		frame(5)
	frame(90)
	ok(width.call() > wide * 1.3, "휠로 가까이 본다: %.1f에서 %.1f" % [wide, width.call()])
	ok(main.hands.ground_under().distance_to(under) < .35, "마우스 밑이 그대로다: %s에서 %s" % [under, main.hands.ground_under()])
	var near: float = width.call()
	var pinch := InputEventMagnifyGesture.new()
	pinch.position = root.get_final_transform() * at
	pinch.factor = .8
	send(pinch)
	frame(90)
	ok(absf(width.call() / near - .8) < .05, "두 손가락을 오므린 만큼 멀어진다: %.2f배" % (width.call() / near))
	# 두 손가락 끌기는 바닥이 손가락에 붙어 다닌다.
	var origin := spot(10, 6)
	var swipe := InputEventPanGesture.new()
	swipe.position = root.get_final_transform() * at
	swipe.delta = Vector2(-60, 0) * .03  # 맥이 오른쪽으로 60점 끈 것을 보내는 값
	send(swipe)
	frame(60)
	var went := spot(10, 6) - origin
	ok(went.x > 40 and went.x < 90, "60점 끌면 바닥도 그만큼 간다: %.0f" % went.x)
	# 가운데 단추, 자판
	origin = spot(10, 6)
	press(MIDDLE)
	move(at + Vector2(80, 0))
	press(MIDDLE, false)
	frame(60)
	ok(absf(spot(10, 6).x - origin.x - 80.0) < 30.0, "가운데 단추로 끈 만큼 간다: %.0f" % (spot(10, 6).x - origin.x))
	for way: Array in [[KEY_D, -1], [KEY_LEFT, 1]]:
		origin = spot(10, 6)
		key(way[0])
		frame(30)
		key(way[0], false)
		frame(40)
		ok(signf(spot(10, 6).x - origin.x) == way[1], "자판으로 옮긴다")
	var rest := spot(10, 6)
	frame(30)
	ok(spot(10, 6).distance_to(rest) < 2.0, "떼면 멈춘다")
	# 돌리고 기울인다. 돌린 뒤에도 마우스 밑의 칸이 맞다.
	for turn: Vector2 in [Vector2(260, -60), Vector2(-420, 90)]:
		var yaw: float = goal.call().yaw
		mods = ALT
		press(LEFT)
		move(at + turn)
		let_go()
		frame(90)
		ok(absf(goal.call().yaw - yaw) > .1, "Alt와 끌기로 돈다")
		var wrong := 0
		var seen := 0
		for x in range(1, 19, 3):
			for y in range(1, 11, 3):
				var p := spot(x, y)
				if p.is_finite() and main.hud.safe_area().grow(-8).has_point(p):
					move(p)
					seen += 1
					wrong += 0 if Vector2i(main.hands.ground_under().round()) == Vector2i(x, y) else 1
		ok(seen > 4 and wrong == 0, "돌린 화면에서도 칸이 맞다: %d곳 가운데 %d곳 틀림" % [seen, wrong])
		move(root.get_visible_rect().size * .5)
	tap(KEY_BRACKETRIGHT)  # 45도 눈금에 맞춘다.
	var before: float = goal.call().yaw
	tap(KEY_BRACKETRIGHT)
	ok(goal.call().yaw != before, "] 로 돈다")
	tap(KEY_BRACKETLEFT)
	ok(absf(goal.call().yaw - before) < .01, "[ 로 돌아온다")
	tap(KEY_0)
	frame(120)
	ok(main.view.is_home(), "0으로 처음 자리")
	var far: float = goal.call().far
	tap(KEY_EQUAL)
	ok(goal.call().far < far, "= 로 당긴다")
	tap(KEY_0)
	frame(120)
	# 빈손으로 빈 바닥을 끌면 화면을 옮긴다.
	origin = spot(10, 6)
	drag([[14, 9], [12, 9]], 3)
	frame(40)
	ok(spot(10, 6).x < origin.x - 40, "빈 바닥을 끌면 따라온다")
	# 가장자리로 옮기기는 켰을 때만
	tap(KEY_0)
	frame(120)
	origin = spot(10, 6)
	move(Vector2(2, 450))
	frame(40)
	ok(spot(10, 6).distance_to(origin) < 1.0, "꺼져 있으면 가장자리에서 안 움직인다")
	main.options[&"edge_pan"] = true
	frame(40)
	ok(spot(10, 6).x > origin.x + 20, "켜면 가장자리로 움직인다: %.0f" % (spot(10, 6).x - origin.x))
	main.options[&"edge_pan"] = false


func _group_hide() -> void:
	await begin()
	var wide := main.hud.safe_area().size
	tap(KEY_H)
	ok(main.hud.is_text_hidden() and main.hud.safe_area().size.y > wide.y - 1, "H로 글자를 숨긴다")
	click(spot(8, 6))
	eq([main.hud.is_text_hidden(), type_at(8, 6)], [false, &""], "바닥을 누르면 놓기 전에 글자부터 돌아온다")
	drag([[8, 6], [12, 6]], 2)
	eq(dirs_at([[8, 6], [12, 6]]), [E, E], "그다음부터는 놓는다")
	tap(KEY_H)
	tap(KEY_ESCAPE)
	ok(not main.hud.is_text_hidden() and main.tool == &"belt", "Esc는 글자부터 되돌린다")
	# Esc는 하나씩 내려놓고 마지막에 메뉴를 연다.
	pick(&"belt")
	drag([[8, 8], [10, 8]], 2, LEFT, false)
	tap(KEY_ESCAPE)
	let_go()
	eq([type_at(8, 8), main.tool], [&"", &"belt"], "끌던 것부터")
	tap(KEY_ESCAPE)
	eq(main.tool, &"", "다음은 도구")
	click(spot(6.5, 2.5))
	ok(main.selected >= 0, "카드가 열렸다")
	tap(KEY_ESCAPE)
	eq(main.selected, -1, "다음은 카드")
	tap(KEY_ESCAPE)
	ok(main.hud.is_blocking() and main.is_stopped(), "마지막은 메뉴. 공장이 멈춘다")
	var tick := sim.tick
	var before := shape()
	frame(30)
	eq(sim.tick, tick, "메뉴가 열려 있으면 안 간다")
	tap(KEY_1)
	click(spot(14, 2))
	eq(shape(), before, "메뉴 뒤의 바닥은 안 눌린다")
	tap(KEY_ESCAPE)
	frame(10)
	ok(not main.hud.is_blocking() and sim.tick > tick, "Esc로 닫으면 다시 간다")


## 알갱이를 골라 창에 불이 켜질 때까지 따라간다.
func _group_follow() -> void:
	await begin()
	var script := SimScenario.load_file(NIGHT)
	for c: Dictionary in script.commands:
		if int(c.tick) < 420:
			sim.run_command(c)
	bare()
	main._speed = 3.0
	wait_until(func() -> bool: return sim.items.size() > 14, 60.0)
	move(spot(14, 1))
	tap(KEY_T)
	ok(not main.follow.is_on() and said().contains("가리키고"), "가리킨 물건이 없으면: " + said())
	tap(KEY_SPACE)
	var pellet: FactorySim.Item = null
	for it: FactorySim.Item in sim.items.values():
		if it.kind == FactorySim.Kind.PELLET and it.cell.x >= 2 and it.cell.x <= 3:
			pellet = it
	if not ok(pellet != null, "알갱이가 있다"):
		return
	frame(2)
	move(spot_of(pellet))
	tap(KEY_T)
	eq(main.follow.item, pellet.id, "가리킨 알갱이를 따라간다")
	tap(KEY_SPACE)
	var follow := main.follow
	var chain: Array[int] = [follow.item]
	var stages := {}
	var off := 0.0
	var left := 12000
	while follow.is_on() and left > 0:
		left -= 1
		frame(1, .05)
		stages[follow.stage] = true
		if follow.item >= 0 and follow.item != chain[-1]:
			chain.append(follow.item)
		if follow.stage == follow.Stage.ITEM and sim.items.has(follow.item):
			var place := main.view.things.item_place(follow.item)
			var goal: Vector3 = main.view._goal.at
			off = maxf(off, Vector2(place.x - goal.x, place.z - goal.z).length() if place.is_finite() else 0.0)
	eq(chain.size(), 3, "알갱이, 케이스, 인터폰으로 갈아탄다: %s" % [chain])
	eq(stages.keys().size(), 5, "물건, 기계, 트럭, 창, 끝까지: %s" % [stages.keys()])
	ok(off < 1.5, "카메라가 물건에서 안 떨어진다: %.2f칸" % off)
	ok(main.view.room.revealed() > 0, "창에 불이 켜졌다: %d집" % main.view.room.revealed())
	# 손으로 화면을 옮기면 그만둔다.
	var some: FactorySim.Item = sim.items.values()[0]
	follow.start(main.view, some.id)
	frame(2)
	ok(follow.is_on(), "다시 따라간다")
	key(KEY_A)
	frame(3)
	key(KEY_A, false)
	frame()
	ok(not follow.is_on(), "화면을 옮기면 그만둔다")
	follow.start(main.view, some.id)
	tap(KEY_ESCAPE)
	ok(not follow.is_on() and not main.hud.is_blocking(), "Esc로 그만둔다")


# ---------------------------------------------------------------- 묶음: 저장, 설정, 빠르기

func keep_in(folder: String) -> void:
	main.store.keeps = true
	main.store.folder = folder


func sweep(folder: String) -> void:
	for name in DirAccess.get_files_at(folder) if DirAccess.dir_exists_absolute(folder) else PackedStringArray():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(folder + "/" + name))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(folder))


func _group_save() -> void:
	sweep(SAVE)
	keep_in(SAVE)
	await begin(true)
	var store: RefCounted = main.store
	eq(store.chapters().map(func(c: Dictionary) -> int: return c.chapter), [1], "시작하면 1번 트럭 저장점이 생긴다")
	main.hud.guide.done = true
	drag([[1, 3], [5, 3]], 2)
	pick(&"winder")
	click(spot(12.5, 6.5))
	frame(40, .1)
	# 메뉴를 열면 저장한다.
	bare()
	tap(KEY_ESCAPE)
	eq(store.now_head().get("tick"), sim.tick, "메뉴를 열면 저장한다")
	var stamp := FileAccess.get_modified_time(SAVE + "/now.sav")
	eq([store.now_head().easy, store.now_head().truck], [true, 1], "머리에 처음인지와 트럭 번호")
	tap(KEY_ESCAPE)
	var want := sim.to_dict()
	main.save_now(3)
	var saved := FileAccess.get_file_as_bytes(SAVE + "/now.sav")
	# 이어 한다. 멈춘 채로, 손놀림째 되돌릴 수 있게.
	main.act(&"resume", "now")
	frame(2)
	eq(var_to_bytes(sim.to_dict()), var_to_bytes(want), "이어 하면 상태가 똑같다")
	ok(main.paused and main._easy, "멈춘 채로 보인다")
	ok(main.hud.stop.visible, "멈춤 판이 떠 있다")
	tap(KEY_Z)
	eq(type_at(12, 6), &"", "이어 한 판에서도 되돌린다")
	eq(type_at(3, 3), &"belt", "한 손놀림만 되돌린다")
	tap(KEY_Z, SHIFT | CMD)
	eq(type_at(12, 6), &"winder", "다시 하기도 된다")
	tap(KEY_SPACE)
	frame(10)
	ok(sim.tick > int(want.plain.tick), "스페이스로 다시 돈다")
	# 1분마다 저장하고, 멈춰서 바뀐 것이 없으면 안 쓴다.
	frame(610, .1)
	ok(store.now_head().tick > int(want.plain.tick) + 1000, "1분마다 저장한다: %s" % store.now_head().get("tick"))
	tap(KEY_SPACE)
	main.save_now()
	var bytes := FileAccess.get_file_as_bytes(SAVE + "/now.sav")
	frame(650, .1)
	eq(FileAccess.get_file_as_bytes(SAVE + "/now.sav"), bytes, "멈춘 동안에는 같은 것을 또 쓰지 않는다")
	ok(DirAccess.get_files_at(SAVE).find("now.sav.new") < 0, "쓰던 파일이 안 남는다")

	# 깨진 파일. 반만 남은 것, 한 글자 바뀐 것, 빈 것, 엉뚱한 것, 다른 판
	var put := func(what: PackedByteArray) -> void:
		var file := FileAccess.open(SAVE + "/now.sav", FileAccess.WRITE)
		file.store_buffer(what)
		file.close()
	var flipped := saved.duplicate()
	flipped[flipped.size() - 200] ^= 0x41
	var in_head := saved.duplicate()
	in_head[60] ^= 0x10
	var longer := saved.duplicate()
	longer.append_array([1, 2, 3])
	for bad: Array in [["반만 남음", saved.slice(0, saved.size() / 2)], ["몸이 바뀜", flipped], ["머리가 바뀜", in_head], ["뒤에 더 붙음", longer],
			["빈 파일", PackedByteArray()], ["엉뚱한 글", "안녕하세요".to_utf8_buffer()], ["길이만 큼", "120S".to_ascii_buffer() + PackedByteArray([255, 255, 255, 127])]]:
		put.call(bad[1])
		var running := sim
		eq(main.resume("now"), false, "%s: 안 연다" % bad[0])
		ok(store.why.contains("깨져"), "%s: 까닭 '%s'" % [bad[0], store.why])
		ok(sim == running and main.screen == Main.Screen.PLAY, "%s: 하던 판은 그대로다" % bad[0])
	var real: int = store.VERSION
	var old: Dictionary = bytes_to_var(saved.slice(4 + 4 + 32, 4 + 4 + 32 + saved.decode_u32(4)))
	eq(old.version, real, "머리를 읽었다")
	old.version = real + 1
	put.call(store._pack(old, {"sim": want, "play": {}}))
	eq(main.resume("now"), false, "판 번호가 다르면 안 연다")
	eq(store.why, "버전이 달라서 이 판은 이어할 수 없어요", "까닭")
	ok(store.now_head().is_empty(), "첫 화면에 이어 하기로 안 보인다")
	eq(store.chapters().map(func(c: Dictionary) -> int: return c.chapter), [1, 3], "저장점은 따로 멀쩡하다")
	# 첫 화면에서 까닭을 말하고 새로 할지 묻는다. 한 번만.
	main.screen = Main.Screen.SCENE  # 하던 판을 저장하지 않고 나간다.
	main.show_title()
	await process_frame
	eq(main._told_broken, true, "첫 화면에서 까닭을 말한다")
	main.act(&"resume", "truck_3")
	eq([main.screen, sim.tick], [Main.Screen.PLAY, int(want.plain.tick)], "저장점에서 다시 한다")
	# 쓸 수 없는 데면 말하고 하던 판은 간다.
	catcher.expected = ["/dev/null/nowhere"]
	store.folder = "/dev/null/nowhere"
	tap(KEY_SPACE)
	frame(5)
	main.save_now()
	ok(main.hud._notice.contains("저장하지 못했어요"), "못 쓰면 말한다: " + main.hud._notice)
	store.folder = SAVE
	# 끝난 판은 이어 하기에서 빠진다.
	main.save_now()
	ok(not store.now_head().is_empty(), "이어 할 판이 있다")
	store.finish()
	ok(store.now_head().is_empty() and store.why == "", "끝난 판은 없앤다")
	eq(store.chapters().size(), 2, "저장점은 남는다")
	ok(stamp > 0, "파일 시각")
	main.store.keeps = false
	sweep(SAVE)


func _group_settings() -> void:
	const FILE := "user://check_settings.cfg"
	var one: RefCounted = Main.Settings.new()
	one.file = FILE
	var write := func(text: String) -> void:
		var file := FileAccess.open(FILE, FileAccess.WRITE)
		file.store_string(text)
		file.close()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FILE))
	one.load_file()
	eq(one.values, one.DEFAULTS, "파일이 없으면 처음 값")
	one.put(&"music", 25.0)
	one.put(&"shake", false)
	var two: RefCounted = Main.Settings.new()
	two.file = FILE
	two.load_file()
	eq([two.values[&"music"], two.values[&"shake"], two.values[&"master"]], [25, false, 80], "적은 값이 다시 읽힌다")
	write.call("[settings]\nmusic=900\nshake=\"네\"\nvoice=-4\nui_scale=125\n없는것=3\n")
	two.load_file()
	eq([two.values[&"music"], two.values[&"shake"], two.values[&"voice"], two.values[&"ui_scale"]], [100, true, 0, 125], "범위 밖은 맞추고, 종류가 다르면 처음 값")
	ok(not two.values.has(&"없는것"), "모르는 이름은 안 받는다")
	catcher.expected = ["ConfigFile parse error"]
	for broken: String in ["[settings\nmusic=", "\u0001\u0002쓰레기", "music = = 3\n]]"]:
		write.call(broken)
		two.load_file()
		eq(two.values, two.DEFAULTS, "깨졌으면 처음 값")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FILE))
	# 바꾸면 바로 듣는다.
	await begin()
	main.act(&"set_option", [&"master", 0])
	eq(main.options[&"master"], 0, "값")
	main.act(&"option", &"shake")
	eq([main.options[&"shake"], main.view.shaking], [false, false], "흔들림을 끈다")
	main.act(&"set_option", [&"render_scale", 50])
	eq(main.hud.world.viewport.scaling_3d_scale, .5, "그림 배율")
	main.act(&"option", &"anomalies")
	eq(sim._anomalies_on, true, "이상 현상은 하던 판에서 안 바뀐다")
	await begin()
	eq(sim._anomalies_on, false, "새 판에서 바뀐다")


func _group_speed() -> void:
	await begin()
	var seen: Array[float] = []
	for i in 3:
		tap(KEY_TAB)
		seen.append(main._speed)
	eq(seen, [2.0, 3.0, 1.0] as Array[float], "Tab으로 1, 2, 3배")
	tap(KEY_SPACE)
	var tick := sim.tick
	frame(30)
	eq(sim.tick, tick, "스페이스로 멈춘다")
	drag([[8, 6], [12, 6]], 2)
	eq(dirs_at([[8, 6]]), [E], "멈춘 채로 짓는다")
	tap(KEY_SPACE)
	# 볼 것이 생기면 1배로.
	for one: Array in [["choice_offered", {"type": &"choice_offered", "from": &"truck"}], ["first_odd", {"type": &"first_odd", "mask": 1, "item_id": -1}]]:
		main._speed = 3.0
		sim._events.append(one[1])
		frame()
		eq(main._speed, 1.0, "%s 때 1배로" % one[0])
		ok(main.hud._notice.contains("1배속으로"), "말: " + main.hud._notice)
	main._speed = 3.0
	for i in 3:
		sim._gauge_up(b_at(6, 2))
	frame()
	eq(main._speed, 1.0, "처음 물들 때 1배로")
	ok(main.hud._notice.contains("사출기가 물들었어요") and main.hud._notice.contains("1배속으로"), "말: " + main.hud._notice)
	tick = sim.tick
	frame(30)
	eq(sim.tick, tick, "물드는 순간 잠깐 멈춘다")
	frame(130)
	ok(sim.tick > tick, "다시 간다")
	main.options[&"slow_on_odd"] = false
	main._speed = 2.0
	sim._events.append({"type": &"choice_offered", "from": &"truck"})
	frame()
	eq(main._speed, 2.0, "꺼 두면 그대로 간다")
	main.options[&"slow_on_odd"] = true

	# 1배와 3배의 끝 상태가 같다.
	var ends: Array = []
	for speed: float in [1.0, 3.0]:
		main.start()
		main._scenario = SimScenario.load_file(NIGHT)
		main.choose_tool(&"")
		main._speed = speed
		while sim.tick < 3600:
			main.advance(.05 if speed == 1.0 else .05 / 3.0)
			main.view.advance(.05)
		ends.append(var_to_bytes(sim.to_dict()))
	eq(ends[0] == ends[1], true, "1배와 3배로 같은 명령을 넣으면 끝 상태가 같다")
	# 느린 컴퓨터에서도 한 장에 몰아 가지 않는다.
	main.start()
	main._speed = 1.0
	tick = sim.tick
	main.advance(5.0)
	ok(sim.tick - tick <= 8, "밀린 시간은 버린다: %d틱" % (sim.tick - tick))


# ---------------------------------------------------------------- 묶음: 야근

## 끝 장면이 끝나고 결과 화면이 뜰 때까지 본다.
func to_result(what: String) -> void:
	wait_until(func() -> bool: return main.screen == Main.Screen.RESULT, 60.0)
	await process_frame
	ok(main.screen == Main.Screen.RESULT and main.hud.ending.visible, what)


## 정상 납품 결과에서 야근을 누르고, 안내대로 구석 조립기를 이어 첫 트럭을 보낸다.
func _group_over1() -> void:
	sweep(OVER_SAVE)
	keep_in(OVER_SAVE)
	await begin()
	var store: RefCounted = main.store
	# 9번 트럭이 와 있는 판에서 기록대로 끝까지 간다.
	main._clear_game()
	main.sim = SimScenario.load_state("res://tools/scenarios/truck9.save.json")
	main._enter_play()
	main.hud.guide.done = true
	for r: Dictionary in sim.records:
		main._trucks.append({"index": r.index, "loaded": r.loaded, "quota": r.quota, "ticks": r.ticks})
	var from := sim.tick
	var player: SimScenario = SimScenario.load_file(NIGHT)
	player.commands = player.commands.filter(func(c: Dictionary) -> bool: return int(c.tick) >= from)
	main._scenario = player
	main._speed = 3.0
	ok(wait_until(func() -> bool: return sim.truck.quota - sim.truck.loaded <= 2, 60.0, .1), "9번 트럭이 거의 찼다")
	main._scenario = null
	main.hud.subtitle("윤 반장", "어, 저거 왜 거꾸로 가요?", 60.0)  # 말하던 도중에 끝난다.
	ok(wait_until(func() -> bool: return main.screen == Main.Screen.SCENE, 30.0), "9번 트럭이 떠나면 결말 장면")
	frame(2)
	ok(not main.hud.message.visible, "하던 말의 자막은 결말 장면까지 안 남는다: " + main.hud.message.text)
	eq(sim.ending(), &"clean", "정상 납품")
	eq(store.chapters().map(func(c: Dictionary) -> int: return c.chapter), [1, 10], "정상 납품이면 야근 저장점이 생긴다")
	frame(20)
	await click_on(main.hud._skip)  # 마지막 동이 찬 장면이 아직 기다리는 때에 넘긴다.
	await to_result("첫 밤의 결과 화면")
	var over: Control = main.hud.ending._over
	eq([over.visible, over.title], [true, "야근하기"], "야근 단추")

	# 단추를 누르면 그 공장 그대로 이어진다.
	var floor_before := sim.buildings.size()
	main.audio._said.erase(&"chief_assembler")  # 조립기 귀띔을 아직 못 들은 판이라도 첫마디는 야근 이야기다.
	main._speed = 3.0
	await click_on(over)
	eq([main.screen, sim.is_overtime(), sim.truck.state, main.paused], [Main.Screen.PLAY, true, &"away", false], "야근이 바로 시작된다")
	eq(main._speed, 1.0, "첫 밤을 빠르게 돌렸어도 야근은 1배로 시작한다")
	eq(main._block, {}, "첫 밤의 마지막 동이 찬 장면은 따라오지 않는다")
	eq(sim.buildings.size(), floor_before + 1, "공장 그대로에 구석 조립기 하나")
	eq(main._trucks.size(), 9, "첫 밤의 트럭 기록도 그대로")
	ok(main.hud._notice.begins_with("야근이에요"), "무엇이 되면 끝나는지 말한다: " + main.hud._notice)
	eq([store.now_head().truck, store.now_head().over], [10, true], "이어 하기 머리")
	var folder := ProjectSettings.globalize_path(OVER_SAVE)
	eq(DirAccess.copy_absolute(folder + "/now.sav", folder + "/started.sav"), OK, "시작하자마자 저장한 것은 over2가 견준다")
	ok(wait_until(func() -> bool: return main.audio._chief_key != &"", 4.0), "반장이 말을 꺼낸다")
	eq(main.audio._chief_key, &"chief_overtime", "첫마디는 야근 이야기")
	eq(main.hud._tally_due, false, "첫 밤의 마지막 동이 찼다는 말은 다음 판까지 따라오지 않는다")
	var floor_now := shape()
	tap(KEY_Z)
	eq([shape() == floor_now, sim.undo_depth()], [true, 0], "야근 앞에 한 일은 되돌리지 않는다")

	# 안내대로 시험대를 놓고 길을 긋는다.
	var guide: RefCounted = main.hud.guide
	ok(wait_until(func() -> bool: return guide.tool == &"tester", 20.0), "구석 조립기 앞에 시험대를 놓으라고 한다: " + guide.text)
	obey()
	eq(guide.tool, &"belt", "다음은 길: " + guide.text)
	obey()
	eq(guide._corner, 0, "이으면 그만 말한다: " + guide.text)
	bare()
	main._speed = 3.0
	ok(wait_until(func() -> bool: return sim.truck.index == 9 and sim.truck.state == &"loading", 120.0, .1), "10번 트럭이 온다")
	eq([store.now_head().tick, store.now_head().truck], [sim.tick, 10], "트럭이 오면 저장한다")
	main.selected = sim.building_at(Vector2i(18, 3)).id if sim.building_at(Vector2i(18, 3)) != null else -1
	frame(2)
	var plate: Rect2 = main.hud.truck.get_global_rect()
	var card: Rect2 = main.hud.side._card.get_global_rect()
	ok(main.hud.side._card.visible and not plate.intersects(card), "명판이 줄이 하나 는 트럭 판에 안 가린다: %s %s" % [plate, card])
	main.selected = -1
	frame(2)
	eq(store.chapters().size(), 2, "야근 트럭마다는 저장점을 안 만든다")
	# 실린 인터폰을 따라가면 트럭이 떠난 뒤 이웃 단지의 그 동을 비춘다.
	ok(wait_until(func() -> bool: return sim.truck.quota - sim.truck.loaded <= 6, 120.0, .1), "거의 다 실었다")
	main._speed = 1.0
	var near := {"id": -1}
	wait_until(func() -> bool:
		for it: FactorySim.Item in sim.items.values():
			if it.kind == FactorySim.Kind.PHONE and it.tested and it.cell.x >= 18 and it.cell.y <= 5:
				near.id = it.id
		return near.id >= 0, 20.0)
	main.follow.start(main.view, near.id)
	var seen := {}  # 걸음 -> 그때 비추는 자리
	wait_until(func() -> bool:
		seen[main.follow.stage] = main.view.rig._visit.rig.at if main.view.rig.is_visiting() else Vector3.ZERO
		return not main.follow.is_on(), 60.0)
	if ok(seen.has(main.follow.Stage.HOME), "트럭이 떠나면 그 집을 비춘다: %s" % [seen.keys()]):
		eq(seen[main.follow.Stage.HOME], main.view.room.city.next_door_place(0), "이웃 단지의 첫 동")
	main._speed = 3.0
	ok(wait_until(func() -> bool: return main._trucks.size() == 10, 150.0, .1), "10번 트럭이 떠난다")
	eq(main._trucks[9].loaded, 80, "다 싣고 떠난다")
	ok(sim.weird_houses() > 0, "이상한 집이 새로 세어진다: %d" % sim.weird_houses())

	tap(KEY_ESCAPE)
	eq(store.now_head().tick, sim.tick, "메뉴를 열면 저장한다")
	ok(var_to_bytes(store.read("now").sim) == var_to_bytes(sim.to_dict()), "지금 상태 그대로 저장한다")
	main.store.keeps = false


## 껐다 켜서 끝까지 가고, 결과를 보고, 처음부터 다시 해 본다.
func _group_over2() -> void:
	keep_in(OVER_SAVE)
	var store: RefCounted = main.store
	if not ok(not store.now_head().is_empty(), "앞 묶음(over1)의 저장이 있다: %s" % store.why):
		return
	eq(main.hud.Words.saved(store.now_head()), "야근 10번 트럭, 80집", "첫 화면의 이어 하기 글")
	var kept := var_to_bytes(store.read("now").sim)
	var started := var_to_bytes(store.read("started").sim)
	main.act(&"resume", "now")
	frame(2)
	ok(var_to_bytes(sim.to_dict()) == kept, "이어 하면 상태가 똑같다")
	eq([main.paused, main._trucks.size(), main.hud.guide._corner], [true, 10, 0], "멈춘 채로, 기록과 안내도 그대로")

	# 이상한 집이 차면 끝난다.
	tap(KEY_SPACE)
	main._speed = 3.0
	ok(wait_until(func() -> bool: return sim.truck.index == 10 and sim.truck.state == &"loading", 60.0, .1), "11번 트럭이 온다")
	for i in 60:
		sim.houses[360 + i] = FactorySim.HOUSE_WEIRD
	sim.truck.ticks_left = 40
	ok(wait_until(func() -> bool: return main.screen == Main.Screen.SCENE, 10.0), "그 트럭이 떠나면 끝난다")
	eq(sim.ending(), &"over_tainted", "야근의 끝")
	ok(not store.now_head().is_empty(), "끝 장면 도중에 꺼도 이어 볼 수 있다")
	await to_result("야근의 결과 화면")
	ok(store.now_head().is_empty(), "다 본 판은 이어 하기에서 빠진다")
	var total := int(main._trucks[9].loaded) + int(main._trucks[10].loaded)
	eq([main.hud.records.best_overtime(false, true).get("loaded"), main.hud.records.keeps], [total, false], "가장 많이 실은 수. 검사는 파일에 안 적는다")
	var again: Control = main.hud.ending._over_again
	eq([main.hud.ending._over.visible, again.visible, again.title], [false, true, "야근 다시 하기"], "다시 하기 단추")

	# 다시 하면 처음 시작한 그 공장이다.
	await click_on(again)
	eq([main.screen, sim.is_overtime(), main._trucks.size(), main.paused], [Main.Screen.PLAY, true, 9, true], "처음부터 다시. 멈춘 채로")
	ok(var_to_bytes(store.read("now").sim) == started, "시작할 때와 똑같은 공장")
	ok(main.hud.guide._corner > 0, "구석 조립기도 다시 가리킨다")
	eq(main._block, {}, "첫 밤의 마지막 동이 찬 장면은 따라오지 않는다")
	var corner_left: int = main.hud.guide._corner_left
	frame(30, .1)
	eq(main.hud.guide._corner_left, corner_left, "멈춰 둔 동안에는 가리키는 시간이 가지 않는다")
	sim.pending_choice = true  # 첫 밤에 고르지 않은 기계가 남은 판
	frame(100, .1)
	sim.pending_choice = false
	frame(2)
	ok(main.hud.message.text.begins_with("야근이에요"), "고르고 나면 무엇이 되면 끝나는지 그때 보인다: " + main.hud.message.text)
	main.store.keeps = false
	sweep(OVER_SAVE)


# ---------------------------------------------------------------- 묶음: 하룻밤

func _group_good1() -> void:
	await _night("good", 1)


func _group_good2() -> void:
	await _night("good", 2)


func _group_good3() -> void:
	await _night("good", 3)


func _group_avg1() -> void:
	await _night("avg", 1)


func _group_avg2() -> void:
	await _night("avg", 2)


func _group_avg3() -> void:
	await _night("avg", 3)


func _group_idle1() -> void:
	await _night("idle", 1)


func _group_idle2() -> void:
	await _night("idle", 2)


func _group_idle3() -> void:
	await _night("idle", 3)


## 기록 하나를 마우스와 자판으로 옮긴다. 셋으로 나누고 저장 파일로 잇는다. 마지막 토막은 결말 화면까지 간다.
func _night(name: String, part: int) -> void:
	const CUTS := [0, 8000, 15000, 99999]
	var folder := NIGHT_SAVE + name
	var spec: Array = NIGHTS[name]
	if part == 1:
		sweep(folder)
	keep_in(folder)
	if part == 1:
		await begin()
	elif not ok(main.resume("now"), "앞 묶음(%s%d)의 저장이 있다: %s" % [name, part - 1, main.store.why]):
		return
	await _by_hand(spec[0], CUTS[part - 1], CUTS[part])
	if part < 3:
		return
	eq(main.screen, Main.Screen.SCENE, "마지막 트럭이 떠나면 결말 장면")
	eq(sim.ending(), spec[3], "결말")
	ok(not main.store.now_head().is_empty(), "결말을 보는 동안 꺼도 다시 볼 수 있게 남아 있다")
	var seconds := 0.0
	while main.screen == Main.Screen.SCENE and seconds < 60.0:
		frame(1, .05)
		seconds += .05
	eq(main.screen, Main.Screen.RESULT, "장면이 끝나면 결과 화면으로 넘어간다: %.0f초" % seconds)
	ok(main.store.now_head().is_empty(), "다 본 판은 이어 하기에서 빠진다")
	eq(main._trucks.map(func(t: Dictionary) -> int: return t.loaded), spec[1], "트럭마다 실은 대수")
	eq([sim.weird_houses(), sim.houses.count(FactorySim.HOUSE_EMPTY) + sim.houses.count(FactorySim.HOUSE_NONE)], spec[2], "이상한 집과 빈집")
	print("    이상한 집 %d, 결말 장면 %.0f초" % [sim.weird_houses(), seconds])
	eq(main.store.chapters().size(), 10 if spec[3] == &"clean" else 9, "저장점 아홉 개. 정상 납품이면 야근 하나 더")
	# 결과 화면에서 단추로 처음 화면까지 간다.
	await process_frame
	ok(main.hud.ending.visible, "결과 화면이 떠 있다")
	main.store.keeps = false
	sweep(folder)


## 기록에서 from틱부터 to틱까지의 명령을 제 틱에 멈춰서 손으로 한다.
func _by_hand(record: String, from: int, to: int) -> void:
	main.hud.guide.done = true
	var script: Array = SimScenario.load_file("res://tools/scenarios/%s.json" % record).commands
	var i := 0
	while i < script.size() and int(script[i].tick) < from:
		i += 1
	bare()
	if not main.paused:
		tap(KEY_SPACE)
	while i < script.size() and int(script[i].tick) < to:
		var c: Dictionary = script[i]
		_run_to(int(c.tick))
		var next: Dictionary = script[i + 1] if i + 1 < script.size() else {}
		var swaps: bool = c.cmd == "remove_at" and next.get("cmd") == "place" and next.cell == c.cell and next.type != "belt" and int(next.tick) == int(c.tick)
		if swaps:  # 벨트 위에 장치를 바로 놓는다.
			i += 1
			c = next
		await _do_by_hand(c)
		i += 1
		if fails.size() > 6:
			return
	_run_to(to)
	if main.screen == Main.Screen.PLAY:
		main.save_now()
		print("    %d틱, 트럭 %d대째, 이상한 집 %d" % [sim.tick, sim.truck.index + 1, sim.weird_houses()])
	await process_frame


## 멈춘 채로 틱을 맞춘다. 화면은 스무 틱에 한 번만 그린다.
func _run_to(tick: int) -> void:
	main.paused = false
	while main.screen == Main.Screen.PLAY and sim.tick < tick:
		main.clock.freeze = 0.0
		main._speed = 1.0
		var left := tick - sim.tick
		var steps := mini(left, 8)
		main.advance(steps * .05 + (.0001 if main.clock.alpha() < .001 else 0.0) - main.clock._time)
		if sim.tick % 24 < 8:
			main.view.advance(.4)
	if main.screen == Main.Screen.PLAY:
		main.paused = true
		main.view.skip_focus()
		while main.view.is_focusing():  # 카메라가 돌아온 뒤에 누른다.
			frame(1, .1)
		main.view.settle_camera()
		frame()


func _do_by_hand(c: Dictionary) -> void:
	var cell := Vector2i(int(c.cell[0]), int(c.cell[1])) if c.has("cell") else Vector2i.ZERO
	match String(c.cmd):
		"place":
			var type := StringName(c.type)
			pick(type)
			var extent: Vector2i = Main.Hands.Picks.size_of(type)
			var where := spot(cell.x + (extent.x - 1) * .5, cell.y + (extent.y - 1) * .5)
			move(where)
			frame()
			if type == &"tunnel":
				var goal: Vector2i = cell + FactorySim.DIRS[int(c.dir)] * int(c.reach)
				drag([[cell.x, cell.y], [goal.x, goal.y]], 2)
			else:
				var turns := 0
				while turns < 4 and not main._ghost.is_empty() and main._ghost[0].dir != int(c.dir):
					tap(KEY_R)
					turns += 1
				click(where)
			var b := sim.building_at(cell)
			ok(b != null and b.type == type and b.cell == cell and b.dir == int(c.dir) and b.reach == int(c.get("reach", 0)), "%d틱 %s" % [sim.tick, c])
		"remove_at":
			if main.tool != &"":
				tap(KEY_ESCAPE)
			click(spot(cell.x, cell.y), RIGHT)
			ok(sim.building_at(cell) == null, "%d틱 치우기 %s" % [sim.tick, cell])
		"grab":
			if main.tool != &"":
				tap(KEY_ESCAPE)
			var it: FactorySim.Item = sim.items.get(int(c.item_id))
			if ok(it != null, "%d틱에 집을 물건이 있다" % sim.tick):
				frame()
				click(open_spot(it))
				ok(sim.hand == it, "%d틱에 눌러서 집는다: %s칸, 집은 것 %s" % [sim.tick, it.cell, sim.hand.id if sim.hand != null else -1])
		"teach":
			click(spot(cell.x, cell.y))
			ok(sim.building_at(cell).taught != 0 and sim.hand == null, "%d틱에 가르친다" % sim.tick)
		"shelf_to_hand":
			await click_on(main.hud.side.shelf_slots[int(c.index)])
			ok(sim.hand != null, "%d틱에 선반에서 든다" % sim.tick)
		"scrap_at":
			if main.tool != &"":
				tap(KEY_ESCAPE)
			click(spot(cell.x, cell.y))
			for twice in 2:  # 정말인지 한 번 더 묻는다.
				await click_on(main.hud.side.buttons[&"scrap"])
			ok(sim.building_at(cell) == null, "%d틱 버리기 %s" % [sim.tick, cell])
		"choose_reward":
			var before := int(sim._choices_left)
			for slot: Node in main.hud.message.picks.get_children():
				if slot.type == StringName(c.type):
					await click_on(slot)
			ok(int(sim._choices_left) == before - 1, "%d틱에 고른다: %s" % [sim.tick, c.type])
		_:
			ok(false, "모르는 명령 %s" % c)


## 짧은 판을 여섯 번 거듭한다. 노드와 메모리가 늘지 않아야 한다.
func _group_again() -> void:
	var rows: Array[Dictionary] = []
	for round in 6:
		await begin()
		main._scenario = SimScenario.load_file(NIGHT)
		main.choose_tool(&"")
		main._speed = 3.0
		while sim.tick < 1500:
			frame(1, .1)
		main._scenario = null
		drag([[12, 1], [16, 1]], 2)
		drag([[11, 0], [17, 2]], 2, LEFT, true, SHIFT)
		tap(KEY_C, CMD)
		tap(KEY_V, CMD)
		move(spot(14, 2))
		frame(2)
		tap(KEY_ESCAPE)
		if not sim.items.is_empty():
			main.follow.start(main.view, sim.items.keys()[0])
		frame(5)
		main.act(&"title")
		main.audio.hush()
		for i in 5:
			frame()
			await process_frame
		await create_timer(.3).timeout
		rows.append({
			"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
			"orphans": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
			"objects": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
			"memory": Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		})
		print("    %d판 뒤: 노드 %d, 떨어진 노드 %d, 객체 %d, 메모리 %.2fMB" % [round + 1, rows[-1].nodes, rows[-1].orphans, rows[-1].objects, rows[-1].memory])
	var a := rows[1]
	var b := rows[5]
	eq(b.nodes, a.nodes, "노드 수가 그대로다")
	eq(b.orphans, a.orphans, "떨어진 노드가 늘지 않는다")
	ok(absi(b.objects - a.objects) <= 40, "객체 수가 그대로다: %d에서 %d" % [a.objects, b.objects])
	ok(b.memory - a.memory < 1.5, "메모리가 늘지 않는다: %.2f에서 %.2f" % [a.memory, b.memory])
