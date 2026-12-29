extends Node3D
## 땅을 잘라 들여다본 지하 공장의 몸통: 바닥판, 지하 벽, 앞쪽 흙 단면, 트럭 굴. 카메라를 막는 면은 set_gone으로 지운다.
## 위의 땅과 둘레 동네는 city.gd가 잇는다.

const Kit := preload("res://src/view/mesh_kit.gd")
const Look := preload("res://src/view/look.gd")

const X0 := -2.7        ## 안쪽 왼벽
const X1 := 23.75       ## 안쪽 오른벽
const Z0 := -1.6        ## 안쪽 뒷벽
const Z1 := 13.1        ## 앞에서 자른 면
const FILE := "res://src/view/shell.gd"
const DOCK := 20.42     ## 여기부터 트럭 길
const LANE := -0.42     ## 트럭 길 높이
const WALL := 3.0       ## 벽 높이
const GROUND := 3.36    ## 땅 높이
const DEEP := -2.2      ## 앞쪽 아랫길 높이. 공장은 두 길 사이 축대 속에 있다
const OUT_X0 := -6.0
const OUT_X1 := 27.0
const BACK := -9.6      ## 트럭 굴의 안쪽 끝
const RISE := 0.8       ## 굴 안쪽 길이 오르는 높이
const CUT := Color("6f6a63")   ## 톱으로 자른 시멘트

var floor_skin: ShaderMaterial
var groups: Dictionary = {}      ## 이름 -> Node3D
var _gone: Dictionary = {}


func _init() -> void:
	for name: StringName in [&"back", &"left", &"right"]:
		var g := Node3D.new()
		add_child(g)
		groups[name] = g
		_gone[name] = 0.0
	_build_floor()
	add_kits(self, Kit.stored("floor", FILE, _floor_kits), [Look.old()])
	add_kits(self, Kit.stored("base", FILE, _base_kits), [Look.shader("earth"), Look.old()])
	add_kits(groups[&"left"], Kit.stored("left", FILE, _side_kits.bind(-1.0)), [Look.shader("earth"), Look.wall()])
	add_kits(groups[&"right"], Kit.stored("right", FILE, _side_kits.bind(1.0)), [Look.shader("earth"), Look.wall()])
	add_kits(groups[&"back"], Kit.stored("back", FILE, _back_kits), [Look.wall()], false)


## amount는 0(보임)~1(없음)
func set_gone(name: StringName, amount: float) -> void:
	if absf(float(_gone[name]) - amount) < 0.001:
		return
	_gone[name] = amount
	var g: Node3D = groups[name]
	g.visible = amount < 0.999
	for node: Node in g.find_children("*", "GeometryInstance3D", true, false):
		(node as GeometryInstance3D).set_instance_shader_parameter("gone", amount)
	_thin(g, amount > 0.0)


## 다 보일 때는 구멍을 뚫지 않는 재질로 그린다. 훨씬 빠르다.
func _thin(g: Node3D, on: bool) -> void:
	for node: Node in g.find_children("*", "GeometryInstance3D", true, false):
		var n := node as GeometryInstance3D
		if n.has_meta("solid"):
			n.material_override = null if on else n.get_meta("solid")


## 방을 다 지은 뒤 한 번 부른다.
func settle() -> void:
	for name: StringName in groups:
		for node: Node in groups[name].find_children("*", "GeometryInstance3D", true, false):
			var mesh: Mesh = null
			if node is MeshInstance3D:
				mesh = node.mesh
			elif node is MultiMeshInstance3D and node.multimesh != null:
				mesh = node.multimesh.mesh
			if mesh != null and mesh.get_surface_count() == 1 and mesh.surface_get_material(0) == Look.wall():
				node.set_meta("solid", Look.wall_solid())
		_thin(groups[name], float(_gone[name]) > 0.0)


func gone(name: StringName) -> float:
	return _gone[name]


# ---------------------------------------------------------------- 도구

static func add_mesh(parent: Node3D, k: Kit, mat: Material, shadow: bool = true) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = k.build(mat)
	if not shadow:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node


