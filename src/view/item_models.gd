extends RefCounted
## 물건 다섯 종의 모형. 한 칸이 1이고 y=0이 벨트 윗면이다. +x가 흐르는 쪽이다.
## fine=false는 벨트 위에 수백 개 까는 가벼운 것, true는 책상에서 가까이 보는 것.

const Kit := preload("res://src/view/mesh_kit.gd")
const Look := preload("res://src/view/look.gd")
const Sim := preload("res://src/sim/factory_sim.gd")

## 책상 깔판의 그림자가 눕는 방향. 공장에서는 진짜 빛이 그림자를 만든다.
const SHADOW_LEAN := Vector2(0.72, 0.58)
## 줄 선 물건 사이가 0.5칸이라 폭이 이보다 크면 겹친다.
const GROW := 0.985

static var _cache: Dictionary = {}
static var _shadows: Dictionary = {}


static func mesh(kind: int, fine: bool = false) -> ArrayMesh:
	var key := kind * 2 + int(fine)
	if not _cache.has(key):
		_cache[key] = Kit.stored("item%d" % key, "res://src/view/item_models.gd", func() -> Array: return [_shape(kind, fine)])[0].build(Look.fresh())
	return _cache[key]


static func triangles(kind: int, fine: bool = false) -> int:
	return _shape(kind, fine).triangles()


static func shadow_mesh(kind: int) -> ArrayMesh:
	if not _shadows.has(kind):
		var kit := Kit.new()
		kit.slab(shadow_outline(kind), 0.0, 0.0)
		_shadows[kind] = kit.build(Look.shadow())
	return _shadows[kind]


## 바닥에 눕힌 그림자의 바깥선. spin은 물건을 세로축으로 돌린 각도(라디안).
static func shadow_outline(kind: int, spin: float = 0.0) -> PackedVector2Array:
	var turn := Basis(Vector3.UP, spin)
	var points := PackedVector2Array()
	for v: Vector3 in mesh(kind).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		var p := turn * v
		points.append(Vector2(p.x, p.z) + SHADOW_LEAN * maxf(p.y, 0.0))
	var hull := Geometry2D.convex_hull(points)
	hull.resize(hull.size() - 1)
	return hull


static func _shape(kind: int, fine: bool) -> Kit:
	var k := Kit.new()
	match kind:
		Sim.Kind.PELLET:
			_pellet(k, fine)
		Sim.Kind.WIRE:
			_wire(k, fine)
		Sim.Kind.CASE:
			_case(k, fine)
		Sim.Kind.SPEAKER:
			_speaker(k, fine)
		Sim.Kind.PHONE:
			_phone(k, fine)
	for i in k.verts.size():
		k.verts[i] *= GROW
	return k


## 알갱이 봉지. 입을 말아 접은 누런 자루에 흰 알갱이가 소복하다.
static func _pellet(k: Kit, fine: bool) -> void:
	var sack := Look.CARD.lightened(0.10)
	k.move(Vector3(0, 0.068, 0)).paint(sack, Kit.PAPER).box(Vector3(0.485, 0.145, 0.455), 0.062, 4 if fine else 3)
	var lip := PackedVector3Array()
	var edge := Kit.rounded_rect(0.425, 0.395, 0.12, 5 if fine else 4)
	for i in edge.size() + 1:
		var p := edge[i % edge.size()]
		lip.append(Vector3(p.x, 0.006 * sin(i * 2.1), p.y))
	k.move(Vector3(0, 0.148, 0)).paint(sack.lightened(0.12), Kit.PAPER).tube(lip, 0.031, 8 if fine else 6, false)
	k.move(Vector3(0, 0.150, 0)).paint(Look.PELLET.darkened(0.35), Kit.PLASTIC).slab(Kit.rounded_rect(0.40, 0.37, 0.11, 4), 0.0, 0.0)
	# 자루에 찍은 띠
	k.move(Vector3(0, 0.066, 0)).paint(Look.MINT_DEEP, Kit.PAPER).box(Vector3(0.4875, 0.045, 0.4575), 0.0)
	k.home()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var r := 0.022 if fine else 0.029
	var step := r * 1.75
	var n := int(0.20 / step) + 1
	for row in range(-n, n + 1):
		for col in range(-n, n + 1):
			var p := Vector2(col + 0.5 * (row & 1), row * 0.88) * step
			if absf(p.x) > 0.185 or absf(p.y) > 0.168 or p.length() > 0.222:
				continue
			p += Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * r * 0.25
			var heap := 0.055 * (1.0 - p.length_squared() / 0.05)
			k.paint(Look.PELLET.darkened(rng.randf_range(0.0, 0.10)), Kit.PLASTIC)
			k.bead(Vector3(p.x, 0.152 + heap + rng.randf_range(0, 0.010), p.y), r)


