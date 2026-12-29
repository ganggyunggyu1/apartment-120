extends Node3D
## 공장 둘레의 밤 신도시. 윗동네(공장 위 땅)와 아랫길 사이 축대를 잘라 공장을 들여다보는 셈이다.
## 땅 한 장(shaders/land), 건물 상자(shaders/city), 가로등, 지나가는 차, 뒷문으로 보낸 먼 동, 야근 트럭이 나르는 이웃 동을 맡는다.

const Kit := preload("res://src/view/mesh_kit.gd")
const Look := preload("res://src/view/look.gd")
const Shell := preload("res://src/view/shell.gd")
const Tower := preload("res://src/view/tower.gd")
const Street := preload("res://src/view/street.gd")

const FILE := "res://src/view/city.gd"
const G := Shell.GROUND
const LOW := Shell.DEEP
const LAMP_GAP := 6.4              ## shaders/night.gdshaderinc와 같다
## 길. [z쪽 길인지, 가운데, 반 폭, 아랫길인지, 처음, 끝, 등 색(0 주황, 1 푸른 흰빛)]
const ROADS := [
	[0, -9.9, 1.25, 0, -230.0, 250.0, 1.0],
	[0, -34.0, 2.6, 0, -230.0, 250.0, 0.0],
	[0, -72.0, 1.6, 0, -230.0, 250.0, 0.0],
	[1, -13.6, 1.25, 0, -230.0, 12.2, 1.0],
	[1, 34.6, 1.25, 0, -230.0, 12.2, 1.0],
	[1, -62.0, 2.6, 0, -230.0, 12.2, 0.0],
	[1, 78.0, 1.6, 0, -230.0, 12.2, 0.0],
	[0, 20.4, 3.9, 1, -230.0, 250.0, 0.0],
	[1, -27.0, 1.6, 1, 20.4, 230.0, 0.0],
	[1, 52.0, 1.6, 1, 20.4, 230.0, 1.0],
]
const LOTS := [Vector4(-10.6, -6.4, 31.0, -1.95), Vector4(-34.0, -9.0, -16.0, 11.4), Vector4(37.4, -9.0, 58.0, 11.4), Vector4(-11.0, -31.0, 32.0, -12.4)]
## 야근 트럭이 차례로 채우는 동쪽 단지. _build_boxes의 이웃 단지 줄에 적힌 자리(x, z)다. 트럭이 나가는 쪽이다
const NEXT_DOOR: Array[Vector2] = [Vector2(46.8, 3.6), Vector2(47.4, -5.2), Vector2(49.0, -18.0), Vector2(64.0, 4.4), Vector2(65.0, -6.0), Vector2(65.5, -19.0)]
## 뒷문으로 보낸 것이 가는 동. 101~103동에서 떨어져 혼자 불이 없다
const FAR_BLOCK := Vector3(31.6, G, -13.6)
const FAR_SIZE := Vector3(6.2, 7.5, 1.6)

var _boxes: MultiMesh
var _where: Array[Transform3D] = []
var _hide := PackedFloat32Array()
var _info := PackedColorArray()
var _skin: ShaderMaterial
var _land: ShaderMaterial
var _sky: ShaderMaterial
var _leaves: ShaderMaterial
var _lamps: Array[Vector4] = []    ## 가로등 알의 자리(x, y, z)와 등 색(0 주황, 1 푸른 흰빛)
var _next_door: Array[int] = []    ## 야근 트럭이 차례로 채우는 동. _where에서의 번호
var _first_lit := PackedFloat32Array()
var _sent := -1
var _sent_shown := 0.0


func _init() -> void:
	_build_sky()
	_build_land()
	_build_boxes()
	_build_lamps()
	_build_traffic()
	_build_trees()


## 뒷문으로 보낸 수만큼 먼 동의 창이 켜진다. lit은 세 동에 켜진 집의 비율이다.
func animate(back_total: int, lit: Vector3, delta: float) -> void:
	if _sent < 0:
		_sent_shown = back_total
	_sent = back_total
	_sent_shown = move_toward(_sent_shown, back_total, delta * 3.0)
	_skin.set_shader_parameter("sent", _sent_shown)
	_land.set_shader_parameter("tower_light", lit)


func reset() -> void:
	_sent = -1
	light_next_door([])


