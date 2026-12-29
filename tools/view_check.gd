extends Node3D
## 화면 확인. 숫자로 맞춰 보는 것은 --headless res://tools/view_check.tscn -- <할 일>,
## 그림까지 남기는 것은 tools/render.py 50 res://tools/view_check.tscn <할 일>.
## 할 일 하나가 1분 안에 끝나게 나눠 두었다. 어긋난 게 있으면 "틀림"을 찍고 종료 코드 1로 끝난다.
##
## 숫자: home coords flow mood town see focus tricks ending_order ending_random
## 그림: speed taint reverse claw ghost clean tainted
## 공장 전체 사진과 빛, 한 장에 걸리는 시간은 look_shots가 맡는다.

const Sim := preload("res://src/sim/factory_sim.gd")
const Scenario := preload("res://src/sim/scenario.gd")
const View := preload("res://src/view/factory_view.gd")
const Items := preload("res://src/view/item_models.gd")
const ItemLayer := preload("res://src/view/item_layer.gd")
const Ending := preload("res://src/view/ending_stage.gd")
const Tower := preload("res://src/view/tower.gd")

const FULL := Vector2i(1600, 900)
## 실제 놀이 화면에서 공장이 그려지는 구역. 1600×900에서 오른쪽 판 292와 아래 도구 104를 뺀 곳이다.
const PLAY_AREA := Vector2i(1308, 796)

var view: View
var sim: Sim
var player: RefCounted
var stage: SubViewport
var bad := 0


func _ready() -> void:
	RenderingServer.render_loop_enabled = false
	var args := OS.get_cmdline_user_args()
	await get_tree().process_frame
	for job in args:
		if not has_method("_job_" + job):
			_bad("모르는 할 일 %s" % job)
			continue
		print("[%s]" % job)
		await call("_job_" + job)
	print("틀린 것 %d개" % bad)
	get_tree().quit(1 if bad > 0 else 0)


func _bad(why: String) -> void:
	bad += 1
	print("틀림: ", why)


func _ok(value: bool, what: String) -> void:
	if value:
		print("맞음: ", what)
	else:
		_bad(what)


# ---------------------------------------------------------------- 준비

func _stage_of(size: Vector2i) -> void:
	if stage != null:
		stage.queue_free()
		await get_tree().process_frame
	stage = SubViewport.new()
	stage.size = size
	stage.own_world_3d = true
	stage.msaa_3d = Viewport.MSAA_4X
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(stage)


func _start(name: String, size: Vector2i) -> void:
	await _stage_of(size)
	sim = Sim.new(Scenario.load_balance(), 1994, true)
	player = Scenario.load_file("res://tools/scenarios/%s.json" % name)
	_attach()


## 저장해 둔 판에서 이어 간다. 손대는 사람 없이 돌기만 한다.
func _resume(name: String, size: Vector2i) -> void:
	await _stage_of(size)
	sim = Scenario.load_state("res://tools/scenarios/%s.save.json" % name)
	player = Scenario.new()
	_attach()


func _attach() -> void:
	view = View.new()
	stage.add_child(view)
	view.set_process(false)  # 붙인 뒤에 꺼야 꺼진다
	view.setup(sim)
	view.advance(0.0)


## until 틱까지 돌린다. 마지막 몇 초만 화면도 틱마다 따라가게 해서 빨리 끝낸다.
func _play(until: int, follow: int = 60) -> void:
	while sim.tick < until and sim.ending() == &"":
		player.pump(sim)
		sim.step()
		view.on_events(sim.take_events())
		if sim.tick > until - follow or sim.tick % 200 == 0:
			view.advance(0.05)
			view.render(0.0)


## 화면만 흐르게 한다(공장은 멈춘 채).
func _wait(seconds: float) -> void:
	for i in int(seconds * 60.0):
		view.advance(1.0 / 60.0)
		view.render(0.5)


