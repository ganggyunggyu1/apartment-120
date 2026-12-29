extends RefCounted
## 공장 둘레를 채우는 것들. 1994년 지하 공장의 세간. 짓는 칸(0~20 × 0~12)에는 아무것도 두지 않는다.

const Kit := preload("res://src/view/mesh_kit.gd")
const Look := preload("res://src/view/look.gd")
const Shell := preload("res://src/view/shell.gd")
const Tower := preload("res://src/view/tower.gd")

const BRICK := Color("a6452f")
const Z := Shell.Z0

const SHELF_X := 3.32
const SHELF_Y := 1.42
const LAMPS := [Vector3(-0.9, 2.62, Z), Vector3(4.55, 2.62, Z), Vector3(9.15, 2.62, Z), Vector3(14.7, 2.62, Z), Vector3(18.9, 2.62, Z)]
const KETTLE := Vector3(11.1, 1.02, Z + 0.62)
## 사무실 창의 가운데(반장이 비친다). 창 그림은 life.gd가 붙인다
const OFFICE := Vector3(13.10, 1.50, Z + 0.02)
const OFFICE_SIZE := Vector2(1.36, 0.90)
const VENTS := [Vector3(6.95, 2.52, Z + 0.10), Vector3(16.55, 2.52, Z + 0.10)]


## 뒷벽, 왼쪽, 앞쪽, 오른쪽, 뒷벽의 높은 것(관과 표지. 벨트에 그림자를 떨어뜨리지 않게 따로 둔다) 차례
static func kits() -> Array:
	var out := [Kit.new(), Kit.new(), Kit.new(), Kit.new(), Kit.new()]
	back_wall(out[0])
	high_wall(out[4])
	left_side(out[1])
	front_side(out[2])
	right_side(out[3])
	return out


# ---------------------------------------------------------------- 뒷벽

static func back_wall(k: Kit) -> void:
	_storage(k)
	_lockers(k, 5.28)
	_bench(k, 8.15)
	_panel(k, 10.05)
	_stove(k)
	_bins(k, 15.55)
	_shipping_desk(k, 18.70)
	for at: Vector3 in VENTS:
		k.move(at).paint(Look.STEEL_DARK, Kit.PAINT).box(Vector3(0.66, 0.66, 0.14), 0.02, 2)
		k.move(at + Vector3(0, 0, 0.072), Vector3(90, 0, 0)).paint(Look.CHAR, Kit.CAST).pipe(0.29, 0.255, 0.03, 32)
		k.move(at + Vector3(0, 0, 0.068), Vector3(90, 0, 0)).paint(Look.BLACK, Kit.RUBBER).slab(Kit.circle(0.258, 28), 0.0, 0.004)
	# 소화전
	k.push(Vector3(-1.85, 0, Z))
	k.move(Vector3(0, 0.95, 0.10)).paint(BRICK, Kit.PAINT).box(Vector3(0.78, 1.10, 0.20), 0.02, 2)
	k.move(Vector3(0, 0.86, 0.205)).paint(BRICK.lightened(0.05), Kit.PAINT).box(Vector3(0.66, 0.80, 0.012), 0.006, 1)
	k.move(Vector3(0, 1.36, 0.212)).paint(Look.IVORY_LIGHT, Kit.PAINT).text("소화전", 0.14, 0.004)
	k.move(Vector3(0.25, 0.86, 0.216)).paint(Look.STEEL, Kit.CHROME).box(Vector3(0.03, 0.13, 0.02), 0.006, 1)
	k.pop()
	for i in 2:
		_extinguisher(k, Vector3(-1.10 + i * 0.27, 0, Z + 0.22))


static func high_wall(k: Kit) -> void:
	_signs(k)
	_phone_clock(k)
	_wall_pipes(k)
	_tubes(k)
	for at: Vector3 in LAMPS:
		gooseneck(k, at)
	# 사무실 창틀
	k.push(OFFICE)
	k.paint(Look.IVORY.darkened(0.15), Kit.PAINT)
	for y: float in [-0.5, 0.5]:
		k.move(Vector3(0, y * (OFFICE_SIZE.y + 0.07), 0.03)).box(Vector3(OFFICE_SIZE.x + 0.14, 0.07, 0.07), 0.008, 1)
	for x: float in [-0.5, 0.0, 0.5]:
		k.move(Vector3(x * (OFFICE_SIZE.x + 0.07), 0, 0.03)).box(Vector3(0.07 if x != 0.0 else 0.04, OFFICE_SIZE.y, 0.07 if x != 0.0 else 0.05), 0.008, 1)
	k.move(Vector3(0, OFFICE_SIZE.y * 0.5 + 0.155, 0.02)).paint(Look.IVORY_LIGHT, Kit.PAINT).box(Vector3(0.74, 0.17, 0.02), 0.004, 1)
	k.move(Vector3(0, OFFICE_SIZE.y * 0.5 + 0.153, 0.032)).paint(Look.CHAR, Kit.PAINT).text("사무실", 0.11, 0.004)
	k.pop()


## 천장판 잘린 턱에 달린 형광등 여덟. 불빛은 room.gd가 하나씩 켜고 끈다
static func tube_at(i: int) -> Vector3:
	return Vector3(1.45 + i * 2.45, Shell.WALL + 0.10, Z + 0.47)


static func _tubes(k: Kit) -> void:
	for i in 8:
		var at := tube_at(i)
		k.move(at + Vector3(0, 0.055, -0.01)).paint(Look.IVORY_LIGHT.darkened(0.2), Kit.PAINT).box(Vector3(1.50, 0.05, 0.13), 0.010, 1)
		for s: float in [-0.71, 0.71]:
			k.move(at + Vector3(s, 0.005, 0)).paint(Look.CHAR, Kit.PLASTIC).box(Vector3(0.05, 0.075, 0.075), 0.010, 1)


