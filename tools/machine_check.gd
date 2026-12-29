extends Node3D
## 기계, 벨트, 물건의 모습만 따로 본다. 그림: python3 tools/render.py 55 res://tools/machine_check.tscn <할 일>
## 할 일: belts tones odd shake dense reverse tunnel door ghosts machines back small scope taint land work speed cost lod lodm. 숫자가 어긋나면 "틀림"을 찍고 종료 코드 1로 끝난다.

const Sim := preload("res://src/sim/factory_sim.gd")
const Scenario := preload("res://src/sim/scenario.gd")
const View := preload("res://src/view/factory_view.gd")

## 놀이에서 공장이 다 보이는 기본 화면과 같은 크기
const FULL := Vector2i(1600, 900)
const TWO: Array[StringName] = [&"molder", &"winder", &"assembler"]

var view: View
var sim: Sim
var stage: SubViewport
var bad := 0


func _ready() -> void:
	RenderingServer.render_loop_enabled = false
	await get_tree().process_frame
	for job in OS.get_cmdline_user_args():
		print("[%s]" % job)
		await call("_job_" + job)
	print("틀린 것 %d개" % bad)
	get_tree().quit(1 if bad > 0 else 0)


func _ok(value: bool, what: String) -> void:
	if not value:
		bad += 1
	print("%s: %s" % ["맞음" if value else "틀림", what])


# ---------------------------------------------------------------- 준비

## 빈 바닥에서 시작한다. fixed면 투입구, 출하구, 뒷문이 있다.
func _floor(size: Vector2i = FULL, fixed: bool = false) -> void:
	if stage != null:
		stage.queue_free()
		await get_tree().process_frame
	stage = SubViewport.new()
	stage.size = size
	stage.own_world_3d = true
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(stage)
	var data := Scenario.load_balance()
	if not fixed:
		data["fixed"] = []
	data["start_buildings"] = []
	data["start_inventory"] = {"molder": 24, "winder": 24, "assembler": 24, "tester": 12, "filter": 24}
	sim = Sim.new(data, 1994, true)


func _show() -> void:
	view = View.new()
	stage.add_child(view)
	view.set_process(false)
	view.setup(sim)
	view.advance(0.0)
	view.render(0.0)


func _put(type: StringName, x: int, y: int, dir: int = 0, reach: int = 0) -> Sim.Building:
	var r: Dictionary = sim.place(type, Vector2i(x, y), dir, reach) if reach > 0 else sim.place(type, Vector2i(x, y), dir)
	if not r.ok:
		_ok(false, "%s 놓기 %s %s" % [type, Vector2i(x, y), r])
	return sim.building_at(Vector2i(x, y))


func _belt(x: int, y: int, dir: int, n: int) -> void:
	for i in n:
		var c := Vector2i(x, y) + Sim.DIRS[dir] * i
		_put(&"belt", c.x, c.y, dir)


var _next := 900000

func _item(kind: int, x: int, y: int, pos: int, dir: int, mask: int = 0, back: bool = false, from: int = -1) -> Sim.Item:
	_next += 1
	var it := Sim.Item.new()
	it.id = _next
	it.kind = kind
	it.mask = mask
	it.cell = Vector2i(x, y)
	it.pos = pos
	it.to_dir = dir
	it.from_dir = (dir + 2) & 3 if from < 0 else from
	it.reversing = back
	sim.items[it.id] = it
	var b := sim.building_at(it.cell)
	if b != null:
		b.lane.append(it)
	return it


## 화면만 흐르게 한다. ticks면 계산의 틱도 함께 센다.
func _flow(seconds: float, ticks: bool = false) -> void:
	for i in int(seconds * 60.0):
		if ticks and i % 3 == 0:
			sim.tick += 1
		view.advance(1.0 / 60.0)
		view.render(i % 3 / 3.0)


func _look(at: Vector3, far: float, pitch: float = 40.0, yaw: float = 0.0) -> void:
	view.look_from(at, yaw, pitch, far)


func _home() -> void:
	view.rig.reset()
	view.rig.settle()
	for i in 90:  # 초점이 따라올 때까지
		view.advance(1.0 / 60.0)


func _grab() -> Image:
	await get_tree().process_frame
	RenderingServer.force_draw(false)
	RenderingServer.force_draw(false)
	return stage.get_texture().get_image()


