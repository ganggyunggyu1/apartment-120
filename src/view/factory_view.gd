class_name FactoryView
extends Node3D
## 공장 화면 전부. 계산(FactorySim)을 읽기만 하고 바꾸지 않는다.
##
## 쓰는 순서: add_child(view) -> view.setup(sim) -> 매 프레임 view.render(alpha), 이벤트가 있으면 view.on_events(events).
## 카메라와 연출은 _process의 실제 시간으로 움직여서 공장을 멈춰도 확대, 이동, 놓기 연출이 된다.
##
## 이 파일은 묶음이다. 카메라는 rig(camera_rig.gd), 바닥에 놓인 것은 things(floor_layer.gd), 건물 껍데기와 아파트는 room이 맡고
## 여기서는 빛과 흐림을 셈한 뒤 부르는 쪽에 같은 이름으로 넘겨준다.

signal ending_finished

const Sim := preload("res://src/sim/factory_sim.gd")
const Lighting := preload("res://src/view/lighting.gd")
const Floor := preload("res://src/view/floor_layer.gd")
const Room := preload("res://src/view/room.gd")
const DeskItem := preload("res://src/view/desk_item.gd")
const Ending := preload("res://src/view/ending_stage.gd")
const Rig := CameraRig.Rig

const NOWHERE := Vector2i(-1, -1)
## 앞을 가린 기계를 비치게 하는 정도
const SEE_THROUGH := 0.72
## 트럭마다 새벽이 가까운 정도. 일곱째 트럭에서 반장이 창밖이 훤해진다고 한다. 열째부터는 야근이다
const DAWN: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.15, 0.4, 0.6, 0.8, 0.9, 1.0]
const DAWN_PACE := 0.012          ## 1초에 이만큼씩 옅어진다

var sim: Sim
var rig: CameraRig
var things: Floor
var room: Room
var lighting: Lighting
## 화면 흔들림 설정. 끄면 카메라가 어떤 까닭으로도 떨리지 않는다
var shaking := true:
	set(on):
		shaking = on
		if not on and rig != null:
			rig.still()

var _attr: CameraAttributesPractical
var _ending: Ending
var _blur := 1.0
var _focus_id := 0                 # 비추고 있는 기계 id. 0이면 없음
var _pending := 0.0
var _clock := 0.0
var _grid := false                 # 놀이가 켠 칸줄
var _grid_shown := 0.0
var _ghosted := false
var _pointer := Vector2.INF        # 마우스가 가리키는 화면 점
var _veiled := {}                  # 비치게 한 기계 id -> 지금 정도

# 바깥(놀이, 결말, 검사 도구)이 부르는 옛 이름
var camera: Camera3D:
	get: return rig.camera
var belts: Floor.BeltLayer:
	get: return things.belts
var items: Floor.ItemLayer:
	get: return things.items
var visuals: Dictionary:
	get: return things.visuals
var _claws: Array:
	get: return things.claws
var _goal: Rig:
	get: return rig._goal


func _init() -> void:
	lighting = Lighting.new()
	add_child(lighting)
	room = Room.new()
	add_child(room)
	room.finish(lighting)
	things = Floor.new()
	add_child(things)
	room.fx = things.fx
	rig = CameraRig.new()
	_attr = CameraAttributesPractical.new()
	rig.camera.attributes = _attr
	add_child(rig)


func _ready() -> void:
	var port := get_viewport()
	port.msaa_3d = Viewport.MSAA_2X
	port.screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA
	port.mesh_lod_threshold = 1.0
	# 그림자를 드리우는 등은 하나라 그림 전체를 그 등에 준다
	port.positional_shadow_atlas_size = 8192
	port.positional_shadow_atlas_16_bits = false
	port.set_positional_shadow_atlas_quadrant_subdiv(0, Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_1)
	for i in range(1, 4):
		port.set_positional_shadow_atlas_quadrant_subdiv(i, Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_4)
	RenderingServer.positional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW)
	RenderingServer.light_projectors_set_filter(RenderingServer.LIGHT_PROJECTOR_FILTER_LINEAR)
	RenderingServer.camera_attributes_set_dof_blur_quality(RenderingServer.DOF_BLUR_QUALITY_LOW, false)
	RenderingServer.camera_attributes_set_dof_blur_bokeh_shape(RenderingServer.DOF_BOKEH_BOX)
	camera.make_current()
	_dress_camera(0.0)