## 물건 보관 선반(여섯 칸). 칸 자리는 room.gd가 쓴다.
static func _storage(k: Kit) -> void:
	const X := SHELF_X
	for x: float in [X - 1.43, X - 0.477, X + 0.477, X + 1.43]:
		for z: float in [0.06, 0.60]:
			k.move(Vector3(x, 1.22, Z + z)).paint(Look.SLATE, Kit.PAINT).box(Vector3(0.05, 2.44, 0.05), 0.006, 1)
			k.move(Vector3(x, 0.015, Z + z)).box(Vector3(0.12, 0.03, 0.12), 0.006, 1)
	for y: float in [0.34, SHELF_Y - 0.02, SHELF_Y + 0.75, 2.42]:
		k.move(Vector3(X, y, Z + 0.33)).paint(Look.IVORY, Kit.PAINT).box(Vector3(2.94, 0.045, 0.60), 0.010, 1)
		k.move(Vector3(X, y - 0.01, Z + 0.635)).paint(Look.SLATE, Kit.PAINT).box(Vector3(2.94, 0.075, 0.018), 0.006, 1)
	for i in 6:
		k.move(Vector3(X - 0.953 + (i % 3) * 0.953, SHELF_Y - 0.03 + (0.77 if i < 3 else 0.0), Z + 0.646)).paint(Look.PAPER, Kit.PAPER).box(Vector3(0.18, 0.055, 0.004), 0.0)
	# 아래 칸: 공구 상자와 상자
	var rng := RandomNumberGenerator.new()
	rng.seed = 8
	var x := X - 1.32
	while x < X + 1.1:
		var w := rng.randf_range(0.28, 0.46)
		var h := rng.randf_range(0.28, 0.62)
		carton(k, Vector3(x + w * 0.5, 0.365, Z + 0.33), Vector3(w, h, 0.42), rng.randf_range(-4, 4))
		x += w + 0.05
	k.move(Vector3(X + 1.18, 0.47, Z + 0.33)).paint(Look.MINT_DEEP, Kit.PAINT).box(Vector3(0.34, 0.20, 0.30), 0.02, 2)
	for i in 3:
		carton(k, Vector3(X - 0.9 + i * 0.86, 2.445, Z + 0.33), Vector3(0.60 - 0.1 * i, 0.26 + 0.07 * (i % 2), 0.44), 3.0 - i * 4)


static func carton(k: Kit, foot: Vector3, size: Vector3, yaw: float) -> void:
	k.push(foot, Vector3(0, yaw, 0))
	k.move(Vector3(0, size.y * 0.5, 0)).paint(Look.CARD, Kit.PAPER).box(size, 0.012, 1)
	k.move(Vector3(0, size.y + 0.001, 0)).paint(Look.PAPER, Kit.PAPER).box(Vector3(size.x + 0.002, 0.003, 0.065), 0.0)
	k.move(Vector3(0, size.y * 0.86, size.z * 0.5 + 0.0012)).box(Vector3(0.065, size.y * 0.28, 0.002), 0.0)
	k.move(Vector3(-size.x * 0.20, size.y * 0.40, size.z * 0.5 + 0.0012)).paint(Look.CHAR, Kit.PAPER).box(Vector3(size.x * 0.30, size.y * 0.16, 0.002), 0.0)
	k.pop()


static func _lockers(k: Kit, x: float) -> void:
	for i in 3:
		var cx := x + (i - 1) * 0.40
		k.move(Vector3(cx, 0.98, Z + 0.24)).paint(Look.MINT, Kit.PAINT).box(Vector3(0.39, 1.84, 0.44), 0.012, 1)
		k.move(Vector3(cx, 0.98, Z + 0.463)).paint(Look.MINT.darkened(0.05), Kit.PAINT).box(Vector3(0.35, 1.76, 0.010), 0.004, 1)
		for j in 4:
			k.move(Vector3(cx, 1.66 - j * 0.04, Z + 0.470)).paint(Look.CHAR, Kit.PAINT).box(Vector3(0.18, 0.012, 0.006), 0.0)
		k.move(Vector3(cx + 0.12, 1.02, Z + 0.480)).paint(Look.STEEL, Kit.CHROME).box(Vector3(0.025, 0.12, 0.022), 0.006, 1)
		k.move(Vector3(cx, 1.40, Z + 0.470)).paint(Look.PAPER, Kit.PAPER).box(Vector3(0.14, 0.055, 0.003), 0.0)
	# 위에 얹은 안전모와 상자
	for i in 2:
		k.move(Vector3(x - 0.34 + i * 0.36, 1.90, Z + 0.24)).paint([Look.OCHRE, Look.IVORY_LIGHT][i], Kit.PLASTIC).lathe([
			Vector2(0, 0.002), Vector2(0.165, 0.0), Vector2(0.17, 0.012), Vector2(0.135, 0.022), Vector2(0.128, 0.07), Vector2(0.09, 0.125), Vector2(0, 0.145)], 24, 40.0)
	carton(k, Vector3(x + 0.42, 1.90, Z + 0.24), Vector3(0.32, 0.20, 0.34), 6)


