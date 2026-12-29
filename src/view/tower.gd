extends Node3D
## 15층 120집 아파트 한 동. 세 동(101, 102, 103)이 진행 표시다. 창 하나하나가 깊이 있는 방이고, 트럭이 떠나면 아래층부터 불이 켜진다.
## 짓는 치수(FLOOR_H, FRONT 따위)는 줄이기 전의 값이고, 마디에 xf()를 걸어 SCALE만큼 줄여 세운다. 바깥에서 자리를 물을 때는 place_of()를 쓴다.

const Kit := preload("res://src/view/mesh_kit.gd")
const Look := preload("res://src/view/look.gd")
const Shell := preload("res://src/view/shell.gd")
const Sim := preload("res://src/sim/factory_sim.gd")

const FILE := "res://src/view/tower.gd"
const FLOORS := 15
const HOUSES_PER_FLOOR := 8
const HOMES := Sim.HOUSES_PER_BLOCK
## 공장보다 작은 축척으로 세운다. 평소 화면에 세 동이 나란히, 여섯 층 넘게 들어온다
const SCALE := 0.55
## 101동 앞면 아래 가운데가 서는 자리
const STAND := Vector3(10.0, Shell.GROUND, -3.25)
## 101동에서 얼마나 떨어져 서는지. 101동이 가운데, 102동이 왼쪽, 103동이 오른쪽이다
const PLACES: Array[Vector3] = [Vector3.ZERO, Vector3(-11.6, 0, -1.1), Vector3(11.8, 0, -1.3)]
## 양옆 동은 가운데를 보고 살짝 튼다(도)
const YAWS: Array[float] = [0.0, 10.0, -10.0]
const FLOOR_H := 0.96
const HOUSE_W := 2.0
const STAIR_W := 0.52
const PAIR_W := HOUSE_W * 2.0 + STAIR_W
const WIDTH := PAIR_W * 4.0
const DEPTH := 2.7
const FRONT := -4.35                       ## 앞면 z
const LEFT := 10.0 - WIDTH * 0.5
const FOOT := Shell.GROUND + 0.42          ## 1층 바닥
const TOP := FOOT + FLOORS * FLOOR_H

const LIGHT_DELAY := 1.4       ## 트럭이 떠나고 첫 집에 불이 켜질 때까지
const LIGHT_GAP := 0.14
const LIGHT_ALL := 3.0         ## 한 트럭 몫이 다 켜지는 데 걸리는 가장 긴 시간. 결말이 넘어가기 전에 끝나야 한다

const BODY := Color("cdbfa4")
const BAND := Color("9c6a4a")
const TRIM := Color("e2d8c0")

var block := 0                 ## 0이 101동
var _panes: MultiMesh
var _frames: MultiMesh
var _shown := PackedInt32Array()
var _lit_at := PackedFloat32Array()
var _windows := Image.create(HOUSES_PER_FLOOR, FLOORS, false, Image.FORMAT_R8)
var _reflection := ImageTexture.create_from_image(_windows)
var _bright := PackedFloat32Array()
var _reveal := 0
var _gap := LIGHT_GAP
var _clock := 0.0
var _next_light := 0.0
var _settled := false


func _init(p_block := 0) -> void:
	block = p_block
	transform = xf(block)
	_build_homes()
	Shell.add_kits(self, Kit.stored("tower%d" % number(), FILE, _body_kits), [Look.wall()])


## 벽에 적힌 동 번호
func number() -> int:
	return 101 + block


## 이 동의 첫 집 번호
func first() -> int:
	return block * HOMES


# ---------------------------------------------------------------- 집마다의 상태

func setup(sim: Sim) -> void:
	Look.shader("land").set_shader_parameter("windows_%d" % number(), _reflection)
	_windows.fill(Color.BLACK)
	_shown.resize(clampi(sim.houses.size() - first(), 0, HOMES))
	_shown.fill(0)
	_lit_at.resize(_shown.size())
	_bright.resize(_shown.size())
	_bright.fill(0.0)
	_reveal = clampi(delivered(sim) - first(), 0, _shown.size())
	for i in _reveal:
		_shown[i] = sim.houses[first() + i]
		_lit_at[i] = -100.0
	_clock = 0.0
	_next_light = 0.0
	_settled = false
	_paint()