## 구리선 뭉치. 동그랗게 감아 종이띠로 세 군데 묶었다.
static func _wire(k: Kit, fine: bool) -> void:
	var sides := 8 if fine else 6
	var steps := 40 if fine else 26
	# 어두운 벨트 위라 쇠처럼 어둡게 비치지 않게 칠 입힌 구리선으로 한다
	var bright := Color("ef9257")
	for layer in 4:
		var shade := 0.10 * (layer % 2)
		k.move(Vector3(0, 0.033 + layer * 0.040, 0), Vector3(0, layer * 17.0, 0))
		k.paint(bright.darkened(shade), Kit.PLASTIC)
		k.ring(0.212 + 0.005 * (layer % 2), 0.027, sides, steps)
		k.ring(0.166, 0.026, sides, steps)
		k.paint(bright.darkened(0.14), Kit.PLASTIC)
		k.ring(0.122, 0.026, sides, steps - 4)
	for i in 3:
		var a := 90.0 + i * 120.0
		k.move(Vector3(cos(deg_to_rad(a)) * 0.167, 0.094, -sin(deg_to_rad(a)) * 0.167), Vector3(0, a, 0))
		k.paint(Look.IVORY_LIGHT, Kit.PAPER).box(Vector3(0.166, 0.196, 0.078), 0.024, 2)
	k.home().paint(bright, Kit.PLASTIC)
	k.tube(Kit.smooth(PackedVector3Array([Vector3(0.2, 0.17, 0.05), Vector3(0.235, 0.15, 0.12), Vector3(0.225, 0.07, 0.19), Vector3(0.18, 0.02, 0.235)]), 3), 0.011, 5)


## 인터폰 껍데기의 바깥 틀. 케이스와 완제품이 같은 틀을 쓴다.
static func _shell(k: Kit, fine: bool) -> void:
	k.move(Vector3(0, 0.05, 0)).paint(Look.IVORY, Kit.PLASTIC).box(Vector3(0.485, 0.10, 0.475), 0.036, 4 if fine else 2)
	k.move(Vector3(0, 0.030, 0)).paint(Look.IVORY_DARK, Kit.PLASTIC).box(Vector3(0.489, 0.010, 0.479), 0.0)