static func _bench(k: Kit, x: float) -> void:
	k.push(Vector3(x, 0, Z + 0.40))
	for sx: float in [-0.98, 0.98]:
		for sz: float in [-0.28, 0.28]:
			k.move(Vector3(sx, 0.40, sz)).paint(Look.SLATE, Kit.PAINT).box(Vector3(0.07, 0.80, 0.07), 0.008, 1)
	k.move(Vector3(0, 0.83, 0)).paint(Look.WOODY, Kit.WOOD).box(Vector3(2.20, 0.075, 0.72), 0.012, 1)
	k.move(Vector3(0, 0.24, 0)).paint(Look.SLATE, Kit.PAINT).box(Vector3(2.0, 0.03, 0.58), 0.006, 1)
	for i in 3:
		k.move(Vector3(0.62, 0.72 - i * 0.16, 0.02)).paint(Look.MINT_DEEP, Kit.PAINT).box(Vector3(0.56, 0.145, 0.60), 0.010, 1)
		k.move(Vector3(0.62, 0.72 - i * 0.16, 0.335)).paint(Look.STEEL, Kit.CHROME).box(Vector3(0.18, 0.022, 0.03), 0.008, 1)
	# 바이스
	k.move(Vector3(-0.78, 0.92, 0.20)).paint(Look.STEEL_DARK, Kit.CAST).box(Vector3(0.14, 0.13, 0.20), 0.020, 2)
	k.move(Vector3(-0.78, 1.0, 0.13)).box(Vector3(0.22, 0.09, 0.05), 0.010, 1)
	k.move(Vector3(-0.78, 1.0, 0.27)).box(Vector3(0.22, 0.09, 0.05), 0.010, 1)
	k.move(Vector3(-0.78, 0.94, 0.28), Vector3(90, 0, 0)).paint(Look.STEEL, Kit.CHROME).rod(0.018, 0.16, 0.003, 10)
	k.move(Vector3(-0.78, 0.94, 0.42)).box(Vector3(0.016, 0.20, 0.016), 0.006, 1)
	# 뜯어 놓은 인터폰, 인두, 부품 통, 전기스탠드
	k.push(Vector3(-0.15, 0.868, 0.14), Vector3(0, 18, 0))
	k.merge(preload("res://src/view/item_models.gd")._shape(4, true))
	k.pop()
	k.push(Vector3(0.38, 0.868, 0.10), Vector3(0, -30, 0))
	k.merge(preload("res://src/view/item_models.gd")._shape(3, true))
	k.pop()
	for i in 4:
		k.move(Vector3(0.62 + (i % 2) * 0.17, 0.90, -0.14 + (i / 2) * 0.16)).paint([Look.OCHRE, Look.MINT, Look.TAN, Look.SLATE][i], Kit.PLASTIC).pipe(0.070, 0.062, 0.075, 16)
	k.move(Vector3(0.95, 0.868, -0.16)).paint(Look.CHAR, Kit.CAST).rod(0.10, 0.022, 0.006, 20)
	k.home().paint(Look.CHAR, Kit.PAINT).tube(PackedVector3Array([Vector3(0.95, 0.88, -0.16), Vector3(0.98, 1.24, -0.22), Vector3(0.70, 1.42, -0.05)]), 0.013, 8)
	k.move(Vector3(0.66, 1.40, -0.02), Vector3(18, 0, 24)).paint(Look.MINT_DEEP, Kit.PAINT).lathe([Vector2(0.115, -0.075), Vector2(0.105, -0.055), Vector2(0.05, 0.03), Vector2(0.025, 0.05), Vector2(0, 0.05)], 22, 40.0)
	k.move(Vector3(0.66, 1.39, -0.02), Vector3(18, 0, 24)).paint(Color("ffdca0"), Kit.GLOW).bead(Vector3(0, -0.04, 0), 0.036)
	# 연장 걸이판
	k.move(Vector3(-0.10, 1.62, -0.385)).paint(Look.WOODY.lightened(0.12), Kit.WOOD).box(Vector3(1.84, 0.86, 0.025), 0.006, 1)
	k.paint(Look.STEEL_DARK, Kit.STEEL)
	for i in 6:                 # 크기 순서로 건 렌치
		var l := 0.44 - i * 0.045
		var c := Vector3(-0.86 + i * 0.125, 1.86 - l * 0.5, -0.362)
		k.move(c).box(Vector3(0.030, l, 0.014), 0.005, 1)
		k.move(c + Vector3(0, l * 0.5, 0), Vector3(90, 0, 0)).pipe(0.042, 0.022, 0.014, 12)
		k.move(c - Vector3(0, l * 0.5, 0), Vector3(90, 0, 0)).pipe(0.036, 0.018, 0.014, 12)
	for i in 5:                 # 드라이버
		var c := Vector3(0.02 + i * 0.105, 1.80, -0.352)
		k.move(c, Vector3(180, 0, 0)).paint([Look.OCHRE, Look.MINT_DEEP, BRICK, Look.OCHRE, Look.CHAR][i], Kit.PLASTIC).rod(0.022, 0.12, 0.008, 10)
		k.move(c - Vector3(0, 0.12, 0), Vector3(180, 0, 0)).paint(Look.STEEL, Kit.CHROME).rod(0.008, 0.17, 0.002, 7)
	k.move(Vector3(0.68, 1.70, -0.355), Vector3(0, 0, 8)).paint(Look.WOODY.darkened(0.25), Kit.WOOD).box(Vector3(0.035, 0.40, 0.030), 0.010, 1)
	k.move(Vector3(0.655, 1.90, -0.355), Vector3(0, 0, 8)).paint(Look.STEEL_DARK, Kit.CAST).box(Vector3(0.20, 0.065, 0.060), 0.012, 1)
	k.move(Vector3(-0.55, 1.35, -0.355), Vector3(90, 0, 0)).paint(Look.BLACK, Kit.RUBBER).pipe(0.095, 0.070, 0.03, 20)
	k.move(Vector3(-0.30, 1.35, -0.355), Vector3(90, 0, 0)).paint(Look.OCHRE.darkened(0.2), Kit.RUBBER).pipe(0.085, 0.060, 0.03, 20)
	# 둥근 걸상
	k.move(Vector3(-0.35, 0.50, 0.66)).paint(BRICK.darkened(0.15), Kit.RUBBER).rod(0.17, 0.055, 0.02, 24)
	for i in 4:
		var a := TAU * (i + 0.5) / 4.0
		k.home().paint(Look.STEEL, Kit.CHROME).tube(PackedVector3Array([Vector3(-0.35 + cos(a) * 0.10, 0.50, 0.66 + sin(a) * 0.10), Vector3(-0.35 + cos(a) * 0.19, 0.0, 0.66 + sin(a) * 0.19)]), 0.012, 7)
	k.move(Vector3(-0.35, 0.17, 0.66)).ring(0.165, 0.009, 6, 22)
	k.pop()


## 배전반과 위로 뻗은 전선관
static func _panel(k: Kit, x: float) -> void:
	k.push(Vector3(x, 0, Z))
	k.move(Vector3(0, 1.35, 0.13)).paint(Look.IVORY, Kit.PAINT).box(Vector3(0.96, 1.30, 0.26), 0.022, 2)
	k.move(Vector3(-0.235, 1.35, 0.266)).paint(Look.IVORY.darkened(0.04), Kit.PAINT).box(Vector3(0.45, 1.22, 0.014), 0.006, 1)
	k.move(Vector3(0.235, 1.35, 0.266)).box(Vector3(0.45, 1.22, 0.014), 0.006, 1)
	for i in 3:
		k.move(Vector3(-0.32 + i * 0.17, 1.80, 0.275)).dial(0.062, -0.7 + i * 0.5)
	for i in 8:
		k.move(Vector3(0.10 + (i % 4) * 0.085, 1.80 - (i / 4) * 0.10, 0.278), Vector3(90, 0, 0)).paint([Look.MINT_DEEP, Look.OCHRE, Look.CHAR, Look.IVORY_LIGHT][(i * 3) % 4], Kit.PLASTIC).rod(0.022, 0.020, 0.006, 14)
	k.push(Vector3(-0.235, 1.22, 0.274), Vector3(90, 0, 0))
	k.paint(Look.OCHRE, Kit.PAINT).slab(PackedVector2Array([Vector2(-0.12, 0.09), Vector2(0.12, 0.09), Vector2(0.0, -0.12)]), 0.0, 0.004)
	k.pop()
	k.move(Vector3(-0.235, 1.19, 0.280)).paint(Look.BLACK, Kit.PAINT).box(Vector3(0.018, 0.09, 0.003), 0.0)
	k.move(Vector3(-0.235, 0.99, 0.276)).text("고압 주의", 0.075, 0.003)
	k.move(Vector3(0.40, 1.30, 0.285)).paint(Look.STEEL_DARK, Kit.CAST).box(Vector3(0.05, 0.22, 0.03), 0.010, 1)
	k.paint(Look.STEEL, Kit.STEEL)
	for i in 5:
		k.home().tube(PackedVector3Array([Vector3(-0.34 + i * 0.17, 1.98, 0.10), Vector3(-0.34 + i * 0.17, 3.0, 0.10)]), 0.026, 9, false)
		k.home().tube(PackedVector3Array([Vector3(-0.34 + i * 0.17, 0.0, 0.10), Vector3(-0.34 + i * 0.17, 0.72, 0.10)]), 0.026, 9, false)
	k.move(Vector3(0, 2.30, 0.10)).box(Vector3(0.86, 0.035, 0.09), 0.006, 1)
	k.pop()