## 야근 트럭 한 대가 이웃 동 하나를 채운다. homes는 트럭마다 [채운 집의 비율, 그 가운데 이상한 집의 비율]이다.
## 채운 만큼 창이 켜지고, 이상한 집은 불 꺼진 창가에 누가 서 있다.
func light_next_door(homes: Array[Vector2]) -> void:
	for k in _next_door.size():
		var i := _next_door[k]
		var nth := k + maxi(homes.size() - 1 - k, 0) / _next_door.size() * _next_door.size()  # 여섯 대를 넘으면 처음 동부터 다시 채운다.
		var on := homes[nth] if nth < homes.size() else Vector2.ZERO
		var info := Color(_info[i].r, lerpf(_first_lit[k], 0.94, on.x), 0.488 * on.y * minf(on.x * 40.0, 1.0), _info[i].a)
		if info != _info[i]:
			_info[i] = info
			_boxes.set_instance_custom_data(i, info)


## 야근 트럭 nth(0부터)가 채우는 동의 앞면 가운데. 여섯 대를 넘으면 처음 동부터 다시 센다.
func next_door_place(nth: int) -> Vector3:
	return _where[_next_door[posmod(nth, _next_door.size())]] * Vector3(0, 0, 0.5)


## 새벽이 가까운 정도 0~1. 하늘과 땅과 둘레 건물이 함께 옅어진다.
func set_dawn(amount: float) -> void:
	for m in [_sky, _land, _skin, _leaves]:
		m.set_shader_parameter("dawn", amount)


## 카메라와 공장 사이에 선 건물을 걷는다. 매 장 부른다.
func clear_for(eye: Vector3, delta: float) -> void:
	var goal_at := Vector3(10.4, 1.0, 5.7)
	var flat := Vector2(goal_at.x - eye.x, goal_at.z - eye.z)
	var length := maxf(flat.length(), 0.01)
	var way := flat / length
	var speed := 1.0 if delta <= 0.0 else 1.0 - exp(-delta * 7.0)
	for i in _where.size():
		var at := _where[i].origin
		if absf(at.x - 10.0) > 95.0 or absf(at.z) > 95.0:
			continue
		var off := Vector2(at.x - eye.x, at.z - eye.z)
		var along := off.dot(way)
		var goal := 0.0
		if along > -6.0 and along < length - 9.0:
			var top := at.y + _where[i].basis.y.y
			var line := lerpf(eye.y, goal_at.y, clampf(along / length, 0.0, 1.0))
			var aside := absf(off.cross(way)) - 6.0 - 13.0 * clampf(along / length, 0.0, 1.0)
			if top > line - 0.5 and aside < 0.0:
				goal = 1.0
		if absf(_hide[i] - goal) > 0.004:
			_hide[i] = lerpf(_hide[i], goal, speed) if absf(_hide[i] - goal) > 0.02 else goal
			_info[i].a = _hide[i]
			_boxes.set_instance_custom_data(i, _info[i])


# ---------------------------------------------------------------- 짓기

func _build_sky() -> void:
	var m := ShaderMaterial.new()
	m.shader = preload("res://src/view/shaders/far_sky.gdshader")
	m.render_priority = -100
	_sky = m
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	quad.material = m
	_node(quad, null).custom_aabb = AABB(Vector3.ONE * -4000.0, Vector3.ONE * 8000.0)


