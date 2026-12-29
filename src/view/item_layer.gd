extends Node3D
## 벨트 위 물건 전부. 종류마다 MultiMesh 둘. 하나는 그림자가 지고, 하나는 그림자 없는 이상품만 담아 그림자가 안 진다.
## 계산은 1초에 20번 움직이고 화면은 그 사이를 이어 그린다.

const Items := preload("res://src/view/item_models.gd")
const Belts := preload("res://src/view/belt_layer.gd")
const Look := preload("res://src/view/look.gd")
const Sim := preload("res://src/sim/factory_sim.gd")

const KINDS := 5
const CLIMB := 0.19         ## 거꾸로 가는 것이 다른 인터폰을 밟고 가는 높이
const UNDER := 0.47         ## 지하 벨트 입구 가운데에서 이만큼 지나면 땅속이라 안 그린다
const SHADE := 0.30         ## 그림자가 눕는 길이(키가 1일 때의 배수를 키로 나눈 값)
const JUMP := 0.17          ## 한 틱에 이보다 멀리 가면 튄 것으로 보고 부드럽게 따라붙인다

## 물건 하나의 화면 쪽 기억
class Track:
	extends RefCounted
	var id: int
	var kind: int
	var mask: int
	var from := Vector2.ZERO    ## 지난 틱 자리
	var to := Vector2.ZERO      ## 이번 틱 자리
	var slip := Vector2.ZERO    ## 튄 만큼. 금방 0이 된다
	var lift := 0.0
	var reversing := false
	var seen := 0
	var cell := Vector2i.ZERO
	var pos := 0
	var to_dir := 0
	var from_dir := 0
	var shown := Vector3.ZERO   ## 지금 화면에 그린 자리
	var yaw_from := 0.0         ## 지난 틱과 이번 틱에 보는 쪽(라디안). 꺾인 벨트에서 같이 돈다
	var yaw_to := 0.0
	var reach := 0              ## 지하 벨트 안이면 그 길이. 밖이면 0
	var hidden := false         ## 땅속이라 안 그렸다
	var tilt := 0.0             ## 물건마다 조금 삐뚤게 놓인 정도

## 계산에서 사라진 뒤 기계, 폐기구, 트럭으로 들어가는 마지막 움직임
class Exit:
	extends RefCounted
	var kind: int
	var mask: int
	var a := Vector2.ZERO
	var b := Vector2.ZERO
	var c := Vector2.ZERO
	var time := 0.0
	var length := 0.25
	var sink := 0.0
	var lift := 0.0
	var hop := 0.0
	var yaw := 0.0

## 물건이 사라졌을 때 부른다. (track, next: Building 또는 null, grabbed: bool)
var on_gone := Callable()

var tracks: Dictionary = {}
var _exits: Array[Exit] = []
var _held: Array[Dictionary] = []
var _body: Array[MultiMesh] = []
var _cast: Array[MultiMesh] = []   ## 종류마다 벨트에 눕힌 그림자. 그림자 없는 이상품은 여기 없다
var _buf: Array[PackedFloat32Array] = []
var _counts := PackedInt32Array()
var _last_tick := -1
var _steps := 1
var _stamp := 0


func _init() -> void:
	_counts.resize(KINDS * 2)
	for kind in KINDS:
		for bare in 2:
			_body.append(_new_layer(Items.mesh(kind), bare == 1))
			_buf.append(PackedFloat32Array())
			_grow(kind * 2 + bare, 128 if bare == 0 else 16)
	for kind in KINDS:
		# 납작한 것도 키 큰 것도 그림자가 같은 만큼 삐져나오게 종류마다 늘인다
		var shade := ShaderMaterial.new()
		shade.shader = preload("res://src/view/shaders/cast.gdshader")
		shade.set_shader_parameter("lean", Items.SHADOW_LEAN)
		shade.set_shader_parameter("plane", Belts.TOP + 0.003)
		shade.set_shader_parameter("stretch", SHADE / Items.mesh(kind).get_aabb().end.y)
		var mm := _new_layer(Items.mesh(kind), true)
		mm.instance_count = _body[kind * 2].instance_count
		_cast.append(mm)
		(get_child(get_child_count() - 1) as MultiMeshInstance3D).material_override = shade