func _shot(name: String) -> Image:
	var img := await _grab()
	if img == null:
		print("그림 없음(headless)")
		return null
	img.save_png("res://shots/m_%s.png" % name)
	print("저장 shots/m_%s.png" % name)
	return img


## 바닥 자리 둘레의 화면 밝기(0~1, 눈에 보이는 값) 가운데값
func _luma(img: Image, at: Vector3, half: int = 3) -> float:
	var p := view.camera.unproject_position(at)
	var list: Array[float] = []
	for y in range(-half, half + 1):
		for x in range(-half, half + 1):
			var q := Vector2i(p) + Vector2i(x, y)
			if q.x >= 0 and q.y >= 0 and q.x < img.get_width() and q.y < img.get_height():
				list.append(img.get_pixelv(q).get_luminance())
	list.sort()
	return list[list.size() / 2] if not list.is_empty() else 0.0


# ---------------------------------------------------------------- 벨트

func _job_belts() -> void:
	await _floor()
	_belt(4, 4, 0, 6)       # 끝과 시작이 트인 곧은 줄
	_belt(4, 6, 0, 4)       # 오른쪽 꺾임, 왼쪽 꺾임
	_belt(8, 6, 1, 2)
	_belt(8, 8, 0, 4)
	_belt(12, 8, 3, 3)
	_belt(12, 5, 0, 4)
	_belt(14, 7, 3, 2)      # 옆에서 합류
	_belt(10, 9, 3, 1)      # 아래에서 합류
	_belt(6, 10, 0, 3)      # 양쪽에서 합류
	_belt(8, 9, 1, 1)
	_put(&"splitter", 16, 5, 0)
	_belt(17, 5, 0, 2)
	_belt(16, 6, 1, 3)
	_belt(16, 4, 3, 3)
	for i in 6:
		_item(i % 5, 4 + i, 4, 3, 0)
		_item((i + 2) % 5, 4 + i, 4, 8, 0)
	_item(4, 8, 6, 5, 1, 0, false, 2)
	_item(2, 12, 8, 5, 3, 0, false, 2)
	_item(4, 13, 5, 5, 0)
	_show()
	_flow(0.6)
	_home()
	await _shot("belts_home")
	_look(Vector3(10.5, 0.2, 7.3), 9.5)
	await _shot("belts")
	_look(Vector3(5.0, 0.3, 4.6), 4.6)
	await _shot("belts_end")
	_look(Vector3(13.2, 0.3, 6.2), 5.2)
	await _shot("belts_merge")


## 흑백으로 줄여도 바닥, 벨트, 물건이 갈리는지 기본 거리에서 잰다.
func _job_tones() -> void:
	await _floor()
	for y: int in [2, 5, 8]:
		_belt(3, y, 0, 14)
		for i in 7:
			_item(i % 5, 3 + i * 2, y, 5, 0)
	_show()
	_flow(0.2)
	_home()
	var img := await _shot("tones_home")
	if img == null:
		return
	var ground: Array[float] = []
	var belt: Array[float] = []
	var goods: Dictionary = {}
	for y: int in [2, 5, 8]:
		for x in 14:
			ground.append(_luma(img, Vector3(3.5 + x, 0, y + 1.75), 4))
			if x % 2 == 1:
				for dz: float in [-0.12, 0.12]:
					belt.append(_luma(img, Vector3(3.25 + x, 0.36, y + 0.5 + dz), 2))
			else:
				var kind := (x / 2) % 5
				if not goods.has(kind):
					goods[kind] = [] as Array[float]
				goods[kind].append(_luma(img, Vector3(3.5 + x, 0.36 + 0.14, y + 0.5), 4))
	ground.sort()
	belt.sort()
	var g := ground[ground.size() / 2]
	var b := belt[belt.size() / 2]
	print("바닥 %.3f, 벨트 %.3f (바닥의 %.0f%%)" % [g, b, b / g * 100.0])
	for kind: int in goods:
		var list: Array = goods[kind]
		list.sort()
		print("  %s %.3f, 벨트의 %.1f배" % [Sim.KIND_NAMES[kind], list[list.size() / 2], list[list.size() / 2] / b])
	_ok(b < g * 0.72, "벨트가 바닥보다 확실히 어둡다")
	var small := img.duplicate() as Image
	small.convert(Image.FORMAT_L8)
	small.save_png("res://shots/m_tones_gray.png")
	print("저장 shots/m_tones_gray.png")


