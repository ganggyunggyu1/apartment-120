extends Node3D
## 컨베이어 전부를 모양별 MultiMesh로 그린다. 다리, 옆틀, 굴림대, 난간이 있고 고무는 셰이더가 흘려 보낸다.
## 벨트 모양 여섯에, 허공에서 끝나거나 시작하는 자리를 마감하는 굴림통 둘, 지하 벨트가 내려가고 올라오는 경사로 둘이 더 있다.

const Kit := preload("res://src/view/mesh_kit.gd")
const Look := preload("res://src/view/look.gd")
const Sim := preload("res://src/sim/factory_sim.gd")

const TOP := 0.36       ## 고무 윗면
const HALF := 0.36      ## 고무 폭의 절반
const RAIL := 0.415     ## 옆틀 가운데
const GUARD := 0.455    ## 난간 높이
const LONG_AGO := -100.0

## 모양 번호: 0~3은 곧은 벨트(1=왼쪽이 트임, 2=오른쪽이 트임), 4는 왼쪽에서 들어와 꺾임, 5는 오른쪽에서 들어와 꺾임
const CURVE_FROM_LEFT := 4
const CURVE_FROM_RIGHT := 5
## 줄 끝과 줄 처음의 굴림통
const CAP_END := 6
const CAP_START := 7
## 지하 벨트의 입구와 출구에 깔리는 경사로
const RAMP_IN := 8
const RAMP_OUT := 9
const SHAPES := 10
## 지하 벨트가 내려가는 깊이
const DIVE := 0.60

var material: ShaderMaterial
var count := 0
var _layers: Array[MultiMeshInstance3D] = []
var _born: Dictionary = {}   # 칸 -> 놓인 시각

static var _meshes: Array[ArrayMesh] = []


func _init() -> void:
	material = ShaderMaterial.new()
	material.shader = preload("res://src/view/shaders/belt.gdshader")
	Look._dress(material)
	material.set_shader_parameter("wear", 0.95)
	material.set_shader_parameter("grime", 0.9)
	for i in SHAPES:
		var node := MultiMeshInstance3D.new()
		node.multimesh = MultiMesh.new()
		node.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		node.multimesh.use_custom_data = true
		node.multimesh.mesh = shape_mesh(i)
		node.material_override = material
		add_child(node)
		_layers.append(node)


func set_travel(cells: float, now: float) -> void:
	material.set_shader_parameter("travel", fposmod(cells, 64.0))
	material.set_shader_parameter("now", now)


func set_material(m: Material) -> void:
	for layer in _layers:
		layer.material_override = m
		layer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## 건물 목록에서 벨트만 골라 다시 깐다. 새로 놓인 칸을 돌려준다.
func show_buildings(buildings: Array, now: float, fresh: bool = true) -> Array[Vector2i]:
	var cells := {}
	for b: Sim.Building in buildings:
		if b.type == &"belt":
			cells[b.cell] = b.dir
	count = cells.size()
	return rebuild(cells, feeders_of(buildings), now, fresh, taken_by(buildings), ramps_of(buildings))


## 지하 벨트의 경사로 자리. [칸, 방향, 모양 번호]의 목록
static func ramps_of(buildings: Array) -> Array:
	var out := []
	for b: Sim.Building in buildings:
		if b.type == &"tunnel":
			out.append([b.cell, b.dir, RAMP_IN])
			out.append([b.cell + Sim.DIRS[b.dir] * b.reach, b.dir, RAMP_OUT])
	return out


## 경사로에서 얼마나 내려갔는지. along은 입구 칸 가운데에서 흐르는 쪽으로 잰 거리(출구는 거꾸로 잰 거리)다.
static func ramp_drop(along: float) -> float:
	var t := clampf((along + 0.45) / 0.80, 0.0, 1.0)
	return DIVE * t * t * (1.6 - 0.6 * t)


## 그 자리의 기울기(내려가는 쪽이 +)
static func ramp_slope(along: float) -> float:
	return atan2(ramp_drop(along + 0.01) - ramp_drop(along - 0.01), 0.02)


## 무엇이든 놓여 있는 칸. 줄 끝이 허공인지 볼 때 쓴다.
static func taken_by(buildings: Array) -> Dictionary:
	var out := {}
	for b: Sim.Building in buildings:
		for y in b.size.y:
			for x in b.size.x:
				out[b.cell + Vector2i(x, y)] = true
		if b.reach > 0:
			out[b.cell + Sim.DIRS[b.dir] * b.reach] = true
	return out


