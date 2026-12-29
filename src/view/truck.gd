extends Node3D
## 90년대 1톤 트럭. 비탈을 뒷걸음으로 내려와 선적대에 옆구리를 대고, 실은 만큼 상자가 쌓이면 올라간다.

const Kit := preload("res://src/view/mesh_kit.gd")
const Look := preload("res://src/view/look.gd")
const Shell := preload("res://src/view/shell.gd")
const Sim := preload("res://src/sim/factory_sim.gd")

const BED := 0.74                 ## 바닥에서 짐칸 바닥까지
const PARK := Vector3(21.55, 0, 5.62)
const GONE_Z := -8.6
const TOP := 72                   ## 가장 큰 트럭의 대수
const FRONT_AXLE := -2.05
const REAR_AXLE := 0.95
const WHEEL := 0.30
const STACK_EACH := 0.1           ## 밀린 상자를 하나 올리는 데 걸리는 시간(초)

var _boxes: MultiMesh
var _wheels: Array[Node3D] = []
var _tail: StandardMaterial3D
var _head: SpotLight3D
var _parts: Array[GeometryInstance3D] = []
var _pos := 1.0                   ## 0이면 서 있고 1이면 떠나 있다
var _loaded := 0
var _stacked := 0.0               ## 짐칸에 올려 보인 상자 수. 차가 선 뒤에 _loaded를 따라잡는다
var _clock := 0.0
var _bounce := 0.0
var _was_z := 0.0


func _init() -> void:
	var kits := Kit.stored("truck", "res://src/view/truck.gd", _kits)
	_add(kits[0], Look.wall())
	for i in 4:
		var node := _add(kits[1 + (i & 1)], Look.wall())
		node.position = Vector3(-0.66 if i % 2 == 0 else 0.66, WHEEL, FRONT_AXLE if i < 2 else REAR_AXLE)
		_wheels.append(node)
	# 미등
	_tail = StandardMaterial3D.new()
	_tail.albedo_color = Color("6b1a10")
	_tail.emission_enabled = true
	_tail.emission = Color("ff4a24")
	_tail.roughness = 0.3
	var t := Kit.new()
	for x: float in [-0.60, 0.60]:
		t.move(Vector3(x, 0.56, 1.69)).box(Vector3(0.20, 0.09, 0.03), 0.010, 1)
	_add(t, _tail)
	_head = SpotLight3D.new()
	_head.position = Vector3(0, 0.85, -3.2)
	_head.rotation_degrees = Vector3(-8, 0, 0)
	_head.light_color = Color("ffeac0")
	_head.spot_range = 7.0
	_head.spot_angle = 34.0
	_head.light_energy = 0.0
	add_child(_head)
	# 실은 상자. 인터폰 한 대에 하나.
	var b := Kit.new()
	b.paint(Look.CARD, Kit.PAPER).box(Vector3(0.44, 0.24, 0.43), 0.012, 1)
	b.move(Vector3(0, 0.1205, 0)).paint(Look.PAPER, Kit.PAPER).box(Vector3(0.441, 0.002, 0.07), 0.0)
	b.move(Vector3(0.0, 0.1210, 0.13)).paint(Look.CHAR, Kit.PAPER).box(Vector3(0.16, 0.002, 0.07), 0.0)
	b.move(Vector3(-0.2205, 0.0, 0)).box(Vector3(0.002, 0.09, 0.18), 0.0)
	var pile := MultiMeshInstance3D.new()
	pile.multimesh = MultiMesh.new()
	pile.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	pile.multimesh.mesh = b.build(Look.wall())
	pile.multimesh.instance_count = TOP
	pile.custom_aabb = AABB(Vector3(-1, 0, -2), Vector3(2, 3, 4))
	for i in TOP:
		var layer := i / 21
		var n := i % 21
		var yaw := sin(i * 12.9898) * 0.05
		pile.multimesh.set_instance_transform(i, Transform3D(Basis(Vector3.UP, yaw), Vector3(0.49 - (n % 3) * 0.475, BED + 0.115 + layer * 0.245, -1.36 + (n / 3) * 0.455)))
	pile.multimesh.visible_instance_count = 0
	_boxes = pile.multimesh
	add_child(pile)
	_parts.append(pile)