## 공장 시계도 같이 흐르게 한다. 등과 연기, 사는 것들은 공장이 멈추면 같이 선다.
func _flow(seconds: float) -> void:
	for i in int(seconds * Sim.TICKS_PER_SEC):
		sim.step()
		view.on_events(sim.take_events())
		view.advance(0.05)
		view.render(0.0)


func _zoom(level: int, around: Vector2) -> void:
	view.set_zoom_level(0, Vector2.ZERO)
	view.settle_camera()
	view.set_zoom_level(level, around)
	view.settle_camera()


func _grab() -> Image:
	await get_tree().process_frame
	if DisplayServer.get_name() == "headless":
		return null
	RenderingServer.force_draw(false)
	return stage.get_texture().get_image()


func _shot(name: String) -> void:
	var img := await _grab()
	if img == null:
		print("그림 없음(headless)")
		return
	img.save_png("res://shots/view_%s.png" % name)
	print("저장 shots/view_%s.png" % name)


# ---------------------------------------------------------------- 그림

## 이상한 물건: 떠는 재료, 그림자 없는 것, 거꾸로 가는 것. 표시는 없어야 하고 움직임과 그림자로만 드러나야 한다.
func _job_tricks() -> void:
	await _resume("truck9", PLAY_AREA)
	var n := 0
	for it: Sim.Item in sim.items.values():
		it.mask = 0
		n += 1
		if it.kind == Sim.Kind.CASE and n % 4 == 0:
			it.mask = Sim.TALK
		elif it.kind == Sim.Kind.SPEAKER and n % 2 == 1:
			it.mask = Sim.NOSHADOW
	sim.tick += 1
	view.render(0.5)
	var shaded := view.items.shadow_count()
	var hidden := 0
	for it: Sim.Item in sim.items.values():
		hidden += int(it.mask & Sim.NOSHADOW != 0)
	_ok(hidden > 0 and view.items.drawn_count() - shaded == hidden, "그림자가 빠진 수 %d = 그림자 없는 물건 %d" % [view.items.drawn_count() - shaded, hidden])
	_zoom(2, Vector2(1080, 560))
	view.render(0.5)
	await _shot("tricks")