## 나가는 칸. 계산의 FactorySim.out_cell()과 같다. 지하 벨트는 출구 앞이다.
static func out_cell(b: Sim.Building) -> Vector2i:
	if b.reach > 0:
		return b.cell + Sim.DIRS[b.dir] * (b.reach + 1)
	if b.size == Vector2i.ONE:
		return b.cell + Sim.DIRS[b.dir]
	return b.cell + [Vector2i(2, 1), Vector2i(0, 2), Vector2i(-1, 0), Vector2i(1, -1)][b.dir]


## 칸 -> 그 칸으로 물건을 넣는 변의 비트
static func feeders_of(buildings: Array) -> Dictionary:
	var out := {}
	for b: Sim.Building in buildings:
		match b.type:
			&"trash", &"gate", &"back_door":
				continue
			&"splitter":
				for d in 4:
					_feed(out, b.cell + Sim.DIRS[d], d)
			&"filter":
				_feed(out, b.cell + Sim.DIRS[b.dir], b.dir)
				var side := (b.dir + (3 if b.flipped else 1)) & 3
				_feed(out, b.cell + Sim.DIRS[side], side)
			_:
				_feed(out, out_cell(b), b.dir)
	return out


static func _feed(out: Dictionary, cell: Vector2i, d: int) -> void:
	out[cell] = int(out.get(cell, 0)) | (1 << ((d + 2) & 3))


## 칸 -> 방향. feeders는 그 칸으로 내보내는 것들의 변 비트(칸 -> 비트). taken을 주면 허공인 끝을 굴림통으로 마감한다.
func rebuild(belts: Dictionary, feeders: Dictionary, now: float, fresh: bool = true, taken: Dictionary = {}, ramps: Array = []) -> Array[Vector2i]:
	var lists: Array[Array] = []
	for i in SHAPES:
		lists.append([])
	var added: Array[Vector2i] = []
	for cell: Vector2i in belts:
		var dir: int = belts[cell]
		lists[shape_of(dir, int(feeders.get(cell, 0)))].append(cell)
		if not taken.is_empty():
			if not taken.has(cell + Sim.DIRS[dir]):
				lists[CAP_END].append(cell)
			if int(feeders.get(cell, 0)) == 0 and not taken.has(cell - Sim.DIRS[dir]):
				lists[CAP_START].append(cell)
		if not _born.has(cell):
			# 한 줄을 놓으면 앞에서부터 차례로 내려앉는다
			_born[cell] = now + added.size() * 0.035 if fresh else LONG_AGO
			added.append(cell)
	var ways := belts
	if not ramps.is_empty():
		ways = belts.duplicate()
		for ramp: Array in ramps:
			ways[ramp[0]] = ramp[1]
			lists[ramp[2]].append(ramp[0])
			if not _born.has(ramp[0]):
				_born[ramp[0]] = now + 0.18 if fresh else LONG_AGO
	for cell: Vector2i in _born.keys():
		if not ways.has(cell):
			_born.erase(cell)
	for i in SHAPES:
		var mm := _layers[i].multimesh
		mm.instance_count = lists[i].size()
		for n in lists[i].size():
			var cell: Vector2i = lists[i][n]
			var basis := Basis.from_euler(Vector3(0, deg_to_rad(-90.0 * int(ways[cell])), 0))
			mm.set_instance_transform(n, Transform3D(basis, Vector3(cell.x + 0.5, 0, cell.y + 0.5)))
			mm.set_instance_custom_data(n, Color(_born[cell], 0, 0, 0))
	return added


## 들어오는 변의 비트를 보고 모양을 고른다. 뒤에서 오는 것이 없고 옆 하나뿐이면 꺾인 벨트다.
static func shape_of(dir: int, sides: int) -> int:
	var back := bool(sides & (1 << ((dir + 2) & 3)))
	var right := bool(sides & (1 << ((dir + 1) & 3)))
	var left := bool(sides & (1 << ((dir + 3) & 3)))
	if not back and left != right:
		return CURVE_FROM_LEFT if left else CURVE_FROM_RIGHT
	return int(left) + 2 * int(right)


## 모양 메시. +x로 흐르고 칸 가운데가 원점이다. 왼쪽은 -z.
static func shape_mesh(index: int) -> ArrayMesh:
	if _meshes.is_empty():
		for i in SHAPES:
			if i >= RAMP_IN:
				_meshes.append(_make_ramp(i == RAMP_OUT))
			else:
				_meshes.append(_make_cap(i == CAP_END) if i >= CAP_END else _make(i))
	return _meshes[index]


const FRAME := Color("5a746c")
const POST := Color("4d5357")