## 석유난로 위 주전자
static func _stove(k: Kit) -> void:
	var x := KETTLE.x
	var z := KETTLE.z
	k.move(Vector3(x, 0, z)).paint(Look.CHAR, Kit.CAST).rod(0.30, 0.05, 0.015, 28)
	k.paint(Look.MINT_DEEP, Kit.PAINT).lathe([Vector2(0.24, 0.05), Vector2(0.25, 0.08), Vector2(0.25, 0.26), Vector2(0.20, 0.30)], 28)
	k.paint(Color("ff8a3a").darkened(0.1), Kit.GLOW).lathe([Vector2(0.145, 0.30), Vector2(0.145, 0.62)], 22)
	k.paint(Look.STEEL_DARK, Kit.STEEL)
	for i in 14:
		var a := TAU * i / 14.0
		k.move(Vector3(x + cos(a) * 0.20, 0.29, z + sin(a) * 0.20)).rod(0.008, 0.36, 0.001, 6)
	for y: float in [0.40, 0.52]:
		k.move(Vector3(x, y, z)).ring(0.202, 0.008, 5, 26)
	k.move(Vector3(x, 0.64, z)).paint(Look.CHAR, Kit.CAST).rod(0.23, 0.04, 0.010, 28)
	# 노란 양은 주전자
	k.move(Vector3(x, 0.68, z)).paint(Color("d9b45a"), Kit.STEEL).lathe([Vector2(0, 0), Vector2(0.155, 0), Vector2(0.185, 0.05), Vector2(0.175, 0.13), Vector2(0.12, 0.19), Vector2(0.10, 0.195), Vector2(0.09, 0.215), Vector2(0.02, 0.235), Vector2(0.02, 0.26), Vector2(0, 0.262)], 28, 45.0)
	k.home().tube(PackedVector3Array([Vector3(x + 0.15, 0.74, z), Vector3(x + 0.24, 0.80, z), Vector3(x + 0.27, 0.89, z)]), 0.022, 9)
	k.tube(Kit.smooth(PackedVector3Array([Vector3(x - 0.13, 0.86, z), Vector3(x - 0.10, 1.00, z), Vector3(x + 0.10, 1.00, z), Vector3(x + 0.13, 0.86, z)]), 5), 0.010, 7)


static func _signs(k: Kit) -> void:
	# 안전제일: 가운데 녹십자. 배관보다 앞에 걸어 잘리지 않는다
	k.paint(Look.STEEL_DARK, Kit.STEEL)
	for x: float in [10.35, 12.05]:
		k.move(Vector3(x, 2.88, Z + 0.33)).box(Vector3(0.035, 0.035, 0.66), 0.004, 1)
		k.move(Vector3(x, 2.80, Z + 0.655)).box(Vector3(0.035, 0.16, 0.012), 0.0)
	k.push(Vector3(11.20, 2.54, Z + 0.67))
	k.paint(Look.IVORY_LIGHT, Kit.PAINT).box(Vector3(2.20, 0.46, 0.03), 0.008, 1)
	k.move(Vector3(-0.80, 0, 0.017)).paint(Look.MINT_DEEP, Kit.PAINT).box(Vector3(0.30, 0.10, 0.006), 0.0)
	k.move(Vector3(-0.80, 0, 0.017)).box(Vector3(0.10, 0.30, 0.006), 0.0)
	k.move(Vector3(0.26, -0.005, 0.017)).text("안전제일", 0.29, 0.005)
	k.pop()
	k.push(Vector3(16.64, 2.03, Z + 0.02))
	k.paint(Look.MINT_DEEP, Kit.PAINT).box(Vector3(0.95, 0.26, 0.02), 0.006, 1)
	k.move(Vector3(0, 0, 0.012)).paint(Look.IVORY_LIGHT, Kit.PAINT).text("정리 정돈", 0.16, 0.004)
	k.pop()
	# 벽보 석 장과 달력
	k.push(Vector3(9.27, 1.72, Z + 0.008))
	k.paint(Look.PAPER, Kit.PAPER).box(Vector3(0.46, 0.64, 0.006), 0.0)
	k.move(Vector3(0, 0.20, 0.004)).paint(BRICK, Kit.PAPER).text("금 연", 0.15, 0.002)
	k.move(Vector3(0, -0.08, 0.003), Vector3(90, 0, 0)).pipe(0.13, 0.105, 0.003, 28)
	k.move(Vector3(0, -0.08, 0.005), Vector3(0, 0, 45)).box(Vector3(0.026, 0.24, 0.003), 0.0)
	k.move(Vector3(0, -0.08, 0.004)).paint(Look.CHAR, Kit.PAPER).box(Vector3(0.16, 0.026, 0.002), 0.0)
	k.pop()


static func _phone_clock(k: Kit) -> void:
	# 11시 7분에 멈춘 시계
	var c := Vector3(15.72, 2.36, Z)
	k.move(c, Vector3(90, 0, 0)).paint(Look.CHAR, Kit.PLASTIC).rod(0.28, 0.075, 0.02, 36)
	k.move(c + Vector3(0, 0, 0.074), Vector3(90, 0, 0)).paint(Look.IVORY_LIGHT, Kit.PAPER).rod(0.245, 0.006, 0.001, 36)
	for i in 12:
		var a := TAU * i / 12.0
		k.move(c + Vector3(sin(a) * 0.205, cos(a) * 0.205, 0.081), Vector3(0, 0, -rad_to_deg(a))).paint(Look.CHAR, Kit.PAPER).box(Vector3(0.016 if i % 3 else 0.026, 0.045, 0.004), 0.0)
	k.move(c + Vector3(-0.052, 0.094, 0.085), Vector3(0, 0, 27)).box(Vector3(0.026, 0.15, 0.005), 0.0)
	k.move(c + Vector3(0.066, 0.074, 0.089), Vector3(0, 0, -42)).box(Vector3(0.017, 0.21, 0.005), 0.0)
	# 벽걸이 전화
	k.push(Vector3(14.05, 1.38, Z), Vector3.ZERO, Vector3.ONE * 0.72)
	k.move(Vector3(0, 0, 0.07)).paint(Look.IVORY, Kit.PLASTIC).box(Vector3(0.62, 0.86, 0.14), 0.05, 3)
	k.move(Vector3(-0.15, 0, 0.19)).paint(Look.IVORY_LIGHT, Kit.PLASTIC).box(Vector3(0.13, 0.62, 0.09), 0.04, 3)
	for y: float in [-0.27, 0.27]:
		k.move(Vector3(-0.15, y, 0.18)).box(Vector3(0.21, 0.20, 0.13), 0.05, 3)
	for r in 4:
		for q in 3:
			k.move(Vector3(0.05 + q * 0.075, 0.13 - r * 0.085, 0.145)).paint(Look.STEEL_DARK, Kit.PLASTIC).box(Vector3(0.05, 0.055, 0.03), 0.01, 1)
	var cord := PackedVector3Array()
	for i in 90:
		var t := i / 89.0
		cord.append(Vector3(lerpf(-0.15, 0.19, t), -0.39 - 0.42 * sin(t * PI), 0.12) + Vector3(0, cos(t * TAU * 15.0), sin(t * TAU * 15.0)) * 0.024)
	k.home().paint(Look.TAN.darkened(0.2), Kit.RUBBER).tube(cord, 0.012, 5)
	k.pop()
	# 달력
	k.move(Vector3(14.72, 1.48, Z + 0.008)).paint(Look.IVORY_LIGHT, Kit.PAPER).box(Vector3(0.36, 0.52, 0.006), 0.0)
	k.move(Vector3(14.72, 1.62, Z + 0.012)).paint(Look.SLATE, Kit.PAPER).box(Vector3(0.32, 0.20, 0.002), 0.0)
	for r in 4:
		for q in 7:
			k.move(Vector3(14.72 - 0.135 + q * 0.045, 1.46 - r * 0.05, Z + 0.012)).paint(BRICK if q == 0 else Look.CHAR, Kit.PAPER).box(Vector3(0.018, 0.022, 0.002), 0.0)