# ---------------------------------------------------------------- 물건과 이상 셋

## 맨 위부터 멀쩡한 것, 그림자 없는 것, 말하는 것, 거꾸로 가는 것. 가장 먼 확대로 본다.
func _job_odd() -> void:
	await _floor()
	for row in 4:
		_belt(3, 2 + row * 2, 0, 14)
		for i in 14:
			var kind := i % 5
			if row == 3:
				_item(4, 3 + i, 8, 5, 0)
				if i % 5 == 3:
					_item(4, 3 + i, 8, 2, 0, Sim.REVERSE, true)
				continue
			# 멀쩡한 것과 이상한 것을 하나 걸러 나란히
			_item(kind, 3 + i, 2 + row * 2, 5, 0, [0, Sim.NOSHADOW, Sim.TALK][row] if i % 2 == 1 else 0)
	_show()
	for tr: Object in view.things.items.tracks.values():
		if tr.reversing:
			tr.lift = 0.19
	_flow(0.35, true)
	_home()
	var a := await _shot("odd_home")
	if a == null:
		return
	a.get_region(Rect2i(300, 330, 1000, 380)).save_png("res://shots/m_odd_crop.png")
	_look(Vector3(8.0, 0.3, 5.2), 9.0)
	await _shot("odd_near")


# ---------------------------------------------------------------- 기계

## 2×2 기계 셋을 나란히. part는 만드는 정도 0~1
func _three(y: int, part: float, taint: int = 0) -> void:
	for i in 3:
		var b := _put(TWO[i], 4 + i * 4, y, 0)
		b.duration = 160 if i == 2 else 80
		b.progress = int(b.duration * part)
		b.taint = taint
		b.in_buf = {}
		for kind: int in ([Sim.Kind.CASE, Sim.Kind.SPEAKER] if i == 2 else [i]):
			b.in_buf[kind] = [0, 0] as Array[int]


func _job_machines() -> void:
	await _floor()
	_three(5, 0.40)
	_show()
	_flow(0.5)
	for i in 3:
		_look(Vector3(5.0 + i * 4, 0.85, 6.0), 5.0, 33.0, -8.0)
		await _shot("machine_%s" % TWO[i])
	_look(Vector3(9.0, 0.6, 6.0), 11.0, 38.0)
	await _shot("machines")


func _job_back() -> void:
	await _floor()
	_three(5, 0.70)
	_show()
	_flow(0.5)
	_look(Vector3(9.0, 0.6, 6.0), 11.0, 40.0, 160.0)
	await _shot("machines_back")


func _job_small() -> void:
	await _floor()
	_belt(3, 6, 0, 1)
	_put(&"tester", 4, 6, 0)
	_belt(5, 6, 0, 1)
	_put(&"splitter", 6, 6, 0)
	_belt(7, 6, 0, 1)
	var f := _put(&"filter", 8, 6, 0)
	f.taught = Sim.TALK
	_belt(9, 6, 0, 1)
	_put(&"trash", 8, 7, 0)
	_put(&"trash", 10, 6, 0)
	_item(4, 4, 6, 5, 0)
	_item(4, 3, 6, 5, 0)
	_item(4, 8, 6, 5, 0)
	_show()
	view.on_events([{"type": &"tested", "item_id": 900001, "said": true, "id": 1}])
	_flow(0.3)
	_look(Vector3(7.0, 0.5, 6.5), 7.4, 36.0, -6.0)
	await _shot("small")


# ---------------------------------------------------------------- 지하 벨트와 뒷문