## 트럭이 떠나 배달된 집 수. houses에는 실리는 순간 값이 들어가지만 창에는 떠난 뒤에 드러낸다.
static func delivered(sim: Sim) -> int:
	var filled := sim.houses.size() - sim.houses.count(0)
	return filled - (int(sim.truck.loaded) if sim.truck.state == &"loading" else 0)


## 이 동에서 창에 드러낸 집 수
func revealed() -> int:
	return _reveal


## 창빛의 세기 0~1. 아래 다섯 층이 다 켜지면 1이다
func brightness() -> float:
	var sum := 0.0
	for b in _bright:
		sum += b
	return minf(sum / 40.0, 1.0)


## 켜지는 중인지(배관에 빛을 흘릴 때 쓴다)
func filling() -> bool:
	return _next_light > 0.0 or not _settled


## upto는 단지 전체에서 드러내도 되는 집 수. 앞 동이 다 켜지기 전에는 room이 늘려 주지 않는다.
func animate(sim: Sim, upto: int, delta: float) -> void:
	_clock += delta
	var goal := clampi(upto - first(), 0, _shown.size())
	if goal > _reveal and _next_light <= 0.0:
		_next_light = _clock + LIGHT_DELAY
		_gap = minf(LIGHT_GAP, LIGHT_ALL / (goal - _reveal))
	while _reveal < goal and _clock >= _next_light:
		_shown[_reveal] = sim.houses[first() + _reveal]
		_lit_at[_reveal] = _next_light
		_reveal += 1
		_next_light = _next_light + _gap if _reveal < goal else 0.0
		_settled = false
	if not _settled:
		_paint()


func _paint() -> void:
	_settled = true
	var rows := PackedFloat32Array()
	rows.resize(FLOORS)
	for i in _shown.size():
		var state := _shown[i]
		var age := _clock - _lit_at[i]
		var b := 0.0
		if state == 1:
			b = _flicker(age)
		elif state == 2:
			# 켜지는 듯하다가 꺼진다
			b = _flicker(age) * (1.0 - smoothstep(0.75, 0.95, age))
		if (state == 1 or state == 2) and age < 1.2:
			_settled = false
		_bright[i] = b
		rows[i / HOUSES_PER_FLOOR] += b
		_mark(i, state, b)
	_reflection.update(_windows)
	if block > 0:
		return
	# 101동의 불 켜진 층이 앞마당과 벽에 번진다
	var glow := Vector3.ZERO
	for i in 3:
		for f in range(i * 5, i * 5 + 5):
			glow[i] += 0.050 * rows[f]
	RenderingServer.global_shader_parameter_set(&"tower_glow", glow)


func _mark(i: int, state: int, b: float) -> void:
	var data := Color(state, b, float((i * 73 + 41) % 251) / 251.0, 0.0)
	_panes.set_instance_custom_data(i, data)
	_frames.set_instance_custom_data(i, data)
	_windows.set_pixel(i % HOUSES_PER_FLOOR, i / HOUSES_PER_FLOOR, Color(b, 0, 0))


## 형광등이 두어 번 깜빡이고 켜진다.
static func _flicker(age: float) -> float:
	if age < 0.0:
		return 0.0
	if age < 0.08:
		return 0.7
	if age < 0.20:
		return 0.08
	if age < 0.28:
		return 0.85
	if age < 0.36:
		return 0.25
	return 1.0


## 물든 결말: 모든 집이 불 꺼진 창가의 사람으로 바뀐다. amount는 0~1.
func haunt(amount: float) -> void:
	for i in _shown.size():
		var order := float((i * 47 + 13) % _shown.size()) / _shown.size()
		var on := order < amount
		_mark(i, 2 if on else _shown[i], 0.0 if on else _bright[i])
	_reflection.update(_windows)