func _process(delta: float) -> void:
	advance(delta)


## 공장을 이 화면에 붙인다. 새 판을 시작하거나 이어 할 때 다시 불러도 된다.
func setup(new_sim: Sim) -> void:
	sim = new_sim
	if _ending != null:
		_ending.queue_free()
		_ending = null
	_stop_focus()
	_clock = sim.tick / float(Sim.TICKS_PER_SEC)
	things.setup(sim)
	room.setup(sim)
	_veiled.clear()
	_read_mood(true)
	_read_dawn(INF)
	set_lights(1.0)
	rig.reset()
	rig.settle()
	_dress_camera(0.0)


## 매 프레임 한 번. alpha는 지난 틱에서 다음 틱까지 0~1.
func render(alpha: float) -> void:
	if sim == null or _ending != null:
		return
	alpha = clampf(alpha, 0.0, 1.0)
	var real := _pending
	_pending = 0.0
	var clock := (sim.tick + alpha) / float(Sim.TICKS_PER_SEC)
	var flow := maxf(0.0, clock - _clock)
	_clock = clock
	things.render(alpha, clock, flow, real)
	room.animate(sim, flow)
	_read_mood(false)
	if flow > 0.0:
		_read_dawn(flow)
		lighting.advance(flow)
	things.fx.advance(flow if flow > 0.0 else 0.0, camera)


## 실제 시간으로 움직이는 것들. 보통 _process가 부른다.
func advance(delta: float) -> void:
	_pending += delta
	things.advance(delta)
	if _ending != null:
		_ending.advance(delta)
		things.fx.advance(delta, camera)
		return
	rig.advance(delta)
	_light_focus()
	_see_through(delta)
	_show_grid(delta)
	_dress_camera(delta)


## 이번에 생긴 이벤트. 놀이가 끼운 것(undone, speed 따위)도 섞여 온다.
func on_events(events: Array[Dictionary]) -> void:
	things.on_events(events)
	if not shaking:
		return
	for e in events:
		match e.type:
			&"truck_arrived", &"truck_left":
				rig.jolt(0.45)
			&"tainted":
				rig.jolt(0.60)
			&"placed":
				if e.what != &"belt":
					rig.jolt(0.22)


# ---------------------------------------------------------------- 화면과 칸

## 화면 점이 가리키는 칸. 바닥 밖이면 (-1,-1).
func screen_to_cell(p: Vector2) -> Vector2i:
	var g := screen_to_floor(p)
	var cell := Vector2i(floori(g.x), floori(g.y))
	if cell.x < 0 or cell.y < 0 or cell.x >= Sim.COLS or cell.y >= Sim.ROWS:
		return NOWHERE
	return cell


## 화면 점이 닿는 바닥의 자리(칸 단위 소수). 바닥 밖도 그대로 준다.
func screen_to_floor(p: Vector2) -> Vector2:
	_pointer = p
	var from := camera.project_ray_origin(p)
	var way := camera.project_ray_normal(p)
	var hit := from - way * (from.y / way.y)
	return Vector2(hit.x, hit.z)


## 바닥의 자리(칸 단위 소수)가 화면 어디인지. 카메라 뒤면 Vector2.INF
func floor_to_screen(g: Vector2) -> Vector2:
	return place_to_screen(Vector3(g.x, 0, g.y))


## 3D 자리가 화면 어디인지. 카메라 뒤이거나 유한하지 않으면 Vector2.INF
func place_to_screen(p: Vector3) -> Vector2:
	return Vector2.INF if not p.is_finite() or camera.is_position_behind(p) else camera.unproject_position(p)


## 칸 가운데의 화면 자리.
func cell_to_screen(cell: Vector2i) -> Vector2:
	return camera.unproject_position(Vector3(cell.x + 0.5, 0, cell.y + 0.5))


## 그 칸에 놓인 것의 윗부분 가운데. 막힌 이유를 띄울 자리로 쓴다. 비어 있으면 칸 가운데.
func label_to_screen(cell: Vector2i) -> Vector2:
	return camera.unproject_position(things.label_place(cell))