func _node(mesh: Mesh, mat: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node


func _many(mesh: Mesh, mat: Material, count: int, custom := true) -> MultiMeshInstance3D:
	var node := MultiMeshInstance3D.new()
	node.multimesh = MultiMesh.new()
	node.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	node.multimesh.use_custom_data = custom
	node.multimesh.mesh = mesh
	node.multimesh.instance_count = count
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node


## 윗동네와 아랫길, 그 사이의 축대. 공장 자리는 비워 둔다.
func _build_land() -> void:
	_land = Look.shader("land")
	var roads := PackedVector4Array()
	var spans := PackedVector4Array()
	for r: Array in ROADS:
		roads.append(Vector4(r[0], r[1], r[2], r[3]))
		spans.append(Vector4(r[4], r[5], r[6], 0.0))
	_land.set_shader_parameter("roads", roads)
	_land.set_shader_parameter("spans", spans)
	_land.set_shader_parameter("lots", PackedVector4Array(LOTS))
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var flat := func(x0: float, z0: float, x1: float, z1: float, y: float) -> void:
		for p: Vector3 in [Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(x0, y, z0), Vector3(x1, y, z1), Vector3(x0, y, z1)]:
			v.append(p)
			n.append(Vector3.UP)
	const FAR := 420.0
	var x0 := Shell.X0 - 0.3
	var x1 := Shell.X1 + 0.3
	var z0 := Shell.Z0 - 0.3
	flat.call(-FAR, -FAR, FAR, z0, G)
	flat.call(-FAR, z0, x0, Shell.Z1, G)
	flat.call(x1, z0, FAR, Shell.Z1, G)
	flat.call(-FAR, Shell.Z1, FAR, FAR, LOW)
	for side: Array in [[-FAR, Shell.OUT_X0], [Shell.OUT_X1, FAR]]:
		for p: Vector2 in [Vector2(side[0], G), Vector2(side[1], G), Vector2(side[1], LOW), Vector2(side[0], G), Vector2(side[1], LOW), Vector2(side[0], LOW)]:
			v.append(Vector3(p.x, p.y, Shell.Z1))
			n.append(Vector3.BACK)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = n
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_node(mesh, _land)
	# 축대 위 난간과 갓돌
	var k := Kit.new()
	for side: Array in [[-60.0, Shell.OUT_X0], [Shell.OUT_X1, 86.0]]:
		k.paint(Look.CONCRETE.darkened(0.2), Kit.CONCRETE)
		Shell.block(k, Vector3(side[0], G - 0.04, Shell.Z1 - 0.26), Vector3(side[1], G + 0.10, Shell.Z1 + 0.05), 0.01)
		k.paint(Look.STEEL_DARK.darkened(0.3), Kit.PAINT)
		var x: float = side[0] + 0.3
		while x < side[1]:
			k.move(Vector3(x, G + 0.08, Shell.Z1 - 0.10)).rod(0.022, 0.52, 0.0, 6)
			x += 1.3
		for y: float in [0.34, 0.58]:
			k.home().tube(PackedVector3Array([Vector3(side[0], G + y, Shell.Z1 - 0.10), Vector3(side[1], G + y, Shell.Z1 - 0.10)]), 0.016, 5)
	_node(k.build(), Look.wall_solid())


func _build_boxes() -> void:
	_skin = ShaderMaterial.new()
	_skin.shader = preload("res://src/view/shaders/city.gdshader")
	var rng := RandomNumberGenerator.new()
	rng.seed = 1994
	_next_door.resize(NEXT_DOOR.size())
	# 뒷문으로 보낸 동
	_put(rng, FAR_BLOCK, FAR_SIZE, 0.0, 3, 0.0)
	# 이웃 단지: 남쪽을 보고 나란히 선 판상형
	for row: Array in [
			[-25.5, 4.2, 13.0, 15], [-25.0, -4.6, 13.0, 15], [-26.0, -17.5, 12.0, 18], [-41.5, 5.0, 11.0, 13], [-43.0, -5.0, 12.0, 15], [-44.0, -18.0, 13.0, 18],
			[46.8, 3.6, 13.0, 13], [47.4, -5.2, 13.0, 15], [49.0, -18.0, 12.0, 18], [64.0, 4.4, 12.0, 15], [65.0, -6.0, 12.0, 15], [65.5, -19.0, 11.0, 20],
			[-3.4, -14.6, 11.0, 18], [13.4, -16.4, 11.5, 20], [2.0, -25.2, 12.0, 22], [19.8, -26.0, 12.5, 20], [-13.6 + 24.0, -45.0, 13.0, 22],
			[-6.0, -44.0, 12.0, 25], [27.5, -43.0, 13.0, 25], [47.0, -46.0, 13.0, 22], [-29.0, -46.0, 13.0, 22]]:
		var order := NEXT_DOOR.find(Vector2(row[0], row[1]))
		if order >= 0:
			_next_door[order] = _where.size()
		_put(rng, Vector3(row[0], G, row[1]), Vector3(row[2], row[3] * 0.50 + 0.3, 1.7), rng.randf_range(0.10, 0.22), 0)
	# 뒤로 갈수록 빽빽한 먼 단지
	for i in 260:
		var at := Vector3(rng.randf_range(-190, 210), G, rng.randf_range(-200, -52))
		if _on_road(at, 5.0):
			continue
		if rng.randf() < 0.72:
			_put(rng, at, Vector3(rng.randf_range(8, 14), 0.3 + 0.5 * rng.randi_range(12, 26), 1.8), rng.randf_range(0.08, 0.20), 0)
		else:
			_put(rng, at, Vector3(rng.randf_range(4, 8), 0.62 * rng.randi_range(3, 9), rng.randf_range(4, 7)), rng.randf_range(0.10, 0.25), 1)
	for i in 70:
		var side := -1.0 if i % 2 == 0 else 1.0
		var at := Vector3(10.0 + side * rng.randf_range(72, 190), G, rng.randf_range(-48, 9))
		if not _on_road(at, 5.0):
			_put(rng, at, Vector3(rng.randf_range(8, 13), 0.3 + 0.5 * rng.randi_range(12, 22), 1.8), rng.randf_range(0.08, 0.20), 0)
	# 아랫길 건너: 낮은 상가와 주택, 그 뒤로 높은 단지
	var x := -118.0
	while x < 140.0:
		var w := rng.randf_range(3.4, 7.5)
		var at := Vector3(x + w * 0.5, LOW, 28.6 + rng.randf_range(-0.3, 0.5))
		if not _on_road(at, w * 0.5 + 0.8):
			_put(rng, at, Vector3(w, 0.62 * rng.randi_range(2, 5), rng.randf_range(4.0, 5.5)), rng.randf_range(0.12, 0.3), 1)
		x += w + rng.randf_range(0.5, 1.4)
	for i in 120:
		var at := Vector3(rng.randf_range(-150, 170), LOW, rng.randf_range(36, 62))
		if not _on_road(at, 3.5):
			_put(rng, at, Vector3(rng.randf_range(2.6, 4.6), 0.62 * rng.randi_range(2, 4), rng.randf_range(2.6, 4.2)), rng.randf_range(0.06, 0.2), 1)
	for i in 120:
		var at := Vector3(rng.randf_range(-190, 210), LOW, rng.randf_range(92, 200))
		if not _on_road(at, 5.0):
			_put(rng, at, Vector3(rng.randf_range(8, 14), 0.3 + 0.5 * rng.randi_range(12, 26), 1.8), rng.randf_range(0.08, 0.20), 0)
	var cube := BoxMesh.new()
	var node := _many(cube, _skin, _where.size())
	_boxes = node.multimesh
	for i in _where.size():
		_boxes.set_instance_transform(i, _where[i])
		_boxes.set_instance_custom_data(i, _info[i])
	_hide.resize(_where.size())
	for i in _next_door:
		_first_lit.append(_info[i].g)


## 건물 하나와 옥상의 계단실, 물탱크
func _put(rng: RandomNumberGenerator, foot: Vector3, size: Vector3, lit: float, kind: int, sway := 0.06) -> void:
	var turn := rng.randf_range(-sway, sway) if kind == 0 else 0.0
	var add := func(at: Vector3, s: Vector3, k: int, l: float) -> void:
		var turned := Basis(Vector3.UP, turn)
		_where.append(Transform3D(Basis(turned.x * s.x, turned.y * s.y, turned.z * s.z), foot + turned * at + Vector3(0, s.y * 0.5, 0)))
		_info.append(Color(rng.randf(), l, k, 0.0))
	add.call(Vector3.ZERO, size, kind, lit)
	if absf(foot.x - 10.0) > 80.0 or foot.z < -60.0 or foot.z > 40.0:
		return
	if kind == 1:
		add.call(Vector3(rng.randf_range(-0.2, 0.2) * size.x, size.y, 0), Vector3(1.0, 0.5, 1.0), 2, 0.0)
	else:
		for i in int(size.x / 3.6):
			add.call(Vector3((i + 0.5) * 3.6 - size.x * 0.5 + 0.3, size.y, -0.1), Vector3(0.8, 0.62, 1.0), 2, 0.0)


func _on_road(at: Vector3, room: float) -> bool:
	for r: Array in ROADS:
		if (int(r[3]) == 1) != (at.z > Shell.Z1):
			continue
		var side := (at.x if int(r[0]) == 1 else at.z) - float(r[1])
		var along := at.z if int(r[0]) == 1 else at.x
		if absf(side) < float(r[2]) + room and along > float(r[4]) - 4.0 and along < float(r[5]) + 4.0:
			return true
	return false


## 길가 가로등. 빛은 땅 셰이더가 셈하고 여기서는 기둥과 알만 세운다.
func _build_lamps() -> void:
	var spots: Array[Transform3D] = []
	for r: Array in ROADS:
		var y := LOW if int(r[3]) == 1 else G
		for k in range(-16, 20):
			var along := (k + 0.5) * LAMP_GAP
			if along < float(r[4]) or along > float(r[5]) or absf(along - 10.0) > 95.0 or absf(float(r[1])) > 80.0:
				continue
			var s := 1.0 if posmod(k, 2) == 0 else -1.0
			var side: float = r[1] + s * (float(r[2]) + 0.22)
			if int(r[0]) == 1:
				spots.append(Transform3D(Basis(Vector3.UP, PI * 0.5 if s < 0 else -PI * 0.5), Vector3(side, y, along)))
			else:
				spots.append(Transform3D(Basis(Vector3.UP, 0.0 if s < 0 else PI), Vector3(along, y, side)))
			var bulb: Vector3 = spots[-1] * Vector3(0, 1.87, 0.47)
			_lamps.append(Vector4(bulb.x, bulb.y, bulb.z, r[6]))
	var k := Kit.new()
	k.paint(Look.CHAR.darkened(0.2), Kit.CAST).rod(0.05, 0.10, 0.01, 8)
	k.rod(0.024, 1.75, 0.0, 6)
	k.home().tube(PackedVector3Array([Vector3(0, 1.74, 0), Vector3(0, 1.86, 0.08), Vector3(0, 1.90, 0.42)]), 0.018, 5)
	k.move(Vector3(0, 1.90, 0.46)).box(Vector3(0.10, 0.045, 0.26), 0.01, 1)
	k.move(Vector3(0, 1.872, 0.47)).paint(Color("ffc27a"), Kit.GLOW).box(Vector3(0.075, 0.02, 0.19), 0.0)
	var node := _many(k.build(), Look.wall_solid(), spots.size(), false)
	for i in spots.size():
		node.multimesh.set_instance_transform(i, spots[i])


func _build_traffic() -> void:
	# 차 하나: 몸통, 앞등(흰색), 뒷등(붉은색). 색의 붉은 값으로 셰이더가 가려 본다
	var k := Kit.new()
	k.paint(Color(0.2, 0.2, 0.5))
	k.move(Vector3(0, 0.16, 0)).box(Vector3(0.98, 0.17, 0.42), 0.03, 1)
	k.paint(Color(0.1, 0.1, 0.25))
	k.move(Vector3(-0.05, 0.31, 0)).box(Vector3(0.52, 0.15, 0.36), 0.03, 1)
	for z: float in [-0.14, 0.14]:
		k.paint(Color(1, 1, 1)).move(Vector3(0.492, 0.17, z)).box(Vector3(0.02, 0.055, 0.09), 0.0)
		k.paint(Color(1, 0, 0)).move(Vector3(-0.492, 0.18, z)).box(Vector3(0.02, 0.05, 0.10), 0.0)
	var beam := ArrayMesh.new()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(0.5, 0.02, -0.75), Vector3(3.6, 0.02, -0.75), Vector3(3.6, 0.02, 0.75), Vector3(0.5, 0.02, 0.75)])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	beam.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var places: Array[Transform3D] = []
	var info: Array[Color] = []
	for r: Array in ROADS:
		var from := maxf(float(r[4]), -120.0)
		var to := minf(float(r[5]), 140.0)
		var y := (LOW if int(r[3]) == 1 else G) + 0.02
		var lanes: Array[float] = [0.42]
		if float(r[2]) > 3.0:
			lanes = [0.55, 1.68, 2.8]
		elif float(r[2]) > 2.0:
			lanes = [0.55, 1.65]
		for lane in lanes:
			for way: float in [1.0, -1.0]:
				var speed := rng.randf_range(4.2, 6.2) if lanes.size() > 1 else rng.randf_range(2.6, 3.6)
				for c in (7 if lanes.size() == 3 else (5 if lanes.size() == 2 else 2)):
					# 오른쪽으로 다닌다
					var side: float = float(r[1]) + (lane * way if int(r[0]) == 0 else -lane * way)
					var turned := Basis.IDENTITY if way > 0 else Basis(Vector3.UP, PI)
					var at := Vector3(from if way > 0 else to, y, side)
					if int(r[0]) == 1:
						turned = Basis(Vector3.UP, -PI * 0.5 if way > 0 else PI * 0.5)
						at = Vector3(side, y, from if way > 0 else to)
					places.append(Transform3D(turned, at))
					info.append(Color(rng.randf(), speed, to - from, rng.randf()))
	for pair: Array in [[k.build(), preload("res://src/view/shaders/traffic.gdshader")], [beam, preload("res://src/view/shaders/beam.gdshader")]]:
		var m := ShaderMaterial.new()
		m.shader = pair[1]
		var node := _many(pair[0], m, places.size())
		node.custom_aabb = AABB(Vector3(-240, -4, -240), Vector3(500, 12, 480))
		for i in places.size():
			node.multimesh.set_instance_transform(i, places[i])
			node.multimesh.set_instance_custom_data(i, info[i])