func _job_tunnel() -> void:
	await _floor()
	# 가로로 가는 줄이 세로 줄 밑을 지난다
	_belt(3, 6, 0, 3)
	var t := _put(&"tunnel", 6, 6, 0, 4)
	_belt(11, 6, 0, 3)
	_belt(8, 3, 1, 7)
	# 위로 가는 짧은 것, 왼쪽으로 가는 것
	_belt(14, 11, 3, 1)
	_put(&"tunnel", 14, 10, 3, 2)
	_belt(14, 7, 3, 2)
	_belt(10, 11, 2, 1)
	_put(&"tunnel", 9, 11, 2, 3)
	_belt(5, 11, 2, 2)
	for i in 3:
		_item(4, 3 + i, 6, 5, 0)
	for pos: int in [47, 43, 39, 11, 7, 3, 0]:
		_item(4, 6, 6, pos, 0)
	_item(4, 11, 6, 5, 0)
	_item(1, 8, 5, 5, 1)
	_item(3, 8, 7, 5, 1)
	_show()
	_flow(0.6)
	_home()
	await _shot("tunnel_home")
	_look(Vector3(8.5, 0.3, 6.5), 7.0, 36.0, -14.0)
	await _shot("tunnel")
	_look(Vector3(6.6, 0.3, 6.5), 3.0, 30.0, -28.0)
	await _shot("tunnel_in")
	_look(Vector3(10.4, 0.3, 6.5), 3.0, 30.0, 28.0)
	await _shot("tunnel_out")


func _job_door() -> void:
	await _floor(FULL, true)
	_belt(16, 11, 0, 3)
	for i in 3:
		_item([1, 4, 3][i], 16 + i, 11, 5, 0, 1)
	_show()
	_flow(0.3)
	_look(Vector3(19.2, 0.6, 11.4), 5.4, 32.0, -24.0)
	await _shot("door_shut")
	sim.back.open = true
	sim.back.held = 4
	_flow(2.2)
	await _shot("door_open")
	_home()
	await _shot("door_home")


# ---------------------------------------------------------------- 물듦

func _job_taint() -> void:
	await _floor()
	for level in 4:
		for i in 3:
			var b := _put(TWO[i], 1 + level * 5, 1 + i * 4, 0)
			b.duration = 160 if i == 2 else 80
			b.progress = int(b.duration * 0.35)
			b.taint = level
			b.in_buf = {}
			for kind: int in ([Sim.Kind.CASE, Sim.Kind.SPEAKER] if i == 2 else [i]):
				b.in_buf[kind] = [0, 0] as Array[int]
			_belt(3 + level * 5, 2 + i * 4, 0, 1)
	_show()
	_flow(2.6)
	_home()
	await _shot("taint_home")
	_look(Vector3(9.5, 0.6, 6.8), 8.5, 38.0)
	await _shot("taint_mid")
	_look(Vector3(14.0, 0.8, 10.0), 5.6, 34.0)
	await _shot("taint_near")


# ---------------------------------------------------------------- 미리보기, 잡아 둔 자리, 옮기기

func _job_ghosts() -> void:
	await _floor()
	_belt(2, 6, 0, 4)
	var a := _put(&"molder", 6, 5, 0)
	_put(&"tester", 9, 2, 0)
	_show()
	_flow(0.2)
	# 잡아 둔 자리
	sim.plans.clear()
	for p: Array in [[&"winder", 10, 5, 0], [&"assembler", 13, 5, 0], [&"filter", 16, 5, 0], [&"belt", 12, 6, 0], [&"trash", 17, 7, 0]]:
		sim.plans.append({"type": p[0], "cell": Vector2i(p[1], p[2]), "dir": p[3]})
	view.things.set_ghost(&"tunnel", [Vector2i(3, 9)] as Array[Vector2i], [0] as Array[int], true, 4)
	view.things.set_marks([Vector2i(2, 6), Vector2i(3, 6), Vector2i(4, 6), Vector2i(5, 6), Vector2i(6, 5), Vector2i(7, 5), Vector2i(6, 6), Vector2i(7, 6)] as Array[Vector2i])
	_flow(0.2)
	_home()
	await _shot("ghosts_plan")
	view.things.set_ghosts([
		{"type": &"molder", "cell": Vector2i(6, 8), "dir": 0, "reach": 0, "ok": true},
		{"type": &"belt", "cell": Vector2i(2, 9), "dir": 0, "reach": 0, "ok": true},
		{"type": &"belt", "cell": Vector2i(3, 9), "dir": 0, "reach": 0, "ok": true},
		{"type": &"belt", "cell": Vector2i(4, 9), "dir": 0, "reach": 0, "ok": true},
		{"type": &"assembler", "cell": Vector2i(8, 2), "dir": 0, "reach": 0, "ok": false},
		{"type": &"tunnel", "cell": Vector2i(10, 9), "dir": 0, "reach": 3, "ok": true}] as Array[Dictionary])
	_flow(0.2)
	await _shot("ghosts_many")
	view.things.clear_ghost()
	view.things.set_marks([] as Array[Vector2i])
	sim.plans.clear()
	# 옮기는 중
	view.things.set_lifted([a.cell] as Array[Vector2i])
	view.things.set_marks([Vector2i(6, 5), Vector2i(7, 5), Vector2i(6, 6), Vector2i(7, 6)] as Array[Vector2i])
	view.things.set_ghosts([{"type": &"molder", "cell": Vector2i(9, 6), "dir": 0, "reach": 0, "ok": true}] as Array[Dictionary])
	_flow(0.6)
	_look(Vector3(8.5, 0.6, 6.5), 7.5, 36.0)
	await _shot("lifted")
	view.things.set_lifted([] as Array[Vector2i])
	view.things.clear_ghost()
	view.things.set_marks([] as Array[Vector2i])
	a.cell = Vector2i(9, 8)
	view.things._log_seen = -1
	_flow(0.24)
	_look(Vector3(9.0, 0.6, 8.0), 7.5, 36.0)
	await _shot("moving")