## 지금 한 칸의 화면 폭(픽셀). 카메라가 바라보는 자리에서 잰다.
func cell_pixels() -> float:
	return rig.cell_pixels()


## 화면 점 가까이에 있는 물건의 id. 없으면 -1. exact면 물건 몸에 바로 닿은 것만.
func item_at(p: Vector2, exact := false) -> int:
	return things.item_at(p, camera, 0.0 if exact else cell_pixels() * 0.34)


# ---------------------------------------------------------------- 카메라(뜻은 camera_rig.gd)

func set_safe_area(area: Rect2) -> void:
	rig.set_safe(area)


## 그 칸이 open 밖에 가렸으면 보일 만큼만 옮긴다.
func reveal(cell: Vector2i, open: Rect2) -> void:
	rig.reveal(Vector3(cell.x + 0.5, 0, cell.y + 0.5), open)


func pan(pixels: Vector2) -> void:
	rig.pan(pixels)
	_dress_camera(0.0)


func nudge(way: Vector2, delta: float) -> void:
	rig.nudge(way, delta)


func orbit(pixels: Vector2) -> void:
	rig.orbit(pixels)


func turn(steps: int) -> void:
	rig.turn(steps)


func tilt(steps: int) -> void:
	rig.tilt(steps)


func dolly(factor: float, around: Vector2) -> void:
	rig.dolly(factor, around)


func set_zoom_level(level: int, around: Vector2) -> void:
	rig.set_level(level, around)


func zoom_level() -> int:
	return rig.level()


func reset_camera() -> void:
	rig.reset()


func is_home() -> bool:
	return rig.is_home()


func look_from(at: Vector3, yaw_deg: float, pitch_deg: float, far: float) -> void:
	rig.look_from(at, yaw_deg, pitch_deg, far)
	_dress_camera(0.0)


func settle_camera() -> void:
	rig.settle()
	_stop_focus()
	_dress_camera(0.0)


func home_rig() -> Rig:
	return rig.home()


func aim_rig(to: Rig) -> void:
	rig.aim(to)
	_dress_camera(0.05)


## 물건 하나를 따라간다. 땅속으로 들어가도 따라가고, 바닥에서 사라지면 그 자리에 선다.
func follow_item(id: int) -> void:
	rig.follow(things.item_place.bind(id))


func unfollow() -> void:
	rig.stop_follow()


func is_following() -> bool:
	return rig.is_following()


## seconds 동안 그 칸의 기계로 다가가 비추고 돌아온다. 공장이 멈춰 있어도 움직인다.
func focus_cell(cell: Vector2i, seconds: float) -> void:
	var b := sim.building_at(cell) if sim != null else null
	var at := Vector3(cell.x + 0.5, 0.0, cell.y + 0.5)
	if b != null:
		at = Vector3(b.cell.x + b.size.x * 0.5, 0.62, b.cell.y + b.size.y * 0.5)
	_stop_focus()
	_focus_id = b.id if b != null else 0
	rig.visit(Rig.make(at, rig.shown().yaw + 0.38, 0.56, CameraRig.FOCUS_FAR), seconds)
	lighting.focus.look_at_from_position(at + Vector3(-1.6, 4.6, -0.6), at, Vector3.FORWARD)


## 동 하나를 멀리서 비추고 돌아온다(한 동이 다 찼을 때).
func show_block(block: int, seconds: float) -> void:
	_stop_focus()
	rig.visit(Rig.make(room.block_place(block), room.block_yaw(block), 0.10, 17.0), seconds)


func is_focusing() -> bool:
	return rig.is_visiting()


## 비추던 것을 그만두고 돌아온다. 아무 단추나 누르면 놀이가 부른다.
func skip_focus() -> void:
	rig.leave()


## 비추는 동안 둘레를 어둡게 하고, 멈춘 공장에서 물든 기계만 혼자 한 바퀴 돌게 한다.
func _light_focus() -> void:
	if _focus_id == 0:
		return
	var w := rig.visit_weight()
	lighting.focus.light_energy = 9.0 * w
	lighting.focus.visible = w > 0.0
	lighting.set_dim(lerpf(1.0, 0.42, w))
	var v: Floor.BuildingVisual = visuals.get(_focus_id)
	if v != null:
		v.restless = rig.visit_part()
	if not rig.is_visiting():
		_stop_focus()