## 색색의 부품 상자를 꽂은 선반
static func _bins(k: Kit, x: float) -> void:
	k.push(Vector3(x, 0, Z + 0.32))
	for sx: float in [-0.88, 0.88]:
		k.move(Vector3(sx, 0.95, 0)).paint(Look.STEEL_DARK, Kit.PAINT).box(Vector3(0.04, 1.90, 0.52), 0.006, 1)
	for r in 5:
		var y := 0.12 + r * 0.36
		k.move(Vector3(0, y, 0)).paint(Look.STEEL_DARK, Kit.PAINT).box(Vector3(1.76, 0.025, 0.52), 0.004, 1)
		for i in 6:
			var c: Color = [Look.OCHRE, Look.SLATE.lightened(0.1), Look.MINT, Look.TAN][(i / 2 + r * 3) % 4]
			var bx := -0.72 + i * 0.288
			k.move(Vector3(bx, y + 0.022, 0.0)).paint(c, Kit.PLASTIC)
			k.move(Vector3(bx, y + 0.09, 0.24)).box(Vector3(0.25, 0.14, 0.018), 0.006, 1)
			for sx: float in [-0.119, 0.119]:
				k.move(Vector3(bx + sx, y + 0.115, 0.03)).box(Vector3(0.012, 0.19, 0.42), 0.004, 1)
			k.move(Vector3(bx, y + 0.06, 0.02)).paint([Look.COPPER, Look.STEEL, Look.IVORY, Look.CHAR][(i * 5 + r) % 4], [Kit.COPPER, Kit.STEEL, Kit.PLASTIC, Kit.CAST][(i * 5 + r) % 4]).box(Vector3(0.21, 0.09, 0.40), 0.03, 2)
	k.pop()


static func _shipping_desk(k: Kit, x: float) -> void:
	k.push(Vector3(x, 0, Z + 0.38))
	k.move(Vector3(0, 0.74, 0)).paint(Look.STEEL_DARK.lightened(0.12), Kit.PAINT).box(Vector3(1.24, 0.045, 0.60), 0.010, 1)
	for sx: float in [-0.42, 0.42]:
		k.move(Vector3(sx, 0.37, 0)).paint(Look.SLATE, Kit.PAINT).box(Vector3(0.36, 0.70, 0.54), 0.012, 1)
		for i in 3:
			k.move(Vector3(sx, 0.60 - i * 0.22, 0.272)).paint(Look.SLATE.lightened(0.08), Kit.PAINT).box(Vector3(0.31, 0.19, 0.012), 0.004, 1)
			k.move(Vector3(sx, 0.60 - i * 0.22, 0.285)).paint(Look.STEEL, Kit.CHROME).box(Vector3(0.10, 0.016, 0.018), 0.005, 1)
	k.move(Vector3(-0.30, 0.775, 0.05), Vector3(0, 8, 0)).paint(Look.IVORY_LIGHT, Kit.PAPER).box(Vector3(0.24, 0.02, 0.32), 0.0)
	k.move(Vector3(0.05, 0.79, 0.02), Vector3(0, -6, 0)).paint(Look.MINT_DEEP, Kit.PAPER).box(Vector3(0.22, 0.05, 0.30), 0.004, 1)
	k.move(Vector3(0.40, 0.765, -0.02)).paint(Look.IVORY_LIGHT, Kit.PLASTIC).pipe(0.045, 0.038, 0.10, 16)
	# 배송 현황판: 동과 층을 그린 표
	k.move(Vector3(0, 1.62, -0.36)).paint(Look.WOODY.darkened(0.2), Kit.WOOD).box(Vector3(1.10, 0.86, 0.03), 0.008, 1)
	k.move(Vector3(0, 1.62, -0.342)).paint(Color("3f5a4c"), Kit.PAPER).box(Vector3(1.02, 0.78, 0.006), 0.0)
	k.move(Vector3(0, 1.93, -0.337)).paint(Look.IVORY_LIGHT, Kit.PAPER).text("101동 배송", 0.105, 0.002)
	for r in 8:
		k.move(Vector3(0, 1.82 - r * 0.073, -0.338)).box(Vector3(0.90, 0.005, 0.002), 0.0)
	for q in 9:
		k.move(Vector3(-0.45 + q * 0.1125, 1.565, -0.338)).box(Vector3(0.005, 0.51, 0.002), 0.0)
	k.pop()


static func _wall_pipes(k: Kit) -> void:
	# 굵은 환기 덕트가 벽을 따라 흐른다
	k.home().paint(Look.STEEL, Kit.STEEL)
	k.duct(PackedVector3Array([Vector3(-2.5, 2.86, Z + 0.26), Vector3(19.7, 2.86, Z + 0.26)]), 0.115, 0.14, 18)
	k.paint(Look.OCHRE.darkened(0.08), Kit.PAINT)
	k.duct(PackedVector3Array([Vector3(-2.5, 2.24, Z + 0.09), Vector3(0.45, 2.24, Z + 0.09), Vector3(0.45, 2.24, Z + 0.30), Vector3(1.40, 2.24, Z + 0.30), Vector3(1.40, 2.70, Z + 0.30), Vector3(19.4, 2.70, Z + 0.30)]), 0.034, 0.08, 10)
	for i in 12:
		k.move(Vector3(-1.9 + i * 1.86, 2.86, Z + 0.26), Vector3(0, 0, 0)).paint(Look.STEEL_DARK, Kit.CAST).box(Vector3(0.05, 0.27, 0.30), 0.010, 1)
	risers(k)