## 시험대 화면: 멀쩡한 말, 다른 말, 말하는 중
func _job_scope() -> void:
	await _floor()
	for i in 3:
		_belt(4 + i * 4, 6, 0, 1)
		var b := _put(&"tester", 5 + i * 4, 6, 0)
		_belt(6 + i * 4, 6, 0, 1)
		_item(4, 5 + i * 4, 6, 5, 0, Sim.TALK if i > 0 else 0)
		b.duration = 60 if i > 0 else 20
		b.progress = [19, 26, 59][i]
	_show()
	_flow(0.4)
	_look(Vector3(9.5, 0.6, 6.5), 6.6, 38.0)
	await _shot("scope")
	_home()
	await _shot("scope_home")


# ---------------------------------------------------------------- 내려앉기와 일하는 차례

func _job_land() -> void:
	await _floor()
	_belt(3, 6, 0, 3)
	_show()
	_flow(0.3)
	sim.take_events()
	sim.place(&"winder", Vector2i(8, 5), 0)
	view.on_events(sim.take_events())
	_look(Vector3(9.0, 0.7, 6.0), 6.4, 30.0, -10.0)
	for step: Array in [["fall", 0.13], ["hit", 0.13], ["dust", 0.15]]:
		_flow(step[1])
		print("먼지 %d개" % view.things.fx._puffs.size())
		await _shot("land_" + step[0])


## 조립기가 하나를 만드는 네 때. 손과 머리가 진행과 맞는지 본다.
func _job_work() -> void:
	await _floor()
	_three(5, 0.0)
	_show()
	var b := sim.building_at(Vector2i(12, 5))
	_look(Vector3(13.0, 1.0, 6.0), 4.0, 34.0, 12.0)
	for step: float in [0.27, 0.48, 0.70, 0.96]:
		b.progress = int(b.duration * step)
		_flow(0.1)
		await _shot("work_%02d" % int(step * 100))


# ---------------------------------------------------------------- 빠르기