static func add_kits(parent: Node3D, kits: Array, mats: Array, shadow := true) -> void:
	for i in kits.size():
		add_mesh(parent, kits[i], mats[mini(i, mats.size() - 1)], shadow)


static func block(k: Kit, a: Vector3, b: Vector3, r: float = 0.0) -> void:
	k.move((a + b) * 0.5).box((b - a).abs(), r, 1)


func _build_floor() -> void:
	var m := Look.shader("floor")
	floor_skin = m
	m.set_shader_parameter("stone", Look.stone())
	m.set_shader_parameter("epoxy", Look.EPOXY)
	m.set_shader_parameter("paint", Look.SAFETY)
	var plane := PlaneMesh.new()
	plane.size = Vector2(DOCK - X0, Z1 - Z0)
	plane.material = m
	var node := MeshInstance3D.new()
	node.mesh = plane
	node.position = Vector3((DOCK + X0) * 0.5, 0, (Z0 + Z1) * 0.5)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	# 트럭 길. 굴 안쪽은 뒷벽과 함께 사라진다
	for part: Array in [[self, Z1, Z0 - 0.3], [groups[&"back"], Z0 - 0.3, BACK]]:
		var strip := MeshInstance3D.new()
		strip.mesh = _lane(part[1], part[2])
		strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		(part[0] as Node3D).add_child(strip)


## 길을 덮는 한 장. 굴 안쪽으로 갈수록 오른다.
func _lane(from: float, to: float) -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var idx := PackedInt32Array()
	const N := 12
	for i in N + 1:
		var z := lerpf(from, to, float(i) / N)
		var y := LANE + RISE * clampf((Z0 - 0.3 - z) / (Z0 - 0.3 - BACK), 0.0, 1.0) + 0.004
		v.append_array([Vector3(DOCK, y, z), Vector3(X1, y, z)])
		n.append_array([Vector3.UP, Vector3.UP])
		if i < N:
			var o := i * 2
			idx.append_array([o, o + 2, o + 1, o + 1, o + 2, o + 3])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = n
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, Look.shader("lane"))
	return mesh


func _floor_kits() -> Array:
	var k := Kit.new()
	k.paint(Look.CONCRETE.darkened(0.18), Kit.CONCRETE)
	# 바닥판 두께. 자른 면에 철근 끝이 점점이 보인다.
	block(k, Vector3(X0 - 0.3, -0.36, Z0 - 0.3), Vector3(DOCK, -0.002, Z1))
	k.paint(Look.CONCRETE.darkened(0.38), Kit.CONCRETE)
	block(k, Vector3(DOCK, LANE - 0.36, Z0 - 0.3), Vector3(X1 + 0.3, LANE, Z1))
	k.paint(Look.RUST, Kit.STEEL)
	for i in 38:
		k.move(Vector3(X0 + 0.2 + i * 0.61, -0.10 if i % 2 else -0.27, Z1 - 0.01), Vector3(90, 0, 0)).rod(0.020, 0.035, 0.003, 8)
	for i in 5:
		k.move(Vector3(DOCK + 0.3 + i * 0.68, LANE - 0.18, Z1 - 0.01), Vector3(90, 0, 0)).rod(0.020, 0.035, 0.003, 8)
	# 선적대 모서리
	k.move(Vector3(DOCK + 0.006, -0.12, 5.6), Vector3(0, 90, 0)).hazard(14.6, 0.20)
	k.move(Vector3(DOCK - 0.05, 0.006, 5.6)).paint(Look.STEEL_DARK, Kit.STEEL).box(Vector3(0.10, 0.012, 14.6), 0.0)
	for z: float in [4.35, 5.0, 6.0, 6.65]:
		k.move(Vector3(DOCK + 0.05, -0.17, z)).paint(Look.BLACK, Kit.RUBBER).box(Vector3(0.09, 0.26, 0.16), 0.02, 2)
	# 트럭 길: 배수로와 차선
	k.move(Vector3(X1 - 0.25, LANE + 0.004, 5.7)).paint(Look.STEEL_DARK, Kit.CAST).box(Vector3(0.26, 0.012, 14.4), 0.0)
	k.paint(Look.IVORY_LIGHT.darkened(0.15), Kit.PAINT)
	for i in 9:
		k.move(Vector3(DOCK + 0.32, LANE + 0.006, 12.2 - i * 1.6)).box(Vector3(0.09, 0.006, 0.9), 0.0)
	return [k]