## 멀쩡한 기계(위)와 물든 기계(아래)를 같은 때에 나란히 찍는다. 물든 쪽은 늦고, 기울고, 거꾸로 돈다.
func _job_taint() -> void:
	await _stage_of(PLAY_AREA)
	var data := Scenario.load_balance()
	data["fixed"] = []
	data["start_buildings"] = []
	data["start_inventory"] = {"molder": 2, "winder": 2, "assembler": 2}
	sim = Sim.new(data, 1994, true)
	var types: Array[StringName] = [&"molder", &"winder", &"assembler"]
	for i in 3:
		sim.place(types[i], Vector2i(6 + i * 3, 4), 0)
		sim.place(types[i], Vector2i(6 + i * 3, 7), 0)
	for b: Sim.Building in sim.buildings.values():
		b.duration = 80 if b.type == &"assembler" else 40
		b.progress = 1
		b.taint = 3 if b.cell.y == 7 else 0
	_attach()
	_zoom(1, Vector2(654, 560))
	var sheet: Image = null
	var differ := 0
	for frame in 4:
		for step in 9:
			sim.tick += 1
			for b: Sim.Building in sim.buildings.values():
				b.progress = b.progress % b.duration + 1
			view.advance(0.05)
			view.render(0.0)
		for i in 3:
			var ids := sim.buildings.keys()
			var a: Node3D = view.visuals[ids[i * 2]]
			var b: Node3D = view.visuals[ids[i * 2 + 1]]
			differ += int(_pose(a) != _pose(b))
		var img := await _grab()
		if img == null:
			continue
		if sheet == null:
			sheet = Image.create(1308, 796, false, img.get_format())
		var part := Rect2i(210, 250, 900, 500)
		var small := img.get_region(part)
		small.resize(648, 360, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(small, Rect2i(0, 0, 648, 360), Vector2i(frame % 2 * 656, frame / 2 * 400))
	if sheet != null:
		sheet.save_png("res://shots/view_taint.png")
		print("저장 shots/view_taint.png")
	_ok(differ == 12, "같은 때 멀쩡한 것과 물든 것의 자세가 다르다 (%d/12)" % differ)


func _pose(node: Node3D) -> String:
	var out := ""
	for child in node.find_children("*", "Node3D", true, false):
		out += "%s;" % (child as Node3D).transform
	return out


## 거꾸로 가는 인터폰
func _job_reverse() -> void:
	await _start("night_taint", PLAY_AREA)
	var found: Sim.Item = null
	while found == null and sim.ending() == &"":
		player.pump(sim)
		sim.step()
		view.on_events(sim.take_events())
		for it: Sim.Item in sim.items.values():
			if it.reversing:
				found = it
				break
		if sim.tick % 200 == 0 or found != null:
			view.advance(0.05)
			view.render(0.0)
	if found == null:
		_bad("거꾸로 가는 것이 안 나옴")
		return
	print("거꾸로 가기 시작한 틱 ", sim.tick, " 칸 ", found.cell)
	for i in 30:
		player.pump(sim)
		sim.step()
		view.on_events(sim.take_events())
		view.advance(0.05)
		view.render(0.0)
	_zoom(2, view.cell_to_screen(found.cell))
	view.render(0.5)
	await _shot("reverse")
	var tr: ItemLayer.Track = view.items.tracks.get(found.id)
	_ok(tr != null and view.item_at(view.camera.unproject_position(tr.shown + Vector3(0, 0.07, 0))) == found.id, "올라탄 것을 눌러 집을 수 있다")


## 놓을 때와 치울 때의 집게, 폐기구
func _job_claw() -> void:
	await _start("one_left_alone", PLAY_AREA)
	_play(2600)
	var data := sim.inventory
	print("보관함 ", data)
	sim.place(&"belt", Vector2i(9, 9), 0)
	sim.inventory[&"splitter"] = [0]
	sim.inventory[&"trash"] = [0]
	sim.place(&"splitter", Vector2i(10, 9), 0)
	sim.place(&"trash", Vector2i(11, 9), 0)
	view.on_events(sim.take_events())
	view.render(0.0)
	_zoom(1, Vector2(700, 760))
	for i in 9:
		view.advance(1.0 / 60.0)
		view.render(0.0)
	await _shot("claw_drop")
	for i in 60:
		view.advance(1.0 / 60.0)
		view.render(0.0)
	sim.remove_at(Vector2i(10, 9))
	view.on_events(sim.take_events())
	view.render(0.0)
	for i in 22:
		view.advance(1.0 / 60.0)
		view.render(0.0)
	await _shot("claw_lift")
	for i in 120:
		view.advance(1.0 / 60.0)
		view.render(0.0)
	_ok(view._claws.is_empty(), "집게가 다 치워진다")


func _job_ghost() -> void:
	await _start("three_with_filters", PLAY_AREA)
	_play(1500)
	var cells: Array[Vector2i] = [Vector2i(9, 9), Vector2i(10, 9), Vector2i(11, 9), Vector2i(11, 10), Vector2i(12, 10)]
	var dirs: Array[int] = [0, 0, 1, 0, 0]
	view.set_ghost(&"belt", cells, dirs, true)
	await _shot("ghost_belt")
	var one: Array[Vector2i] = [Vector2i(7, 9)]
	var way: Array[int] = [0]
	view.set_ghost(&"assembler", one, way, true)
	await _shot("ghost_ok")
	one = [Vector2i(8, 3)]
	view.set_ghost(&"winder", one, way, false)
	await _shot("ghost_no")
	view.clear_ghost()


func _job_focus() -> void:
	await _start("one_left_alone", PLAY_AREA)
	var target: Sim.Building = null
	while target == null and sim.tick < 14000:
		player.pump(sim)
		sim.step()
		for e in sim.take_events():
			if e.type == &"tainted":
				target = sim.buildings[e.id]
		if sim.tick % 200 == 0 or target != null:
			view.advance(0.05)
			view.render(0.0)
	if target == null:
		_bad("물든 기계가 안 나옴")
		return
	print("물든 틱 ", sim.tick, " ", target.type)
	view.focus_cell(target.cell, 0.8)
	for i in 24:
		view.advance(1.0 / 60.0)
		view.render(0.0)
	await _shot("focus")
	for i in 40:
		view.advance(1.0 / 60.0)
		view.render(0.0)
	_ok(not view.is_focusing(), "0.8초 뒤에 풀린다")
	_ok(view.cell_to_screen(Vector2i(0, 0)).distance_to(_plain(Vector2i(0, 0))) < 0.01, "비춘 뒤 카메라가 제자리로 온다")


func _plain(cell: Vector2i) -> Vector2:
	view.settle_camera()
	return view.cell_to_screen(cell)


func _job_clean() -> void:
	await _ending_shots("three_with_filters", &"clean", [1.6, 4.6, 6.4, 6.95, 9.3])


func _job_tainted() -> void:
	await _ending_shots("one_left_alone", &"tainted", [2.0, 5.0, 8.0, 11.2, 12.4, 14.5, 16.3])


func _ending_shots(name: String, kind: StringName, times: Array) -> void:
	await _start(name, FULL)
	_play(99999)
	_ok(sim.ending() == kind, "결말 %s (이상한 집 %d)" % [sim.ending(), sim.weird_houses()])
	var ended := [0]
	view.ending_finished.connect(func() -> void: ended[0] += 1)
	view.play_ending(kind)
	var t := 0.0
	var shot := 0
	while t < 25.0 and ended[0] == 0:
		t += 1.0 / 15.0  # 컴퓨터가 바빠도 1분 안에 끝나게 성기게 넘긴다. 매 장 보는 것은 final_shots가 한다.
		view.advance(1.0 / 15.0)
		view.render(0.0)
		if shot < times.size() and t >= times[shot]:
			await _shot("%s_%d" % [kind, shot + 1])
			shot += 1
	view.advance(1.0)
	_ok(ended[0] == 1, "끝났다는 신호가 한 번 온다 (%.1f초)" % t)


# ---------------------------------------------------------------- 숫자

## 기본 자리에서 보여야 할 것이 다 보이는지. 창 크기 여럿에 아래 도구 줄(900에서 104)을 뺀 구역으로 잰다.
func _job_home() -> void:
	for size: Vector2i in [Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(1280, 720), Vector2i(2560, 1080), Vector2i(1280, 960)]:
		await _stage_of(size)
		sim = Sim.new(Scenario.load_balance(), 1994, true)
		_attach()
		var safe := Rect2(0, 0, size.x, roundf(size.y * 796.0 / 900.0))
		view.set_safe_area(safe)
		view.reset_camera()
		view.settle_camera()
		var cam := view.camera
		var out := 0
		var grid := Rect2(cam.unproject_position(Vector3(10, 0, 6)), Vector2.ZERO)
		for y in Sim.ROWS + 1:
			for x in Sim.COLS + 1:
				var p := cam.unproject_position(Vector3(x, 0, y))
				grid = grid.expand(p)
				out += int(not safe.has_point(p))
		# 출하구 기둥과 뒷문은 꼭대기까지
		for p: Vector3 in [Vector3(20.3, 2.0, 5.0), Vector3(20.3, 2.0, 6.0), Vector3(20.2, 1.9, 11.0), Vector3(20.2, 1.9, 12.0)]:
			out += int(not safe.has_point(cam.unproject_position(p)))
		# 101동에서 층 전체(양 끝 집까지)가 화면에 들어오는 층 수
		var floors := 0
		for f in 15:
			var whole := true
			for home: int in [f * 8, f * 8 + 7]:
				whole = whole and safe.has_point(cam.unproject_position(Tower.place_of(home)))
			floors += int(whole)
		# 원료 자리부터 트럭 길까지, 기계 줄이 화면에서 차지하는 폭
		var row := 0.0
		for z: float in [4.0, 9.0]:
			row = maxf(row, cam.unproject_position(Vector3(23.7, 0, z)).x - cam.unproject_position(Vector3(-2.4, 0, z)).x)
		var front := cam.unproject_position(Vector3(10, 0, 13.1)).y - cam.unproject_position(Vector3(10, 0, 12)).y
		var below := safe.end.y - cam.unproject_position(Vector3(0, 0, 12)).y
		_ok(out == 0, "%d×%d: 칸과 출하구, 뒷문이 글자판 밖에 다 보인다 (벗어난 점 %d)" % [size.x, size.y, out])
		_ok(floors >= 6, "%d×%d: 101동 %d개 층이 통째로 보인다" % [size.x, size.y, floors])
		_ok(front / safe.size.y <= 0.2 and below / safe.size.y <= 0.08, "%d×%d: 앞쪽 빈 바닥 %.0f%%, 짓는 자리 앞 모서리 아래로 남는 높이 %.0f%%" % [size.x, size.y, front / safe.size.y * 100.0, below / safe.size.y * 100.0])
		_ok(row / safe.size.x >= (0.64 if size.x > size.y * 2 else 0.86) and view.cell_pixels() >= size.y * 0.043, "%d×%d: 기계 줄이 화면 폭의 %.0f%%(짓는 자리만 %.0f%%), 한 칸 %.0f픽셀" % [size.x, size.y, row / safe.size.x * 100.0, grid.size.x / safe.size.x * 100.0, view.cell_pixels()])


## 물든 기계가 늘면 형광등이 하나씩 나가고, 다 물들어도 둘은 남는지
func _job_mood() -> void:
	await _start("two_assemblers", PLAY_AREA)
	var l := view.lighting
	var row: Array[int] = []
	for i in 11:
		view.set_mood(i / 10.0, true)
		row.append(l._alive.count(1))
	var falling := true
	for i in 10:
		falling = falling and row[i + 1] <= row[i]
	_ok(row[0] == 8 and row[10] == 2 and falling, "켜진 형광등 %s" % str(row))
	view.set_mood(0.0, true)
	_ok(l._alive.count(1) == 8, "다시 멀쩡해지면 여덟 개가 다 돌아온다")
	var before := l.env.adjustment_saturation
	view.set_mood(1.0)
	_flow(1.0)
	_ok(l.mood > 0.02 and l.mood < 0.5, "천천히 식는다 (1초 뒤 %.2f)" % l.mood)
	_flow(12.0)
	_ok(l.mood > 0.99 and l.env.adjustment_saturation < before - 0.2, "색이 식는다 (채도 %.2f에서 %.2f)" % [before, l.env.adjustment_saturation])


## 야근 트럭마다 이웃 동 하나가 켜진다. 여섯 대를 넘으면 따라가기가 비추는 그 동부터 다시 채우는지
func _job_town() -> void:
	await _resume("over13", PLAY_AREA)
	var city := view.room.city
	for count: int in [1, 4, 6, 7, 8, 13]:
		var homes: Array[Vector2] = []
		for i in count:
			homes.append(Vector2((i + 1) / 20.0, 0.0))
		city.light_next_door(homes)
		var k := posmod(count - 1, city._next_door.size())
		var lit: float = city._info[city._next_door[k]].g
		var want := lerpf(city._first_lit[k], 0.94, count / 20.0)
		_ok(absf(lit - want) < 0.001 and city.next_door_place(count - 1) == city.next_door_place(k), "야근 %d대째는 %d번째 동에 불이 켜진다 (%.3f, %.3f여야 한다)" % [count, k + 1, lit, want])


## 마우스가 가리킨 칸을 앞 기계가 가리면 그 기계가 비치고, 떠나면 돌아오는지
func _job_see() -> void:
	await _stage_of(PLAY_AREA)
	var data := Scenario.load_balance()
	data["fixed"] = []
	data["start_buildings"] = []
	data["start_inventory"] = {"molder": 1, "winder": 1}
	sim = Sim.new(data, 1994, true)
	sim.place(&"winder", Vector2i(9, 6), 0)
	sim.place(&"belt", Vector2i(9, 5), 0)
	sim.place(&"belt", Vector2i(9, 10), 0)
	_attach()
	view.reset_camera()
	view.settle_camera()
	var machine: Node3D = view.visuals[sim.building_at(Vector2i(9, 6)).id]
	view.point_at(view.cell_to_screen(Vector2i(9, 5)))
	_wait(0.6)
	var veiled := _veil(machine)
	view.point_at(view.cell_to_screen(Vector2i(9, 10)))
	_wait(0.6)
	var back := _veil(machine)
	view.point_at(view.cell_to_screen(Vector2i(9, 6)))
	_wait(0.6)
	_ok(veiled > 0.5, "뒤의 벨트를 가리키면 앞 기계가 비친다 (%.2f)" % veiled)
	_ok(back == 0.0, "앞을 가리키면 도로 또렷하다 (%.2f)" % back)
	_ok(_veil(machine) == 0.0, "그 기계를 가리킬 때는 비치지 않는다")


func _veil(node: Node3D) -> float:
	var most := 0.0
	for child in node.find_children("*", "GeometryInstance3D", true, false):
		most = maxf(most, (child as GeometryInstance3D).transparency)
	return most


## 모든 칸 × 확대 세 단계 × 여러 위치에서 칸 -> 화면 -> 칸이 맞는지. 칸 가운데와 네 귀퉁이 바로 안쪽을 본다.
func _job_coords() -> void:
	for size: Vector2i in [PLAY_AREA, FULL, Vector2i(1280, 720), Vector2i(2560, 1440), Vector2i(988, 616)]:
		await _start("three_with_filters", size)
		var checked := 0
		var wrong := 0
		var worst := 0.0
		for level in 3:
			var spots: Array[Vector2] = [Vector2.ZERO]
			if level > 0:
				spots = [Vector2(0.02, 0.02), Vector2(0.98, 0.02), Vector2(0.5, 0.5), Vector2(0.02, 0.98), Vector2(0.98, 0.98)]
			for at in spots:
				_zoom(level, at * Vector2(size))
				for y in Sim.ROWS:
					for x in Sim.COLS:
						var cell := Vector2i(x, y)
						var p := view.cell_to_screen(cell)
						worst = maxf(worst, view.screen_to_floor(p).distance_to(Vector2(x + 0.5, y + 0.5)))
						checked += 1
						wrong += int(view.screen_to_cell(p) != cell)
						for corner: Vector2 in [Vector2(0.01, 0.01), Vector2(0.99, 0.01), Vector2(0.01, 0.99), Vector2(0.99, 0.99)]:
							var q := view.camera.unproject_position(Vector3(x + corner.x, 0, y + corner.y))
							checked += 1
							wrong += int(view.screen_to_cell(q) != cell)
				# 바닥 밖은 (-1,-1)
				for out: Vector3 in [Vector3(-0.02, 0, 5), Vector3(20.02, 0, 5), Vector3(5, 0, -0.02), Vector3(5, 0, 12.02)]:
					checked += 1
					wrong += int(view.screen_to_cell(view.camera.unproject_position(out)) != Vector2i(-1, -1))
		_ok(wrong == 0, "%d×%d: %d번 맞춰 봄, 틀린 것 %d, 가장 큰 어긋남 %.5f칸" % [size.x, size.y, checked, wrong, worst])
		# 움직이는 도중에도 맞아야 한다(확대 애니메이션 가운데)
		view.set_zoom_level(0, Vector2.ZERO)
		view.settle_camera()
		view.set_zoom_level(2, Vector2(size) * 0.7)
		view.advance(0.05)
		var moving := 0
		for y in Sim.ROWS:
			for x in Sim.COLS:
				moving += int(view.screen_to_cell(view.cell_to_screen(Vector2i(x, y))) != Vector2i(x, y))
		_ok(moving == 0, "%d×%d: 확대하는 도중 틀린 것 %d" % [size.x, size.y, moving])


## 60분의 1초마다 물건이 얼마나 움직이는지. 튀면 한 장에 크게 움직인다.
func _job_flow() -> void:
	for name: String in ["three_with_filters", "one_left_alone"]:
		await _start(name, PLAY_AREA)
		_play(3000 if name == "three_with_filters" else 6000)
		var last := {}
		var most := 0.0
		var over := 0
		var count := 0
		for frame in 1800:
			var t := frame / 60.0 * Sim.TICKS_PER_SEC
			var target := int(t)
			while sim.tick < target + (3000 if name == "three_with_filters" else 6000):
				player.pump(sim)
				sim.step()
				view.on_events(sim.take_events())
			view.advance(1.0 / 60.0)
			view.render(t - target)
			var now := {}
			for id: int in view.items.tracks:
				var tr: ItemLayer.Track = view.items.tracks[id]
				now[id] = tr.shown
				if last.has(id):
					var d: float = tr.shown.distance_to(last[id])
					count += 1
					most = maxf(most, d)
					over += int(d > 0.12)
			last = now
		# 벨트는 1초에 2칸이라 한 장에 0.033칸이 보통이다
		_ok(over == 0, "%s: 30초 동안 %d번 잼, 한 장에 가장 멀리 %.3f칸, 0.12칸 넘게 튄 것 %d" % [name, count, most, over])


## 바닥 240칸을 벨트로 채우고 물건 480개를 올려 한 장 그리는 시간을 잰다.
func _job_speed() -> void:
	await _stage_of(FULL)
	var data := Scenario.load_balance()
	data["fixed"] = []
	data["start_buildings"] = []
	data["start_inventory"] = {"trash": 1}
	sim = Sim.new(data, 1994, true)
	for y in Sim.ROWS:
		for i in Sim.COLS:
			var x := i if y % 2 == 0 else Sim.COLS - 1 - i
			sim.place(&"belt", Vector2i(x, y), 1 if i == Sim.COLS - 1 else (0 if y % 2 == 0 else 2))
	var id := 0
	for b: Sim.Building in sim.buildings.values():
		for pos: int in [7, 2]:
			id += 1
			var it := Sim.Item.new()
			it.id = id
			it.kind = id % 5
			it.mask = [0, 0, Sim.TALK, Sim.NOSHADOW][id % 4]
			it.cell = b.cell
			it.pos = pos
			it.to_dir = b.dir
			it.from_dir = (b.dir + 2) % 4
			if b.cell.x == (0 if b.cell.y % 2 == 0 else Sim.COLS - 1) and b.cell.y > 0:
				it.from_dir = 3
			sim.items[id] = it
	_attach()
	RenderingServer.viewport_set_measure_render_time(stage.get_viewport_rid(), true)
	var script: Array[int] = []
	var whole: Array[int] = []
	var gpu: Array[float] = []
	var cpu: Array[float] = []
	for frame in 240:
		# 공장이 도는 것처럼 세 장에 한 번 모두 한 자리씩 움직인다
		if frame % 3 == 0:
			sim.tick += 1
			for it: Sim.Item in sim.items.values():
				it.pos = (it.pos + 1) % 5 + (5 if it.id % 2 == 1 else 0)
		var a := Time.get_ticks_usec()
		view.advance(1.0 / 60.0)
		view.render(frame % 3 / 3.0)
		var b := Time.get_ticks_usec()
		await get_tree().process_frame
		var c := Time.get_ticks_usec()
		RenderingServer.force_draw(false)
		var d := Time.get_ticks_usec()
		if frame % 60 == 0:
			print("  %d장째 %.1f초" % [frame, Time.get_ticks_msec() / 1000.0])
		if frame >= 40:
			script.append(b - a)
			whole.append(b - a + d - c)
			gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(stage.get_viewport_rid()))
			cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(stage.get_viewport_rid()))
	print("물건 %d개, 그린 물건 %d개, 그림자 %d개" % [sim.items.size(), view.items.drawn_count(), view.items.shadow_count()])
	for row: Array in [["화면 계산(render+advance)", script, 0.001], ["계산+그리기 전체", whole, 0.001], ["그래픽카드", gpu, 1.0], ["그리기 명령 준비", cpu, 1.0]]:
		var list: Array = row[1]
		list.sort()
		print("%s: 가운데값 %.2fms, 느린 5%% %.2fms, 최대 %.2fms" % [row[0], list[list.size() / 2] * row[2], list[list.size() * 95 / 100] * row[2], list[-1] * row[2]])
	_ok(whole[whole.size() / 2] < 16667, "가운데값이 60장(16.7ms) 안에 든다")
	await _shot("items480")