## 길가 나무. 성긴 덩어리 몇 개의 가장자리를 셰이더(shaders/tree)가 잎처럼 깎는다. 나무마다 가장 가까운 가로등을 적어 준다.
func _build_trees() -> void:
	var k := Kit.new()
	k.paint(Color("4a3b2a"), Kit.WOOD).rod(0.05, 0.7, 0.0, 6)
	for i in 3:
		var a := TAU * i / 3.0
		k.home().paint(Color("36402a").lerp(Color("454528"), i * 0.4), Kit.FOLIAGE)
		k.rock(Vector3(cos(a) * 0.20, 0.95 + 0.14 * (i % 3), sin(a) * 0.20), Vector3(0.40, 0.42, 0.40), i * 7 + 3)
	k.rock(Vector3(0.05, 1.38, -0.04), Vector3(0.30, 0.28, 0.30), 24)
	var rng := RandomNumberGenerator.new()
	rng.seed = 31
	var spots: Array[Vector3] = []
	while spots.size() < 300:
		var at := Vector3(rng.randf_range(-85, 105), G, rng.randf_range(-60, 60))
		if at.z > Shell.Z1 - 0.6:
			at.y = LOW
			if at.z < 14.0:
				continue
		elif at.x > Shell.OUT_X0 - 0.5 and at.x < Shell.OUT_X1 + 0.5 and at.z > -7.6:
			continue
		if _on_road(at, 0.5):
			continue
		if _in_house(at):
			continue
		spots.append(at)
	for i in Street.LAMP_COUNT:
		_lamps.append(Vector4(Street.LAMP_X0 + Street.LAMP_STEP * i, G + 1.9, -2.42, 0.0))
	_leaves = Look.shader("tree")
	var node := _many(k.build(), _leaves, spots.size())
	for i in spots.size():
		var s := rng.randf_range(0.7, 1.25)
		node.multimesh.set_instance_transform(i, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.9, 1.3), s)), spots[i]))
		node.multimesh.set_instance_custom_data(i, _lamp_near(spots[i]))


## 그 자리에서 가장 가까운 가로등. (쪽 x, 쪽 z, 세기, 등 색). 세기는 땅에 번지는 빛(shaders/land)과 같이 준다.
func _lamp_near(at: Vector3) -> Color:
	var best := Color(0, 0, 0, 0)
	var least := INF
	for l in _lamps:
		var to := Vector2(l.x - at.x, l.z - at.z)
		if absf(l.y - 1.9 - at.y) < 0.5 and to.length_squared() < least:
			least = to.length_squared()
			best = Color(to.x, to.y, exp(-least * 0.55) + 0.30 * exp(-least * 0.13), l.w)
	return best


func _in_house(at: Vector3) -> bool:
	for xf in _where:
		if absf(at.x - xf.origin.x) < xf.basis.x.length() * 0.5 + 0.6 and absf(at.z - xf.origin.z) < xf.basis.z.length() * 0.5 + 0.7:
			return true
	return false