func _kits() -> Array:
	var blue := Color("4f7484")
	const W := 1.56
	var k := Kit.new()
	# 짐칸: 나무 바닥, 접히는 옆판, 앞 막이틀
	k.move(Vector3(0, BED - 0.10, 0)).paint(Look.CHAR, Kit.CAST).box(Vector3(W - 0.10, 0.12, 3.30), 0.015, 1)
	for i in 9:
		k.move(Vector3(-0.68 + i * 0.17, BED - 0.025, 0)).paint(Look.WOODY.darkened(0.12 + 0.08 * ((i * 5) % 3)), Kit.WOOD).box(Vector3(0.162, 0.035, 3.26), 0.004, 1)
	k.paint(blue, Kit.PAINT)
	k.move(Vector3(W * 0.5, BED + 0.13, 0)).box(Vector3(0.045, 0.34, 3.30), 0.010, 1)
	k.move(Vector3(0, BED + 0.13, 1.65)).box(Vector3(W, 0.34, 0.045), 0.010, 1)
	k.move(Vector3(-W * 0.5 - 0.02, BED - 0.20, 0)).box(Vector3(0.035, 0.32, 3.24), 0.010, 1)       # 내려 둔 옆판
	for i in 5:
		k.move(Vector3(W * 0.5 + 0.026, BED + 0.13, -1.38 + i * 0.69)).paint(blue.darkened(0.15), Kit.PAINT).box(Vector3(0.018, 0.30, 0.05), 0.004, 1)
		k.move(Vector3(-W * 0.5 - 0.04, BED - 0.20, -1.38 + i * 0.69)).box(Vector3(0.014, 0.28, 0.05), 0.004, 1)
	k.paint(blue, Kit.PAINT)
	for x: float in [-0.70, -0.235, 0.235, 0.70]:
		k.move(Vector3(x, BED + 0.42, -1.63)).box(Vector3(0.045, 0.90, 0.045), 0.010, 1)
	for y: float in [0.12, 0.48, 0.86]:
		k.move(Vector3(0, BED + y, -1.63)).box(Vector3(1.46, 0.045, 0.045), 0.010, 1)
	# 운전석. 앞은 -z.
	var cab := Kit.round_poly(PackedVector2Array([Vector2(1.72, 0.40), Vector2(3.02, 0.40), Vector2(3.06, 0.98), Vector2(2.78, 1.62), Vector2(2.68, 1.72), Vector2(1.76, 1.74)]), 0.09, 4)
	k.at = Transform3D(Basis(Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3(1, 0, 0)), Vector3.ZERO)
	k.paint(blue, Kit.PAINT).loaf(cab, W, 0.07)
	var glass := Kit.round_poly(PackedVector2Array([Vector2(2.02, 1.06), Vector2(2.92, 1.06), Vector2(2.73, 1.56), Vector2(2.02, 1.58)]), 0.05, 3)
	k.at = Transform3D(Basis(Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3(1, 0, 0)), Vector3.ZERO)
	k.paint(Look.BLACK, Kit.GLASS).loaf(glass, W + 0.012, 0.006)
	k.move(Vector3(0, 1.31, -2.915), Vector3(-23.6, 0, 0) * -1.0).paint(Look.BLACK, Kit.GLASS).box(Vector3(W - 0.22, 0.55, 0.02), 0.008, 1)
	k.move(Vector3(0, 0.80, -3.052)).paint(Look.CHAR, Kit.PLASTIC).box(Vector3(W - 0.16, 0.20, 0.03), 0.01, 1)
	for i in 4:
		k.move(Vector3(0, 0.74 + i * 0.042, -3.070)).paint(Look.STEEL_DARK, Kit.PLASTIC).box(Vector3(0.74, 0.012, 0.012), 0.0)
	k.move(Vector3(0, 0.50, -3.06)).paint(Look.CHAR.lightened(0.05), Kit.PLASTIC).box(Vector3(W + 0.04, 0.20, 0.14), 0.04, 2)
	k.move(Vector3(0, 0.50, -3.135)).paint(Color("3f6b58"), Kit.PAINT).box(Vector3(0.36, 0.13, 0.012), 0.004, 1)
	k.move(Vector3(0, 0.50, -3.142), Vector3(0, 180, 0)).paint(Look.IVORY_LIGHT, Kit.PAINT).text("1994", 0.09, 0.002)
	k.paint(Look.STEEL_DARK, Kit.PLASTIC)
	for x: float in [-1.0, 1.0]:
		k.move(Vector3(x * 0.58, 0.80, -3.075)).paint(Color("fff0cf"), Kit.GLOW).box(Vector3(0.22, 0.15, 0.03), 0.010, 1)
		k.home().paint(Look.CHAR, Kit.CAST).tube(PackedVector3Array([Vector3(x * 0.76, 1.10, -2.80), Vector3(x * 0.98, 1.22, -2.84)]), 0.014, 6)
		k.move(Vector3(x * 1.0, 1.24, -2.83)).paint(Look.CHAR, Kit.PLASTIC).box(Vector3(0.035, 0.24, 0.14), 0.014, 2)
		k.move(Vector3(x * (W * 0.5 + 0.008), 0.99, -2.14)).paint(Look.CHAR, Kit.PLASTIC).box(Vector3(0.02, 0.03, 0.13), 0.006, 1)
		k.move(Vector3(x * (W * 0.5 + 0.004), 0.75, -2.42)).paint(Look.IVORY_LIGHT, Kit.PAINT).box(Vector3(0.008, 0.16, 0.95), 0.0)
	k.move(Vector3(W * 0.5 + 0.010, 0.755, -2.40), Vector3(0, 90, 0)).paint(blue.darkened(0.35), Kit.PAINT).text("제일 용달", 0.12, 0.003)
	k.move(Vector3(-W * 0.5 - 0.010, 0.755, -2.40), Vector3(0, -90, 0)).text("제일 용달", 0.12, 0.003)
	# 차대, 기름통, 흙받이, 뒤 범퍼
	for x: float in [-0.40, 0.40]:
		k.move(Vector3(x, 0.44, -0.60)).paint(Look.BLACK, Kit.CAST).box(Vector3(0.09, 0.12, 4.40), 0.010, 1)
	k.move(Vector3(0.56, 0.42, -0.75), Vector3(90, 0, 0)).paint(Look.STEEL_DARK, Kit.PAINT).rod(0.15, 0.60, 0.02, 18)
	k.move(Vector3(0, 0.48, 1.66)).paint(Look.STEEL_DARK, Kit.CAST).box(Vector3(1.40, 0.10, 0.06), 0.012, 1)
	for z: float in [FRONT_AXLE, REAR_AXLE]:
		k.move(Vector3(-0.62, WHEEL, z), Vector3(0, 0, -90)).paint(Look.CHAR, Kit.CAST).rod(0.05, 1.24, 0.004, 10)
	var out := [k]
	for side: float in [-1.0, 1.0]:
		var w := Kit.new()
		w.move(Vector3(-0.11, 0, 0), Vector3(0, 0, -90)).paint(Look.BLACK, Kit.RUBBER).lathe([
			Vector2(0.17, 0), Vector2(0.27, 0), Vector2(WHEEL, 0.03), Vector2(WHEEL, 0.19), Vector2(0.27, 0.22), Vector2(0.17, 0.22)], 28, 30.0)
		w.move(Vector3(-0.09, 0, 0), Vector3(0, 0, -90)).paint(Look.IVORY_DARK, Kit.PAINT).rod(0.172, 0.18, 0.012, 22)
		for i in 5:
			var a := TAU * i / 5.0
			w.move(Vector3(side * 0.092, cos(a) * 0.078, sin(a) * 0.078), Vector3(0, 0, -90 * side)).paint(Look.STEEL_DARK, Kit.STEEL).bolt(0.014)
		w.move(Vector3(side * 0.088, 0, 0), Vector3(0, 0, -90 * side)).paint(Look.CHAR, Kit.CAST).rod(0.052, 0.034, 0.010, 18)
		w.move(Vector3(side * 0.090, 0, 0), Vector3(0, 90, 0)).paint(Look.STEEL_DARK, Kit.PAINT).ring(0.128, 0.010, 6, 26)
		out.append(w)
	return out