## 물든 결말이 기록대로 다시 지은 모습이 마지막 공장과 똑같은지. 화면 없이 계산만 맞춰 본다.
func _job_ending_order() -> void:
	for name: String in ["one_left_alone", "three_with_filters", "two_assemblers"]:
		await _start(name, PLAY_AREA)
		_play(99999)
		var ending := Ending.new()
		view.add_child(ending)
		ending.start(view, &"tainted")
		var orders := ending.replay_all()
		var plan := ending.plan()
		var wrong := _plan_errors(plan)
		_ok(wrong == 0, "%s: 짓는 명령 %d개로 %d채를 다시 지음, 실제와 다른 것 %d" % [name, orders, plan.size(), wrong])
		ending.queue_free()


## 놓기, 치우기, 돌리기, 뒤집기, 폐기, 되돌리기를 마구 섞은 기록도 똑같이 다시 짓는지.
func _job_ending_random() -> void:
	var rng := RandomNumberGenerator.new()
	var types: Array[StringName] = [&"belt", &"belt", &"molder", &"winder", &"assembler", &"tester", &"splitter", &"filter", &"trash"]
	var off := 0
	var rounds := 40
	var commands := 0
	for seed in rounds:
		rng.seed = seed
		var data := Scenario.load_balance()
		data["start_inventory"] = {"molder": 6, "winder": 6, "assembler": 6, "tester": 6, "splitter": 6, "filter": 6, "trash": 6}
		sim = Sim.new(data, 1994, true)
		await _stage_of(PLAY_AREA)
		_attach()
		for i in 300:
			var cell := Vector2i(rng.randi_range(0, 19), rng.randi_range(0, 11))
			var dice := rng.randf()
			if dice < 0.55:
				sim.place(types[rng.randi_range(0, types.size() - 1)], cell, rng.randi_range(0, 3))
			elif dice < 0.68:
				sim.remove_at(cell)
			elif dice < 0.78:
				sim.rotate_at(cell, rng.randi_range(0, 3))
			elif dice < 0.82:
				sim.flip_filter(cell)
			elif dice < 0.84:
				sim.scrap_at(cell)
			else:
				sim.undo()
		commands += sim.command_log.size()
		var ending := Ending.new()
		view.add_child(ending)
		ending.start(view, &"tainted")
		ending.replay_all()
		off += _plan_errors(ending.plan())
	_ok(off == 0, "무작위 기록 %d벌(명령 %d개): 실제와 다른 것 %d" % [rounds, commands, off])


func _plan_errors(plan: Dictionary) -> int:
	var wrong := absi(plan.size() - sim.buildings.size())
	for id: int in sim.buildings:
		var a: Sim.Building = sim.buildings[id]
		var b: Sim.Building = plan.get(id)
		wrong += int(b == null or a.type != b.type or a.cell != b.cell or a.dir != b.dir or a.flipped != b.flipped or a.size != b.size)
	return wrong