func _new_layer(mesh: Mesh, bare: bool) -> MultiMesh:
	var node := MultiMeshInstance3D.new()
	node.multimesh = MultiMesh.new()
	node.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	node.multimesh.mesh = mesh
	node.layers = 4  # Room.GOODS
	# 기본 거리에서 물건 하나는 서른 픽셀이다. 조금 성긴 모양을 써도 똑같이 보이고, 다가가면 저절로 촘촘해진다.
	node.lod_bias = 0.3
	if bare:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# 자리마다 다시 재지 않게 바닥 전체로 고정한다.
	node.custom_aabb = AABB(Vector3(-4, -1, -4), Vector3(30, 6, 22))
	add_child(node)
	return node.multimesh


func _grow(layer: int, capacity: int) -> void:
	_buf[layer].resize(capacity * 12)
	_body[layer].instance_count = capacity
	if layer % 2 == 0 and layer / 2 < _cast.size():
		_cast[layer / 2].instance_count = capacity


func clear() -> void:
	tracks.clear()
	_exits.clear()
	_held.clear()
	_last_tick = -1
	draw(0.0, 0.0, 0.0)


# ---------------------------------------------------------------- 자리

## 칸 안의 자리를 0~1로 늘린 곡선. 곧은 길은 곧게, 꺾인 길은 둥글게 돈다.
static func path_point(cell: Vector2i, from_dir: int, to_dir: int, pos: float, round_corner: bool) -> Vector2:
	var center := Vector2(cell.x + 0.5, cell.y + 0.5)
	var t := pos / float(Sim.UNITS)
	var a := Vector2(Sim.DIRS[from_dir]) * 0.5
	var b := Vector2(Sim.DIRS[to_dir]) * 0.5
	if round_corner:
		return center + a * (1.0 - t) * (1.0 - t) + b * t * t
	if t < 0.5:
		return center + a * (1.0 - 2.0 * t)
	return center + b * (2.0 * t - 1.0)


## 계산이 흐른 만큼 따라간다. 틱이 그대로면 아무 일도 안 한다.
func follow(sim: Sim) -> void:
	if sim.tick != _last_tick:
		_steps = clampi(sim.tick - _last_tick, 1, 20) if _last_tick >= 0 else 1
		_last_tick = sim.tick
		_read(sim, true)
	else:
		_read(sim, false)


## moved가 false면 멈춘 채 집거나 치운 것만 반영한다.
func _read(sim: Sim, moved: bool) -> void:
	if not moved and tracks.size() == sim.items.size():
		return
	_stamp += 1
	for it: Sim.Item in sim.items.values():
		var tr: Track = tracks.get(it.id)
		if tr != null and not moved:
			tr.seen = _stamp
			continue
		var here := sim.building_at(it.cell)
		var curved := here != null and (here.type == &"belt" or here.type == &"filter")
		var target := path_point(it.cell, it.from_dir, it.to_dir, it.pos, curved)
		if tr == null:
			tr = Track.new()
			tr.id = it.id
			tr.kind = it.kind
			tr.tilt = (fposmod(it.id * 0.6180339, 1.0) - 0.5) * 0.16
			tracks[it.id] = tr
			tr.to = target
			if it.pos == 0:
				tr.to = target + Vector2(Sim.DIRS[it.from_dir]) * 0.1
		tr.mask = it.mask
		tr.from = tr.to
		tr.to = target
		if tr.from.distance_to(target) > JUMP * _steps:
			tr.slip += tr.from - target
			tr.from = target
		tr.reversing = it.reversing
		tr.reach = here.reach if here != null else 0
		tr.seen = _stamp
		tr.cell = it.cell
		tr.pos = it.pos
		tr.to_dir = it.to_dir
		tr.from_dir = it.from_dir
		var ahead := _heading((it.from_dir + 2) & 3)
		if curved:
			ahead = lerp_angle(ahead, _heading(it.to_dir), smoothstep(0.0, 9.0, float(it.pos)))
		elif it.pos >= 5:
			ahead = _heading(it.to_dir)
		if tr.kind == Sim.Kind.PHONE and it.reversing:
			ahead = tr.yaw_to
		tr.yaw_from = tr.yaw_to if tr.shown != Vector3.ZERO else ahead
		tr.yaw_to = lerp_angle(tr.yaw_from, ahead, 0.55) if not curved else ahead
	for id: int in tracks.keys():
		var tr: Track = tracks[id]
		if tr.seen != _stamp:
			tracks.erase(id)
			_leave(sim, tr)


