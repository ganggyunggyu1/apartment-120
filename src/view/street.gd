extends RefCounted
## 공장 바로 위 앞마당. 동 앞 길, 주차한 차, 화단, 가로등, 놀이터, 경비실. 아파트와 같은 축척으로 줄여 세운다.
## 짓는 치수는 줄이기 전 값이고 뒤쪽 마디에 XF를 건다. 둘레 동네와 땅바닥은 city.gd가 맡는다.

const Kit := preload("res://src/view/mesh_kit.gd")
const Look := preload("res://src/view/look.gd")
const Shell := preload("res://src/view/shell.gd")
const Tower := preload("res://src/view/tower.gd")

const FILE := "res://src/view/street.gd"
const Y := Shell.GROUND
const S := Tower.SCALE
const EDGE := Vector3(10.0, Y, -1.9)
const XF := Transform3D(Basis(Vector3(S, 0, 0), Vector3(0, S, 0), Vector3(0, 0, S)), Vector3(10.0 - 10.0 * S, Y - Y * S, -1.9 + 1.9 * S))
## 앞마당 가로등(세계 x). shaders/pool.gdshaderinc의 STREET과 같은 값이다
const LAMP_X0 := -6.0
const LAMP_STEP := 4.0
const LAMP_COUNT := 9


## 이름(back, left, right) -> 그 면과 같이 사라질 것들
var parts: Dictionary = {}


## 세계 자리를 줄이기 전 치수로
static func _local(p: Vector3) -> Vector3:
	return (p - EDGE) / S + EDGE


func _init() -> void:
	var kits := Kit.stored("street", FILE, _kits)
	for i in 3:
		var name: StringName = [&"back", &"left", &"right"][i]
		parts[name] = Node3D.new()
		var node := Shell.add_mesh(parts[name], kits[i], Look.wall(), false)
		if i == 0:
			node.transform = XF
	_plant(kits[3], kits[4])


func _kits() -> Array:
	var k := Kit.new()
	_paving(k)
	for i in LAMP_COUNT:
		_lamp(k, _local(Vector3(LAMP_X0 + i * LAMP_STEP, Y, -2.30)))
	_guard(k, _local(Vector3(-8.9, Y, -3.1)))
	_playground(k, _local(Vector3(29.6, Y, -4.6)))
	var paints: Array[Color] = [Color("c9c3b4"), Color("7a2f2a"), Color("48606b"), Color("d8d4c8"), Color("4b5a48"), Color("a58d62")]
	var x := -7.4
	var i := 0
	while x < 27.0:
		if (i * 7) % 5 < 3:
			_car(k, _local(Vector3(x, Y + 0.01, -2.74)), 90.0 if i % 3 else -90.0, paints[i % 6])
		x += 1.075
		i += 1
	_hedge(k, _local(Vector3(-8.6, Y, -2.02)), _local(Vector3(28.6, Y, -2.02)))
	# 구덩이 양옆: 난간과 화단
	var left := Kit.new()
	var right := Kit.new()
	_rail(left, Shell.X0 - 0.42)
	_rail(right, Shell.X1 + 0.42)
	return [k, left, right, _tree(0), _tree(1)]


## 땅을 파낸 가장자리를 두른 낮은 난간
func _rail(k: Kit, x: float) -> void:
	k.paint(Look.CONCRETE.lightened(0.08), Kit.CONCRETE)
	Shell.block(k, Vector3(x - 0.14, Y - 0.05, -2.0), Vector3(x + 0.14, Y + 0.07, Shell.Z1 - 0.01), 0.01)
	k.paint(Look.STEEL_DARK, Kit.PAINT)
	for i in 24:
		k.move(Vector3(x, Y + 0.05, -1.7 + i * 0.63)).rod(0.016, 0.42, 0.003, 7)
	for y: float in [0.26, 0.46]:
		k.home().tube(PackedVector3Array([Vector3(x, Y + y, -1.9), Vector3(x, Y + y, Shell.Z1 - 0.1)]), 0.014, 6)