## 공장 밑의 흙. 어느 쪽에서 봐도 층이 보인다.
func _base_kits() -> Array:
	var soil := Kit.new()
	soil.paint(Color.WHITE)
	block(soil, Vector3(OUT_X0, DEEP - 0.3, Z0 - 0.3), Vector3(OUT_X1, LANE - 0.36, Z1 - 0.004))
	block(soil, Vector3(OUT_X0, LANE - 0.37, Z0 - 0.3), Vector3(DOCK, -0.36, Z1 - 0.004))
	block(soil, Vector3(X1 + 0.3, LANE - 0.37, Z0 - 0.3), Vector3(OUT_X1, -0.36, Z1 - 0.004))
	var k := Kit.new()
	# 바닥판을 받친 버림 시멘트와 말뚝, 흙에 박힌 돌
	k.paint(Look.CONCRETE.darkened(0.30), Kit.CONCRETE)
	block(k, Vector3(OUT_X0 + 0.6, LANE - 0.50, Z1 - 0.3), Vector3(OUT_X1 - 0.6, LANE - 0.36, Z1 + 0.012))
	for x: float in [0.8, 5.4, 10.0, 14.6, 19.2]:
		k.move(Vector3(x, DEEP - 0.1, Z1 - 0.10)).paint(Look.CONCRETE.darkened(0.12), Kit.CONCRETE).rod(0.30, 1.6, 0.02, 24)
		k.move(Vector3(x, -0.78, Z1 - 0.05)).box(Vector3(1.0, 0.24, 0.16), 0.01, 1)
	_rocks(k, 34, Rect2(OUT_X0 + 0.4, DEEP + 0.15, OUT_X1 - OUT_X0 - 0.8, 1.2), Z1, 0)
	# 단면에 드러난 묻힌 관. 물, 하수, 가스
	for pipe: Array in [[-1.28, 0.15, Look.MINT_DEEP], [-1.72, 0.22, Look.CONCRETE_DARK]]:
		for x: float in [2.9, 12.2, 17.3]:
			var at := Vector3(x + pipe[0], pipe[0], Z1 - 0.20)
			k.move(at, Vector3(90, 0, 0)).paint(pipe[2], Kit.PAINT).pipe(pipe[1], pipe[1] * 0.80, 0.24, 26)
			k.move(at + Vector3(0, 0, 0.02), Vector3(90, 0, 0)).paint(Look.BLACK, Kit.RUBBER).slab(Kit.circle(pipe[1] * 0.80, 22), 0.0, 0.18)
	# 벽을 걷어 냈을 때 드러나는 묻힌 관과 돌. 평소에는 흙 속에 있다.
	for side: Array in [[X0 - 0.3, OUT_X0, -1.0], [X1 + 0.3, OUT_X1, 1.0]]:
		var near: float = side[0]
		var s: float = side[2]
		var lay := func(off: float, r: float, c: Color, fin: int) -> void:
			k.home().paint(c, fin).tube(PackedVector3Array([Vector3(near + s * off, -0.36 + r * 0.55, Z0 - 0.2), Vector3(near + s * off, -0.36 + r * 0.55, Z1 - 0.3)]), r, 16)
			for i in 5:
				k.move(Vector3(near + s * off, -0.36 + r * 0.55, 0.9 + i * 2.5), Vector3(90, 0, 0)).paint(c.darkened(0.25), Kit.CAST).rod(r * 1.22, 0.16, 0.01, 18)
		lay.call(0.75, 0.20, Look.CONCRETE, Kit.CONCRETE)
		lay.call(1.35, 0.09, Look.OCHRE, Kit.PAINT)
		lay.call(1.62, 0.06, Look.COPPER, Kit.COPPER)
		var rng := RandomNumberGenerator.new()
		rng.seed = 5
		for i in 26:
			var size := rng.randf_range(0.08, 0.30)
			k.home().paint([Color("8a837a"), Color("6f6a64"), Color("9b8f7f")][i % 3], Kit.CONCRETE)
			k.rock(Vector3(near + s * rng.randf_range(1.9, absf(float(side[1]) - near) - 0.3), -0.36, rng.randf_range(-1.0, Z1 - 0.5)), Vector3(size * 1.3, size * 0.7, size), rng.randi())
	# 누가 묻어 둔 인터폰 하나
	k.push(Vector3(21.6, -1.55, Z1 - 0.02), Vector3(74, 0, 21), Vector3.ONE * 1.1)
	k.merge(preload("res://src/view/item_models.gd")._shape(4, false))
	k.pop()
	return [soil, k]