## 줄이기 전 치수에서 세계 자리로
static func xf(p_block: int) -> Transform3D:
	var turned := Basis(Vector3.UP, deg_to_rad(YAWS[p_block])).scaled(Vector3.ONE * SCALE)
	return Transform3D(turned, STAND + PLACES[p_block]) * Transform3D(Basis.IDENTITY, -Vector3(10.0, Shell.GROUND, FRONT))


## 단지 전체 번호로 본 집의 자리
static func place_of(house: int) -> Vector3:
	return xf(house / HOMES) * home_at(house % HOMES)


## 101동에서 아래로부터 f층(0부터) 바닥의 세계 높이
static func floor_y(f: float) -> float:
	return Shell.GROUND + (FOOT - Shell.GROUND + f * FLOOR_H) * SCALE


## 동 안의 번호로 본 집 가운데 자리(101동 기준)
static func home_at(i: int) -> Vector3:
	var col := i % HOUSES_PER_FLOOR
	var pair := col / 2
	var x := LEFT + pair * PAIR_W + (HOUSE_W * 0.5 if col % 2 == 0 else HOUSE_W * 1.5 + STAIR_W)
	return Vector3(x, FOOT + (i / HOUSES_PER_FLOOR) * FLOOR_H, FRONT)


# ---------------------------------------------------------------- 짓기

func _layer(mesh: Mesh, mat: Material) -> MultiMesh:
	var node := MultiMeshInstance3D.new()
	node.multimesh = MultiMesh.new()
	node.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	node.multimesh.use_custom_data = true
	node.multimesh.mesh = mesh
	node.multimesh.instance_count = FLOORS * HOUSES_PER_FLOOR
	node.material_override = mat
	node.custom_aabb = AABB(Vector3(LEFT - 1, FOOT - 1, FRONT - 1), Vector3(WIDTH + 2, TOP - FOOT + 2, 2.2))
	for i in node.multimesh.instance_count:
		node.multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, home_at(i)))
	add_child(node)
	return node.multimesh


func _build_homes() -> void:
	# 유리: 큰 창과 작은 창
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var idx := PackedInt32Array()
	for w: Array in [[Vector2(-0.24, 0.50), Vector2(1.18, 0.60)], [Vector2(0.72, 0.56), Vector2(0.36, 0.44)]]:
		var o := v.size()
		for c: Vector2 in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)]:
			v.append(Vector3(w[0].x + c.x * w[1].x, w[0].y + c.y * w[1].y, -0.235))
			n.append(Vector3.BACK)
			uv.append(c + Vector2(0.5, 0.5))
			uv2.append(w[1] * 0.5)
		idx.append_array([o, o + 2, o + 1, o, o + 3, o + 2])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = n
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	arrays[Mesh.ARRAY_INDEX] = idx
	var glass := ArrayMesh.new()
	glass.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var gm := ShaderMaterial.new()
	gm.shader = preload("res://src/view/shaders/home_window.gdshader")
	_panes = _layer(glass, gm)
	# 창틀, 베란다, 난간
	var fm := ShaderMaterial.new()
	fm.shader = preload("res://src/view/shaders/home_frame.gdshader")
	Look._dress(fm)
	fm.set_shader_parameter("wear", 0.5)
	fm.set_shader_parameter("grime", 1.1)
	fm.set_shader_parameter("tex_scale", 0.5)
	_frames = _layer(Kit.stored("frame", FILE, _frame_kits)[0].build(), fm)