func _plant(green: Kit, brown: Kit) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	var spots: Array[Vector3] = []
	for p: Vector2 in [Vector2(-4.9, 1.4), Vector2(-4.6, 5.6), Vector2(-5.0, 9.6), Vector2(-4.4, 12.2), Vector2(25.6, 0.4), Vector2(25.9, 4.3), Vector2(25.4, 8.6), Vector2(26.0, 12.3),
			Vector2(-9.6, -4.4), Vector2(-7.6, -6.4), Vector2(4.2, -4.7), Vector2(4.0, -6.3), Vector2(15.75, -4.6), Vector2(16.1, -6.4), Vector2(27.9, -3.2), Vector2(28.0, -6.2), Vector2(8.0, -6.6), Vector2(12.4, -6.9), Vector2(21.0, -7.4), Vector2(-1.6, -7.3),
			Vector2(4.25, -2.15), Vector2(15.8, -2.15)]:
		spots.append(Vector3(p.x, Y, p.y))
	for kind in 2:
		var mesh := (green if kind == 0 else brown).build(Look.wall())
		for name: StringName in parts:
			var mine: Array[Vector3] = []
			for i in spots.size():
				var p := spots[i]
				var home: StringName = &"back" if p.z < -1.7 else (&"left" if p.x < 0.0 else &"right")
				if (i % 3 == 1) == (kind == 1) and home == name:
					mine.append(p)
			if mine.is_empty():
				continue
			var node := MultiMeshInstance3D.new()
			node.multimesh = MultiMesh.new()
			node.multimesh.transform_format = MultiMesh.TRANSFORM_3D
			node.multimesh.mesh = mesh
			node.multimesh.instance_count = mine.size()
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			for i in mine.size():
				var s := rng.randf_range(0.62, 0.92)
				node.multimesh.set_instance_transform(i, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.95, 1.2), s)), mine[i]))
			(parts[name] as Node3D).add_child(node)


func _paving(k: Kit) -> void:
	# 보도블록과 주차 줄. 길바닥은 city.gd의 땅이 그린다
	var a := _local(Vector3(-9.4, Y, 0)).x
	var b := _local(Vector3(29.4, Y, 0)).x
	k.paint(Look.IVORY_LIGHT.darkened(0.2), Kit.PAINT)
	var x := _local(Vector3(-7.94, Y, 0)).x
	while x < b - 4.0:
		k.move(Vector3(x, Y + 0.016, -3.42)).box(Vector3(0.05, 0.004, 1.05), 0.0)
		x += 1.955
	k.paint(Look.CONCRETE.lightened(0.06), Kit.CONCRETE)
	Shell.block(k, Vector3(a, Y - 0.02, -2.52), Vector3(b, Y + 0.075, -1.98), 0.01)
	x = a + 0.4
	while x < b:
		k.move(Vector3(x, Y + 0.077, -2.25)).paint(Look.CONCRETE_DARK, Kit.CONCRETE).box(Vector3(0.018, 0.004, 0.52), 0.0)
		x += 0.76


func _lamp(k: Kit, foot: Vector3) -> void:
	k.move(foot).paint(Look.CHAR, Kit.CAST).rod(0.075, 0.12, 0.015, 14)
	k.move(foot).rod(0.030, 1.75, 0.004, 10)
	k.home().tube(Kit.smooth(PackedVector3Array([foot + Vector3(0, 1.72, 0), foot + Vector3(0, 1.92, 0.04), foot + Vector3(0, 1.95, 0.30)]), 5), 0.022, 8)
	k.move(foot + Vector3(0, 1.93, 0.36)).paint(Look.CHAR, Kit.PAINT).lathe([Vector2(0.10, -0.03), Vector2(0.085, 0.02), Vector2(0.03, 0.05), Vector2(0, 0.05)], 16)
	k.paint(Color("ffc27a"), Kit.GLOW).bead(Vector3(0, -0.03, 0), 0.075)