## 단면에 박힌 돌. face 0은 앞면(z), 1과 -1은 옆면(x).
func _rocks(k: Kit, count: int, area: Rect2, plane: float, face: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77 + face * 5 + int(area.position.y * 3)
	for i in count:
		var p := area.position + Vector2(rng.randf() * area.size.x, rng.randf() * area.size.y)
		var s := rng.randf_range(0.10, 0.34) * (1.25 if p.y < -1.5 else 0.8)
		var tone: Color = [Color("8a837a"), Color("6f6a64"), Color("9b8f7f"), Color("7b6f62")][i % 4]
		k.home().paint(tone, Kit.CONCRETE)
		var at := Vector3(p.x, p.y, plane - s * 0.55) if face == 0 else Vector3(plane - face * s * 0.55, p.y, p.x)
		k.rock(at, Vector3(s * rng.randf_range(0.9, 1.5), s * rng.randf_range(0.6, 0.9), s), rng.randi())


## 왼쪽(-1), 오른쪽(1) 흙과 벽
func _side_kits(side: float) -> Array:
	var wall_x := X0 if side < 0 else X1
	var far_x := OUT_X0 if side < 0 else OUT_X1
	var low := 0.0 if side < 0 else LANE
	var soil := Kit.new()
	soil.paint(Color.WHITE)
	block(soil, Vector3(wall_x + side * 0.3, -0.36, Z0 - 0.3), Vector3(far_x, GROUND - 0.03, Z1 - 0.004))
	var k := Kit.new()
	_wall_strip(k, side, low, wall_x)
	_rocks(k, 9, Rect2(minf(wall_x + side * 0.7, far_x) + (0.3 if side > 0 else 0.4), 0.0, absf(far_x - wall_x) - 1.0, 2.3), Z1, 0)
	# 땅속 관이 잘린 자리와 지상으로 솟은 환기통
	var px := wall_x + side * 1.55
	k.move(Vector3(px, 1.9, Z1 - 0.20), Vector3(90, 0, 0)).paint(Look.OCHRE.darkened(0.1), Kit.PAINT).pipe(0.15, 0.115, 0.24, 24)
	k.move(Vector3(px, 1.9, Z1 - 0.19), Vector3(90, 0, 0)).paint(Look.BLACK, Kit.RUBBER).slab(Kit.circle(0.118, 20), 0.0, 0.18)
	k.move(Vector3(px + side * 0.55, 1.35, Z1 - 0.20), Vector3(90, 0, 0)).paint(Look.CONCRETE, Kit.CONCRETE).pipe(0.30, 0.23, 0.24, 26)
	k.move(Vector3(px + side * 0.55, 1.35, Z1 - 0.19), Vector3(90, 0, 0)).paint(Look.BLACK, Kit.RUBBER).slab(Kit.circle(0.235, 22), 0.0, 0.18)
	for z: float in [3.0, 9.4]:
		k.move(Vector3(px, GROUND - 0.02, z)).paint(Look.CONCRETE, Kit.CONCRETE).box(Vector3(1.0, 0.36, 1.0), 0.02, 1)
		k.move(Vector3(px, GROUND + 0.16, z)).paint(Look.STEEL_DARK, Kit.PAINT).box(Vector3(0.80, 0.34, 0.80), 0.02, 1)
		for d in 4:
			k.push(Vector3(px, GROUND + 0.17, z), Vector3(0, 90.0 * d, 0))
			k.move(Vector3(0, 0, 0.402)).louver(0.62, 0.22, 4, Look.STEEL_DARK)
			k.pop()
		k.move(Vector3(px, GROUND + 0.36, z)).paint(Look.STEEL_DARK, Kit.PAINT).box(Vector3(0.96, 0.05, 0.96), 0.014, 1)
	return [soil, k]


## 벽면 하나. 아래는 녹색, 위는 크림색 수성 칠에 띠를 둘렀다.
func _wall_strip(k: Kit, side: float, low: float, wall_x: float) -> void:
	var a := wall_x
	var b := wall_x + side * 0.3
	k.paint(Look.WALL_LOW, Kit.CONCRETE)
	block(k, Vector3(a, low - 0.3, Z0 - 0.3), Vector3(b, 1.12, Z1))
	k.paint(Look.WALL_HIGH, Kit.CONCRETE)
	block(k, Vector3(a, 1.12, Z0 - 0.3), Vector3(b, WALL, Z1))
	k.paint(Look.MINT_DEEP.darkened(0.3), Kit.PAINT)
	block(k, Vector3(a - side * 0.008, 1.10, Z0), Vector3(b, 1.15, Z1 - 0.002))
	# 잘린 천장판과 삐져나온 철근
	k.paint(CUT, Kit.CONCRETE)
	block(k, Vector3(a - side * 0.42, WALL, Z0 - 0.3), Vector3(b + side * 0.2, WALL + 0.34, Z1))
	k.paint(Look.RUST, Kit.STEEL)
	for i in 24:
		var z := Z0 + 0.4 + i * 0.6
		k.move(Vector3(a - side * (0.42 + 0.10 + 0.07 * ((i * 7) % 3)), WALL + (0.10 if i % 2 else 0.24), z), Vector3(0, 0, 90 * side)).rod(0.017, 0.30, 0.002, 7)
	# 기둥
	for z: float in [1.4, 5.6, 9.8]:
		k.paint(Look.WALL_LOW.darkened(0.08), Kit.CONCRETE)
		block(k, Vector3(a - side * 0.20, low, z - 0.25), Vector3(a, 1.12, z + 0.25), 0.02)
		k.paint(Look.WALL_HIGH.darkened(0.05), Kit.CONCRETE)
		block(k, Vector3(a - side * 0.20, 1.12, z - 0.25), Vector3(a, WALL, z + 0.25), 0.02)


func _back_kits() -> Array:
	var k := Kit.new()
	var z := Z0
	k.paint(Look.WALL_LOW, Kit.CONCRETE)
	block(k, Vector3(X0 - 0.3, -0.3, z - 0.3), Vector3(DOCK, 1.12, z))
	k.paint(Look.WALL_HIGH, Kit.CONCRETE)
	block(k, Vector3(X0 - 0.3, 1.12, z - 0.3), Vector3(DOCK, WALL, z))
	k.paint(Look.MINT_DEEP.darkened(0.3), Kit.PAINT)
	block(k, Vector3(X0, 1.10, z), Vector3(DOCK, 1.15, z + 0.008))
	block(k, Vector3(X0, 0.0, z), Vector3(DOCK, 0.12, z + 0.02))
	# 천장판 잘린 자리
	k.paint(CUT, Kit.CONCRETE)
	block(k, Vector3(X0 - 0.3, WALL, z - 0.5), Vector3(X1 + 0.3, WALL + 0.34, z + 0.40))
	k.paint(Look.RUST, Kit.STEEL)
	for i in 43:
		k.move(Vector3(X0 + 0.3 + i * 0.6, WALL + (0.10 if i % 2 else 0.24), z + 0.38), Vector3(90, 0, 0)).rod(0.017, 0.16 + 0.09 * ((i * 7) % 3), 0.002, 7)
	# 기둥 넷과 들보 받침
	for x: float in [0.9, 6.3, 12.0, 17.4]:
		k.paint(Look.WALL_LOW.darkened(0.08), Kit.CONCRETE)
		block(k, Vector3(x - 0.28, 0, z), Vector3(x + 0.28, 1.12, z + 0.22), 0.02)
		k.paint(Look.WALL_HIGH.darkened(0.05), Kit.CONCRETE)
		block(k, Vector3(x - 0.28, 1.12, z), Vector3(x + 0.28, WALL, z + 0.22), 0.02)
	# 갓돌: 땅과 벽이 만나는 턱
	k.paint(Look.CONCRETE.lightened(0.10), Kit.CONCRETE)
	block(k, Vector3(X0 - 0.3, WALL + 0.30, z - 0.62), Vector3(X1 + 0.3, GROUND + 0.05, z - 0.28), 0.012)
	# 트럭 굴: 입구 틀, 안쪽 벽과 천장, 살짝 오르는 길
	k.paint(Look.WALL_HIGH.darkened(0.08), Kit.CONCRETE)
	block(k, Vector3(DOCK - 0.3, LANE, z - 0.3), Vector3(DOCK + 0.02, WALL, z + 0.06))
	block(k, Vector3(X1, LANE, z - 0.3), Vector3(X1 + 0.3, WALL, z + 0.06))
	block(k, Vector3(DOCK - 0.3, 2.36, z - 0.3), Vector3(X1 + 0.3, WALL, z + 0.02))
	k.move(Vector3((DOCK + X1) * 0.5, 2.46, z + 0.035)).hazard(X1 - DOCK, 0.16)
	k.move(Vector3((DOCK + X1) * 0.5, 2.76, z + 0.035)).paint(Look.MINT_DEEP, Kit.PAINT).box(Vector3(2.1, 0.32, 0.03), 0.008, 1)
	k.move(Vector3((DOCK + X1) * 0.5, 2.76, z + 0.055)).paint(Look.IVORY_LIGHT, Kit.PAINT).text("차고 2.3m", 0.21, 0.006)
	k.paint(Look.CONCRETE.darkened(0.25), Kit.CONCRETE)
	block(k, Vector3(DOCK - 0.3, LANE - 0.3, BACK), Vector3(DOCK, WALL, z - 0.3))
	block(k, Vector3(X1, LANE - 0.3, BACK), Vector3(X1 + 0.3, WALL, z - 0.3))
	block(k, Vector3(DOCK, 2.60, BACK), Vector3(X1, WALL, z - 0.3))
	k.paint(Look.BLACK, Kit.RUBBER)
	block(k, Vector3(DOCK, LANE, BACK - 0.1), Vector3(X1, 2.7, BACK))
	var slope := PackedVector2Array([Vector2(-z + 0.3, LANE - 0.3), Vector2(-z + 0.3, LANE + 0.002), Vector2(-BACK, LANE + RISE), Vector2(-BACK, LANE - 0.3)])
	k.at = Transform3D(Basis(Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3(1, 0, 0)), Vector3((DOCK + X1) * 0.5, 0, 0))
	k.paint(Look.CONCRETE.darkened(0.34), Kit.CONCRETE).loaf(slope, X1 - DOCK, 0.0)
	# 굴 안쪽 벽에 줄지은 등
	for i in 3:
		for side: float in [-1.0, 1.0]:
			var lx := DOCK + 0.05 if side < 0 else X1 - 0.05
			k.move(Vector3(lx, 1.95, z - 1.3 - i * 2.3)).paint(Look.CHAR, Kit.CAST).box(Vector3(0.10, 0.16, 0.62), 0.012, 1)
			k.move(Vector3(lx - side * 0.055, 1.95, z - 1.3 - i * 2.3)).paint(Color("ffb35c"), Kit.GLOW).box(Vector3(0.02, 0.09, 0.52), 0.006, 1)
	return [k]