func _stop_focus() -> void:
	if _focus_id == 0:
		return
	var v: Floor.BuildingVisual = visuals.get(_focus_id)
	if v != null:
		v.restless = 0.0
	_focus_id = 0
	lighting.focus.light_energy = 0.0
	lighting.focus.visible = false
	lighting.set_dim(1.0)


## 카메라가 움직인 뒤 벽을 걷고 앞뒤 흐림을 맞춘다.
func _dress_camera(delta: float) -> void:
	var r := rig.shown()
	room.clear_for(camera.position, delta)
	lighting.see_from(r.far)
	# 멀리서 볼수록 모형처럼 앞뒤가 살짝 흐려진다. 짓는 화면에서는 바닥 전체가 또렷하다.
	var clear := lerpf(1.5, 10.0, smoothstep(5.0, 21.0, r.far)) / maxf(_blur, 0.01)
	# 내려다보며 짓는 화면에서는 흐릴 것이 없어서 아예 끈다.
	var amount := 0.055 * minf(_blur, 2.0) * (1.0 - smoothstep(17.0, 21.0, r.far) * smoothstep(0.34, 0.50, r.pitch))
	_attr.dof_blur_far_enabled = amount > 0.004
	_attr.dof_blur_near_enabled = amount > 0.004 and r.far < 12.0
	_attr.dof_blur_far_distance = r.far + clear
	_attr.dof_blur_far_transition = r.far * 0.9 + 2.0
	_attr.dof_blur_near_distance = maxf(0.3, r.far - clear)
	_attr.dof_blur_near_transition = maxf(0.3, r.far * 0.35)
	_attr.dof_blur_amount = amount


## 앞뒤 흐림 세기. 0이면 끈다.
func set_blur(amount: float) -> void:
	_blur = amount
	_dress_camera(0.0)


# ---------------------------------------------------------------- 미리보기와 표시(뜻은 floor_layer.gd)

func set_ghost(type: StringName, cells: Array[Vector2i], dirs: Array[int], ok: bool, reach := 0) -> void:
	_ghosted = true
	things.set_ghost(type, cells, dirs, ok, reach)


func set_ghosts(list: Array[Dictionary]) -> void:
	_ghosted = not list.is_empty()
	things.set_ghosts(list)


func clear_ghost() -> void:
	_ghosted = false
	things.clear_ghost()


func set_marks(cells: Array[Vector2i]) -> void:
	things.set_marks(cells)


## 책상에서 돌려 볼 모형. 이상 증상도 보인다. 원점은 물건 가운데, 폭은 약 1.
func make_item_model(kind: int, mask: int) -> Node3D:
	var model := DeskItem.new()
	model.setup(kind, mask)
	return model


# ---------------------------------------------------------------- 결말

## 결말을 튼다. 끝나면 ending_finished를 보낸다. 그동안 render()는 아무 일도 안 한다.
func play_ending(kind: StringName) -> void:
	clear_ghost()
	set_marks([])
	_stop_focus()
	if kind == &"tainted":
		# 처음부터 다시 지어 보이는 장면이라 등도 멀쩡할 때로 돌려놓는다
		set_mood(0.0, true)
	if _ending != null:
		_ending.queue_free()
	_ending = Ending.new()
	add_child(_ending)
	_ending.finished.connect(func() -> void: ending_finished.emit())
	_ending.start(self, kind)


## 결말을 넘긴다. 결과 글자 뒤의 장면으로 바로 간다. 이미 끝났으면 아무 일도 안 한다.
func skip_ending() -> void:
	if _ending != null:
		_ending.skip()


func show_plan(plan: Dictionary, animated: bool, with_claw: bool) -> void:
	things.show_plan(plan, animated, with_claw)


func first_buildings() -> Array[Sim.Building]:
	return things.first_buildings()


static func copy_building(b: Sim.Building) -> Sim.Building:
	return Floor.copy_building(b)


func real_time() -> float:
	return things.real_time()


# ---------------------------------------------------------------- 빛

## 공장 등 밝기. 1이면 평소, 0이면 창밖 빛만 남는다.
func set_lights(level: float) -> void:
	lighting.set_level(level)
	room.set_level(level)


