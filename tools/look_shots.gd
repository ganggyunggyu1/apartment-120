extends Node
## 공장 화면의 사진과 시간. 글자판 없이 3D만 그린다. 창은 안 뜬다.
## tools/render.py 58 res://tools/look_shots.tscn <할 일...> [--state=truck9] [--size=1920x1080] [--out=res://shots]
##   home orbit low near dock wall wide back block focus    사진(정해 둔 자리)
##   street side top cat                                    마당, 옆, 위, 고양이
##   grid see dark leave                                    칸줄, 가린 기계, 식은 공장, 트럭이 떠난 뒤
##   look 이름 x y z yaw pitch far [이름 ...]                 아무 자리에서나 한 장(각도는 도)
##   speed [자리...]                                         한 장에 걸리는 시간
##   cost [이름...]                                          하나씩 꺼 보며 무엇이 시간을 먹는지
##   weigh                                                  덩어리마다 세모 수
##
## 판은 tools/scenarios/<state>.save.json 에서 읽는다(truck5, truck9, truck9_sick). new면 첫 화면이다.

const FPS := 30
## 자리: 바라보는 점, yaw, pitch(도), 거리
const SPOTS := {
	"orbit": [Vector3(9.5, 0, 5.0), 38.0, 34.0, 20.0],
	"low": [Vector3(9.0, 1.4, 3.6), -24.0, 13.0, 15.0],
	"near": [Vector3(8.0, 0.5, 4.6), -30.0, 30.0, 7.0],
	"dock": [Vector3(20.4, 0.6, 5.6), -32.0, 24.0, 10.0],
	"wall": [Vector3(11.8, 1.6, -1.0), -8.0, 14.0, 7.5],
	"desk": [Vector3(5.4, 1.4, -1.0), 6.0, 14.0, 7.5],
	"wide": [Vector3(10.0, 2.0, 3.0), -26.0, 22.0, 62.0],
	"top": [Vector3(10.0, 0, 5.0), 0.0, 80.0, 40.0],
	"back": [Vector3(10.0, 0, 5.5), 180.0, 34.0, 24.0],
	"side": [Vector3(10.0, 0, 5.5), 90.0, 26.0, 26.0],
	"street": [Vector3(10.0, 5.0, -3.0), 10.0, 7.0, 16.0],
	"cat": [Vector3(9.1, 0.2, 12.3), 10.0, 26.0, 3.0],
}

var view: FactoryView
var sim: FactorySim
var stage := SubViewport.new()
var out := "res://shots"
var extent := Vector2i(1600, 900)
var state := "truck9"
var _debt := 0.0


func _ready() -> void:
	RenderingServer.render_loop_enabled = false
	var jobs: Array[String] = []
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		elif arg.begins_with("--state="):
			state = arg.trim_prefix("--state=")
		elif arg.begins_with("--scale="):
			stage.scaling_3d_scale = float(arg.trim_prefix("--scale=")) / 100.0   # 설정의 그림 배율과 같은 값
		elif arg.begins_with("--size="):
			var p := arg.trim_prefix("--size=").split("x")
			extent = Vector2i(int(p[0]), int(p[1]))
		else:
			jobs.append(arg)
	var born := Time.get_ticks_msec()
	stage.size = extent
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	stage.own_world_3d = true
	add_child(stage)
	view = FactoryView.new()
	stage.add_child(view)
	view.set_process(false)
	# 놀이 화면과 같이 아래 104픽셀은 도구 줄이 쓴다
	view.set_safe_area(Rect2(0, 0, extent.x, extent.y * 796.0 / 900.0))
	print("모형 만들기 %.1f초" % ((Time.get_ticks_msec() - born) / 1000.0))
	await get_tree().process_frame
	_load(state)
	match jobs[0]:
		"speed":
			_speed(jobs.slice(1))
		"cost":
			_cost(jobs.slice(1))
		"weigh":
			_weigh()
		"look":
			for i in range(1, jobs.size(), 7):
				var v := jobs.slice(i + 1, i + 7).map(func(s: String) -> float: return float(s))
				view.look_from(Vector3(v[0], v[1], v[2]), v[3], v[4], v[5])
				_still()
				await _save(jobs[i])
		_:
			for job in jobs:
				await _one(job)
	print("끝 %.1f초" % (Time.get_ticks_msec() / 1000.0))
	get_tree().quit()