static func _make(index: int) -> ArrayMesh:
	var k := Kit.new()
	var strip := {"v": PackedVector3Array(), "n": PackedVector3Array(), "uv": PackedVector2Array(), "k": PackedFloat32Array(), "i": PackedInt32Array(), "bend": 0.0}
	if index < 4:
		_strip(strip, func(t: float) -> Array: return [Vector3(t - 0.5, TOP, 0), Vector3(0, 0, 1)], 1)
		_under(strip)
		# 고무를 받치는 쇠판과 굴림대
		k.move(Vector3(0, TOP - 0.035, 0)).paint(Look.STEEL_DARK, Kit.CAST).box(Vector3(1.0, 0.03, 0.74), 0.0)
		for x: float in [-0.25, 0.25]:
			k.move(Vector3(x, TOP - 0.115, -0.39), Vector3(90, 0, 0)).paint(Look.STEEL, Kit.STEEL).rod(0.036, 0.78, 0.006, 10)
		for side in 2:
			var z := RAIL * (-1.0 if side == 0 else 1.0)
			if index & (1 << side):
				for x: float in [-0.455, 0.455]:
					_channel(k, Vector3(x, 0, z), 0.09, 1.0 if side else -1.0)
				_side_mouth(strip, -1.0 if side == 0 else 1.0)
				# 옆 줄의 난간과 둥글게 이어 준다
				var out := -1.0 if side == 0 else 1.0
				for e: float in [-1.0, 1.0]:
					var bend := PackedVector3Array()
					for i in 6:
						var a := PI * 0.5 * i / 5.0
						bend.append(Vector3(e * (0.5 - 0.085 * sin(a)), GUARD, out * (0.5 - 0.085 * cos(a))))
					_guard(k, bend, [])
			else:
				_channel(k, Vector3(0, 0, z), 1.0, 1.0 if side else -1.0)
				_guard(k, PackedVector3Array([Vector3(-0.5, GUARD, z), Vector3(0.5, GUARD, z)]), [Vector3(-0.25, 0, z), Vector3(0.25, 0, z)])
			_leg(k, Vector3(0.0, 0, z))
		# 다리를 잇는 가로대
		k.move(Vector3(0, 0.115, 0)).paint(POST, Kit.PAINT).box(Vector3(0.045, 0.03, 0.82), 0.008, 1)
	else:
		# 왼쪽(-z)에서 들어와 +x로 나간다. 도는 중심은 (0.5, -0.5).
		var m := 1.0 if index == CURVE_FROM_LEFT else -1.0
		const STEPS := 14
		strip.bend = m
		var hub := Vector3(0.5, 0, -0.5 * m)
		_strip(strip, func(t: float) -> Array:
			var a := t * PI * 0.5
			var out := Vector3(-cos(a), 0, sin(a) * m)
			return [hub + out * 0.5 + Vector3(0, TOP, 0), out * m], STEPS)
		var sector := func(r0: float, r1: float) -> PackedVector2Array:
			var poly := PackedVector2Array()
			for i in STEPS + 1:
				var a := PI * 0.5 * i / STEPS
				poly.append(Vector2(hub.x - cos(a) * r1, hub.z + sin(a) * r1 * m))
			for i in range(STEPS, -1, -1):
				var a := PI * 0.5 * i / STEPS
				poly.append(Vector2(hub.x - cos(a) * r0, hub.z + sin(a) * r0 * m))
			return poly
		k.home().paint(Look.STEEL_DARK, Kit.CAST).slab(sector.call(0.13, 0.87), TOP - 0.05, TOP - 0.02)
		for edge: float in [0.5 + RAIL, 0.5 - RAIL]:
			k.home().paint(FRAME, Kit.PAINT).slab(sector.call(edge - 0.035, edge + 0.035), TOP - 0.17, TOP + 0.022, true, 0.008)
			var line := PackedVector3Array()
			var posts: Array = []
			for i in STEPS + 1:
				var a := PI * 0.5 * i / STEPS
				line.append(hub + Vector3(-cos(a), 0, sin(a) * m) * edge + Vector3(0, GUARD, 0))
				if edge > 0.5 and i in [3, 7, 11] or edge < 0.5 and i == 7:
					posts.append(line[i] * Vector3(1, 0, 1))
			_guard(k, line, posts)
		for i in 3:
			var a := PI * 0.5 * (i + 0.5) / 3.0
			var out := Vector3(-cos(a), 0, sin(a) * m)
			k.at = Transform3D(Kit._facing(out), hub + out * 0.13 + Vector3(0, TOP - 0.10, 0))
			k.paint(Look.STEEL, Kit.STEEL).lathe([Vector2(0, 0), Vector2(0.020, 0), Vector2(0.044, 0.74), Vector2(0, 0.74)], 10)
		var mid := Vector3(-cos(PI / 4), 0, sin(PI / 4) * m)
		_leg(k, hub + mid * (0.5 + RAIL))
		_leg(k, hub + mid * (0.5 - RAIL) + Vector3(0, 0, 0))
		for a: float in [0.12, PI * 0.5 - 0.12]:
			_leg(k, hub + Vector3(-cos(a), 0, sin(a) * m) * (0.5 + RAIL))
	return _join(k, strip)