func _add(k: Kit, mat: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = k.build(mat)
	add_child(node)
	_parts.append(node)
	return node


func setup(sim: Sim) -> void:
	_pos = 0.0 if sim.truck.state == &"loading" else 1.0
	_loaded = int(sim.truck.loaded)
	_stacked = _loaded
	_place(0.0)


## 길 높이. 공장 안은 평평하고 굴 입구부터 조금씩 오른다.
static func road(z: float) -> float:
	var a := Shell.Z0 - 0.3
	if z >= a:
		return Shell.LANE
	return Shell.LANE + Shell.RISE * clampf((a - z) / (a - Shell.BACK), 0.0, 1.2)


func animate(sim: Sim, delta: float) -> void:
	_clock += delta
	var here: bool = sim.truck.state == &"loading"
	if here:
		_pos = maxf(0.0, _pos - delta / 2.6)
	else:
		_pos = minf(1.0, _pos + delta / 2.6)
	_loaded = int(sim.truck.loaded)
	# 뒤로 들어오는 동안 실린 것은 차가 선 뒤에 하나씩 올린다. 달리는 짐칸에 상자가 솟지 않는다
	if here and _pos > 0.0:
		_stacked = 0.0
	elif here:
		var last := floori(_stacked)
		_stacked = minf(_loaded, _stacked + delta / STACK_EACH)
		if floori(_stacked) > last:
			_bounce = 1.0
	else:
		_stacked = _loaded
	_bounce = maxf(0.0, _bounce - delta * 4.0)
	_boxes.visible_instance_count = mini(floori(_stacked), TOP)
	_place(delta)
	_tail.emission_energy_multiplier = 0.25 if _pos <= 0.0 else (2.6 if here else 0.8)
	_head.light_energy = 0.0 if _pos <= 0.0 else 3.0


func _place(_delta: float) -> void:
	visible = _pos < 1.0
	var e := _pos * _pos * (3.0 - 2.0 * _pos)
	var z := lerpf(PARK.z, GONE_Z, e)
	var front := road(z + FRONT_AXLE)
	var rear := road(z + REAR_AXLE)
	var moving := _pos > 0.0 and _pos < 1.0
	var shake := 0.010 * sin(_clock * 38.0) if moving else 0.0016 * sin(_clock * 61.0)
	var pitch := atan2(front - rear, REAR_AXLE - FRONT_AXLE)
	position = Vector3(PARK.x, lerpf(rear, front, REAR_AXLE / (REAR_AXLE - FRONT_AXLE)) + shake - 0.012 * sin(_bounce * PI), z)
	rotation = Vector3(pitch, 0, 0.006 * sin(_bounce * PI))
	for w in _wheels:
		w.rotation.x = z / WHEEL
	# 굴 안쪽 어둠으로 스러진다
	var gone := smoothstep(GONE_Z + 3.4, GONE_Z + 0.4, z)
	for p in _parts:
		p.set_instance_shader_parameter("gone", gone)