func _load(name: String) -> void:
	if name == "new":
		sim = FactorySim.new(SimScenario.load_balance(), 1994, true)
	else:
		sim = SimScenario.load_state("res://tools/scenarios/%s.save.json" % name)
	if sim == null:
		push_error("판을 못 읽음: " + name)
		get_tree().quit(1)
		return
	view.setup(sim)
	for i in 75:
		_tick(1.0 / FPS)


## 화면 한 장만큼 제 속도로
func _tick(delta: float) -> void:
	_debt += delta * FactorySim.TICKS_PER_SEC
	while _debt >= 1.0:
		_debt -= 1.0
		sim.step()
		view.on_events(sim.take_events())
	view.advance(delta)
	view.render(_debt)


## 카메라만 가만히 둔 채 벽이 사라지는 것과 등이 자리를 잡게 한다.
func _still() -> void:
	for i in 12:
		view.advance(0.1)
		view.render(_debt)


func _grab() -> Image:
	await get_tree().process_frame
	RenderingServer.force_draw(false)
	return stage.get_texture().get_image()


func _save(name: String) -> void:
	await _grab()
	var image := await _grab()
	image.save_png("%s/%s_%s.png" % [out, "look", name])
	print("저장 look_%s.png  거리 %.1f" % [name, view.rig.shown().far])


func _one(job: String) -> void:
	if SPOTS.has(job):
		var s: Array = SPOTS[job]
		view.look_from(s[0], s[1], s[2], s[3])
		_still()
		if job == "cat":
			# 가운데쯤 앉아 두리번거릴 때
			view.room.life._clock = 28.0
			view.room.life.animate(sim, 0.0)
		await _save(job)
		return
	view.reset_camera()
	view.settle_camera()
	_still()
	match job:
		"home":
			await _save("home_" + state)
		"leave":
			# 트럭이 떠난 뒤: 배관을 오르는 빛, 켜지는 창, 다녀가는 지게차
			for i in 12000:
				sim.step()
				view.on_events(sim.take_events())
				if sim.truck.state != &"loading":
					break
			view.look_from(Vector3(11.0, 2.6, 0.0), -10.0, 20.0, 19.0)
			for i in 4:
				for n in 42:
					_tick(1.0 / FPS)
				await _save("leave_%d" % i)
			for i in 1200:
				_tick(1.0 / FPS)
				if view.room.life._lift_time > 7.0:
					break
			print("지게차 ", view.room.life._lift.visible, " 트럭 ", sim.truck.index, " ", sim.truck.state)
			view.look_from(Vector3(20.6, 0.6, 3.6), -26.0, 26.0, 10.0)
			for i in 30:
				view.advance(0.1)
			await _save("leave_lift")
		"grid":
			view.set_grid(true)
			_still()
			await _save("grid")
			view.set_grid(false)
		"dark":
			view.set_mood(1.0, true)
			_still()
			await _save("dark")
			view._read_mood(true)
		"block":
			for b in 3:
				view.show_block(b, 20.0)
				for i in 80:
					view.advance(0.05)
				view.render(_debt)
				await _save("block%d" % (101 + b))
				view.settle_camera()
		"see":
			for b: FactorySim.Building in sim.buildings.values():
				if b.type == &"assembler" and b.cell.y > 2:
					var hidden := b.cell + Vector2i(0, -1)
					if sim.building_at(hidden) != null and sim.building_at(hidden).size.x == 2:
						continue
					view.rig.dolly(2.0, view.cell_to_screen(b.cell))
					view.settle_camera()
					await _save("see_off")
					view.point_at(view.cell_to_screen(hidden))
					_still()
					await _save("see_on")
					view.point_at(Vector2.INF)
					break
		"focus":
			for b: FactorySim.Building in sim.buildings.values():
				if b.type == &"assembler":
					view.focus_cell(b.cell, 20.0)
					for i in 60:
						view.advance(0.05)
					view.render(_debt)
					await _save("focus")
					view.skip_focus()
					for i in 60:
						view.advance(0.05)
					break
		_:
			print("모르는 할 일 ", job)