## 허공에서 끝나는 줄의 굴림통. 고무가 통을 감아 돌아 내려간다. 처음이면 아래에서 감아 올라온다.
static func _make_cap(end: bool) -> ArrayMesh:
	const R := 0.062
	const STEPS := 9
	var k := Kit.new()
	var s := {"v": PackedVector3Array(), "n": PackedVector3Array(), "uv": PackedVector2Array(), "k": PackedFloat32Array(), "i": PackedInt32Array(), "bend": 0.0}
	var way := 1.0 if end else -1.0
	for i in STEPS + 1:
		var a := PI * i / STEPS
		var n := Vector3(sin(a) * way, cos(a), 0)
		for side: float in [-1.0, 0.0, 1.0]:
			_point(s, Vector3(0.5 * way, TOP - R, side * HALF) + n * R, n, Vector2(side, (1.0 + a * R) if end else (-a * R)), 1.0)
	for i in STEPS:
		for j in 2:
			var o := i * 3 + j
			s.i.append_array([o, o + 3, o + 4, o, o + 4, o + 1])
	for z: float in [-1.0, 1.0]:
		var cheek := Kit.capsule(Vector2(0.485 * way, TOP - R), 0.074, Vector2(0.505 * way, TOP - R), 0.074, 8)
		k.move(Vector3(0, 0, z * RAIL)).paint(FRAME, Kit.PAINT).loaf(cheek, 0.040, 0.010)
		k.move(Vector3(0.5 * way, TOP - R, z * (RAIL + 0.018)), Vector3(90 * z, 0, 0)).paint(Look.STEEL, Kit.STEEL).rod(0.026, 0.022, 0.005, 12)
	return _join(k, s)


## 굴 속으로 휘어 내려가는(출구면 올라오는) 고무. 옆벽과 지붕은 기계 모형 쪽에 있다.
static func _make_ramp(out: bool) -> ArrayMesh:
	const STEPS := 16
	const LONG := 0.86
	var k := Kit.new()
	var s := {"v": PackedVector3Array(), "n": PackedVector3Array(), "uv": PackedVector2Array(), "k": PackedFloat32Array(), "i": PackedInt32Array(), "bend": 0.0}
	for i in STEPS + 1:
		var t := (1.0 - LONG) + LONG * i / STEPS if out else LONG * i / STEPS
		var x := t - 0.5
		var along := -x if out else x
		var a := ramp_slope(along) * (-1.0 if out else 1.0)
		for side: float in [-1.0, 0.0, 1.0]:
			_point(s, Vector3(x, TOP - ramp_drop(along), side * HALF), Vector3(sin(a), cos(a), 0), Vector2(side, t), 1.0)
	for i in STEPS:
		for j in 2:
			var o := i * 3 + j
			s.i.append_array([o, o + 3, o + 4, o, o + 4, o + 1])
	# 고무를 누르는 가는 굴림대. 앞 칸 벨트와 맞물리는 자리다.
	k.move(Vector3(0.485 if out else -0.485, TOP - 0.055, -0.40), Vector3(90, 0, 0)).paint(Look.STEEL, Kit.STEEL).rod(0.036, 0.80, 0.006, 10)
	return _join(k, s)


## ㄷ자 쇠틀. out은 바깥쪽(z 부호).
static func _channel(k: Kit, pos: Vector3, length: float, out: float) -> void:
	k.paint(FRAME, Kit.PAINT)
	k.move(pos + Vector3(0, TOP - 0.074, 0)).box(Vector3(length, 0.192, 0.034), 0.0)
	k.move(pos + Vector3(0, TOP + 0.012, out * 0.012)).box(Vector3(length, 0.020, 0.072), 0.006, 1)
	k.move(pos + Vector3(0, TOP - 0.162, out * 0.012)).box(Vector3(length, 0.018, 0.066), 0.006, 1)
	if length > 0.5:
		k.paint(Look.STEEL, Kit.STEEL)
		for x: float in [-0.25, 0.25]:
			k.move(pos + Vector3(x, TOP - 0.115, out * 0.017), Vector3(90 * out, 0, 0)).bolt(0.020)
		k.paint(Look.CHAR, Kit.CAST)
		k.move(pos + Vector3(0.5, TOP - 0.074, out * 0.018)).box(Vector3(0.012, 0.15, 0.012), 0.0)