## 빈 케이스. 뚜껑 없는 얕은 껍데기라 안쪽 바닥과 스피커 자리 구멍이 보인다.
static func _case(k: Kit, fine: bool) -> void:
	var segs := 3 if fine else 2
	k.move(Vector3(0, 0.02, 0)).paint(Look.IVORY_DARK, Kit.PLASTIC).box(Vector3(0.475, 0.04, 0.465), 0.015, 1)
	k.move(Vector3(0, 0.0405, 0)).paint(Look.TAN.darkened(0.25), Kit.PLASTIC).slab(Kit.rounded_rect(0.455, 0.44, 0.02, 2), 0.0, 0.001)
	for x: float in [-1.0, 1.0]:
		k.move(Vector3(x * 0.2215, 0.07, 0)).paint(Look.IVORY, Kit.PLASTIC).box(Vector3(0.036, 0.12, 0.475), 0.015, segs)
	for z: float in [-1.0, 1.0]:
		k.move(Vector3(0, 0.07, z * 0.2165)).paint(Look.IVORY, Kit.PLASTIC).box(Vector3(0.465, 0.12, 0.036), 0.015, segs)
	# 스피커가 들어갈 둥근 자리와 수화기 쪽 칸막이
	k.move(Vector3(0.075, 0.042, 0)).paint(Look.CHAR, Kit.PLASTIC).slab(Kit.circle(0.098, 28 if fine else 20), 0.0, 0.002)
	k.move(Vector3(0.075, 0.046, 0)).paint(Look.IVORY, Kit.PLASTIC).ring(0.104, 0.012, 6, 28 if fine else 20)
	k.move(Vector3(-0.085, 0.06, 0)).paint(Look.IVORY, Kit.PLASTIC).box(Vector3(0.020, 0.07, 0.40), 0.006, 1)
	for z: float in [-0.12, 0.0, 0.12]:
		k.move(Vector3(-0.15, 0.052, z)).box(Vector3(0.11, 0.03, 0.012), 0.004, 1)
	for x: float in [-0.180, 0.186]:
		for z: float in [-0.180, 0.180]:
			k.move(Vector3(x, 0.04, z)).paint(Look.IVORY, Kit.PLASTIC).rod(0.017, 0.055, 0.005, 10)
			k.move(Vector3(x, 0.0955, z)).paint(Look.CHAR, Kit.PLASTIC).slab(Kit.circle(0.007, 8), 0.0, 0.0006)


## 스피커. 둥근 쇠테, 누런 종이 고깔, 가운데 봉긋한 검은 뚜껑. 어두운 벨트 위라 테와 고깔을 밝게 둔다.
static func _speaker(k: Kit, fine: bool) -> void:
	var sides := 40 if fine else 28
	k.move(Vector3.ZERO).paint(Look.STEEL_DARK, Kit.CAST).lathe([
		Vector2(0, 0), Vector2(0.10, 0), Vector2(0.11, 0.015), Vector2(0.11, 0.055), Vector2(0.185, 0.10),
	], sides)
	k.paint(Look.STEEL.lightened(0.30), Kit.PLASTIC).lathe([
		Vector2(0.185, 0.095), Vector2(0.236, 0.10), Vector2(0.2425, 0.115), Vector2(0.236, 0.135), Vector2(0.202, 0.137),
	], sides)
	k.paint(Look.CHAR.darkened(0.1), Kit.RUBBER).lathe([
		Vector2(0.204, 0.134), Vector2(0.197, 0.146), Vector2(0.186, 0.148), Vector2(0.174, 0.134),
	], sides, 65.0)
	k.paint(Color("c9ab78"), Kit.PAPER).lathe([
		Vector2(0.176, 0.135), Vector2(0.13, 0.106), Vector2(0.075, 0.072),
	], sides, 65.0)
	k.paint(Look.BLACK, Kit.PLASTIC).lathe([
		Vector2(0.075, 0.076), Vector2(0.066, 0.108), Vector2(0.04, 0.126), Vector2(0, 0.132),
	], sides, 65.0)
	for x: float in [-0.05, 0.05]:
		k.move(Vector3(x, 0.112, 0.222)).paint(Look.COPPER, Kit.COPPER).box(Vector3(0.05, 0.03, 0.05), 0.006, 1)
	for i in 4:
		var a := PI * 0.25 + PI * 0.5 * i
		k.move(Vector3(cos(a) * 0.219, 0.134, sin(a) * 0.219)).paint(Look.CHAR, Kit.CAST).rod(0.011, 0.007, 0.002, 8)