## 90년대 각진 승용차
func _car(k: Kit, foot: Vector3, yaw: float, c: Color) -> void:
	k.push(foot, Vector3(0, yaw, 0), Vector3.ONE * 0.80)
	var side := Kit.round_poly(PackedVector2Array([Vector2(-1.02, 0.16), Vector2(1.04, 0.16), Vector2(1.06, 0.40), Vector2(0.52, 0.47), Vector2(-0.98, 0.48), Vector2(-1.05, 0.42)]), 0.05, 3)
	k.paint(c, Kit.PLASTIC).loaf(side, 0.84, 0.045)
	var cabin := Kit.round_poly(PackedVector2Array([Vector2(-0.80, 0.44), Vector2(0.56, 0.44), Vector2(0.20, 0.78), Vector2(-0.52, 0.78)]), 0.06, 3)
	k.paint(Look.BLACK, Kit.GLASS).loaf(cabin, 0.72, 0.05)
	k.move(Vector3(-0.16, 0.775, 0)).paint(c, Kit.PLASTIC).box(Vector3(0.66, 0.035, 0.66), 0.015, 1)
	for z: float in [-0.365, 0.365]:
		k.move(Vector3(-0.14, 0.61, z)).box(Vector3(0.045, 0.32, 0.012), 0.0)
	for x: float in [-0.62, 0.66]:
		for z: float in [-0.35, 0.35]:
			k.move(Vector3(x, 0.17, z - 0.07), Vector3(90, 0, 0)).paint(Look.BLACK, Kit.RUBBER).rod(0.17, 0.14, 0.025, 20)
			k.move(Vector3(x, 0.17, z + 0.066 * signf(z)), Vector3(90 * signf(z), 0, 0)).paint(Look.STEEL, Kit.STEEL).rod(0.095, 0.016, 0.005, 14)
	for z: float in [-0.29, 0.29]:
		k.move(Vector3(1.055, 0.35, z)).paint(Look.IVORY_LIGHT, Kit.GLASS).box(Vector3(0.02, 0.09, 0.18), 0.006, 1)
		k.move(Vector3(-1.045, 0.37, z)).paint(Color("7c2a1c"), Kit.PLASTIC).box(Vector3(0.02, 0.08, 0.20), 0.006, 1)
	k.move(Vector3(1.05, 0.22, 0)).paint(Look.CHAR, Kit.PLASTIC).box(Vector3(0.07, 0.09, 0.84), 0.02, 1)
	k.move(Vector3(-1.04, 0.23, 0)).box(Vector3(0.07, 0.09, 0.84), 0.02, 1)
	k.pop()


func _hedge(k: Kit, a: Vector3, b: Vector3) -> void:
	var length := a.distance_to(b)
	var n := int(length / 0.30)
	var along_x := absf(b.x - a.x) > absf(b.z - a.z)
	for i in n:
		var p := a.lerp(b, (i + 0.5) / n)
		if along_x and fmod(p.x + 40.0, 4.52) < 0.9:
			continue
		k.home().paint(Color("4f6137").lerp(Color("6c7240"), fmod(i * 0.37, 1.0)), Kit.FOLIAGE)
		k.rock(p + Vector3(0, 0.15, 0), Vector3(0.23, 0.21, 0.20), i * 13 + 5)


func _guard(k: Kit, foot: Vector3) -> void:
	k.push(foot)
	k.move(Vector3(0, 0.06, 0)).paint(Look.CONCRETE, Kit.CONCRETE).box(Vector3(1.5, 0.14, 1.3), 0.02, 1)
	k.move(Vector3(0, 0.40, 0)).paint(Tower.BODY, Kit.CONCRETE).box(Vector3(1.2, 0.56, 1.0), 0.02, 1)
	k.move(Vector3(0, 0.90, 0)).paint(Color("ffd79a"), Kit.GLOW).box(Vector3(1.10, 0.46, 0.90), 0.0)
	k.paint(Look.STEEL_DARK, Kit.PAINT)
	for x: float in [-0.57, 0.0, 0.57]:
		for z: float in [-0.47, 0.47]:
			k.move(Vector3(x, 0.90, z)).box(Vector3(0.05, 0.50, 0.05), 0.0)
	k.move(Vector3(0, 1.18, 0.05)).paint(Tower.BAND, Kit.CONCRETE).box(Vector3(1.55, 0.09, 1.35), 0.02, 1)
	k.move(Vector3(0, 1.19, 0.735)).paint(Look.IVORY_LIGHT, Kit.PAINT).text("경비실", 0.085, 0.004)
	k.pop()