## 물건이 떨어지지 않게 막는 가는 난간
static func _guard(k: Kit, line: PackedVector3Array, posts: Array) -> void:
	k.home().paint(Look.STEEL, Kit.CHROME).tube(line, 0.014, 7, false)
	k.paint(Look.STEEL_DARK, Kit.STEEL)
	for p: Vector3 in posts:
		k.move(Vector3(p.x, TOP + 0.015, p.z)).rod(0.012, GUARD - TOP - 0.012, 0.002, 7)


static func _leg(k: Kit, p: Vector3) -> void:
	k.move(Vector3(p.x, 0.105, p.z)).paint(POST, Kit.PAINT).box(Vector3(0.05, 0.21, 0.05), 0.010, 1)
	k.move(Vector3(p.x, 0.0, p.z)).paint(Look.CHAR, Kit.CAST).rod(0.052, 0.022, 0.006, 12)
	k.move(Vector3(p.x, 0.022, p.z)).paint(Look.STEEL, Kit.STEEL).rod(0.018, 0.03, 0.002, 8)


## path(t)는 [가운데 점, 오른쪽 벡터]를 준다. 고무 윗면을 깐다.
static func _strip(s: Dictionary, path: Callable, steps: int) -> void:
	var start: int = s.v.size()
	for i in steps + 1:
		var t := float(i) / steps
		var pair: Array = path.call(t)
		for side: float in [-1.0, 0.0, 1.0]:
			_point(s, pair[0] + pair[1] * side * HALF, Vector3.UP, Vector2(side, t), 1.0)
	for i in steps:
		for j in 2:
			var o := start + i * 3 + j
			s.i.append_array([o, o + 3, o + 4, o, o + 4, o + 1])


static func _under(s: Dictionary) -> void:
	var start: int = s.v.size()
	for i in 2:
		for side: float in [-1.0, 1.0]:
			_point(s, Vector3(0.5 - i, TOP - 0.158, side * 0.34), Vector3.UP, Vector2(side, i), 2.0)
	s.i.append_array([start, start + 2, start + 3, start, start + 3, start + 1])


static func _side_mouth(s: Dictionary, side: float) -> void:
	var start: int = s.v.size()
	for i in 2:
		for x: float in [-1.0, 0.0, 1.0]:
			_point(s, Vector3(x * HALF, TOP - 0.002, side * lerpf(0.5, 0.36, i)), Vector3.UP, Vector2(x, i * 0.14), 1.0)
	for j in 2:
		var o := start + j
		s.i.append_array([o, o + 1, o + 4, o, o + 4, o + 3])


static func _point(s: Dictionary, p: Vector3, n: Vector3, uv: Vector2, kind: float) -> void:
	s.v.append(p)
	s.n.append(n)
	s.uv.append(uv)
	s.k.append(kind)


static func _join(frame: Kit, s: Dictionary) -> ArrayMesh:
	var v := frame.verts.duplicate()
	var n := frame.norms.duplicate()
	var c := frame.cols.duplicate()
	var uv := frame.uvs.duplicate()
	var idx := frame.idx.duplicate()
	frame.thin_out()
	var rubber := PackedInt32Array()
	var uv2 := PackedVector2Array()
	uv2.resize(v.size())
	var start := v.size()
	for i in s.v.size():
		v.append(s.v[i])
		n.append(s.n[i])
		c.append(Color.WHITE)
		uv.append(s.uv[i])
		uv2.append(Vector2(s.k[i], s.bend))
	for t in range(0, s.i.size(), 3):
		var a: int = s.i[t]
		var b: int = s.i[t + 1]
		var d: int = s.i[t + 2]
		# 바깥에서 볼 때 시계 방향이 앞면
		if (s.v[b] - s.v[a]).cross(s.v[d] - s.v[a]).dot(s.n[a] + s.n[b] + s.n[d]) > 0.0:
			var keep := b
			b = d
			d = keep
		rubber.append_array([start + a, start + b, start + d])
	idx.append_array(rubber)
	# 멀리서는 틀만 성기게. 고무판은 무늬가 어긋나지 않게 그대로 둔다.
	var lods := {}
	for size: float in frame.lods:
		lods[size] = (frame.lods[size] as PackedInt32Array) + rubber
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = n
	arrays[Mesh.ARRAY_COLOR] = c
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], lods)
	return mesh