## 90년대 아파트 인터폰. 왼쪽 수화기, 오른쪽 위 스피커 구멍, 오른쪽 아래 문 열림 단추, 꼬인 줄.
static func _phone(k: Kit, fine: bool) -> void:
	_shell(k, fine)
	var segs := 4 if fine else 2
	const HX := -0.128
	k.move(Vector3(HX, 0.0985, -0.005)).paint(Look.TAN.darkened(0.45), Kit.PLASTIC).slab(Kit.rounded_rect(0.190, 0.440, 0.03, 3), 0.0, 0.004)
	# 수화기: 양 끝이 도톰하고 가운데가 가는 손잡이
	var hand := Look.IVORY_LIGHT
	for z: float in [-0.152, 0.148]:
		k.move(Vector3(HX, 0.142, z)).paint(hand, Kit.PLASTIC).box(Vector3(0.158, 0.092, 0.126), 0.036, segs)
	k.move(Vector3(HX, 0.166, -0.002)).paint(hand, Kit.PLASTIC).box(Vector3(0.098, 0.060, 0.26), 0.027, segs)
	# 스피커 구멍
	var holes := 5 if fine else 4
	var gap := 0.145 / holes
	k.move(Vector3(0.112, 0.0995, -0.115)).paint(Look.IVORY_DARK.darkened(0.15), Kit.PLASTIC).slab(Kit.rounded_rect(0.182, 0.172, 0.02, 3), 0.0, 0.003)
	for r in holes:
		for c in holes:
			var p := Vector3(0.112 + (c - (holes - 1) * 0.5) * gap, 0.1025, -0.115 + (r - (holes - 1) * 0.5) * gap)
			k.move(p).paint(Look.BLACK, Kit.PLASTIC).slab(Kit.circle(0.0095 if fine else 0.0125, 12 if fine else 7), 0.0, 0.0008)
	# 큰 문 열림 단추와 작은 호출 단추
	k.move(Vector3(0.112, 0.108, 0.058)).paint(Look.SLATE.darkened(0.2), Kit.PLASTIC).box(Vector3(0.155, 0.034, 0.076), 0.012, segs)
	k.move(Vector3(0.112, 0.105, 0.152)).paint(Look.OCHRE, Kit.PLASTIC).box(Vector3(0.092, 0.026, 0.054), 0.010, segs)
	# 꼬인 줄: 수화기 아래에서 본체 옆으로 늘어진다
	var points := PackedVector3Array()
	var steps := 90 if fine else 40
	for i in steps + 1:
		var t := float(i) / steps
		var line := Vector3(lerpf(HX, 0.045, t), 0.115 - 0.02 * sin(t * PI), 0.210 + 0.028 * sin(t * PI))
		var a := t * TAU * (13.0 if fine else 8.0)
		points.append(line + Vector3(0, cos(a), sin(a)) * 0.013)
	k.home().paint(Look.IVORY_DARK.darkened(0.25), Kit.PLASTIC).tube(points, 0.0065 if fine else 0.008, 6 if fine else 4)
	if fine:
		# 이음매, 나사, 통화등 자리(꺼진 유리), 상표 자리
		k.move(Vector3(0.112, 0.101, -0.0125)).paint(Look.TAN, Kit.PLASTIC).slab(Kit.rounded_rect(0.09, 0.016, 0.004, 2), 0.0, 0.0015)
		k.move(Vector3(0.192, 0.101, -0.0125)).paint(Look.BLACK, Kit.GLASS).rod(0.010, 0.006, 0.002, 12)
		for z: float in [-0.215, 0.215]:
			k.move(Vector3(0.212, 0.099, z)).paint(Look.STEEL, Kit.STEEL).rod(0.009, 0.003, 0.001, 10)
		for z: float in [-0.152, 0.148]:
			k.move(Vector3(HX, 0.1875, z)).paint(hand.darkened(0.12), Kit.PLASTIC).slab(Kit.rounded_rect(0.07, 0.055, 0.018, 3), 0.0, 0.0012)