static func _heading(d: int) -> float:
	return -PI * 0.5 * d


func _leave(sim: Sim, tr: Track) -> void:
	var grabbed := sim.hand != null and sim.hand.id == tr.id
	var d := tr.from_dir if tr.reversing else tr.to_dir
	var next: Sim.Building = null
	var near_end := tr.pos <= 1 if tr.reversing else tr.pos >= Sim.UNITS * (tr.reach + 1) - 2
	if not grabbed and near_end:
		next = sim.building_at(tr.cell + Sim.DIRS[d] * (1 if tr.reversing else tr.reach + 1))
	if next != null and next.type != &"belt" and next.type != &"tunnel" and next.type != &"splitter" and next.type != &"filter" and next.type != &"tester":
		var way := Vector2(Sim.DIRS[d])
		var x := Exit.new()
		x.kind = tr.kind
		x.mask = tr.mask
		x.lift = tr.lift
		x.yaw = tr.yaw_to + tr.tilt
		x.a = tr.to + tr.slip
		x.b = x.a + way * 0.3
		x.c = x.a + way * 0.6
		x.length = 0.30
		if next.type == &"trash":
			x.sink = 0.75
			x.length = 0.34
		elif next.type == &"back_door":
			var hole := Vector2(next.cell) + Vector2(0.40 + 0.10 * ((tr.id * 7) % 3 - 1), 0.5 + 0.11 * ((tr.id * 5) % 3 - 1))
			x.b = x.a.lerp(hole, 0.55)
			x.c = hole
			x.hop = 0.10
			x.sink = 0.22
			x.length = 0.36
		elif next.type == &"gate":
			x.b = Vector2(next.cell) + Vector2(0.55, 0.5)
			x.c = Vector2(next.cell) + Vector2(1.65, 0.5)
			x.length = 0.75
		_exits.append(x)
	if on_gone.is_valid():
		on_gone.call(tr, next, grabbed)


## 기계와 투입구가 들고 있는 완성품. [{kind, mask, at: Vector2}]
func set_held(list: Array[Dictionary]) -> void:
	_held = list


# ---------------------------------------------------------------- 그리기