func _numbers(view_on: bool) -> Dictionary:
	view.things.visible = view_on
	var rid := stage.get_viewport_rid()
	var script: Array[float] = []
	var gpu: Array[float] = []
	var cpu: Array[float] = []
	var whole: Array[float] = []
	for frame in 110:
		if frame % 3 == 0:
			sim.tick += 1
			for it: Sim.Item in sim.items.values():
				it.pos = (it.pos + 1) % 3 + int(it.id % 3) * 3
			for b: Sim.Building in sim.buildings.values():
				if b.size.x == 2:
					b.progress = (b.progress + 1) % b.duration
		var a := Time.get_ticks_usec()
		view.advance(1.0 / 60.0)
		view.render(frame % 3 / 3.0)
		var c := Time.get_ticks_usec()
		await get_tree().process_frame
		var d := Time.get_ticks_usec()
		RenderingServer.force_draw(false)
		var e := Time.get_ticks_usec()
		if frame >= 30:
			script.append((c - a) * 0.001)
			whole.append((c - a + e - d) * 0.001)
			gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
			cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
	var out := {}
	for row: Array in [["script", script], ["gpu", gpu], ["cpu", cpu], ["whole", whole]]:
		(row[1] as Array).sort()
		out[row[0]] = row[1][row[1].size() / 2]
	for kind: Array in [["보임", RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE], ["그림자", RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW]]:
		out[kind[0]] = [RenderingServer.viewport_get_render_info(rid, kind[1], RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
			RenderingServer.viewport_get_render_info(rid, kind[1], RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)]
	return out


## 물건 480개와 기계 20대(물든 것 넷)가 도는 동안. 바닥에 놓인 것을 끈 값과 견준다.
func _job_speed() -> void:
	await _crowd()
	var on := await _numbers(true)
	print("물건 %d개 가운데 그린 것 %d개, 기계 %d대, 벨트 %d칸" % [sim.items.size(), view.things.items.drawn_count(), view.things.visuals.size(), view.things.belts.count])
	await _shot("speed")
	for part: String in ["물건", "물건의 해 그림자", "기계", "벨트"]:
		var nodes: Array = [view.things.items] if part == "물건" else ([view.things.belts] if part == "벨트" else (view.things.visuals.values() if part == "기계" else []))
		for node: Node3D in nodes:
			node.visible = false
		if part == "물건의 해 그림자":
			for node: MultiMeshInstance3D in view.things.items.get_children():
				node.set_meta("cast", node.cast_shadow)
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var less := await _numbers(true)
		print("  %s 빼면: 그래픽카드 %.2f, 화면 계산 %.2f, 보임 %s, 그림자 %s" % [part, less.gpu, less.script, less["보임"], less["그림자"]])
		for node: Node3D in nodes:
			node.visible = true
		if part == "물건의 해 그림자":
			for node: MultiMeshInstance3D in view.things.items.get_children():
				node.cast_shadow = node.get_meta("cast")
	var off := await _numbers(false)
	for key: String in ["script", "gpu", "cpu", "whole"]:
		print("%s 가운데값 %.2fms (바닥 위를 끄면 %.2fms)" % [{"script": "화면 계산", "gpu": "그래픽카드", "cpu": "그리기 명령 준비", "whole": "전체"}[key], on[key], off[key]])
	for key: String in ["보임", "그림자"]:
		print("%s: 그리기 명령 %d번(끄면 %d번), 삼각형 %d(끄면 %d)" % [key, on[key][0], off[key][0], on[key][1], off[key][1]])
	_ok(on.whole < 16.667, "가운데값이 60장(16.7ms) 안에 든다")
	_ok(view.things.items.drawn_count() == sim.items.size(), "물건을 빠짐없이 그린다")


# ---------------------------------------------------------------- 떨림과 빽빽한 줄

## 말하는 재료가 기본 거리에서도 떠는 게 보이는지: 여섯 장에 걸쳐 둘레 화소가 얼마나 바뀌는지 잰다.
func _job_shake() -> void:
	await _floor()
	for i in 8:
		_put(&"belt", 3 + i, 4, 0)
		_item(i / 2 % 4, 3 + i, 4, 5, 0, Sim.TALK if i % 2 == 1 else 0)
	_show()
	_home()
	var shots: Array[Image] = []
	for i in 27:  # 떠는 세기가 1.3초에 한 번 오르내린다. 한 번을 다 봐야 물건마다 고르게 잰다.
		sim.tick += 1
		view.advance(0.05)
		view.render(0.0)
		shots.append(await _grab())
	var still: Array[float] = []
	var shaky: Array[float] = []
	for i in 8:
		var p := Vector2i(view.camera.unproject_position(Vector3(3.5 + i, 0.44, 4.5)))
		var sum := 0.0
		for n in range(1, shots.size()):
			for y in range(-16, 17):
				for x in range(-20, 21):
					var q := p + Vector2i(x, y)
					sum += absf(shots[n].get_pixelv(q).get_luminance() - shots[n - 1].get_pixelv(q).get_luminance())
		sum /= (shots.size() - 1) * 33.0 * 41.0
		(shaky if i % 2 == 1 else still).append(sum)
	print("한 틱에 바뀌는 밝기: 가만한 재료 %s, 말하는 재료 %s" % [still.map(func(v: float) -> String: return "%.4f" % v), shaky.map(func(v: float) -> String: return "%.4f" % v)])
	# 가만한 재료 둘레에서 바뀌는 것은 흐르는 벨트 화살표다. 화살표가 걸리는 정도는 칸마다 달라 넷을 고르게 친다. 그보다 두 배 반은 커야 눈에 걸린다.
	var belt: float = still.reduce(func(a: float, b: float) -> float: return a + b) / still.size()
	for i in 4:
		_ok(shaky[i] > belt * 2.5, "%s: 말하는 쪽이 눈에 띄게 떤다" % ["알갱이", "구리선", "케이스", "스피커"][i])


## 빽빽이 붙은 줄 가운데에 그림자 없는 것이 하나씩 섞여 있어도 가려지는지
func _job_dense() -> void:
	await _floor()
	for row in 5:
		for i in 9:
			_put(&"belt", 4 + i, 2 + row * 2, 0)
			for pos: int in [7, 3]:
				_item([4, 3, 1, 0, 2][row], 4 + i, 2 + row * 2, pos, 0, Sim.NOSHADOW if i % 3 == 1 and pos == 3 else 0)
	_show()
	_home()
	var img := await _shot("dense")
	if img != null:
		img.get_region(Rect2i(360, 330, 640, 520)).save_png("res://shots/m_dense_crop.png")


## 실제 판에서 거꾸로 가는 인터폰. 열둘에 하나 나오는 것을 이 검사에서만 모두 나오게 하고, 화면과 함께 돌리다가 처음 돌아서면 찍는다.
func _job_reverse() -> void:
	await _floor()
	if view != null:
		view.queue_free()
	var data := Scenario.load_balance()
	data["anomalies"]["reverse"]["one_in"] = 1
	sim = Sim.new(data, 1994, true)
	var player := Scenario.load_file("res://tools/scenarios/night_good.json")
	view = View.new()
	stage.add_child(view)
	view.set_process(false)
	view.setup(sim)
	view.advance(0.0)
	var found: Sim.Item = null
	var turned := false
	var began := Time.get_ticks_msec()
	while found == null and sim.ending() == &"" and Time.get_ticks_msec() - began < 45000:
		player.pump(sim)
		sim.step()
		view.on_events(sim.take_events())
		var back: Array = sim.items.values().filter(func(it: Sim.Item) -> bool: return it.reversing)
		turned = turned or not back.is_empty()
		if turned or sim.tick % 200 == 0:
			view.advance(0.05)
			view.render(0.0)
		for it: Sim.Item in back:
			# 땅속이나 기계 뒤 말고, 트인 벨트에서 남의 위를 넘어갈 때
			var b := sim.building_at(it.cell)
			var tr: Object = view.things.items.tracks.get(it.id)
			if b != null and b.type == &"belt" and tr != null and not tr.hidden and tr.lift > 0.12:
				found = it
	_ok(found != null, "거꾸로 가는 것이 실제 판에서 나온다 (틱 %d)" % sim.tick)
	if found == null:
		return
	var tr: Object = view.things.items.tracks.get(found.id)
	_ok(tr != null and not tr.hidden, "그 물건을 그리고 있다")
	await _shot("reverse_home")
	if tr != null:
		_look(tr.shown, 5.0)
		await _shot("reverse")


## 물건 480개, 기계 20대, 벨트 160칸
func _crowd() -> void:
	await _floor()
	for i in 20:
		var b := _put(TWO[i % 3], (i % 10) * 2, 2 if i < 10 else 7, 0)
		b.duration = 160 if i % 3 == 2 else 80
		b.progress = i * 7 % b.duration
		b.taint = 3 if i % 5 == 4 else (i % 3 if i % 2 == 0 else 0)
		for kind: int in ([Sim.Kind.CASE, Sim.Kind.SPEAKER] if i % 3 == 2 else [i % 3]):
			b.in_buf[kind] = [0, 0] as Array[int]
	var n := 0
	for y: int in [0, 1, 4, 5, 6, 9, 10, 11]:
		for x in Sim.COLS:
			var dir := 0 if y % 2 == 0 else 2
			_put(&"belt", x, y, dir)
			for pos: int in [6, 3, 0]:
				var it := _item(n % 5, x, y, pos, dir, [0, 0, Sim.TALK, Sim.NOSHADOW][n % 4])
				it.id = n + 3
				n += 1
	var all := sim.items.values()
	sim.items.clear()
	for it: Sim.Item in all:
		sim.items[it.id] = it
	_show()
	RenderingServer.viewport_set_measure_render_time(stage.get_viewport_rid(), true)
	_flow(0.3)


func _gpu(frames: int) -> float:
	var rid := stage.get_viewport_rid()
	var all: Array[float] = []
	for i in frames:
		view.advance(1.0 / 60.0)
		view.render(i % 3 / 3.0)
		await get_tree().process_frame
		RenderingServer.force_draw(false)
		if i >= 6:
			all.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
	all.sort()
	return all[all.size() / 2]


## 무엇이 그래픽카드를 쓰는지. 켠 것과 끈 것을 번갈아 여러 번 재서, 다른 일이 섞여도 차이는 남게 한다.
func _job_cost() -> void:
	await _crowd()
	var t: Object = view.things
	var casts: Array = []
	var bodies: Array = []
	for node: Node in t.items.get_children():
		if node is MultiMeshInstance3D:
			(casts if node.material_override != null else bodies).append(node)
	var stains: Array = []
	var shades: Array = []
	for v: Object in t.visuals.values():
		if v._stain != null:
			stains.append(v._stain)
		if v._shade != null:
			shades.append(v._shade)
	var parts := {"물건 몸": bodies, "물건 밑 그림자": casts, "벨트": [t.belts], "기계 전부": t.visuals.values(), "기계 해 그림자": shades, "기계 얼룩": stains}
	for name: String in parts:
		var gaps: Array[float] = []
		var base: Array[float] = []
		for turn in 5:
			var on := await _gpu(16)
			for node: Node3D in parts[name]:
				node.visible = false
			var off := await _gpu(16)
			for node: Node3D in parts[name]:
				node.visible = true
			gaps.append(on - off)
			base.append(on)
		gaps.sort()
		base.sort()
		print("  %s: %.2fms (전체 %.2f, 차이 %.2f~%.2f)" % [name, gaps[2], base[2], gaps[0], gaps[4]])


## 물건을 성긴 모양으로 그릴 때 얼마나 싸지고 얼마나 달라 보이는지
func _job_lod() -> void:
	await _crowd()
	var nodes: Array = view.things.items.get_children().filter(func(n: Node) -> bool: return n is MultiMeshInstance3D)
	var was: float = nodes[0].lod_bias
	for bias: float in [0.5, 0.3, 0.18, 0.1]:
		var gaps: Array[float] = []
		var tris := 0
		for turn in 5:
			var on := await _gpu(16)
			for n: MultiMeshInstance3D in nodes:
				n.lod_bias = bias
			var off := await _gpu(16)
			tris = RenderingServer.viewport_get_render_info(stage.get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
			if turn == 4:
				var img := await _grab()
				img.get_region(Rect2i(380, 660, 420, 200)).save_png("res://shots/m_lod_%d.png" % int(bias * 100))
			for n: MultiMeshInstance3D in nodes:
				n.lod_bias = was
			gaps.append(on - off)
		gaps.sort()
		print("  성김 %.2f: %.2fms 싸짐 (%.2f~%.2f), 보이는 삼각형 %d" % [bias, gaps[2], gaps[0], gaps[4], tris])
	var img := await _grab()
	img.get_region(Rect2i(380, 660, 420, 200)).save_png("res://shots/m_lod_full.png")


## 큰 기계 몸통을 성긴 모양으로 그릴 때
func _job_lodm() -> void:
	await _crowd()
	var nodes: Array = view.things.visuals.values().filter(func(v: Object) -> bool: return v._shade != null).map(func(v: Object) -> Node: return v._body)
	var was: float = nodes[0].lod_bias
	for bias: float in [1.0, 0.55, 0.35, 0.22]:
		for n: MeshInstance3D in nodes:
			n.lod_bias = bias
		await _gpu(8)
		var tris := RenderingServer.viewport_get_render_info(stage.get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
		(await _grab()).get_region(Rect2i(180, 300, 640, 380)).save_png("res://shots/m_lodm_%d.png" % int(bias * 100))
		print("  성김 %.2f: 보이는 삼각형 %d" % [bias, tris])
	for n: MeshInstance3D in nodes:
		n.lod_bias = was