## 공장에서 땅을 지나 아파트로 올라가는 인터폰 배관. 줄기 넷이 계단마다 하나씩 선다.
static func risers(k: Kit) -> void:
	for pair in 4:
		var p := riser(pair)
		k.home().paint(Look.COPPER, Kit.COPPER).duct(PackedVector3Array([p[0], p[1], p[2]]), 0.055, 0.16, 14)
		k.home().duct(PackedVector3Array([p[2], p[3]]), 0.040, 0.10, 12)
		k.move(Vector3(p[0].x, p[0].y - 0.02, p[0].z)).paint(Look.CHAR, Kit.CAST).box(Vector3(0.34, 0.42, 0.20), 0.02, 2)
		k.move(Vector3(p[0].x, p[0].y - 0.02, p[0].z + 0.105)).paint(Look.IVORY, Kit.PAINT).box(Vector3(0.26, 0.32, 0.012), 0.005, 1)
		k.move(Vector3(p[0].x, p[0].y + 0.05, p[0].z + 0.112)).paint(Look.CHAR, Kit.PAINT).text("%d,%d호" % [pair * 2 + 1, pair * 2 + 2], 0.075, 0.002)
		k.move(Vector3(p[1].x, Shell.WALL + 0.36, p[1].z)).paint(Look.STEEL_DARK, Kit.CAST).rod(0.12, 0.03, 0.006, 20)
		for f in Tower.FLOORS:
			k.move(Vector3(p[3].x, Tower.floor_y(f + 0.5), p[3].z - 0.02)).paint(Look.STEEL, Kit.STEEL).box(Vector3(0.12, 0.03, 0.09), 0.006, 1)


## 배관 한 줄기의 꺾이는 점들
static func riser(pair: int) -> PackedVector3Array:
	var x := 10.0 + (Tower.LEFT + pair * Tower.PAIR_W + Tower.HOUSE_W - 0.10 - 10.0) * Tower.SCALE
	var front := Tower.STAND.z + 0.13
	# 셋째 줄기의 상자는 안전제일 표지 밑으로 내려 글자가 보이게 한다
	return PackedVector3Array([
		Vector3(x, 2.02 if pair == 2 else 2.30, Z + 0.52), Vector3(x, Shell.GROUND + 0.42, Z + 0.52), Vector3(x, Shell.GROUND + 0.42, front), Vector3(x, Tower.floor_y(Tower.FLOORS + 0.4), front)])


## 벽에서 나와 고개 숙인 갓등
static func gooseneck(k: Kit, at: Vector3) -> void:
	k.move(at + Vector3(0, -0.25, 0), Vector3(90, 0, 0)).paint(Look.CHAR, Kit.CAST).rod(0.07, 0.03, 0.008, 16)
	k.home().tube(Kit.smooth(PackedVector3Array([at + Vector3(0, -0.25, 0.02), at + Vector3(0, -0.22, 0.30), at + Vector3(0, -0.02, 0.62), at + Vector3(0, -0.10, 0.88), at + Vector3(0, -0.20, 0.93)]), 6), 0.017, 8)
	k.move(at + Vector3(0, -0.38, 0.95), Vector3(-10, 0, 0)).paint(Look.MINT_DEEP, Kit.PAINT).lathe([
		Vector2(0.245, 0.0), Vector2(0.250, 0.006), Vector2(0.20, 0.075), Vector2(0.085, 0.135), Vector2(0.055, 0.20), Vector2(0, 0.20)], 28, 40.0)
	k.paint(Look.IVORY_LIGHT, Kit.PAINT).lathe([Vector2(0.080, 0.125), Vector2(0.195, 0.068), Vector2(0.243, 0.0)], 28, 40.0)
	k.paint(Color("ffd59a"), Kit.GLOW).bead(Vector3(0, 0.045, 0), 0.062)


static func _extinguisher(k: Kit, foot: Vector3) -> void:
	k.move(foot).paint(BRICK, Kit.PAINT).lathe([Vector2(0, 0), Vector2(0.085, 0), Vector2(0.092, 0.02), Vector2(0.092, 0.38), Vector2(0.06, 0.45), Vector2(0.03, 0.47), Vector2(0.03, 0.50), Vector2(0, 0.50)], 20, 40.0)
	k.move(foot + Vector3(0, 0.25, 0.092)).paint(Look.IVORY_LIGHT, Kit.PAPER).box(Vector3(0.10, 0.14, 0.004), 0.0)
	k.move(foot + Vector3(0.02, 0.52, 0)).paint(Look.CHAR, Kit.CAST).box(Vector3(0.15, 0.035, 0.03), 0.006, 1)
	k.home().paint(Look.BLACK, Kit.RUBBER).tube(PackedVector3Array([foot + Vector3(0.03, 0.49, 0), foot + Vector3(0.12, 0.42, 0.03), foot + Vector3(0.11, 0.18, 0.04)]), 0.013, 7)


# ---------------------------------------------------------------- 왼쪽과 앞쪽 바닥

static func left_side(k: Kit) -> void:
	sacks(k, Vector3(-1.55, 0, 0.75), 4, 90)
	sacks(k, Vector3(-1.60, 0, 5.90), 3, 84)
	_compressor(k, Vector3(-1.62, 0, 10.75))
	for i in 3:
		drum(k, Vector3(-2.18 + (i % 2) * 0.62, 0, 12.15 + (i / 2) * 0.05), [Look.SLATE, BRICK.darkened(0.1), Look.SLATE][i])
	# 벽의 케이블 걸이와 안내판
	var x := Shell.X0
	for i in 3:
		k.move(Vector3(x + 0.10, 1.95, 3.0 + i * 0.44), Vector3(0, 0, -90)).paint([Look.BLACK, Look.OCHRE.darkened(0.15), Look.MINT_DEEP][i], Kit.RUBBER)
		for j in 3:
			k.move(Vector3(x + 0.05 + j * 0.035, 1.92 - j * 0.012, 3.0 + i * 0.44), Vector3(0, 0, -90)).ring(0.165 + 0.008 * j, 0.018, 7, 24)
	k.push(Vector3(x + 0.02, 2.05, 7.75), Vector3(0, 90, 0))
	k.paint(Look.IVORY_LIGHT, Kit.PAINT).box(Vector3(1.90, 0.60, 0.025), 0.008, 1)
	k.move(Vector3(0, 0.10, 0.014)).paint(Look.MINT_DEEP, Kit.PAINT).text("오늘 만든 것은", 0.17, 0.004)
	k.move(Vector3(0, -0.15, 0.014)).paint(Look.CHAR, Kit.PAINT).text("오늘 나간다", 0.20, 0.004)
	k.pop()
	k.home().paint(Look.STEEL, Kit.STEEL).duct(PackedVector3Array([Vector3(x + 0.12, 2.62, -1.2), Vector3(x + 0.12, 2.62, 12.9)]), 0.05, 0.1, 12)
	k.paint(Look.STEEL_DARK, Kit.PAINT).duct(PackedVector3Array([Vector3(x + 0.09, 2.45, -1.2), Vector3(x + 0.09, 2.45, 10.3), Vector3(x + 0.09, 0.9, 10.3)]), 0.028, 0.08, 9)