func _frame_kits() -> Array:
	var k := Kit.new()
	var white := Look.IVORY_LIGHT
	k.paint(BODY, Kit.CONCRETE)
	# 창이 뚫린 벽(판 네 조각)
	for piece: Array in [
			[-1.0, 0.0, -0.85, 0.96], [0.36, 0.0, 0.52, 0.96], [0.92, 0.0, 1.0, 0.96],
			[-0.85, 0.0, 0.36, 0.19], [-0.85, 0.81, 0.36, 0.96], [0.52, 0.0, 0.92, 0.33], [0.52, 0.79, 0.92, 0.96]]:
		k.move(Vector3((piece[0] + piece[2]) * 0.5, (piece[1] + piece[3]) * 0.5, -0.24)).box(Vector3(piece[2] - piece[0], piece[3] - piece[1], 0.12), 0.0)
	# 옆 칸막이와 층 바닥판
	k.move(Vector3(-0.965, 0.48, -0.03)).box(Vector3(0.07, 0.96, 0.40), 0.0)
	k.move(Vector3(0.965, 0.48, -0.03)).box(Vector3(0.07, 0.96, 0.40), 0.0)
	k.paint(TRIM, Kit.CONCRETE)
	k.move(Vector3(0, 0.0, 0.02)).box(Vector3(2.0, 0.075, 0.48), 0.0)
	# 베란다 앞턱
	k.paint(BAND, Kit.CONCRETE)
	k.move(Vector3(-0.24, 0.12, 0.225)).box(Vector3(1.40, 0.20, 0.045), 0.0)
	k.paint(white, Kit.PAINT)
	k.move(Vector3(-0.24, 0.335, 0.225)).box(Vector3(1.40, 0.022, 0.030), 0.0)
	for i in 8:
		k.move(Vector3(-0.92 + i * 0.194, 0.275, 0.225)).box(Vector3(0.013, 0.12, 0.013), 0.0)
	# 알루미늄 창살
	k.paint(Look.STEEL, Kit.STEEL)
	for x: float in [-0.835, -0.535, -0.24, 0.055, 0.345]:
		k.move(Vector3(x, 0.50, -0.205)).box(Vector3(0.026, 0.62, 0.030), 0.0)
	for y: float in [0.20, 0.80, 0.63]:
		k.move(Vector3(-0.24, y, -0.205)).box(Vector3(1.20, 0.024, 0.030), 0.0)
	for x: float in [0.54, 0.72, 0.90]:
		k.move(Vector3(x, 0.56, -0.205)).box(Vector3(0.020, 0.46, 0.026), 0.0)
	for y: float in [0.34, 0.78]:
		k.move(Vector3(0.72, y, -0.205)).box(Vector3(0.38, 0.020, 0.026), 0.0)
	return [k]