## 이상이 번진 정도(0~1). 형광등이 하나씩 나가고 색이 식는다. 보통은 물든 기계를 세어 스스로 맞추고, 장면이 직접 부를 수도 있다.
func set_mood(amount: float, at_once := false) -> void:
	_mood_by_hand = true
	lighting.set_mood(amount, PackedVector2Array(), at_once)


var _mood_by_hand := false


## 물든 기계의 몫으로 분위기를 정한다. 눈금 하나와 둘은 조금씩만 친다. 넷이 물들거나 절반이 물들면 끝까지 간다.
func _read_mood(at_once: bool) -> void:
	if at_once:
		_mood_by_hand = false
	if _mood_by_hand:
		return
	var sum := 0.0
	var machines := 0
	var spots := PackedVector2Array()
	for b: Sim.Building in sim.buildings.values():
		if b.size.x < 2:
			continue
		machines += 1
		if b.taint >= 3:
			sum += 1.0
			spots.append(Vector2(b.cell) + Vector2(b.size) * 0.5)
		else:
			sum += 0.12 * b.taint
	lighting.set_mood(sum / clampf(machines * 0.6, 3.0, 7.0), spots, at_once)


## 창밖을 새벽 쪽으로 조금씩 옮긴다. flow는 흐른 공장 시간이고 INF면 바로 맞춘다.
func _read_dawn(flow: float) -> void:
	var goal := DAWN[clampi(sim.truck.index, 0, DAWN.size() - 1)]
	var now := move_toward(lighting.dawn, goal, flow * DAWN_PACE) if is_finite(flow) else goal
	if flow == INF or not is_equal_approx(now, lighting.dawn):
		lighting.dawn = now
		room.city.set_dawn(now)


# ---------------------------------------------------------------- 칸줄과 가린 기계

## 옮기려고 든 기계를 살짝 띄운다. 빈 목록이면 내려놓는다.
func set_lifted(cells: Array[Vector2i]) -> void:
	things.set_lifted(cells)


## 도구를 들었을 때 바닥에 흰 칸줄을 켠다. 미리보기(set_ghost)가 떠 있으면 부르지 않아도 켜진다.
func set_grid(on: bool) -> void:
	_grid = on


func _show_grid(delta: float) -> void:
	_grid_shown = move_toward(_grid_shown, 1.0 if _grid or _ghosted else 0.0, delta * 7.0)
	room.shell.floor_skin.set_shader_parameter("grid_on", _grid_shown)


## 마우스가 가리키는 화면 점. 이 점의 칸을 가린 앞 기계가 비친다. 화면을 벗어나면 Vector2.INF.
## screen_to_cell과 screen_to_floor를 부르면 그 점이 저절로 들어가므로 따로 부르지 않아도 된다.
func point_at(p: Vector2) -> void:
	_pointer = p


func _see_through(delta: float) -> void:
	if sim == null:
		return
	var want := {}
	if _pointer.is_finite() and not rig.is_visiting():
		var from := camera.project_ray_origin(_pointer)
		var way := camera.project_ray_normal(_pointer)
		if way.y < -0.05:
			var hit := from - way * (from.y / way.y)
			var mine := sim.building_at(Vector2i(floori(hit.x), floori(hit.z)))
			for b: Sim.Building in sim.buildings.values():
				if b.size.x < 2 or b == mine:
					continue
				# 칸 가운데가 아니라 둘레까지 봐서 옆 칸을 훑을 때 깜빡이지 않는다
				var box := AABB(Vector3(b.cell.x + 0.1, 0.05, b.cell.y + 0.1), Vector3(b.size.x - 0.2, 1.75, b.size.y - 0.2)).grow(0.12)
				if box.intersects_segment(from, hit) != null:
					want[b.id] = true
	for id: int in want:
		if not _veiled.has(id):
			_veiled[id] = 0.0
	for id: int in _veiled.keys():
		var now := move_toward(float(_veiled[id]), SEE_THROUGH if want.has(id) else 0.0, delta * 5.0)
		var v: Node3D = visuals.get(id)
		if v != null:
			for node: Node in v.find_children("*", "GeometryInstance3D", true, false):
				(node as GeometryInstance3D).transparency = now
		if now <= 0.0 and not want.has(id):
			_veiled.erase(id)
		else:
			_veiled[id] = now