## alpha는 틱 사이 0~1, clock은 공장 시계(초), step은 공장 시계가 흐른 만큼(멈추면 0).
func draw(alpha: float, clock: float, delta: float) -> void:
	var f := (_steps - 1 + alpha) / _steps
	var settle := exp(-delta * 13.0)
	_counts.fill(0)
	var need := tracks.size() + _exits.size() + _held.size()
	for layer in _body.size():
		if need * 12 > _buf[layer].size():
			_grow(layer, need * 2)
	for tr: Track in tracks.values():
		if tr.slip != Vector2.ZERO:
			tr.slip *= settle
			if tr.slip.length_squared() < 0.00001:
				tr.slip = Vector2.ZERO
		if tr.reversing:
			tr.lift = lerpf(tr.lift, CLIMB, 1.0 - exp(-delta * 9.0))
		var x := lerpf(tr.from.x, tr.to.x, f) + tr.slip.x
		var z := lerpf(tr.from.y, tr.to.y, f) + tr.slip.y
		var sink := 0.0
		var pitch := 0.0
		tr.hidden = false
		if tr.reach > 0:
			# 입구에서 휘어 내려가고 출구에서 올라온다. 몸도 경사를 따라 기운다.
			var along := (Vector2(x, z) - Vector2(tr.cell) - Vector2(0.5, 0.5)).dot(Vector2(Sim.DIRS[tr.to_dir]))
			var late := along > tr.reach * 0.5
			var deep := tr.reach - along if late else along
			sink = Belts.ramp_drop(deep)
			tr.hidden = deep > UNDER
			pitch = Belts.ramp_slope(deep) * (-0.85 if late else 0.85)
			if tr.hidden:
				# 땅속에서는 거꾸로 걷는 것도 티가 안 난다
				tr.lift = CLIMB if tr.reversing else 0.0
		tr.shown = Vector3(x, Belts.TOP + tr.lift - sink, z)
		if tr.hidden:
			continue
		if absf(pitch) > 0.01:
			_put(tr.kind, tr.mask, x, tr.shown.y, z, lerp_angle(tr.yaw_from, tr.yaw_to, f) + tr.tilt, clock, tr.id, tr.reversing, pitch, tr.to_dir)
			continue
		_put(tr.kind, tr.mask, x, tr.shown.y, z, lerp_angle(tr.yaw_from, tr.yaw_to, f) + tr.tilt, clock, tr.id, tr.reversing)
	for h in _held:
		_put(h.kind, h.mask, h.at.x, Belts.TOP, h.at.y, h.get("yaw", 0.0), clock, h.id, false)
	for i in range(_exits.size() - 1, -1, -1):
		var e := _exits[i]
		e.time += delta
		var t := e.time / e.length
		if t >= 1.0:
			_exits.remove_at(i)
			continue
		var p := e.a.lerp(e.b, t).lerp(e.b.lerp(e.c, t), t)
		if e.hop > 0.0:
			# 뒷문 상자로 폴짝 떨어진다
			_put(e.kind, e.mask, p.x, Belts.TOP + e.lift + e.hop * 4.0 * t * (1.0 - t) - e.sink * t * t, p.y, e.yaw + t * 1.6, clock, i, false, 0.9 * t, 0)
			continue
		_put(e.kind, e.mask, p.x, Belts.TOP + e.lift - e.sink * t * t, p.y, e.yaw + e.sink * t * 2.0, clock, i, false)
	for layer in _body.size():
		if _counts[layer] > 0:
			_body[layer].buffer = _buf[layer]
		_body[layer].visible_instance_count = _counts[layer]
	for kind in KINDS:
		if _counts[kind * 2] > 0:
			_cast[kind].buffer = _buf[kind * 2]
		_cast[kind].visible_instance_count = _counts[kind * 2]