func _body_kits() -> Array:
	var k := Kit.new()
	var back := FRONT - DEPTH
	k.paint(BODY, Kit.CONCRETE)
	# 몸통은 창 뒤에서 시작한다
	Shell.block(k, Vector3(LEFT - 0.10, FOOT, back), Vector3(LEFT + WIDTH + 0.10, TOP, FRONT - 1.35))
	for x: float in [LEFT - 0.10, LEFT + WIDTH]:
		Shell.block(k, Vector3(x, FOOT, FRONT - 1.36), Vector3(x + 0.10, TOP, FRONT + 0.10))
	k.paint(Look.CONCRETE.darkened(0.1), Kit.CONCRETE)
	Shell.block(k, Vector3(LEFT - 0.22, Shell.GROUND - 0.2, back - 0.12), Vector3(LEFT + WIDTH + 0.22, FOOT, FRONT + 0.32), 0.02)
	# 창 뒤를 막는 어두운 속
	k.paint(Look.BLACK, Kit.RUBBER)
	Shell.block(k, Vector3(LEFT, FOOT, FRONT - 1.40), Vector3(LEFT + WIDTH, TOP, FRONT - 0.32))
	for pair in 4:
		var x0 := LEFT + pair * PAIR_W + HOUSE_W
		# 계단실: 앞으로 조금 나온 기둥에 반 층 엇갈린 창
		k.paint(TRIM, Kit.CONCRETE)
		Shell.block(k, Vector3(x0, FOOT, FRONT - 0.30), Vector3(x0 + STAIR_W, TOP + 0.35, FRONT + 0.12), 0.012)
		for f in FLOORS:
			var y := FOOT + (f + (0.5 if f < FLOORS - 1 else 0.35)) * FLOOR_H + 0.18
			k.move(Vector3(x0 + STAIR_W * 0.5, y, FRONT + 0.122)).paint(Color("ffcf8a").darkened(0.45), Kit.GLOW if (f * 3 + pair) % 4 == 0 else Kit.GLASS).box(Vector3(0.26, 0.30, 0.012), 0.0)
			k.move(Vector3(x0 + STAIR_W * 0.5, y, FRONT + 0.130)).paint(Look.STEEL, Kit.STEEL).box(Vector3(0.018, 0.30, 0.012), 0.0)
			k.move(Vector3(x0 + STAIR_W * 0.5, y - 0.16, FRONT + 0.135)).box(Vector3(0.32, 0.022, 0.05), 0.0)
		# 현관: 지붕, 유리문, 등
		k.move(Vector3(x0 + STAIR_W * 0.5, FOOT + 0.72, FRONT + 0.40)).paint(BAND, Kit.CONCRETE).box(Vector3(1.05, 0.085, 0.72), 0.018, 2)
		for sx: float in [-0.44, 0.44]:
			k.move(Vector3(x0 + STAIR_W * 0.5 + sx, Shell.GROUND + 0.1, FRONT + 0.66)).paint(TRIM, Kit.CONCRETE).rod(0.040, 1.02, 0.005, 14)
		k.move(Vector3(x0 + STAIR_W * 0.5, FOOT + 0.30, FRONT + 0.128)).paint(Color("ffd9a0"), Kit.GLOW).box(Vector3(0.38, 0.62, 0.016), 0.0)
		k.move(Vector3(x0 + STAIR_W * 0.5, FOOT + 0.30, FRONT + 0.142)).paint(Look.CHAR, Kit.CAST).box(Vector3(0.022, 0.62, 0.016), 0.0)
		k.move(Vector3(x0 + STAIR_W * 0.5, FOOT + 0.735, FRONT + 0.765)).paint(TRIM, Kit.PAINT).text("%d,%d호" % [pair * 2 + 1, pair * 2 + 2], 0.075, 0.004)
		for s in 3:
			k.paint(Look.CONCRETE, Kit.CONCRETE)
			Shell.block(k, Vector3(x0 - 0.25, Shell.GROUND, FRONT + 0.32), Vector3(x0 + STAIR_W + 0.25, FOOT - 0.02 - s * 0.14, FRONT + 0.62 + s * 0.16), 0.008)
		# 옥상 기계실
		k.paint(BODY.darkened(0.06), Kit.CONCRETE)
		Shell.block(k, Vector3(x0 - 0.45, TOP, FRONT - 2.0), Vector3(x0 + STAIR_W + 0.45, TOP + 1.02, FRONT - 0.42), 0.02)
		k.paint(TRIM, Kit.CONCRETE)
		Shell.block(k, Vector3(x0 - 0.55, TOP + 1.02, FRONT - 2.1), Vector3(x0 + STAIR_W + 0.55, TOP + 1.12, FRONT - 0.32), 0.02)
		k.move(Vector3(x0 + 0.05, TOP + 0.42, FRONT - 0.412)).paint(Look.MINT_DEEP, Kit.PAINT).box(Vector3(0.34, 0.72, 0.02), 0.004, 1)
		k.move(Vector3(x0 + 0.62, TOP + 0.60, FRONT - 0.412)).louver(0.40, 0.34, 5, Look.STEEL_DARK)
		# 텔레비전 안테나
		var ax := x0 + STAIR_W + 0.20
		k.move(Vector3(ax, TOP + 1.1, FRONT - 1.4)).paint(Look.STEEL, Kit.STEEL).rod(0.018, 1.15, 0.002, 7)
		k.move(Vector3(ax, TOP + 2.1, FRONT - 1.4)).box(Vector3(0.82, 0.018, 0.018), 0.0)
		for i in 6:
			k.move(Vector3(ax - 0.36 + i * 0.145, TOP + 2.1, FRONT - 1.4)).box(Vector3(0.012, 0.012, 0.46 - i * 0.05), 0.0)
	# 일부 집의 작은 창 아래에 둔 실외기. home_frame의 data.z와 같은 집을 고른다.
	for i in HOMES:
		if (i * 73 + 41) % 251 >= 48:
			continue
		var unit := home_at(i) + Vector3(0.70, 0.18, -0.045)
		k.move(unit).paint(Look.IVORY_LIGHT, Kit.PAINT).box(Vector3(0.39, 0.24, 0.25), 0.012, 1)
		k.move(unit + Vector3(-0.035, 0, 0.128)).louver(0.25, 0.16, 5, Look.STEEL_DARK)
	# 동 앞 표지석
	k.move(Vector3(14.18, Shell.GROUND + 0.45, FRONT + 1.78)).paint(Look.CONCRETE.darkened(0.25), Kit.CONCRETE).box(Vector3(2.3, 0.95, 0.24), 0.04, 2)
	k.move(Vector3(14.18, Shell.GROUND + 0.52, FRONT + 1.905)).paint(Color("ffe2b0"), Kit.GLOW).text("%d동" % number(), 0.62, 0.02)
	# 옥상 난간, 물탱크
	k.paint(TRIM, Kit.CONCRETE)
	Shell.block(k, Vector3(LEFT - 0.16, TOP - 0.05, FRONT + 0.02), Vector3(LEFT + WIDTH + 0.16, TOP + 0.34, FRONT + 0.16), 0.015)
	Shell.block(k, Vector3(LEFT - 0.16, TOP - 0.05, back - 0.06), Vector3(LEFT + WIDTH + 0.16, TOP + 0.34, back + 0.08), 0.015)
	for x: float in [LEFT - 0.16, LEFT + WIDTH + 0.02]:
		Shell.block(k, Vector3(x, TOP - 0.05, back), Vector3(x + 0.14, TOP + 0.34, FRONT + 0.1), 0.015)
	for x: float in [LEFT + PAIR_W * 1.0, LEFT + PAIR_W * 3.0]:
		k.move(Vector3(x, TOP + 0.10, FRONT - 1.3)).paint(Look.CONCRETE, Kit.CONCRETE).box(Vector3(1.7, 0.2, 1.5), 0.02, 1)
		k.move(Vector3(x, TOP + 0.62, FRONT - 1.3)).paint(Color("a9b7b4"), Kit.PAINT).box(Vector3(1.5, 0.86, 1.3), 0.03, 2)
		for i in 5:
			k.move(Vector3(x - 0.6 + i * 0.3, TOP + 0.62, FRONT - 0.645)).box(Vector3(0.04, 0.80, 0.03), 0.004, 1)
	# 뒤 복도 쪽 창과 층마다 띠
	for f in FLOORS:
		k.move(Vector3(10.0, FOOT + f * FLOOR_H + 0.02, back - 0.02)).paint(TRIM, Kit.CONCRETE).box(Vector3(WIDTH + 0.2, 0.08, 0.10), 0.008, 1)
		for i in 16:
			k.move(Vector3(LEFT + 0.6 + i * (WIDTH - 1.2) / 15.0, FOOT + f * FLOOR_H + 0.52, back - 0.004)).paint(Color("e8b878").darkened(0.35), Kit.GLOW if (i * 7 + f * 5) % 11 == 0 else Kit.GLASS).box(Vector3(0.52, 0.42, 0.014), 0.0)
			k.move(Vector3(LEFT + 0.6 + i * (WIDTH - 1.2) / 15.0, FOOT + f * FLOOR_H + 0.52, back - 0.014)).paint(Look.STEEL, Kit.STEEL).box(Vector3(0.018, 0.42, 0.012), 0.0)
	# 옆벽: 띠 무늬와 큰 동 번호
	for side: float in [-1.0, 1.0]:
		var x := LEFT - 0.105 if side < 0 else LEFT + WIDTH + 0.105
		var zc := FRONT - DEPTH * 0.5 + 0.05
		for i in 3:
			k.move(Vector3(x, FOOT + 2.0 + i * 0.34, zc)).paint([BAND, Look.MINT_DEEP, Look.OCHRE.darkened(0.12)][i], Kit.CONCRETE).box(Vector3(0.012, 0.20, DEPTH + 0.1), 0.0)
		k.move(Vector3(x, TOP - 1.75, zc), Vector3(0, 90 * side, 0)).paint(BAND.darkened(0.25), Kit.CONCRETE).text(str(number()), 1.75, 0.02)
		k.move(Vector3(x, TOP - 3.15, zc), Vector3(0, 90 * side, 0)).paint(Look.MINT_DEEP, Kit.CONCRETE).text("새마음", 0.62, 0.02)
	return [k]