func _playground(k: Kit, foot: Vector3) -> void:
	k.push(foot)
	k.move(Vector3(0, 0.01, 0)).paint(Look.CARD.lightened(0.1), Kit.CONCRETE).box(Vector3(2.7, 0.04, 2.0), 0.0)
	# 미끄럼틀
	k.paint(Look.OCHRE, Kit.PAINT)
	for x: float in [-0.95, -0.60]:
		for z: float in [-0.18, 0.18]:
			k.move(Vector3(x, 0, z)).rod(0.022, 1.25 if x < -0.7 else 1.25, 0.003, 9)
	k.move(Vector3(-0.77, 0.80, 0)).paint(Look.MINT_DEEP, Kit.PAINT).box(Vector3(0.42, 0.03, 0.42), 0.006, 1)
	k.move(Vector3(-0.08, 0.44, 0), Vector3(0, 0, -38)).paint(Look.STEEL, Kit.STEEL).box(Vector3(1.18, 0.02, 0.34), 0.004, 1)
	for z: float in [-0.18, 0.18]:
		k.move(Vector3(-0.08, 0.49, z), Vector3(0, 0, -38)).paint(Color("a6452f"), Kit.PAINT).box(Vector3(1.20, 0.09, 0.022), 0.006, 1)
	# 그네
	k.paint(Look.SLATE, Kit.PAINT)
	k.home().tube(PackedVector3Array([Vector3(0.75, 1.05, -0.75), Vector3(0.75, 1.05, 0.75)]), 0.026, 9)
	for z: float in [-0.75, 0.75]:
		for x: float in [0.45, 1.05]:
			k.home().tube(PackedVector3Array([Vector3(x, 0, z), Vector3(0.75, 1.05, z)]), 0.022, 8)
	for z: float in [-0.35, 0.35]:
		k.paint(Look.STEEL, Kit.STEEL)
		for o: float in [-0.10, 0.10]:
			k.home().tube(PackedVector3Array([Vector3(0.75, 1.05, z + o), Vector3(0.75, 0.30, z + o)]), 0.006, 5)
		k.move(Vector3(0.75, 0.29, z)).paint(Look.WOODY, Kit.WOOD).box(Vector3(0.13, 0.022, 0.26), 0.005, 1)
	k.pop()


## 모형 나무. 줄기 하나에 작은 잎 조각 수백 장을 둥글게 붙였다.
func _tree(kind: int) -> Kit:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12 + kind
	var k := Kit.new()
	k.paint(Color("6a5138"), Kit.WOOD)
	k.home().tube(Kit.smooth(PackedVector3Array([Vector3(0, -0.05, 0), Vector3(0.03, 0.45, 0.02), Vector3(-0.02, 0.95, 0)]), 4), 0.060, 8)
	for i in 6:
		var a := TAU * i / 6.0 + rng.randf()
		k.tube(PackedVector3Array([Vector3(0.0, 0.62 + i * 0.06, 0), Vector3(cos(a) * 0.38, 1.02 + i * 0.09, sin(a) * 0.38)]), 0.022, 5)
	var lobes: Array[Vector4] = []
	for i in 8:
		var a := TAU * i / 7.0
		lobes.append(Vector4(cos(a) * 0.34, 1.12 + 0.20 * sin(i * 2.1), sin(a) * 0.34, 0.36) if i < 7 else Vector4(0, 1.52, 0, 0.40))
	var tones := [[Color("6f7f3e"), Color("8a8b45"), Color("55692f")], [Color("b2772f"), Color("8d5a2b"), Color("c29038")]][kind] as Array
	for i in 620:
		var lobe := lobes[i % lobes.size()]
		var n := Vector3(rng.randfn(), rng.randfn() * 0.9 + 0.12, rng.randfn()).normalized()
		var p := Vector3(lobe.x, lobe.y, lobe.z) + n * lobe.w * rng.randf_range(0.72, 1.06)
		var tilt := (n + Vector3(rng.randfn(), rng.randfn(), rng.randfn()) * 0.45).normalized()
		var side := tilt.cross(Vector3(0.3, 1, 0.2)).normalized()
		var up := side.cross(tilt)
		var s := rng.randf_range(0.055, 0.105)
		k.home().paint((tones[rng.randi() % 3] as Color).darkened(0.38 * (1.0 - clampf((p.y - 0.75) / 0.9, 0.0, 1.0)) + rng.randf() * 0.10), Kit.FOLIAGE)
		for face: float in [1.0, -1.0]:
			var o := k.verts.size()
			k._vert(p - side * s, tilt * face)
			k._vert(p + up * s * 0.62, tilt * face)
			k._vert(p + side * s, tilt * face)
			k._vert(p - up * s * 0.62, tilt * face)
			k._quad(o, o + 1, o + 2, o + 3)
	return k