## 트럭 길 쪽 벽
static func right_side(k: Kit) -> void:
	var x := Shell.X1
	var y := Shell.LANE
	k.home().paint(Look.OCHRE, Kit.PAINT).tube(PackedVector3Array([Vector3(x - 0.16, y + 0.55, -1.0), Vector3(x - 0.16, y + 0.55, 12.8)]), 0.055, 12)
	for i in 8:
		k.move(Vector3(x - 0.09, y + 0.30, -0.8 + i * 1.92)).paint(Look.CHAR, Kit.CAST).box(Vector3(0.14, 0.62, 0.12), 0.012, 1)
	for z: float in [-0.2, 4.0, 8.2, 12.0]:
		k.move(Vector3(x - 0.008, y + 0.95, z), Vector3(0, -90, 0)).hazard(0.9, 0.20)
	k.push(Vector3(x - 0.03, 1.95, 3.45), Vector3(0, -90, 0))
	k.paint(Look.OCHRE, Kit.PAINT).box(Vector3(1.35, 0.56, 0.03), 0.010, 1)
	k.move(Vector3(0, 0, 0.017)).paint(Look.BLACK, Kit.PAINT).text("서  행", 0.32, 0.005)
	k.pop()
	k.push(Vector3(x - 0.03, 1.95, 7.7), Vector3(0, -90, 0))
	k.paint(Look.IVORY_LIGHT, Kit.PAINT).box(Vector3(2.20, 0.52, 0.03), 0.010, 1)
	k.move(Vector3(0, 0, 0.017)).paint(Look.MINT_DEEP, Kit.PAINT).text("상차 중 시동 끄기", 0.21, 0.005)
	k.pop()
	# 볼록 거울
	k.home().paint(Look.OCHRE, Kit.PAINT).tube(PackedVector3Array([Vector3(x, 2.2, 0.35), Vector3(x - 0.32, 2.3, 0.35)]), 0.022, 8)
	k.move(Vector3(x - 0.32, 2.3, 0.35), Vector3(20, 0, 62)).paint(Color("d8662c"), Kit.PLASTIC).lathe([Vector2(0, -0.03), Vector2(0.30, -0.02), Vector2(0.32, 0.02), Vector2(0.29, 0.03)], 32)
	k.paint(Look.STEEL.lightened(0.3), Kit.CHROME).lathe([Vector2(0.29, 0.025), Vector2(0.20, 0.06), Vector2(0.10, 0.075), Vector2(0, 0.08)], 32, 80.0)
	# 전선관과 물 내려가는 관
	k.home().paint(Look.STEEL, Kit.STEEL).duct(PackedVector3Array([Vector3(x - 0.10, 2.66, -1.2), Vector3(x - 0.10, 2.66, 12.9)]), 0.055, 0.1, 12)
	k.paint(Look.STEEL_DARK, Kit.PAINT).duct(PackedVector3Array([Vector3(x - 0.08, 2.48, -1.2), Vector3(x - 0.08, 2.48, 9.0), Vector3(x - 0.08, 0.6, 9.0)]), 0.028, 0.08, 9)
	k.move(Vector3(x - 0.08, 0.62, 9.0)).paint(Look.STEEL_DARK, Kit.CAST).box(Vector3(0.12, 0.26, 0.20), 0.012, 1)
	k.move(Vector3(x - 0.143, 0.64, 9.0)).paint(BRICK, Kit.PLASTIC).box(Vector3(0.012, 0.05, 0.05), 0.004, 1)
	k.paint(Look.CONCRETE_DARK, Kit.PAINT).duct(PackedVector3Array([Vector3(x - 0.13, 2.95, 11.0), Vector3(x - 0.13, y + 0.1, 11.0)]), 0.09, 0.1, 14)
	for z: float in [2.0, 6.4, 10.4]:
		k.move(Vector3(x - 0.10, 2.30, z)).paint(Look.CHAR, Kit.CAST).box(Vector3(0.12, 0.14, 0.52), 0.02, 2)
		k.move(Vector3(x - 0.17, 2.29, z)).paint(Color("ffdca0"), Kit.GLOW).box(Vector3(0.05, 0.08, 0.44), 0.02, 2)


static func front_side(k: Kit) -> void:
	# 앞쪽은 낮은 것만. 0.5칸을 넘지 않는다.
	pallet(k, Vector3(3.0, 0, 12.56), 0)
	pallet(k, Vector3(3.02, 0.14, 12.57), 2)
	pallet(k, Vector3(16.6, 0, 12.56), -3)
	for i in 3:
		carton(k, Vector3(16.15 + i * 0.44, 0.145, 12.52 + 0.04 * (i % 2)), Vector3(0.38, 0.26, 0.42), -3 + i * 4)
	_coil_reel(k, Vector3(7.1, 0, 12.55), 0.36)
	_coil_reel(k, Vector3(7.95, 0, 12.62), 0.28)
	# 밀대, 양동이, 연장통
	k.move(Vector3(10.2, 0, 12.55)).paint(Look.SLATE, Kit.PAINT).pipe(0.17, 0.155, 0.26, 22)
	k.move(Vector3(10.2, 0.16, 12.55)).paint(Look.BLACK, Kit.GLASS).slab(Kit.circle(0.154, 20), 0.0, 0.002)
	k.home().paint(Look.STEEL, Kit.STEEL).tube(Kit.smooth(PackedVector3Array([Vector3(10.03, 0.25, 12.55), Vector3(10.06, 0.36, 12.72), Vector3(10.34, 0.36, 12.72), Vector3(10.37, 0.25, 12.55)]), 4), 0.007, 5)
	k.move(Vector3(11.0, 0.13, 12.6), Vector3(0, 12, 0)).paint(BRICK, Kit.PAINT).box(Vector3(0.52, 0.22, 0.24), 0.015, 1)
	k.move(Vector3(11.0, 0.27, 12.6), Vector3(0, 12, 0)).paint(Look.STEEL, Kit.CHROME).box(Vector3(0.30, 0.025, 0.03), 0.010, 1)
	k.home().paint(Look.WOODY, Kit.WOOD).tube(PackedVector3Array([Vector3(12.4, 0.03, 12.85), Vector3(13.95, 0.03, 12.62)]), 0.016, 7)
	k.move(Vector3(14.05, 0.035, 12.60), Vector3(0, 82, 0)).paint(Look.TAN, Kit.WOOD).box(Vector3(0.44, 0.06, 0.16), 0.02, 1)
	# 드러난 배수 뚜껑
	for x: float in [5.2, 13.2, 18.4]:
		k.move(Vector3(x, 0.004, 12.62)).paint(Look.STEEL_DARK, Kit.CAST).box(Vector3(0.62, 0.010, 0.40), 0.0)
		for i in 7:
			k.move(Vector3(x - 0.24 + i * 0.08, 0.010, 12.62)).paint(Look.BLACK, Kit.RUBBER).box(Vector3(0.030, 0.004, 0.32), 0.0)
	# 안전 고깔
	for p: Vector3 in [Vector3(20.15, 0, 11.4), Vector3(20.15, 0, 2.9)]:
		k.move(p).paint(Color("d8662c"), Kit.PLASTIC).box(Vector3(0.26, 0.03, 0.26), 0.008, 1)
		k.move(p).lathe([Vector2(0.10, 0.02), Vector2(0.055, 0.22), Vector2(0.024, 0.42), Vector2(0, 0.42)], 20, 40.0)
		k.move(p).paint(Look.IVORY_LIGHT, Kit.PLASTIC).lathe([Vector2(0.0655, 0.19), Vector2(0.0455, 0.275)], 20)