## pitch는 way(방향 번호) 쪽으로 숙인 정도. 경사로에서만 쓴다.
func _put(kind: int, mask: int, x: float, y: float, z: float, yaw: float, clock: float, id: int, crawling: bool, pitch: float = 0.0, way: int = 0) -> void:
	var layer := kind * 2 + (1 if mask & Sim.NOSHADOW else 0)
	var slot := _counts[layer] * 12
	_counts[layer] += 1
	var b := _buf[layer]
	var c := cos(yaw)
	var s := sin(yaw)
	if crawling or pitch != 0.0 or (mask & Sim.TALK and kind != Sim.Kind.PHONE):
		var basis := Basis(Vector3.UP, yaw)
		if crawling:
			# 몸을 좌우로 갸웃거리며 기어간다
			var step := clock * 9.0 + id
			basis = basis * Basis.from_euler(Vector3(0.12 * sin(step * 2.0), 0.15 * sin(step), 0.20 * sin(step)))
			y += 0.036 * absf(sin(step))
		elif mask & Sim.TALK and kind != Sim.Kind.PHONE:
			# 말하는 재료는 제자리에서 떤다. 폭은 공장이 다 보이는 기본 자리(한 칸 52픽셀쯤)에서 눈에 걸리게 맞췄다
			var n := clock * 61.0 + id * 1.7
			var burst := 0.55 + 0.45 * sin(clock * 5.0 + id)
			x += (0.054 * sin(n) + 0.020 * sin(n * 2.3)) * burst
			z += 0.043 * cos(n * 1.31) * burst
			y += 0.050 * absf(sin(n * 0.83)) * burst
			basis = basis * Basis.from_euler(Vector3(0.12 * cos(n * 1.1), 0.21 * sin(n * 0.9), 0.12 * sin(n * 1.2)) * burst)
		if pitch != 0.0:
			var ahead := Vector3(Sim.DIRS[way].x, 0, Sim.DIRS[way].y)
			basis = Basis(ahead.cross(Vector3.DOWN), pitch) * basis
		b[slot] = basis.x.x
		b[slot + 1] = basis.y.x
		b[slot + 2] = basis.z.x
		b[slot + 4] = basis.x.y
		b[slot + 5] = basis.y.y
		b[slot + 6] = basis.z.y
		b[slot + 8] = basis.x.z
		b[slot + 9] = basis.y.z
		b[slot + 10] = basis.z.z
	else:
		b[slot] = c
		b[slot + 1] = 0.0
		b[slot + 2] = s
		b[slot + 4] = 0.0
		b[slot + 5] = 1.0
		b[slot + 6] = 0.0
		b[slot + 8] = -s
		b[slot + 9] = 0.0
		b[slot + 10] = c
	b[slot + 3] = x
	b[slot + 7] = y
	b[slot + 11] = z
	_buf[layer] = b


# ---------------------------------------------------------------- 묻기

## 화면 점 p가 가리키는 물건. 빛줄기가 맨 먼저 닿는 것을 고르고, 비켜 갔으면 radius(픽셀) 안에서 가장 가까운 것을 고른다.
## blockers는 앞을 가리는 기계의 AABB. 그 뒤에 숨은 물건은 안 집힌다.
func pick(p: Vector2, camera: Camera3D, radius: float, blockers: Array[AABB] = []) -> int:
	var from := camera.project_ray_origin(p)
	var way := camera.project_ray_normal(p)
	var wall := INF
	for box in blockers:
		var hit: Variant = box.intersects_ray(from, way)
		if hit != null:
			wall = minf(wall, from.distance_to(hit))
	var best := -1
	var near := wall
	for tr: Track in tracks.values():
		if tr.hidden:
			continue
		var hit: Variant = AABB(tr.shown + Vector3(-0.25, 0.0, -0.25), Vector3(0.5, 0.2, 0.5)).intersects_ray(from, way)
		if hit != null and from.distance_to(hit) < near:
			near = from.distance_to(hit)
			best = tr.id
	if best >= 0:
		return best
	var best_score := radius
	for tr: Track in tracks.values():
		var middle := tr.shown + Vector3(0, 0.09, 0)
		if tr.hidden or camera.is_position_behind(middle) or from.distance_to(middle) > wall + 0.3:
			continue
		var score := camera.unproject_position(middle).distance_to(p) - (radius * 0.3 if tr.reversing else 0.0)
		if score < best_score:
			best_score = score
			best = tr.id
	return best


## 지금 그림자가 지는 물건 수(검사용)
func shadow_count() -> int:
	var total := 0
	for kind in KINDS:
		total += _counts[kind * 2]
	return total


## 지금 그린 물건 수(검사용)
func drawn_count() -> int:
	var total := 0
	for n in _counts:
		total += n
	return total