# ---------------------------------------------------------------- 시간

func _speed(only: Array) -> void:
	RenderingServer.viewport_set_measure_render_time(stage.get_viewport_rid(), true)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)   # 60Hz에 묶이면 GPU가 느리게 돈다
	var names: Array = ["home", "orbit", "near", "wide", "low"] if only.is_empty() else only
	for name: String in names:
		if name == "home":
			view.reset_camera()
			view.settle_camera()
		else:
			var s: Array = SPOTS[name]
			view.look_from(s[0], s[1], s[2], s[3])
		_still()
		var took := PackedFloat64Array()
		var gpu := PackedFloat64Array()
		var cpu := PackedFloat64Array()
		for i in 130:
			var t0 := Time.get_ticks_usec()
			_tick(1.0 / 60.0)
			var t1 := Time.get_ticks_usec()
			RenderingServer.force_draw(false, 1.0 / 60.0)
			RenderingServer.force_sync()
			if i >= 10:
				took.append((Time.get_ticks_usec() - t0) / 1000.0)
				cpu.append((t1 - t0) / 1000.0)
				gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(stage.get_viewport_rid()))
		for a: PackedFloat64Array in [took, gpu, cpu]:
			a.sort()
		print("%s %s 배율 %.2f: 한 장 가운데 %.2fms, 빠른 10%% %.2f, 느린 5%% %.2f | GPU 가운데 %.2f | 화면 맞추기 %.2f | 삼각형 %d, 호출 %d" % [name, extent, stage.scaling_3d_scale, took[60], took[12], took[114], gpu[60], cpu[60], _info(0, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME), _info(0, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)])


func _info(kind: int, what: int) -> int:
	return RenderingServer.viewport_get_render_info(stage.get_viewport_rid(), kind, what)