static func pallet(k: Kit, foot: Vector3, yaw: float) -> void:
	k.push(foot, Vector3(0, yaw, 0))
	k.paint(Look.WOODY, Kit.WOOD)
	for x: float in [-0.52, 0.0, 0.52]:
		k.move(Vector3(x, 0.055, 0)).box(Vector3(0.10, 0.075, 0.82), 0.006, 1)
	for i in 6:
		k.move(Vector3(0, 0.108, -0.355 + i * 0.142)).paint(Look.WOODY.darkened(0.08 * ((i * 5) % 3)), Kit.WOOD).box(Vector3(1.20, 0.022, 0.105), 0.004, 1)
	for z: float in [-0.355, 0.0, 0.355]:
		k.move(Vector3(0, 0.010, z)).box(Vector3(1.20, 0.018, 0.10), 0.004, 1)
	k.pop()


## 받침대에 쌓은 원료 포대
static func sacks(k: Kit, foot: Vector3, layers: int, yaw: float) -> void:
	k.push(foot, Vector3(0, yaw, 0))
	pallet(k, Vector3.ZERO, 0)
	for l in layers:
		for i in 4:
			var at := Vector3(-0.29 + (i % 2) * 0.58, 0.20 + l * 0.145, -0.20 + (i / 2) * 0.40)
			k.push(at, Vector3(sin(i * 5.0 + l) * 2.0, sin(i * 3.0 + l * 2.0) * 3.0, sin(i + l * 4.0) * 2.0))
			k.paint(Look.IVORY_LIGHT.darkened(0.06 * ((i + l * 3) % 3)), Kit.PAPER).box(Vector3(0.55, 0.155, 0.37), 0.070, 4)
			k.move(Vector3(0, 0.0785, 0)).paint(Look.MINT_DEEP, Kit.PAPER).box(Vector3(0.26, 0.004, 0.14), 0.0)
			k.pop()
	k.pop()


static func drum(k: Kit, foot: Vector3, c: Color) -> void:
	k.move(foot).paint(c, Kit.PAINT).lathe([
		Vector2(0, 0.01), Vector2(0.27, 0.01), Vector2(0.28, 0), Vector2(0.285, 0.02), Vector2(0.28, 0.04), Vector2(0.28, 0.27), Vector2(0.295, 0.285), Vector2(0.28, 0.30),
		Vector2(0.28, 0.56), Vector2(0.295, 0.575), Vector2(0.28, 0.59), Vector2(0.28, 0.84), Vector2(0.288, 0.86), Vector2(0.28, 0.875), Vector2(0.268, 0.86), Vector2(0, 0.86)], 30, 40.0)
	k.move(foot + Vector3(0.15, 0.86, 0.05)).paint(Look.STEEL, Kit.STEEL).rod(0.035, 0.022, 0.005, 14)


static func _coil_reel(k: Kit, foot: Vector3, r: float) -> void:
	for y: float in [0.0, 0.28]:
		k.move(foot + Vector3(0, y, 0)).paint(Look.WOODY, Kit.WOOD).rod(r, 0.045, 0.006, 30)
	k.move(foot + Vector3(0, 0.045, 0)).paint(Look.BLACK, Kit.RUBBER).rod(r * 0.80, 0.235, 0.004, 28)
	k.move(foot + Vector3(0, 0.045, 0)).coil(r * 0.81, 0.235, 7.0, 0.018, 6, 26)
	k.move(foot + Vector3(0, 0.3255, 0)).paint(Look.CHAR, Kit.CAST).pipe(0.07, 0.04, 0.008, 16)


static func _compressor(k: Kit, foot: Vector3) -> void:
	k.push(foot, Vector3(0, 90, 0))
	k.move(Vector3(0, 0.42, 0), Vector3(0, 0, 90)).paint(Look.SLATE, Kit.PAINT).lathe([
		Vector2(0, -0.66), Vector2(0.14, -0.64), Vector2(0.24, -0.56), Vector2(0.27, -0.46), Vector2(0.27, 0.46), Vector2(0.24, 0.56), Vector2(0.14, 0.64), Vector2(0, 0.66)], 32, 40.0)
	for x: float in [-0.42, 0.42]:
		k.move(Vector3(x, 0.10, 0)).paint(Look.CHAR, Kit.CAST).box(Vector3(0.07, 0.20, 0.42), 0.010, 1)
	k.move(Vector3(0, 0.70, 0)).paint(Look.CHAR, Kit.CAST).box(Vector3(1.0, 0.04, 0.40), 0.008, 1)
	k.move(Vector3(-0.28, 0.89, 0), Vector3(0, 0, -90)).paint(Look.MINT_DEEP, Kit.PAINT).rod(0.15, 0.32, 0.03, 24)
	for i in 6:
		k.move(Vector3(-0.24 + i * 0.045, 0.89, 0), Vector3(0, 0, -90)).rod(0.165, 0.014, 0.003, 24)
	k.move(Vector3(0.30, 0.86, 0)).paint(Look.CHAR, Kit.CAST).box(Vector3(0.24, 0.28, 0.26), 0.02, 2)
	for i in 5:
		k.move(Vector3(0.30, 0.94 + i * 0.045, 0)).paint(Look.STEEL_DARK, Kit.CAST).box(Vector3(0.28, 0.016, 0.30), 0.004, 1)
	k.move(Vector3(0.02, 0.90, 0.20), Vector3(90, 0, 0)).paint(Look.STEEL_DARK, Kit.CAST).pipe(0.23, 0.19, 0.05, 32)
	for i in 5:
		k.move(Vector3(0.02, 0.90, 0.225), Vector3(0, 0, i * 36.0)).box(Vector3(0.40, 0.030, 0.025), 0.004, 1)
	k.move(Vector3(0.56, 0.70, 0.0)).dial(0.06, 0.4)
	k.pop()
	k.home().paint(Look.OCHRE.darkened(0.15), Kit.RUBBER).tube(Kit.smooth(PackedVector3Array([foot + Vector3(0.0, 0.42, -0.62), foot + Vector3(0.35, 0.03, -0.9), foot + Vector3(0.75, 0.02, -0.4), foot + Vector3(0.62, 0.02, 0.4), foot + Vector3(0.95, 0.02, 0.95)]), 7), 0.018, 7)