## 하나씩 꺼 보며 무엇이 시간을 먹는지 본다. 컴퓨터가 바빠서 켠 것과 끈 것을 번갈아 잰다.
func _cost(only: Array) -> void:
	RenderingServer.viewport_set_measure_render_time(stage.get_viewport_rid(), true)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	view.reset_camera()
	view.settle_camera()
	_still()
	var l := view.lighting
	var hide := func(node: Node3D) -> Array: return [func() -> void: node.visible = false, func() -> void: node.visible = true]
	var tests := {
		"그대로": [func() -> void: pass, func() -> void: pass],
		"조명 없이": [func() -> void: stage.debug_draw = Viewport.DEBUG_DRAW_UNSHADED, func() -> void: stage.debug_draw = Viewport.DEBUG_DRAW_DISABLED],
		"MSAA": [func() -> void: stage.msaa_3d = Viewport.MSAA_DISABLED, func() -> void: stage.msaa_3d = Viewport.MSAA_2X],
		"윤곽 다듬기": [func() -> void: stage.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED, func() -> void: stage.screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA],
		"윤곽을 FXAA로": [func() -> void: stage.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA, func() -> void: stage.screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA],
		"그림자 딱딱하게": [func() -> void: RenderingServer.positional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_HARD), func() -> void: RenderingServer.positional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_LOW)],
		"그림자 덜 부드럽게": [func() -> void: RenderingServer.positional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW), func() -> void: RenderingServer.positional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_LOW)],
		"번짐": [func() -> void: l.env.glow_enabled = false, func() -> void: l.env.glow_enabled = true],
		"초점 흐림": [func() -> void: view.camera.attributes = null, func() -> void: view.camera.attributes = view._attr],
		"작은 등": [func() -> void: _each(view.find_children("*", "OmniLight3D", true, false), false), func() -> void: _each(view.find_children("*", "OmniLight3D", true, false).filter(func(n: OmniLight3D) -> bool: return n.light_energy > 0.0), true)],
		"색 맞추기": [func() -> void: l.env.adjustment_enabled = false, func() -> void: l.env.adjustment_enabled = true],
		"안개": [func() -> void: l.env.fog_enabled = false, func() -> void: l.env.fog_enabled = true],
		"주된 빛": hide.call(l.key),
		"그림자": [func() -> void: l.key.shadow_enabled = false, func() -> void: l.key.shadow_enabled = true],
		"갓등": hide.call(l.bench),
		"빛줄기": [func() -> void: _each(l._shafts + l._warm, false), func() -> void: _each(l._shafts + l._warm, true)],
		"먼지": [func() -> void: _each(l.find_children("*", "MultiMeshInstance3D", true, false), false), func() -> void: _each(l.find_children("*", "MultiMeshInstance3D", true, false), true)],
		"둘레 동네": hide.call(view.room.city),
		"아파트": [func() -> void: _towers(false), func() -> void: _towers(true)],
		"껍데기와 아파트": hide.call(view.room.shell),
		"사는 것": hide.call(view.room.life),
		"바닥에 놓인 것": hide.call(view.things),
		"벨트": hide.call(view.things.belts),
		"물건": hide.call(view.things.items),
		"기계": [func() -> void: _each(view.things.visuals.values(), false), func() -> void: _each(view.things.visuals.values(), true)],
	}
	# 덩어리 하나하나. 이름 대신 "동네#번호", "껍데기#번호"로 부른다
	for pair: Array in [["동네", view.room.city], ["껍데기", view.room.shell], ["뒤", view.room.shell.groups[&"back"]]]:
		for i in (pair[1] as Node).get_child_count():
			if "%s#" % pair[0] in only or "%s#%d" % [pair[0], i] in only:
				tests["%s#%d" % [pair[0], i]] = hide.call(pair[1].get_child(i))
				only.append("%s#%d" % [pair[0], i])
	var sums := {}
	for name: String in tests.keys():
		if not only.is_empty() and not name in only:
			tests.erase(name)
		else:
			sums[name] = PackedFloat64Array()
	for turn in 5:
		for name: String in tests:
			tests[name][0].call()
			for i in (14 if turn > 0 else 6):
				RenderingServer.force_draw(false, 1.0 / 60.0)
				RenderingServer.force_sync()
				if i >= 5 and turn > 0:
					sums[name].append(RenderingServer.viewport_get_measured_render_time_gpu(stage.get_viewport_rid()))
			tests[name][1].call()
	for name: String in tests:
		var a: PackedFloat64Array = sums[name]
		a.sort()
		print("%s 끔: 가운데 %.2fms, 빠른 10%% %.2fms" % [name, a[a.size() / 2], a[a.size() / 10]])
	for kind: int in [RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW]:
		print("삼각형 %d, 호출 %d" % [_info(kind, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME), _info(kind, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)])


func _towers(on: bool) -> void:
	for t in view.room.towers:
		t.visible = on


func _each(nodes: Array, on: bool) -> void:
	for n: Node3D in nodes:
		n.visible = on


## 덩어리마다 세모가 몇 개인지. 많은 것부터 적는다.
func _weigh() -> void:
	var rows := []
	for node: Node in view.find_children("*", "GeometryInstance3D", true, false):
		var mesh: Mesh = null
		var many := 1
		if node is MeshInstance3D:
			mesh = node.mesh
		elif node is MultiMeshInstance3D and node.multimesh != null:
			mesh = node.multimesh.mesh
			many = node.multimesh.visible_instance_count if node.multimesh.visible_instance_count >= 0 else node.multimesh.instance_count
		if mesh == null or not (node as Node3D).is_visible_in_tree():
			continue
		var faces := 0
		for i in mesh.get_surface_count():
			var n := (mesh as ArrayMesh).surface_get_array_index_len(i) if mesh is ArrayMesh else 6
			faces += (n if n > 0 else (mesh as ArrayMesh).surface_get_array_len(i)) / 3
		rows.append([faces * many, faces, many, str(view.get_path_to(node))])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for r: Array in rows.slice(0, 34):
		print("세모 %7d = %6d x %4d  %s" % r)
