extends RefCounted
## 기계와 장치의 모형. 2×2 기계는 벨트 높이의 어두운 입(고무 발)이 둘레에 있고 그 위 작업대에서 일이 벌어진다.
## 2×2 기계는 네 칸의 가운데, 1×1 장치는 칸 가운데가 원점이다. y=0이 바닥, 벨트 윗면은 BELT_Y.
##
## shape(type, dir)은 {"body": ArrayMesh, "parts": {이름: {"mesh", "at", "in"}}}를 준다. 움직이는 것은 parts에 있고 in은 어느 부품에 매달렸는지다.

const Kit := preload("res://src/view/mesh_kit.gd")
const Look := preload("res://src/view/look.gd")

const BELT_Y := 0.36
## 2×2 몸통 윗면(작업대)
const DECK := 0.70
const SIDE := 0.90          ## 몸통 절반 폭
## 눈금 등탑 자리. 어느 쪽에서 봐도 보이게 뒤쪽 모서리에 세운다.
const TOWER_AT := Vector3(0.75, DECK, -0.75)
const LAMP_Y := 0.50        ## 첫 등의 높이(작업대에서)
const LAMP_STEP := 0.232
## 등 하나의 높이와 반지름. 남는 틈은 검은 띠다. 기본 거리에서 칸이 세어지는 크기로 잡았다.
const LAMP_TALL := 0.165
const LAMP_WIDE := 0.118
const MAGNET_ARM := [0.50, 0.44]

const RED := Color("a63227")
const BLUE := Color("33568c")

static var _cache: Dictionary = {}
static var _skin: ShaderMaterial


## 기계가 다 같이 쓰는 겉. 물든 정도는 마디마다 set_instance_shader_parameter("rot", 0~3)으로 준다.
static func skin() -> ShaderMaterial:
	if _skin == null:
		_skin = ShaderMaterial.new()
		_skin.shader = preload("res://src/view/shaders/machine.gdshader")
		Look._dress(_skin)
		_skin.set_shader_parameter("wear", 0.75)
		_skin.set_shader_parameter("grime", 0.8)
		_skin.set_shader_parameter("tex_scale", 1.0)
	return _skin


static func shape(type: StringName, dir: int) -> Dictionary:
	var key := "%s%d" % [type, dir]
	if not _cache.has(key):
		_cache[key] = _load(type, dir)
	return _cache[key]


static func _make(type: StringName, dir: int) -> Dictionary:
	var k := Kit.new()
	var parts := {}
	match type:
		&"molder":
			_chassis(k, dir, Look.MINT, Look.MINT_DEEP, "사출기")
			_molder(k, parts)
		&"winder":
			_chassis(k, dir, Look.IVORY, Look.TAN, "권선기")
			_winder(k, parts)
		&"assembler":
			_chassis(k, dir, Look.SLATE.lightened(0.10), Look.SLATE.darkened(0.25), "조립기")
			_assembler(k, parts)
		&"tester":
			_tester(k, parts, dir)
		&"splitter":
			_splitter(k, parts)
		&"filter":
			_filter(k, parts, dir)
		&"trash":
			_trash(k, parts)
		&"source_pellet":
			_source_pellet(k, parts, dir)
		&"source_wire":
			_source_wire(k, parts, dir)
		&"gate":
			_gate(k, parts, dir)
		&"tunnel":
			_tunnel(k, parts, dir, false)
		&"tunnel_out":
			_tunnel(k, parts, dir, true)
		&"back_door":
			_back_door(k, parts)
	return {"body": k, "parts": parts}


static func _part(parts: Dictionary, name: StringName, k: Kit, at: Vector3, parent: StringName = &"", clear: bool = false) -> void:
	parts[name] = {"kit": k, "at": at, "in": parent, "clear": clear}


## 적어 둔 모형을 읽어 메시로 만든다. 자리와 매달린 곳은 따로 적는다.
static func _load(type: StringName, dir: int) -> Dictionary:
	var file := "res://src/view/machine_models.gd"
	var key := "%s%d" % [type, dir]
	var made := [{}]
	var kits := Kit.stored(key, file, func() -> Array:
		made[0] = _make(type, dir)
		var out := [made[0].body]
		for name: StringName in made[0].parts:
			out.append(made[0].parts[name].kit)
		return out)
	var note := "%s/%s_%s.parts" % [Kit._folder(), key, Kit._mark(file)]
	var list := []
	if made[0].is_empty():
		var read := FileAccess.open(note, FileAccess.READ)
		if read != null:
			list = read.get_var()
	if list.is_empty():
		if made[0].is_empty():
			made[0] = _make(type, dir)
		for name: StringName in made[0].parts:
			var p: Dictionary = made[0].parts[name]
			list.append([String(name), p.at, String(p.in), p.clear])
		var save := FileAccess.open(note, FileAccess.WRITE)
		if save != null:
			save.store_var(list)
	var parts := {}
	for i in list.size():
		var one: Array = list[i]
		parts[StringName(one[0])] = {"mesh": kits[i + 1].build(Look.glass() if one[3] else skin()), "at": one[1], "in": StringName(one[2])}
	return {"body": kits[0].build(skin()), "parts": parts}


## dir 쪽 단위 벡터
static func way(dir: int) -> Vector3:
	return [Vector3.RIGHT, Vector3.BACK, Vector3.LEFT, Vector3.FORWARD][dir & 3]


## dir 쪽을 +x로 삼는 회전(도)
static func turn(dir: int) -> float:
	return -90.0 * dir


## 2×2 기계에서 완성품이 나오는 안쪽 칸의 중심(몸통 기준)
static func exit_offset(dir: int) -> Vector3:
	return [Vector3(0.5, 0, 0.5), Vector3(-0.5, 0, 0.5), Vector3(-0.5, 0, -0.5), Vector3(0.5, 0, -0.5)][dir & 3]


## 검은 이름표에 크림색 글자. +z를 본다. h는 글자 높이.
static func _name_tag(k: Kit, what: String, at: Vector3, euler: Vector3, h: float) -> void:
	k.push(at, euler)
	k.paint(Look.BLACK, Kit.PLASTIC).box(Vector3(h * (what.length() * 1.02 + 0.75), h * 1.62, 0.014), 0.005, 1)
	k.move(Vector3(0, 0, 0.0085)).paint(Look.IVORY_LIGHT, Kit.PLASTIC).text(what, h, 0.003)
	k.pop()


## 세모 주의 딱지. +z를 본다.
static func _warning(k: Kit, at: Vector3, euler: Vector3, w: float) -> void:
	k.push(at, euler)
	k.paint(Color("d9a92c"), Kit.PLASTIC).box(Vector3(w, w * 1.05, 0.006), 0.002, 1)
	k.move(Vector3(0, 0, 0.0035), Vector3(90, 0, 0)).paint(Look.BLACK, Kit.PLASTIC).slab(PackedVector2Array([Vector2(-w * 0.38, w * 0.33), Vector2(w * 0.38, w * 0.33), Vector2(0, -w * 0.38)]), 0.0, 0.002)
	k.move(Vector3(0, -w * 0.02, 0.006)).paint(Color("d9a92c"), Kit.PLASTIC).box(Vector3(w * 0.075, w * 0.27, 0.002), 0.0)
	k.move(Vector3(0, -w * 0.24, 0.006)).box(Vector3(w * 0.075, w * 0.075, 0.002), 0.0)
	k.pop()


## 굵은 호스. 점을 부드럽게 잇는다.
static func _hose(k: Kit, c: Color, points: Array, r: float, ribs: float = 0.0) -> void:
	k.home().paint(c, Kit.RUBBER).tube(Kit.smooth(PackedVector3Array(points), 7), r, 8, true, ribs)


# ---------------------------------------------------------------- 2×2 몸통

static func _chassis(k: Kit, dir: int, body: Color, deep: Color, title: String) -> void:
	# 높이를 맞추는 발과 받침 틀
	for x: float in [-0.76, 0.76]:
		for z: float in [-0.76, 0.76]:
			k.move(Vector3(x, 0, z)).paint(Look.CHAR, Kit.CAST).rod(0.095, 0.03, 0.008, 16)
			k.move(Vector3(x, 0.03, z)).paint(Look.STEEL, Kit.STEEL).rod(0.032, 0.05, 0.003, 10)
	k.fray = 0.045
	k.move(Vector3(0, 0.155, 0)).paint(deep, Kit.PAINT).box(Vector3(1.80, 0.17, 1.80), 0.030, 2)
	k.move(Vector3(0, 0.155, 0.902)).hazard(1.30, 0.075)
	k.move(Vector3(0, 0.155, -0.902), Vector3(0, 180, 0)).hazard(1.30, 0.075)
	# 벨트 높이의 어두운 속. 물건은 고무 발을 밀고 들어간다.
	k.move(Vector3(0, 0.42, 0)).paint(Look.BLACK.darkened(0.3), Kit.RUBBER).box(Vector3(1.56, 0.42, 1.56), 0.0)
	for d in 4:
		k.push(Vector3.ZERO, Vector3(0, turn(d), 0))
		# 기둥 셋 사이로 입 둘
		for z: float in [-0.835, 0.0, 0.835]:
			var w := 0.13 if z == 0.0 else 0.13
			k.move(Vector3(0.845, 0.43, z)).paint(body, Kit.PAINT).box(Vector3(0.11, 0.42, w), 0.018, 2)
		k.move(Vector3(0.845, 0.262, 0)).paint(body, Kit.PAINT).box(Vector3(0.11, 0.075, 1.78), 0.016, 1)
		for m: float in [-0.4175, 0.4175]:
			for i in 9:
				k.move(Vector3(0.838 + 0.010 * (i & 1), 0.468, m + (i - 4) * 0.074), Vector3(0, 0, 2.0 * sin(i * 2.4)))
				k.paint(Color("575249").darkened(0.10 * (i & 1)), Kit.RUBBER).box(Vector3(0.012, 0.34, 0.078), 0.004, 1)
		k.pop()
	# 작업대
	k.fray = 0.030
	k.move(Vector3(0, 0.650, 0)).paint(body, Kit.PAINT).box(Vector3(1.86, 0.10, 1.86), 0.034, 3)
	k.fray = 0.0
	k.move(Vector3(0, DECK, 0)).paint(Look.STEEL_DARK, Kit.TREAD).slab(Kit.rounded_rect(1.66, 1.66, 0.06), -0.004, 0.004, false, 0.0055)
	k.paint(Look.STEEL, Kit.STEEL).bolts(Vector3(0, DECK + 0.003, 0), 1.56, 1.56, 0.018)
	# 앞뒤 이름표, 만든 회사, 바닥으로 나가는 전선
	_name_tag(k, title, Vector3(-0.56, 0.655, 0.940), Vector3(-16, 0, 0), 0.118)
	_name_tag(k, title, Vector3(0.40, 0.655, -0.940), Vector3(-16, 180, 0), 0.118)
	k.move(Vector3(0.70, 0.650, 0.932)).paint(Look.STEEL, Kit.STEEL).box(Vector3(0.24, 0.052, 0.004), 0.0)
	k.move(Vector3(0.70, 0.650, 0.9345)).paint(Look.CHAR, Kit.PLASTIC).text("제일정공 '87", 0.030, 0.001)
	k.home().paint(Look.BLACK, Kit.RUBBER)
	k.tube(Kit.smooth(PackedVector3Array([Vector3(-0.72, 0.30, -0.90), Vector3(-0.74, 0.12, -0.98), Vector3(-0.60, 0.03, -1.0), Vector3(-0.30, 0.03, -0.96)]), 5), 0.024, 7)
	_stack_light(k)
	_outlet(k, exit_offset(dir) + way(dir) * 0.5, dir, 0.66, body, deep)


## 눈금 등탑의 기둥, 검은 띠, 갓. 등 셋은 building_visual이 띠 사이에 끼운다.
static func _stack_light(k: Kit) -> void:
	var p := TOWER_AT
	var band := LAMP_STEP - LAMP_TALL
	k.move(p).paint(Look.CHAR, Kit.CAST).rod(0.090, 0.045, 0.012, 18)
	k.move(p).paint(Look.STEEL, Kit.CHROME).rod(0.028, LAMP_Y, 0.003, 12)
	for i in 4:
		k.move(p + Vector3(0, LAMP_Y + LAMP_STEP * i - band, 0)).paint(Look.BLACK, Kit.PLASTIC).rod(LAMP_WIDE + 0.016, band, 0.010, 24)
	k.move(p + Vector3(0, LAMP_Y + LAMP_STEP * 3, 0)).paint(Look.BLACK, Kit.PLASTIC).lathe([
		Vector2(LAMP_WIDE, 0), Vector2(LAMP_WIDE * 0.72, 0.040), Vector2(0, 0.055)], 24, 60.0)


## 등 하나. 세로 골이 진 등갓이고 밑면 가운데가 원점이다.
static func lamp_mesh() -> ArrayMesh:
	if not _cache.has("lamp"):
		var k := Kit.new()
		var line: Array = [Vector2(0, 0)]
		for i in 5:
			line.append(Vector2(LAMP_WIDE - 0.007, 0.004 + i * LAMP_TALL / 5.0))
			line.append(Vector2(LAMP_WIDE, 0.018 + i * LAMP_TALL / 5.0))
		line.append(Vector2(LAMP_WIDE - 0.007, LAMP_TALL))
		line.append(Vector2(0, LAMP_TALL))
		k.paint(Look.MAGENTA_OFF, Kit.PLASTIC).lathe(line, 22, 30.0)
		_cache["lamp"] = k.build()
	return _cache["lamp"]


## 아래에서부터 i번째 등의 자리(몸통 기준)
static func lamp_at(i: int) -> Vector3:
	return TOWER_AT + Vector3(0, LAMP_Y + i * LAMP_STEP, 0)


## 배출구. 덮개 달린 짧은 미끄럼틀과 큰 화살표.
static func _outlet(k: Kit, edge: Vector3, dir: int, width: float, body: Color, deep: Color) -> void:
	k.push(edge, Vector3(0, turn(dir), 0))
	# 덮개: 앞이 낮은 지붕
	var side := Kit.round_poly(PackedVector2Array([Vector2(-0.26, 0.20), Vector2(0.0, 0.20), Vector2(0.0, 0.64), Vector2(-0.05, 0.69), Vector2(-0.26, 0.75)]), 0.03, 2)
	for z: float in [-width * 0.5, width * 0.5]:
		k.move(Vector3(0, 0, z)).paint(deep, Kit.PAINT).loaf(side, 0.045, 0.010)
	k.move(Vector3(-0.142, 0.713, 0), Vector3(0, 0, -11)).paint(Look.OCHRE, Kit.PAINT).box(Vector3(0.24, 0.035, width), 0.012, 1)
	k.move(Vector3(-0.02, 0.640, 0)).paint(Look.OCHRE, Kit.PAINT).box(Vector3(0.035, 0.085, width - 0.02), 0.010, 1)
	for i in 6:
		k.move(Vector3(0.004, 0.545, (i - 2.5) * (width - 0.10) / 6.0), Vector3(0, 0, 6.0 + 4.0 * sin(i * 2.1))).paint(Color("4a4740").darkened(0.12 * (i & 1)), Kit.RUBBER).box(Vector3(0.010, 0.13, (width - 0.12) / 6.0), 0.0)
	k.move(Vector3(-0.10, 0.47, 0)).paint(Look.BLACK.darkened(0.5), Kit.RUBBER).box(Vector3(0.10, 0.26, width - 0.04), 0.0)
	k.move(Vector3(-0.02, 0.338, 0)).paint(Look.STEEL, Kit.STEEL).box(Vector3(0.20, 0.016, width - 0.05), 0.004, 1)
	k.move(Vector3(0.05, 0.300, -width * 0.5 + 0.03), Vector3(90, 0, 0)).paint(Look.STEEL, Kit.CHROME).rod(0.026, width - 0.06, 0.003, 10)
	# 나가는 쪽 화살표
	k.move(Vector3(-0.142, 0.733, 0), Vector3(0, 0, -11)).paint(Look.BLACK, Kit.PLASTIC).slab(Kit.arrow(0.20, 0.34, 0.44), 0.0, 0.004)
	k.pop()


# ---------------------------------------------------------------- 사출기: 깔때기, 가열통, 여닫는 금형

static func _molder(k: Kit, parts: Dictionary) -> void:
	const Z := -0.10
	const Y := 1.02
	# 주물 받침
	k.move(Vector3(0.0, DECK + 0.075, Z)).paint(Look.MINT_DEEP, Kit.PAINT).box(Vector3(1.66, 0.15, 0.56), 0.03, 2)
	for x: float in [-0.60, -0.18, 0.24, 0.62]:
		k.move(Vector3(x, DECK + 0.08, Z + 0.285)).paint(Look.MINT_DEEP.darkened(0.25), Kit.CAST).box(Vector3(0.20, 0.085, 0.012), 0.004, 1)
	k.move(Vector3(0.45, DECK + 0.155, Z)).paint(Look.STEEL, Kit.STEEL).box(Vector3(0.78, 0.02, 0.44), 0.004, 1)
	# 구동 모터와 감속기
	k.move(Vector3(-0.82, Y, Z), Vector3(0, 0, -90)).paint(Look.MINT, Kit.PAINT).rod(0.17, 0.24, 0.03, 26)
	k.move(Vector3(-0.60, Y - 0.03, Z)).paint(Look.MINT, Kit.PAINT).box(Vector3(0.18, 0.40, 0.42), 0.035, 3)
	for i in 6:
		k.move(Vector3(-0.795 + i * 0.030, Y, Z), Vector3(0, 0, -90)).paint(Look.MINT_DEEP, Kit.PAINT).rod(0.183, 0.010, 0.002, 26)
	k.paint(Look.STEEL, Kit.STEEL).bolts(Vector3(-0.505, Y - 0.03, Z), 0.32, 0.34, 0.017, Vector3(0, 0, -90))
	# 가열통과 데우는 띠, 띠마다 나온 전선
	k.move(Vector3(-0.52, Y, Z), Vector3(0, 0, -90)).paint(Look.STEEL, Kit.STEEL).rod(0.105, 0.60, 0.012, 24)
	for i in 4:
		var x := -0.38 + i * 0.115
		k.move(Vector3(x, Y, Z), Vector3(0, 0, -90)).paint(Look.RUST.lightened(0.08), Kit.STEEL).rod(0.128, 0.085, 0.010, 24)
		k.move(Vector3(x + 0.042, Y + 0.135, Z)).paint(Look.IVORY_LIGHT, Kit.PLASTIC).box(Vector3(0.05, 0.03, 0.07), 0.008, 1)
		k.home().paint(Look.OCHRE.darkened(0.1), Kit.RUBBER)
		k.tube(Kit.smooth(PackedVector3Array([Vector3(x + 0.042, Y + 0.14, Z - 0.03), Vector3(x + 0.04, Y + 0.17, Z - 0.16), Vector3(x + 0.0, Y - 0.02, Z - 0.30), Vector3(-0.30, DECK + 0.10, Z - 0.32)]), 4), 0.011, 5)
		k.move(Vector3(x + 0.087, Y, Z), Vector3(0, 0, -90)).paint(Color("ff6a22"), Kit.HOT).rod(0.114, 0.026, 0.0, 24)
	k.move(Vector3(0.08, Y, Z), Vector3(0, 0, -90)).paint(Look.STEEL, Kit.STEEL).lathe([Vector2(0.105, 0), Vector2(0.105, 0.02), Vector2(0.045, 0.09), Vector2(0.03, 0.12), Vector2(0, 0.12)], 20)
	# 깔때기: 쇠 고깔, 들여다보는 창, 젖혀 둔 뚜껑
	k.move(Vector3(-0.42, 0, Z)).paint(Look.STEEL_DARK, Kit.CAST).rod(0.09, Y + 0.10, 0.01, 16)
	k.move(Vector3(-0.42, 0, Z)).paint(Look.IVORY_LIGHT, Kit.PAINT).lathe([
		Vector2(0.075, Y + 0.09), Vector2(0.085, Y + 0.16), Vector2(0.30, Y + 0.42), Vector2(0.30, Y + 0.56),
		Vector2(0.318, Y + 0.565), Vector2(0.318, Y + 0.585), Vector2(0.285, Y + 0.585), Vector2(0.285, Y + 0.42)], 30, 30.0)
	k.paint(Look.PELLET.darkened(0.4), Kit.PLASTIC).lathe([Vector2(0.287, Y + 0.50), Vector2(0, Y + 0.50)], 30)
	k.move(Vector3(-0.42, Y + 0.31, Z + 0.225), Vector3(-39, 0, 0)).paint(Look.BLACK, Kit.GLASS).box(Vector3(0.07, 0.20, 0.012), 0.005, 1)
	k.move(Vector3(-0.42, Y + 0.72, Z - 0.325), Vector3(74, 0, 0)).paint(Look.IVORY_LIGHT, Kit.PAINT).rod(0.30, 0.018, 0.005, 30)
	k.move(Vector3(-0.42, Y + 0.72, Z - 0.30), Vector3(74, 0, 0)).paint(Look.CHAR, Kit.PLASTIC).box(Vector3(0.12, 0.05, 0.025), 0.008, 1)
	var beads := Kit.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i in 150:
		var p := Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * 0.262
		beads.paint(Look.PELLET.darkened(rng.randf_range(0, 0.12)), Kit.PLASTIC).bead(
			Vector3(p.x, 0.06 * (1.0 - p.length() / 0.262) + rng.randf_range(-0.006, 0.014), p.y), 0.027)
	_part(parts, &"beads", beads, Vector3(-0.42, Y + 0.51, Z))
	# 고정판, 뒤판, 네 봉
	for x: float in [0.20, 0.815]:
		k.move(Vector3(x, Y - 0.01, Z)).paint(Look.MINT, Kit.PAINT).box(Vector3(0.10, 0.52, 0.58), 0.022, 2)
		for y: float in [-0.19, 0.19]:
			for z: float in [-0.22, 0.22]:
				k.move(Vector3(x - 0.075, Y + y, Z + z), Vector3(0, 0, -90)).paint(Look.STEEL, Kit.STEEL).lathe([Vector2(0, 0), Vector2(0.05, 0), Vector2(0.05, 0.028), Vector2(0, 0.028)], 6, 20.0)
				k.move(Vector3(x + 0.048, Y + y, Z + z), Vector3(0, 0, -90)).lathe([Vector2(0, 0), Vector2(0.05, 0), Vector2(0.05, 0.028), Vector2(0, 0.028)], 6, 20.0)
	for y: float in [-0.19, 0.19]:
		for z: float in [-0.22, 0.22]:
			k.move(Vector3(0.12, Y + y, Z + z), Vector3(0, 0, -90)).paint(Look.STEEL.lightened(0.2), Kit.CHROME).rod(0.030, 0.78, 0.004, 14)
	# 붙박이 금형 반쪽
	k.move(Vector3(0.275, Y, Z)).paint(Look.STEEL, Kit.STEEL).box(Vector3(0.055, 0.32, 0.34), 0.006, 1)
	k.move(Vector3(0.304, Y, Z)).paint(Look.STEEL_DARK.darkened(0.3), Kit.STEEL).box(Vector3(0.006, 0.22, 0.24), 0.0)
	# 움직이는 판과 금형 반쪽, 미는 유압 기둥
	var plate := Kit.new()
	plate.paint(Look.MINT_DEEP, Kit.PAINT).box(Vector3(0.095, 0.50, 0.56), 0.020, 2)
	plate.move(Vector3(-0.085, 0, 0)).paint(Look.STEEL, Kit.STEEL).box(Vector3(0.080, 0.32, 0.34), 0.006, 1)
	plate.move(Vector3(-0.128, 0, 0)).paint(Look.STEEL.lightened(0.2), Kit.CHROME).box(Vector3(0.022, 0.20, 0.22), 0.008, 1)
	plate.move(Vector3(-0.085, 0.175, 0.10)).paint(Look.COPPER, Kit.COPPER).rod(0.016, 0.05, 0.003, 8)
	plate.move(Vector3(-0.085, 0.175, -0.10)).rod(0.016, 0.05, 0.003, 8)
	plate.move(Vector3(0.04, 0, 0), Vector3(0, 0, -90)).paint(Look.STEEL.lightened(0.2), Kit.CHROME).rod(0.055, 0.34, 0.004, 18)
	for y: float in [-0.19, 0.19]:
		for z: float in [-0.22, 0.22]:
			plate.move(Vector3(-0.055, y, z), Vector3(0, 0, -90)).paint(Look.COPPER_DARK.lightened(0.2), Kit.COPPER).rod(0.044, 0.11, 0.004, 14)
	_part(parts, &"plate", plate, Vector3(0.665, Y, Z))
	# 금형에서 나오는 케이스
	var molded := Kit.new()
	molded.paint(Look.IVORY, Kit.PLASTIC).box(Vector3(0.050, 0.20, 0.22), 0.012, 2)
	_part(parts, &"molded", molded, Vector3(0.335, Y, Z))
	# 녹은 플라스틱이 비치는 틈
	var melt := Kit.new()
	melt.paint(Color("ff9a3c"), Kit.GLOW).box(Vector3(0.010, 0.23, 0.25), 0.003, 1)
	_part(parts, &"melt", melt, Vector3(0.310, Y, Z))
	# 안전문: 노란 틀에 투명판
	for x: float in [0.10, 0.90]:
		k.move(Vector3(x, Y + 0.02, Z + 0.375)).paint(Look.OCHRE, Kit.PAINT).box(Vector3(0.035, 0.60, 0.035), 0.008, 1)
	for y: float in [-0.27, 0.31]:
		k.move(Vector3(0.50, Y + y, Z + 0.375)).paint(Look.OCHRE, Kit.PAINT).box(Vector3(0.83, 0.035, 0.035), 0.008, 1)
	k.move(Vector3(0.20, Y + 0.02, Z + 0.41)).paint(Look.CHAR, Kit.PLASTIC).box(Vector3(0.025, 0.18, 0.030), 0.010, 2)
	var pane := Kit.new()
	pane.paint(Color.WHITE, Kit.GLASS).box(Vector3(0.77, 0.55, 0.008), 0.0)
	_part(parts, &"pane", pane, Vector3(0.50, Y + 0.02, Z + 0.375), &"", true)
	# 안전문에서 뒤판까지 두른 지붕 틀
	for x: float in [0.10, 0.90]:
		k.move(Vector3(x, Y + 0.32, Z + 0.03)).paint(Look.OCHRE, Kit.PAINT).box(Vector3(0.030, 0.030, 0.70), 0.007, 1)
		k.move(Vector3(x, Y + 0.02, Z - 0.32)).box(Vector3(0.030, 0.62, 0.030), 0.007, 1)
	k.move(Vector3(0.50, Y + 0.32, Z - 0.32)).box(Vector3(0.83, 0.030, 0.030), 0.007, 1)
	_warning(k, Vector3(0.74, Y + 0.16, Z + 0.382), Vector3.ZERO, 0.16)
	# 유압 호스
	_hose(k, Look.BLACK, [Vector3(0.80, Y + 0.27, Z - 0.12), Vector3(0.62, Y + 0.50, Z - 0.28), Vector3(0.10, Y + 0.38, Z - 0.44), Vector3(-0.32, DECK + 0.22, Z - 0.42), Vector3(-0.52, DECK + 0.10, Z - 0.36)], 0.026, 0.10)
	_hose(k, RED, [Vector3(0.80, Y + 0.27, Z - 0.02), Vector3(0.58, Y + 0.45, Z - 0.20), Vector3(0.06, Y + 0.30, Z - 0.38), Vector3(-0.34, DECK + 0.12, Z - 0.34)], 0.020)
	for z: float in [-0.12, -0.02]:
		k.move(Vector3(0.80, Y + 0.24, Z + z)).paint(Look.STEEL, Kit.STEEL).rod(0.034, 0.05, 0.005, 6)
	_console(k, Vector3(-0.56, DECK, 0.62), 0.0, Look.IVORY)
	k.move(Vector3(0.50, 0.835, 0.72)).paint(Look.CHAR, Kit.CAST).box(Vector3(0.34, 0.06, 0.05), 0.01, 1)
	k.move(Vector3(-0.02, DECK + 0.005, 0.62)).paint(Look.RUST, Kit.PAINT).box(Vector3(0.24, 0.10, 0.17), 0.012, 1)
	k.move(Vector3(-0.02, DECK + 0.06, 0.62), Vector3(0, 90, 0)).paint(Look.CHAR, Kit.CAST).ring(0.05, 0.010, 6, 14)


## 기울어진 조작반. 작은 화면, 단추, 비상 단추.
static func _console(k: Kit, p: Vector3, yaw: float, body: Color) -> void:
	k.push(p, Vector3(0, yaw, 0))
	k.move(Vector3(0, 0.09, 0)).paint(body, Kit.PAINT).box(Vector3(0.40, 0.18, 0.20), 0.02, 2)
	k.push(Vector3(0, 0.205, 0.02), Vector3(-52, 0, 0))
	k.paint(body, Kit.PAINT).box(Vector3(0.42, 0.24, 0.05), 0.018, 2)
	k.move(Vector3(-0.09, 0.02, 0.026)).paint(Look.CHAR, Kit.PLASTIC).box(Vector3(0.19, 0.14, 0.012), 0.008, 1)
	k.move(Vector3(-0.09, 0.02, 0.0325)).paint(Color("62e58c"), Kit.SCREEN).box(Vector3(0.15, 0.10, 0.004), 0.0)
	for i in 6:
		k.move(Vector3(0.055 + (i % 3) * 0.042, 0.055 - (i / 3) * 0.045, 0.028)).paint([Look.CHAR, Look.OCHRE, Look.MINT_DEEP][i % 3], Kit.PLASTIC).box(Vector3(0.028, 0.028, 0.016), 0.005, 1)
	k.move(Vector3(0.115, -0.065, 0.026), Vector3(90, 0, 0)).stop_button(0.026)
	k.pop()
	k.pop()


# ---------------------------------------------------------------- 권선기: 큰 구리 실패에서 풀린 선이 작은 틀에 감긴다

static func _winder(k: Kit, parts: Dictionary) -> void:
	const Y := 1.17
	const Z := -0.12
	# 실패를 받치는 두 기둥
	for z: float in [-0.36, 0.36]:
		var side := Kit.round_poly(PackedVector2Array([Vector2(-0.24, 0), Vector2(0.24, 0), Vector2(0.09, 0.50), Vector2(0.09, 0.58), Vector2(-0.09, 0.58), Vector2(-0.09, 0.50)]), 0.05, 3)
		k.move(Vector3(-0.40, DECK, Z + z)).paint(Look.IVORY, Kit.PAINT).loaf(side, 0.06, 0.014)
		k.move(Vector3(-0.40, Y, Z + z * 1.0 - 0.055), Vector3(90, 0, 0)).paint(Look.STEEL_DARK, Kit.CAST).rod(0.085, 0.11, 0.012, 20)
		k.move(Vector3(-0.40, DECK + 0.20, Z + z * 1.10), Vector3(90, 0, 0)).paint(Look.TAN, Kit.PAINT).rod(0.055, 0.012, 0.003, 18)
	k.move(Vector3(-0.40, DECK + 0.03, Z)).paint(Look.TAN, Kit.PAINT).box(Vector3(0.60, 0.06, 0.66), 0.014, 2)
	# 실패. z축으로 눕고 통째로 돈다.
	var drum := Kit.new()
	for z: float in [-0.295, 0.255]:
		drum.move(Vector3(0, 0, z), Vector3(90, 0, 0)).paint(Look.IVORY_LIGHT, Kit.PAINT).pipe(0.445, 0.36, 0.040, 40)
		drum.move(Vector3(0, 0, z + 0.004), Vector3(90, 0, 0)).pipe(0.15, 0.03, 0.032, 24)
		for i in 5:
			var a := TAU * i / 5.0
			drum.move(Vector3(cos(a) * 0.255, sin(a) * 0.255, z + 0.020), Vector3(0, 0, rad_to_deg(a))).box(Vector3(0.24, 0.075, 0.028), 0.008, 1)
			drum.move(Vector3(cos(a) * 0.395, sin(a) * 0.395, z + (0.040 if z > 0 else -0.004)), Vector3(90 if z > 0 else -90, 0, 0)).paint(Look.STEEL, Kit.STEEL).bolt(0.014)
			drum.paint(Look.IVORY_LIGHT, Kit.PAINT)
	drum.move(Vector3(0, 0, -0.26), Vector3(90, 0, 0)).paint(Look.COPPER_DARK, Kit.COPPER).rod(0.325, 0.52, 0.004, 40)
	drum.paint(Look.COPPER, Kit.COPPER).coil(0.335, 0.52, 17.0, 0.0165, 6, 34)
	drum.move(Vector3(0, 0, -0.44), Vector3(90, 0, 0)).paint(Look.STEEL, Kit.CHROME).rod(0.036, 0.90, 0.006, 14)
	_part(parts, &"drum", drum, Vector3(-0.40, Y, Z))
	# 선의 팽팽함을 잡는 도르래 둘
	k.move(Vector3(0.13, DECK, Z + 0.02)).paint(Look.IVORY, Kit.PAINT).box(Vector3(0.09, 0.10, 0.09), 0.012, 1)
	k.move(Vector3(0.13, DECK, Z + 0.02)).paint(Look.STEEL, Kit.CHROME).rod(0.022, 0.82, 0.004, 12)
	for y: float in [0.46, 0.76]:
		k.move(Vector3(0.13, DECK + y, Z + 0.035), Vector3(90, 0, 0)).paint(Look.CHAR, Kit.PLASTIC).lathe([
			Vector2(0, 0), Vector2(0.065, 0), Vector2(0.065, 0.010), Vector2(0.048, 0.022), Vector2(0.065, 0.034), Vector2(0.065, 0.044), Vector2(0, 0.044)], 22, 20.0)
	k.home().paint(Look.COPPER, Kit.COPPER)
	k.tube(PackedVector3Array([Vector3(-0.38, Y + 0.345, Z + 0.06), Vector3(0.12, DECK + 0.82, Z + 0.06), Vector3(0.185, DECK + 0.76, Z + 0.06), Vector3(0.175, DECK + 0.46, Z + 0.06), Vector3(0.22, DECK + 0.42, Z + 0.08), Vector3(0.46, DECK + 0.62, 0.10)]), 0.009, 6)
	# 감는 자리: 네 자리 회전판, 자리마다 틀
	k.move(Vector3(0.46, DECK, 0.12)).paint(Look.IVORY, Kit.PAINT).rod(0.17, 0.10, 0.015, 26)
	var table := Kit.new()
	table.paint(Look.STEEL_DARK, Kit.STEEL).rod(0.40, 0.035, 0.008, 44)
	table.move(Vector3(0, 0.035, 0)).paint(Look.TAN, Kit.PAINT).rod(0.085, 0.06, 0.012, 20)
	for i in 4:
		var a := TAU * i / 4.0
		var at := Vector3(cos(a) * 0.265, 0.035, sin(a) * 0.265)
		table.move(at).paint(Look.CHAR, Kit.PLASTIC).rod(0.095, 0.018, 0.004, 22)
		table.move(at + Vector3(0, 0.018, 0)).paint(Look.PAPER, Kit.PAPER).rod(0.052, 0.13, 0.004, 18)
		table.move(at + Vector3(0, 0.148, 0)).paint(Look.CHAR, Kit.PLASTIC).rod(0.070, 0.014, 0.004, 20)
		if i in [1, 2]:
			table.move(at + Vector3(0, 0.030, 0)).paint(Look.COPPER_DARK, Kit.COPPER).rod(0.078, 0.108, 0.004, 22)
			table.paint(Look.COPPER, Kit.COPPER).coil(0.080, 0.108, 7.0, 0.0085, 5, 18)
	_part(parts, &"table", table, Vector3(0.46, DECK + 0.10, 0.12))
	# 감기고 있는 구리(점점 굵어진다)
	var copper := Kit.new()
	copper.paint(Look.COPPER_DARK, Kit.COPPER).rod(0.074, 0.108, 0.004, 22)
	copper.paint(Look.COPPER, Kit.COPPER).coil(0.076, 0.108, 7.0, 0.0085, 5, 18)
	_part(parts, &"copper", copper, Vector3(0.265, 0.065, 0), &"table")
	# 위에서 내려와 도는 감개 팔
	k.move(Vector3(0.725, DECK, -0.34)).paint(Look.IVORY, Kit.PAINT).box(Vector3(0.16, 0.74, 0.16), 0.025, 2)
	k.move(Vector3(0.725, DECK + 0.70, -0.11)).paint(Look.IVORY, Kit.PAINT).box(Vector3(0.16, 0.13, 0.62), 0.030, 3)
	k.move(Vector3(0.725, DECK + 0.76, -0.12)).paint(Look.TAN, Kit.PAINT).rod(0.105, 0.17, 0.016, 24)
	for i in 5:
		k.move(Vector3(0.725, DECK + 0.785 + i * 0.026, -0.12)).rod(0.113, 0.009, 0.002, 24)
	k.move(Vector3(0.725, DECK + 0.565, 0.12)).paint(Look.STEEL_DARK, Kit.CAST).rod(0.058, 0.08, 0.008, 18)
	var flyer := Kit.new()
	flyer.move(Vector3(0, -0.12, 0)).paint(Look.STEEL, Kit.CHROME).rod(0.020, 0.14, 0.003, 12)
	flyer.move(Vector3(0.062, -0.12, 0)).paint(Look.OCHRE, Kit.PAINT).box(Vector3(0.185, 0.030, 0.045), 0.010, 2)
	flyer.move(Vector3(0.140, -0.27, 0)).paint(Look.STEEL, Kit.CHROME).rod(0.012, 0.16, 0.002, 10)
	flyer.move(Vector3(0.122, -0.275, 0)).paint(Look.CHAR, Kit.PLASTIC).box(Vector3(0.055, 0.030, 0.030), 0.008, 1)
	flyer.move(Vector3(-0.045, -0.12, 0)).paint(Look.STEEL_DARK, Kit.CAST).rod(0.026, 0.03, 0.004, 12)
	_part(parts, &"flyer", flyer, Vector3(0.725, DECK + 0.565, 0.12))
	_console(k, Vector3(-0.42, DECK, 0.66), 0.0, Look.IVORY)
	# 종이 고깔을 쌓아 둔 통
	k.move(Vector3(0.10, DECK, 0.66)).paint(Look.STEEL_DARK, Kit.PAINT).pipe(0.115, 0.10, 0.12, 22)
	for i in 4:
		k.move(Vector3(0.10, DECK + 0.05 + i * 0.030, 0.66)).paint(Look.CHAR.lightened(0.05 * (i & 1)), Kit.PAPER).lathe([Vector2(0.03, 0), Vector2(0.092, 0.04), Vector2(0.088, 0.044), Vector2(0.0, 0.01)], 18, 30.0)
	for i in 2:
		_hose(k, [Look.BLACK, RED][i], [Vector3(0.70 - i * 0.05, DECK + 0.92, -0.15), Vector3(0.60 - i * 0.03, DECK + 0.96, -0.40), Vector3(0.34 - i * 0.05, DECK + 0.40, -0.70), Vector3(0.14 - i * 0.06, DECK + 0.03, -0.76)], 0.017)
	_warning(k, Vector3(0.725, DECK + 0.30, -0.254), Vector3.ZERO, 0.13)


# ---------------------------------------------------------------- 조립기: 노란 로봇 팔 둘이 끼우고 위에서 조인다

const ARM_AT := Vector3(0.50, DECK, -0.42)
const NEST_AT := Vector3(0.0, DECK, 0.20)
## 누르는 머리의 쉬는 높이와 내려오는 길이
const PRESS_Y := DECK + 0.77
const PRESS_DOWN := 0.315
const TRAY_AT := Vector3(0.61, DECK + 0.05, 0.42)

static func _assembler(k: Kit, parts: Dictionary) -> void:
	# 가운데 인터폰 자리: 네 발 집게가 달린 원판이 오르내린다
	k.move(NEST_AT).paint(Look.CHAR, Kit.CAST).pipe(0.40, 0.345, 0.030, 40)
	k.move(NEST_AT + Vector3(0, 0.0045, 0)).paint(Look.BLACK, Kit.RUBBER).slab(Kit.circle(0.345, 30), 0.0, 0.001)
	for i in 8:
		var a := TAU * (i + 0.5) / 8.0
		k.move(NEST_AT + Vector3(cos(a) * 0.372, 0.030, sin(a) * 0.372)).paint(Look.STEEL, Kit.STEEL).bolt(0.012)
	var nest := Kit.new()
	nest.paint(Look.STEEL, Kit.STEEL).rod(0.335, 0.028, 0.006, 40)
	nest.move(Vector3(0, -0.20, 0)).paint(Look.STEEL, Kit.CHROME).rod(0.05, 0.20, 0.004, 14)
	for d in 4:
		nest.move(way(d) * 0.272 + Vector3(0, 0.055, 0), Vector3(0, turn(d), 0)).paint(Look.OCHRE, Kit.PAINT).box(Vector3(0.035, 0.065, 0.12), 0.010, 1)
	_part(parts, &"nest", nest, NEST_AT + Vector3(0, 0.02, 0))
	# 양쪽 부품 받침: 얕은 접시가 기울어 있다
	for s: float in [-1.0, 1.0]:
		k.push(Vector3(TRAY_AT.x * s, DECK + 0.025, TRAY_AT.z), Vector3(0, 0, 0))
		k.move(Vector3.ZERO).paint(Look.STEEL_DARK, Kit.CAST).box(Vector3(0.50, 0.05, 0.50), 0.010, 1)
		for d in 4:
			k.move(way(d) * 0.245 + Vector3(0, 0.030, 0), Vector3(0, turn(d), 0)).paint(Look.SLATE.lightened(0.3), Kit.PAINT).box(Vector3(0.020, 0.07, 0.50), 0.006, 1)
		k.pop()
		# 팔이 선 받침
		k.move(Vector3(ARM_AT.x * s, DECK, ARM_AT.z)).paint(Look.CHAR, Kit.CAST).rod(0.185, 0.045, 0.012, 30)
		for i in 6:
			var a := TAU * i / 6.0
			k.move(Vector3(ARM_AT.x * s + cos(a) * 0.155, DECK + 0.045, ARM_AT.z + sin(a) * 0.155)).paint(Look.STEEL, Kit.STEEL).bolt(0.014)
		var side: StringName = &"l" if s < 0 else &"r"
		_arm(parts, side, Vector3(ARM_AT.x * s, DECK + 0.045, ARM_AT.z))
	# ㄱ자 기둥과 머리. 멀리서도 조립기인 줄 알게 하는 큰 덩어리다.
	# 정면에서도 꺾인 옆모습이 보이게 누르는 자리를 축으로 비스듬히 돌려 세운다.
	k.push(Vector3(0, 0, NEST_AT.z), Vector3(0, -27, 0))
	k.push(Vector3(0, 0, -NEST_AT.z))
	k.move(Vector3(0, DECK + 0.03, -0.74)).paint(Look.CHAR, Kit.CAST).box(Vector3(0.46, 0.07, 0.34), 0.014, 1)
	k.fray = 0.040
	k.move(Vector3(0, DECK + 0.55, -0.755)).paint(Look.IVORY, Kit.PAINT).box(Vector3(0.31, 1.04, 0.25), 0.030, 3)
	k.move(Vector3(0, DECK + 1.03, -0.27)).paint(Look.IVORY, Kit.PAINT).box(Vector3(0.36, 0.27, 1.20), 0.042, 3)
	k.fray = 0.0
	for x: float in [-0.115, 0.115]:
		k.move(Vector3(x, DECK + 1.170, -0.32)).paint(Look.STEEL_DARK, Kit.STEEL).box(Vector3(0.022, 0.022, 0.72), 0.006, 1)
	for s: float in [-1.0, 1.0]:
		k.move(Vector3(0.182 * s, DECK + 1.03, -0.46), Vector3(0, 90 * s, 0)).louver(0.36, 0.15, 5, Look.IVORY_DARK)
		_name_tag(k, "조립기", Vector3(0.184 * s, DECK + 1.03, 0.02), Vector3(0, 90 * s, 0), 0.088)
	_name_tag(k, "조립기", Vector3(0, DECK + 1.045, 0.334), Vector3.ZERO, 0.080)
	_warning(k, Vector3(0, DECK + 0.74, -0.626), Vector3.ZERO, 0.15)
	for y: float in [0.16, 0.36]:
		k.move(Vector3(0, DECK + y, -0.628), Vector3(90, 0, 0)).paint(Look.STEEL, Kit.STEEL).bolt(0.020)
	# 머리 밑의 둥근 작업등과 나사 머리 집
	k.move(Vector3(0, DECK + 0.875, NEST_AT.z)).paint(Look.CHAR, Kit.CAST).lathe([Vector2(0.095, 0), Vector2(0.165, 0), Vector2(0.165, 0.05), Vector2(0.095, 0.05), Vector2(0.095, 0)], 28)
	k.move(Vector3(0, DECK + 0.872, NEST_AT.z)).paint(Color("ffe2ae"), Kit.GLOW).ring(0.130, 0.012, 6, 28)
	# 머리 위로 넘어가는 공기 호스 셋
	for i in 3:
		var x := -0.075 + i * 0.075
		_hose(k, [BLUE, Look.BLACK, RED][i], [Vector3(x, DECK + 1.16, 0.10), Vector3(x * 1.2, DECK + 1.31, -0.10), Vector3(x * 1.1, DECK + 1.33, -0.55), Vector3(x, DECK + 1.10, -0.885), Vector3(x, DECK + 0.60, -0.905), Vector3(x, DECK + 0.02, -0.90)], 0.018)
		k.move(Vector3(x, DECK + 1.15, 0.10)).paint(Look.STEEL, Kit.STEEL).rod(0.026, 0.035, 0.004, 8)
	k.pop()
	k.pop()
	# 누르는 머리: 노란 판에 전동 드라이버 넷
	var press := Kit.new()
	press.move(Vector3(0, 0.0, 0)).paint(Look.STEEL.lightened(0.15), Kit.CHROME).rod(0.046, 0.46, 0.004, 18)
	press.fray = 0.030
	press.move(Vector3(0, -0.035, 0)).paint(Look.OCHRE, Kit.PAINT).box(Vector3(0.38, 0.055, 0.34), 0.014, 2)
	press.fray = 0.0
	press.move(Vector3(0, -0.115, 0)).paint(Look.CHAR, Kit.RUBBER).rod(0.070, 0.06, 0.012, 18)
	for x: float in [-0.135, 0.135]:
		for z: float in [-0.115, 0.115]:
			press.move(Vector3(x, -0.02, z)).paint(Look.CHAR, Kit.PLASTIC).rod(0.034, 0.12, 0.008, 14)
			press.move(Vector3(x, -0.235, z)).paint(Look.STEEL, Kit.CHROME).lathe([Vector2(0, 0), Vector2(0.007, 0.0), Vector2(0.010, 0.05), Vector2(0.017, 0.07), Vector2(0.017, 0.175), Vector2(0, 0.175)], 10)
	_part(parts, &"press", press, Vector3(0, PRESS_Y, NEST_AT.z))
	# 양옆 안전판: 노란 틀에 흠집 난 유리
	var pane := Kit.new()
	for s: float in [-1.0, 1.0]:
		var x := 0.875 * s
		for z: float in [-0.60, 0.12]:
			k.move(Vector3(x, DECK + 0.23, z)).paint(Look.OCHRE, Kit.PAINT).box(Vector3(0.032, 0.46, 0.032), 0.008, 1)
		k.move(Vector3(x, DECK + 0.46, -0.24)).box(Vector3(0.032, 0.032, 0.752), 0.008, 1)
		pane.move(Vector3(x, DECK + 0.235, -0.24)).paint(Color.WHITE, Kit.GLASS).box(Vector3(0.006, 0.43, 0.69), 0.0)
	_part(parts, &"pane", pane, Vector3.ZERO, &"", true)
	_console(k, Vector3(0.0, DECK, 0.76), 0.0, Look.IVORY)
	# 초록 화면이 달린 기둥, 그 아래 공기통
	k.move(Vector3(-0.50, DECK, -0.78)).paint(Look.CHAR, Kit.CAST).rod(0.022, 0.62, 0.004, 12)
	k.push(Vector3(-0.50, DECK + 0.72, -0.76), Vector3(-16, 10, 0))
	k.paint(Look.IVORY, Kit.PLASTIC).box(Vector3(0.38, 0.30, 0.22), 0.030, 2)
	k.move(Vector3(0, 0, 0.110)).paint(Look.BLACK, Kit.PLASTIC).box(Vector3(0.31, 0.235, 0.012), 0.008, 1)
	k.move(Vector3(0, 0, 0.1175)).paint(Color("62e58c"), Kit.SCREEN).box(Vector3(0.265, 0.190, 0.004), 0.0)
	k.pop()
	k.move(Vector3(-0.50, DECK + 0.10, -0.62), Vector3(0, 0, 90)).paint(BLUE.lightened(0.1), Kit.PAINT).lathe([Vector2(0, -0.16), Vector2(0.055, -0.15), Vector2(0.075, -0.12), Vector2(0.075, 0.12), Vector2(0.055, 0.15), Vector2(0, 0.16)], 20, 50.0)


## 로봇 팔. waist(세로축) - upper(어깨) - fore(팔꿈치) - wrist - 손가락 둘.
static func _arm(parts: Dictionary, s: StringName, at: Vector3) -> void:
	var body := Look.OCHRE
	var waist := Kit.new()
	waist.paint(body, Kit.PAINT).rod(0.130, 0.09, 0.020, 28)
	for x: float in [-0.075, 0.075]:
		waist.move(Vector3(x, 0, 0), Vector3(0, 90, 0)).loaf(Kit.round_poly(PackedVector2Array([Vector2(-0.085, 0.07), Vector2(0.085, 0.07), Vector2(0.060, 0.25), Vector2(-0.060, 0.25)]), 0.05, 4), 0.040, 0.010)
		waist.move(Vector3(x * 1.32, 0.20, 0), Vector3(0, 0, -90 if x > 0 else 90)).paint(Look.CHAR, Kit.CAST).rod(0.048, 0.018, 0.005, 18)
		waist.paint(body, Kit.PAINT)
	waist.move(Vector3(0, 0.13, -0.10)).paint(Look.CHAR, Kit.CAST).box(Vector3(0.10, 0.12, 0.08), 0.02, 2)
	_part(parts, StringName("waist_" + s), waist, at)
	# 마디는 +y로 뻗는다
	var upper := Kit.new()
	var L1: float = MAGNET_ARM[0]
	upper.move(Vector3.ZERO, Vector3(0, 90, 0)).paint(body, Kit.PAINT).loaf(Kit.capsule(Vector2.ZERO, 0.075, Vector2(0, L1), 0.056), 0.090, 0.016)
	upper.move(Vector3(0, L1 * 0.5, 0), Vector3(0, 90, 0)).paint(body.darkened(0.45), Kit.PAINT).loaf(Kit.capsule(Vector2(0, -0.09), 0.028, Vector2(0, 0.09), 0.022), 0.096, 0.004)
	upper.move(Vector3(-0.060, L1, 0), Vector3(0, 0, -90)).paint(Look.CHAR, Kit.CAST).rod(0.050, 0.120, 0.008, 20)
	upper.home().paint(Look.BLACK, Kit.RUBBER).tube(Kit.smooth(PackedVector3Array([Vector3(0.03, 0.02, -0.08), Vector3(0.035, L1 * 0.5, -0.105), Vector3(0.03, L1 * 0.96, -0.06)]), 6), 0.012, 6)
	_part(parts, StringName("upper_" + s), upper, Vector3(0, 0.20, 0), StringName("waist_" + s))
	var fore := Kit.new()
	var L2: float = MAGNET_ARM[1]
	fore.move(Vector3.ZERO, Vector3(0, 90, 0)).paint(body, Kit.PAINT).loaf(Kit.capsule(Vector2.ZERO, 0.054, Vector2(0, L2), 0.036), 0.066, 0.013)
	fore.move(Vector3(0, 0.02, -0.075)).paint(Look.CHAR, Kit.CAST).box(Vector3(0.07, 0.13, 0.08), 0.018, 2)
	fore.move(Vector3(-0.040, L2, 0), Vector3(0, 0, -90)).paint(Look.CHAR, Kit.CAST).rod(0.034, 0.080, 0.006, 16)
	_part(parts, StringName("fore_" + s), fore, Vector3(0, L1, 0), StringName("upper_" + s))
	var wrist := Kit.new()
	wrist.move(Vector3(0, -0.085, 0)).paint(Look.STEEL, Kit.CHROME).rod(0.026, 0.085, 0.004, 14)
	wrist.move(Vector3(0, -0.125, 0)).paint(Look.CHAR, Kit.PLASTIC).box(Vector3(0.17, 0.045, 0.075), 0.012, 2)
	_part(parts, StringName("wrist_" + s), wrist, Vector3(0, L2, 0), StringName("fore_" + s))
	for f in 2:
		var finger := Kit.new()
		var o := -1.0 if f == 0 else 1.0
		finger.move(Vector3(0, -0.045, 0)).paint(Look.STEEL, Kit.STEEL).box(Vector3(0.020, 0.10, 0.060), 0.005, 1)
		finger.move(Vector3(-o * 0.010, -0.085, 0)).paint(Look.BLACK, Kit.RUBBER).box(Vector3(0.012, 0.045, 0.064), 0.004, 1)
		_part(parts, StringName("finger%d_%s" % [f, s]), finger, Vector3(o * 0.1, -0.14, 0), StringName("wrist_" + s))


# ---------------------------------------------------------------- 1×1 장치

## 벨트와 높이가 같은 짧은 굴림대 대
static func _pad(k: Kit, body: Color, deep: Color, title: String, rollers: bool = true, dir: int = 0) -> void:
	k.move(Vector3(0, 0.04, 0)).paint(Look.CHAR, Kit.CAST).box(Vector3(0.90, 0.08, 0.90), 0.012, 1)
	k.move(Vector3(0, 0.185, 0)).paint(deep, Kit.PAINT).box(Vector3(0.84, 0.23, 0.84), 0.020, 2)
	k.move(Vector3(0, 0.322, 0)).paint(body, Kit.PAINT).box(Vector3(0.97, 0.060, 0.97), 0.018, 2)
	for d in 4:
		k.push(Vector3.ZERO, Vector3(0, turn(d), 0))
		if d != 1 or title == "시험대":
			k.move(Vector3(0.424, 0.19, 0), Vector3(0, 90, 0)).louver(0.34, 0.11, 4, deep)
		k.pop()
	if title != "시험대":  # 시험대는 들보에 이름표가 있다
		_name_tag(k, title, Vector3(0, 0.185, 0.430), Vector3.ZERO, 0.098)
	if rollers:
		k.push(Vector3.ZERO, Vector3(0, turn(dir), 0))
		k.move(Vector3(0, BELT_Y - 0.014, 0)).paint(Look.BLACK, Kit.RUBBER).box(Vector3(0.94, 0.014, 0.76), 0.0)
		for i in 9:
			k.move(Vector3(-0.42 + i * 0.105, BELT_Y - 0.026, -0.37), Vector3(90, 0, 0)).paint(Look.STEEL, Kit.STEEL).rod(0.034, 0.74, 0.004, 12)
		k.pop()
	else:
		k.move(Vector3(0, BELT_Y - 0.010, 0)).paint(Look.STEEL_DARK, Kit.CAST).box(Vector3(0.93, 0.020, 0.93), 0.006, 1)


static func _flat_arrow(k: Kit, dir: int, dist: float, length: float, width: float, c: Color) -> void:
	k.move(way(dir) * dist + Vector3(0, BELT_Y + 0.009, 0), Vector3(0, turn(dir), 0)).paint(c, Kit.PAINT).slab(Kit.arrow(length, width, 0.40), 0.0, 0.004)


## 문처럼 선 두 기둥과 들보. 물건이 밑으로 지나간다.
static func _arch(k: Kit, body: Color, deep: Color) -> void:
	for x: float in [-0.445, 0.445]:
		k.move(Vector3(x, 0.52, -0.43)).paint(deep, Kit.PAINT).box(Vector3(0.085, 0.38, 0.12), 0.018, 2)
	k.move(Vector3(0, 0.80, -0.43)).paint(body, Kit.PAINT).box(Vector3(0.98, 0.24, 0.20), 0.040, 3)


## 시험대. 큰 나팔로 말을 들려준다. 오실로스코프에 목소리가 뜬다.
static func _tester(k: Kit, parts: Dictionary, dir: int) -> void:
	_pad(k, Look.IVORY, Look.TAN, "시험대", true, dir)
	_flat_arrow(k, dir, 0.36, 0.17, 0.30, Look.IVORY_LIGHT)
	_arch(k, Look.IVORY, Look.TAN)
	# 나팔: 들보 왼쪽 위에서 앞 위를 본다
	k.push(Vector3(-0.27, 0.94, -0.46), Vector3(0, 0, 0))
	k.move(Vector3(0, -0.03, 0)).paint(Look.STEEL_DARK, Kit.CAST).rod(0.055, 0.07, 0.010, 16)
	k.move(Vector3(0, 0.13, -0.05), Vector3(62, -10, 0)).paint(Look.STEEL_DARK, Kit.CAST).rod(0.075, 0.09, 0.014, 20)
	k.move(Vector3(0, 0.13, -0.05), Vector3(62, -10, 0)).paint(Look.IVORY_LIGHT, Kit.PAINT).lathe([
		Vector2(0.040, 0.08), Vector2(0.046, 0.15), Vector2(0.075, 0.24), Vector2(0.135, 0.31), Vector2(0.215, 0.345),
		Vector2(0.222, 0.352), Vector2(0.215, 0.358), Vector2(0.130, 0.322), Vector2(0.066, 0.245), Vector2(0.034, 0.15), Vector2(0, 0.15)], 32, 40.0)
	k.pop()
	# 파형 화면: 들보 위에 비스듬히 얹은 오실로스코프. 목소리가 지나간 자국이 그려진다.
	k.push(Vector3(0.21, 1.045, -0.44), Vector3(-30, 0, 0))
	k.fray = 0.025
	k.paint(Look.IVORY, Kit.PAINT).box(Vector3(0.54, 0.34, 0.20), 0.028, 2)
	k.fray = 0.0
	k.move(Vector3(0, 0.015, 0.100)).paint(Look.BLACK, Kit.PLASTIC).box(Vector3(0.48, 0.265, 0.014), 0.010, 1)
	for i in 3:
		k.move(Vector3(-0.17 + i * 0.07, -0.142, 0.102), Vector3(90, 0, 0)).paint(Look.CHAR, Kit.PLASTIC).rod(0.018, 0.014, 0.004, 12)
	k.pop()
	var wave := Kit.new()
	wave.paint(Color("8fe0a4"), Kit.SCREEN).box(Vector3(0.440, 0.225, 0.004), 0.0)
	parts[&"wave"] = {"kit": wave, "at": Vector3(0.21, 1.045, -0.44) + Basis.from_euler(Vector3(deg_to_rad(-30), 0, 0)) * Vector3(0, 0.015, 0.1085), "in": &"", "clear": false}
	k.move(Vector3(-0.36, 0.80, -0.325)).dial(0.060, -0.5)
	var lamp := Kit.new()
	lamp.paint(Look.IVORY_LIGHT, Kit.PLASTIC).dome(0.062, 0.075, 20, 6)
	_part(parts, &"lamp", lamp, Vector3(-0.05, 0.945, -0.36))
	k.move(Vector3(-0.05, 0.915, -0.36)).paint(Look.CHAR, Kit.CAST).rod(0.078, 0.032, 0.006, 20)
	_name_tag(k, "시험대", Vector3(0.24, 0.79, -0.322), Vector3.ZERO, 0.096)
	# 단추를 누르는 손가락: 들보에 달린 공기 기둥
	k.move(Vector3(0.04, 0.70, -0.20)).paint(Look.TAN, Kit.PAINT).box(Vector3(0.10, 0.07, 0.36), 0.016, 2)
	k.move(Vector3(0.04, 0.72, -0.02)).paint(Look.STEEL, Kit.STEEL).rod(0.050, 0.17, 0.008, 18)
	var probe := Kit.new()
	probe.move(Vector3(0, -0.02, 0)).paint(Look.STEEL.lightened(0.1), Kit.CHROME).rod(0.020, 0.20, 0.003, 12)
	probe.move(Vector3(0, -0.05, 0)).paint(Look.BLACK, Kit.RUBBER).rod(0.042, 0.040, 0.012, 16)
	_part(parts, &"probe", probe, Vector3(0.04, 0.665, -0.02))
	_hose(k, RED, [Vector3(0.04, 0.89, -0.02), Vector3(0.0, 0.99, -0.08), Vector3(-0.10, 0.98, -0.26), Vector3(-0.13, 0.91, -0.38)], 0.012)


## 분배기. 가운데 둥근 판이 보낼 쪽으로 돈다.
static func _splitter(k: Kit, parts: Dictionary) -> void:
	_pad(k, Look.MINT, Look.MINT_DEEP, "분배기", false)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			k.move(Vector3(x * 0.425, 0.33, z * 0.425)).paint(Look.OCHRE, Kit.PAINT).rod(0.055, 0.20, 0.018, 18)
			k.move(Vector3(x * 0.425, 0.44, z * 0.425)).paint(Look.CHAR, Kit.RUBBER).rod(0.057, 0.035, 0.004, 18)
	k.move(Vector3(0, BELT_Y - 0.002, 0)).paint(Look.CHAR, Kit.CAST).pipe(0.415, 0.385, 0.012, 40)
	var disc := Kit.new()
	disc.paint(Look.STEEL_DARK, Kit.STEEL).rod(0.384, 0.012, 0.003, 44)
	for i in 7:
		var half := sqrt(0.36 * 0.36 - pow((i - 3) * 0.10, 2.0)) - 0.02
		disc.move(Vector3((i - 3) * 0.10, 0.006, -half), Vector3(90, 0, 0)).paint(Look.STEEL.lightened(0.1), Kit.CHROME).rod(0.026, half * 2.0, 0.003, 10)
	disc.move(Vector3(0, 0.030, 0)).paint(Look.IVORY_LIGHT, Kit.PAINT).slab(Kit.arrow(0.52, 0.34, 0.34), 0.0, 0.006, false, 0.002)
	_part(parts, &"disc", disc, Vector3(0, BELT_Y - 0.004, 0))


## 판별기. 문틀 위에 릴 녹음기가 있고, 배운 종류 그림이 끼워진다. 옆길 쪽으로 문짝이 열린다.
static func _filter(k: Kit, parts: Dictionary, dir: int) -> void:
	_pad(k, Look.SLATE.lightened(0.25), Look.SLATE.darkened(0.1), "판별기", false)
	_flat_arrow(k, dir, 0.37, 0.16, 0.28, Look.IVORY_LIGHT)
	_arch(k, Look.SLATE.lightened(0.25), Look.SLATE.darkened(0.1))
	# 비스듬히 선 릴 녹음기
	k.push(Vector3(0, 0.99, -0.47), Vector3(-34, 0, 0))
	k.move(Vector3(0, 0.03, -0.02)).paint(Look.WOODY, Kit.WOOD).box(Vector3(0.94, 0.44, 0.12), 0.018, 2)
	k.move(Vector3(0, 0.03, 0.042)).paint(Look.STEEL, Kit.STEEL).box(Vector3(0.88, 0.38, 0.012), 0.006, 1)
	k.move(Vector3(0, -0.105, 0.055)).paint(Look.CHAR, Kit.PLASTIC).box(Vector3(0.20, 0.07, 0.030), 0.008, 1)
	for i in 5:
		k.move(Vector3(-0.36 + i * 0.045, -0.125, 0.052)).paint(Look.IVORY_LIGHT, Kit.PLASTIC).box(Vector3(0.034, 0.030, 0.020), 0.005, 1)
	k.move(Vector3(0.33, -0.115, 0.050), Vector3(90, 0, 0)).paint(Look.CHAR, Kit.PLASTIC).rod(0.026, 0.026, 0.005, 14)
	k.home().paint(Color("5a3a28"), Kit.PLASTIC).tube(PackedVector3Array([Vector3(-0.32, -0.02, 0.066), Vector3(-0.12, -0.098, 0.075), Vector3(0.12, -0.098, 0.075), Vector3(0.32, -0.02, 0.066)]), 0.006, 4)
	k.pop()
	var reel := Kit.new()
	reel.move(Vector3.ZERO, Vector3(90, 0, 0)).paint(Color("4a2f22"), Kit.PLASTIC).rod(0.115, 0.022, 0.002, 28)
	reel.move(Vector3(0, 0, 0.022), Vector3(90, 0, 0)).paint(Look.STEEL.lightened(0.2), Kit.STEEL).pipe(0.152, 0.120, 0.006, 32)
	for i in 3:
		reel.move(Vector3(0, 0, 0.025), Vector3(0, 0, i * 120.0 + 30)).box(Vector3(0.05, 0.05, 0.006), 0.0)
		var a := TAU * i / 3.0
		reel.move(Vector3(cos(a) * 0.075, sin(a) * 0.075, 0.025), Vector3(0, 0, rad_to_deg(a))).box(Vector3(0.12, 0.052, 0.006), 0.002, 1)
	reel.move(Vector3(0, 0, 0.026), Vector3(90, 0, 0)).paint(Look.CHAR, Kit.PLASTIC).rod(0.024, 0.016, 0.004, 14)
	_part(parts, &"reel_l", reel, Vector3(0, 0.99, -0.47) + Basis.from_euler(Vector3(deg_to_rad(-34), 0, 0)) * Vector3(-0.235, 0.065, 0.050))
	_part(parts, &"reel_r", reel, Vector3(0, 0.99, -0.47) + Basis.from_euler(Vector3(deg_to_rad(-34), 0, 0)) * Vector3(0.235, 0.065, 0.050))
	# 그림을 끼우는 창과 귀
	k.move(Vector3(0, 0.80, -0.328)).paint(Look.CHAR, Kit.CAST).box(Vector3(0.40, 0.205, 0.016), 0.006, 1)
	for side: float in [-1.0, 1.0]:
		k.move(Vector3(side * 0.35, 0.80, -0.335), Vector3(90, 0, 0)).paint(Look.STEEL, Kit.STEEL).lathe([
			Vector2(0.04, 0.0), Vector2(0.045, 0.03), Vector2(0.080, 0.065), Vector2(0.088, 0.068), Vector2(0.075, 0.066), Vector2(0.03, 0.02), Vector2(0, 0.02)], 20, 40.0)
	var flap := Kit.new()
	flap.move(Vector3(0.22, 0.10, 0)).paint(Look.OCHRE, Kit.PAINT).box(Vector3(0.42, 0.13, 0.030), 0.010, 2)
	flap.move(Vector3(0.22, 0.10, 0)).paint(Look.CHAR, Kit.RUBBER).box(Vector3(0.40, 0.030, 0.036), 0.004, 1)
	flap.move(Vector3(0, 0.0, 0)).paint(Look.STEEL_DARK, Kit.CAST).rod(0.040, 0.21, 0.008, 16)
	_part(parts, &"flap", flap, Vector3(0, BELT_Y, 0))
	var side_arrow := Kit.new()
	side_arrow.paint(Look.CHAR, Kit.PAINT).slab(Kit.arrow(0.20, 0.30, 0.40), 0.0, 0.004)
	side_arrow.move(Vector3(-0.012, 0.004, 0)).paint(Look.STEEL, Kit.STEEL).slab(Kit.arrow(0.115, 0.17, 0.40), 0.0, 0.002)
	_part(parts, &"side", side_arrow, Vector3(0, BELT_Y + 0.001, 0))


## 배운 종류를 그린 그림. 창에 끼우는 얇은 판이라 색 대신 모양으로 알린다.
static func lesson_card(mask: int) -> ArrayMesh:
	var key := "card%d" % mask
	if _cache.has(key):
		return _cache[key]
	var k := Kit.new()
	var flat := Basis.from_euler(Vector3(PI / 2, 0, 0))
	var put := func(x: float, y: float, z: float, spin: float = 0.0) -> void:
		k.at = Transform3D(flat * Basis.from_euler(Vector3(0, deg_to_rad(spin), 0)), Vector3(x, y, z))
	put.call(0, 0, 0)
	k.paint(Look.IVORY_LIGHT, Kit.PAPER).slab(Kit.rounded_rect(0.42, 0.235, 0.02), 0.0, 0.010)
	k.paint(Look.CHAR, Kit.PAPER)
	match mask:
		1:  # 말하는 것: 스피커와 소리 물결
			put.call(-0.11, 0, 0.010)
			k.slab(PackedVector2Array([Vector2(-0.045, -0.03), Vector2(0, -0.03), Vector2(0.045, -0.075), Vector2(0.045, 0.075), Vector2(0, 0.03), Vector2(-0.045, 0.03)]), 0, 0.003)
			for i in 3:
				var arc := PackedVector2Array()
				var r := 0.075 + i * 0.05
				for j in 9:
					arc.append(Vector2.from_angle(deg_to_rad(-42 + j * 10.5)) * (r + 0.011))
				for j in range(8, -1, -1):
					arc.append(Vector2.from_angle(deg_to_rad(-42 + j * 10.5)) * (r - 0.011))
				put.call(-0.07, 0, 0.010)
				k.slab(arc, 0, 0.003)
		2:  # 그림자 없는 것: 인터폰 옆 점선뿐인 그림자
			put.call(-0.06, 0.012, 0.010)
			k.slab(Kit.rounded_rect(0.13, 0.155, 0.02), 0, 0.003)
			put.call(-0.085, 0.012, 0.0135)
			k.paint(Look.IVORY_LIGHT, Kit.PAPER).slab(Kit.rounded_rect(0.034, 0.115, 0.012), 0, 0.001)
			k.paint(Look.CHAR, Kit.PAPER)
			for i in 3:
				put.call(0.045 + i * 0.045, -0.072 + i * 0.012, 0.010, 20)
				k.slab(Kit.rounded_rect(0.026, 0.014, 0.004), 0, 0.003)
			for i in 2:
				put.call(0.135, 0.0 + i * 0.045, 0.010)
				k.slab(Kit.rounded_rect(0.014, 0.026, 0.004), 0, 0.003)
		4:  # 거꾸로 가는 것: 되돌아 도는 화살표
			var u := PackedVector2Array()
			for j in 13:
				u.append(Vector2(0.05, 0) + Vector2.from_angle(deg_to_rad(-90 + j * 15)) * 0.068)
			u.append(Vector2(-0.05, 0.068))
			u.append(Vector2(-0.05, 0.104))
			u.append(Vector2(-0.135, 0.053))
			u.append(Vector2(-0.05, 0.002))
			u.append(Vector2(-0.05, 0.036))
			for j in range(12, -1, -1):
				u.append(Vector2(0.05, 0) + Vector2.from_angle(deg_to_rad(-90 + j * 15)) * 0.036)
			u.append(Vector2(-0.13, -0.036))
			u.append(Vector2(-0.13, -0.068))
			put.call(0.01, 0.02, 0.010)
			k.slab(u, 0, 0.003)
	_cache[key] = k.build(Look.fresh())
	return _cache[key]


## 폐기구. 바닥에 뚫린 구멍에서 이빨 달린 굴림대 둘이 물고 돈다.
static func _trash(k: Kit, parts: Dictionary) -> void:
	k.move(Vector3(0, 0.03, 0)).paint(Look.CHAR, Kit.CAST).box(Vector3(0.97, 0.06, 0.97), 0.012, 1)
	k.move(Vector3(0, 0.062, 0)).paint(Look.BLACK.darkened(0.6), Kit.RUBBER).box(Vector3(0.80, 0.004, 0.80), 0.0)
	for d in 4:
		k.push(Vector3.ZERO, Vector3(0, turn(d), 0))
		k.move(Vector3(0.445, 0.175, 0)).paint(Look.RUST, Kit.PAINT).box(Vector3(0.060, 0.29, 0.95), 0.012, 1)
		k.move(Vector3(0.443, 0.330, 0)).paint(Look.STEEL_DARK, Kit.STEEL).box(Vector3(0.090, 0.024, 0.97), 0.008, 1)
		k.move(Vector3(0.477, 0.18, 0), Vector3(0, 90, 0)).hazard(0.94, 0.13)
		# 안쪽으로 기운 미끄럼판
		k.move(Vector3(0.365, 0.255, 0), Vector3(0, 0, 52)).paint(Look.STEEL, Kit.STEEL).box(Vector3(0.17, 0.012, 0.70), 0.0)
		k.pop()
	for x: float in [-0.43, 0.43]:
		k.move(Vector3(x, 0.33, -0.43)).paint(Look.CHAR, Kit.CAST).rod(0.030, 0.62, 0.008, 12)
	k.move(Vector3(0, 0.80, -0.43)).paint(Look.OCHRE, Kit.PAINT).box(Vector3(0.92, 0.26, 0.035), 0.012, 2)
	k.move(Vector3(0, 0.80, -0.411)).paint(Look.BLACK, Kit.PAINT).text("폐 기", 0.17, 0.004)
	k.move(Vector3(0, 0.80, -0.449), Vector3(0, 180, 0)).text("폐 기", 0.17, 0.004)
	for side: float in [-1.0, 1.0]:
		var roll := Kit.new()
		roll.move(Vector3(0, 0, -0.36), Vector3(90, 0, 0)).paint(Look.STEEL_DARK, Kit.CAST).rod(0.085, 0.72, 0.006, 18)
		for i in 9:
			roll.move(Vector3(0, 0, -0.33 + i * 0.076 + (0.038 if side > 0 else 0.0)), Vector3(90, i * 17.0, 0)).paint(Look.STEEL, Kit.STEEL).gear(0.150, 7, 0.030, 0.055)
		_part(parts, &"roll_l" if side < 0 else &"roll_r", roll, Vector3(side * 0.135, 0.165, 0))


## 알갱이 투입구. 왼쪽 바깥에 큰 저장통이 서고 칸 안의 상자로 이어진다.
static func _source_pellet(k: Kit, parts: Dictionary, dir: int) -> void:
	_feeder(k, dir, Look.MINT, Look.MINT_DEEP)
	# 저장통: 세 다리에 얹은 큰 고깔통
	k.push(Vector3(-1.45, 0, 0))
	for i in 4:
		var a := TAU * (i + 0.5) / 4.0
		var foot := Vector3(cos(a) * 0.70, 0, sin(a) * 0.70)
		k.move(foot).paint(Look.CHAR, Kit.CAST).box(Vector3(0.18, 0.03, 0.18), 0.008, 1)
		k.home().paint(Look.STEEL_DARK, Kit.PAINT).tube(PackedVector3Array([foot, Vector3(cos(a) * 0.66, 1.45, sin(a) * 0.66)]), 0.040, 10)
	for y: float in [0.50, 1.0]:
		k.move(Vector3(0, y, 0), Vector3(0, 45, 0)).paint(Look.STEEL_DARK, Kit.PAINT)
		for d in 4:
			k.move(Vector3(0, y, 0) + way(d) * 0.485, Vector3(0, turn(d), 0)).box(Vector3(0.03, 0.03, 0.96), 0.006, 1)
	k.move(Vector3.ZERO).paint(Look.IVORY, Kit.PAINT).lathe([
		Vector2(0.11, 0.62), Vector2(0.13, 0.72), Vector2(0.74, 1.42), Vector2(0.76, 1.50), Vector2(0.76, 2.30), Vector2(0.72, 2.36), Vector2(0.20, 2.52), Vector2(0, 2.54)], 48, 30.0)
	for y: float in [1.50, 1.88, 2.26]:
		k.move(Vector3(0, y, 0)).paint(Look.STEEL_DARK, Kit.PAINT).pipe(0.785, 0.75, 0.05, 48)
	k.move(Vector3(0.30, 2.42, 0.30)).paint(Look.CHAR, Kit.CAST).rod(0.10, 0.07, 0.01, 18)
	# 속이 보이는 긴 창
	k.move(Vector3(0.0, 1.90, 0.752)).paint(Look.STEEL_DARK, Kit.CAST).box(Vector3(0.16, 0.66, 0.045), 0.015, 2)
	k.move(Vector3(0.0, 1.74, 0.768)).paint(Look.PELLET, Kit.PLASTIC).box(Vector3(0.10, 0.28, 0.026), 0.006, 1)
	k.move(Vector3(0.0, 2.03, 0.768)).paint(Look.BLACK, Kit.GLASS).box(Vector3(0.10, 0.30, 0.026), 0.006, 1)
	k.move(Vector3(0.44, 1.86, 0.625), Vector3(0, 35, 0)).paint(Look.MINT_DEEP, Kit.PAINT).text("원 료", 0.22, 0.012)
	# 사다리
	for x: float in [-0.13, 0.13]:
		k.move(Vector3(-0.46 + x, 1.25, 0.80), Vector3(0, 0, 0)).paint(Look.OCHRE, Kit.PAINT).box(Vector3(0.028, 2.30, 0.028), 0.006, 1)
	for i in 8:
		k.move(Vector3(-0.46, 0.30 + i * 0.27, 0.80)).box(Vector3(0.26, 0.022, 0.022), 0.005, 1)
	# 칸으로 내려가는 관
	k.move(Vector3(0, 0.50, 0)).paint(Look.STEEL_DARK, Kit.CAST).rod(0.16, 0.13, 0.012, 22)
	k.home().paint(Look.STEEL, Kit.STEEL).duct(PackedVector3Array([Vector3(0, 0.60, 0), Vector3(0, 0.40, 0), Vector3(0.62, 0.40, 0), Vector3(0.62, 1.16, 0), Vector3(1.28, 1.16, 0), Vector3(1.28, 1.0, 0)]), 0.075, 0.14, 16)
	k.pop()
	# 칸 위의 작은 깔때기
	k.move(Vector3(-0.17, 0, 0)).paint(Look.IVORY_LIGHT, Kit.PAINT).lathe([
		Vector2(0.12, 0.62), Vector2(0.13, 0.68), Vector2(0.29, 0.88), Vector2(0.30, 0.97), Vector2(0.315, 0.985), Vector2(0.285, 0.985), Vector2(0.275, 0.89)], 30, 30.0)
	k.paint(Look.PELLET.darkened(0.4), Kit.PLASTIC).lathe([Vector2(0.28, 0.91), Vector2(0, 0.91)], 30)
	var beads := Kit.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in 130:
		var p := Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * 0.255
		beads.paint(Look.PELLET.darkened(rng.randf_range(0, 0.12)), Kit.PLASTIC).bead(Vector3(p.x, 0.05 * (1.0 - p.length() / 0.255) + rng.randf_range(-0.004, 0.014), p.y), 0.028)
	_part(parts, &"beads", beads, Vector3(-0.17, 0.92, 0))


## 투입구 두 곳이 같이 쓰는 칸 상자
static func _feeder(k: Kit, dir: int, body: Color, deep: Color) -> void:
	k.move(Vector3(-0.03, 0.04, 0)).paint(Look.CHAR, Kit.CAST).box(Vector3(0.90, 0.08, 0.88), 0.012, 1)
	k.move(Vector3(-0.09, 0.35, 0)).paint(body, Kit.PAINT).box(Vector3(0.74, 0.56, 0.84), 0.032, 3)
	k.move(Vector3(-0.20, 0.34, 0.424)).louver(0.34, 0.24, 6, deep)
	k.move(Vector3(0.12, 0.44, 0.424)).paint(Look.OCHRE, Kit.PAINT).box(Vector3(0.12, 0.10, 0.008), 0.0)
	k.move(Vector3(0.12, 0.44, 0.430)).paint(Look.BLACK, Kit.PAINT).text("!", 0.08, 0.002)
	k.move(Vector3(0.12, 0.30, 0.424), Vector3(90, 0, 0)).stop_button(0.030)
	_outlet(k, way(dir) * 0.5, dir, 0.68, body, deep)


## 구리선 투입구. 왼쪽 바깥에 나무 전선 드럼이 돌고, 칸 안에서 뭉치로 잘려 나온다.
static func _source_wire(k: Kit, parts: Dictionary, dir: int) -> void:
	_feeder(k, dir, Look.IVORY, Look.TAN)
	const X := -1.38
	const Y := 0.90
	# 드럼을 올린 쇠 받침
	for z: float in [-0.60, 0.60]:
		var side := Kit.round_poly(PackedVector2Array([Vector2(-0.55, 0), Vector2(0.55, 0), Vector2(0.10, 0.92), Vector2(-0.10, 0.92)]), 0.04, 2)
		k.move(Vector3(X, 0.03, z)).paint(Look.OCHRE, Kit.PAINT).loaf(side, 0.05, 0.010)
		k.move(Vector3(X, 0.36, z)).paint(Look.BLACK, Kit.RUBBER).loaf(Kit.round_poly(PackedVector2Array([Vector2(-0.24, -0.18), Vector2(0.24, -0.18), Vector2(0.06, 0.20), Vector2(-0.06, 0.20)]), 0.03, 2), 0.054, 0.0)
		k.move(Vector3(X, Y, z - 0.05), Vector3(90, 0, 0)).paint(Look.CHAR, Kit.CAST).rod(0.09, 0.10, 0.010, 18)
	k.move(Vector3(X, 0.045, 0)).paint(Look.OCHRE, Kit.PAINT).box(Vector3(1.10, 0.05, 1.18), 0.010, 1)
	var spool := Kit.new()
	for z: float in [-0.46, 0.40]:
		# 널빤지로 짠 옆판
		for i in 9:
			var x := (i - 4) * 0.166
			var h := sqrt(maxf(0.0, 0.75 * 0.75 - x * x))
			var hh := sqrt(maxf(0.0, 0.75 * 0.75 - pow(absf(x) + 0.080, 2.0)))
			spool.move(Vector3(x, 0, z + 0.03)).paint(Look.WOODY.darkened(0.10 * ((i * 5) % 3)), Kit.WOOD).loaf(PackedVector2Array([
				Vector2(-0.080, -(hh if x < 0 else h)), Vector2(0.080, -(h if x < 0 else hh)), Vector2(0.080, h if x < 0 else hh), Vector2(-0.080, hh if x < 0 else h)]), 0.052, 0.006)
		for i in 8:
			var a := TAU * i / 8.0
			spool.move(Vector3(cos(a) * 0.42, sin(a) * 0.42, z + (0.056 if z > 0 else 0.004)), Vector3(90 if z > 0 else -90, 0, 0)).paint(Look.STEEL_DARK, Kit.CAST).bolt(0.026)
		spool.move(Vector3(0, 0, z + (0.055 if z > 0 else -0.005)), Vector3(90, 0, 0)).paint(Look.STEEL_DARK, Kit.CAST).rod(0.15, 0.012, 0.003, 20)
	spool.move(Vector3(0, 0, -0.42), Vector3(90, 0, 0)).paint(Look.COPPER_DARK, Kit.COPPER).rod(0.535, 0.84, 0.004, 48)
	spool.paint(Look.COPPER, Kit.COPPER).coil(0.545, 0.80, 21.0, 0.021, 6, 40)
	spool.move(Vector3(0, 0, -0.62), Vector3(90, 0, 0)).paint(Look.STEEL, Kit.STEEL).rod(0.045, 1.24, 0.008, 14)
	_part(parts, &"spool", spool, Vector3(X, Y, 0))
	# 선이 넘어가는 도르래와 칼날 상자
	k.home().paint(Look.COPPER, Kit.COPPER).tube(PackedVector3Array([Vector3(X, Y + 0.56, 0.06), Vector3(-0.50, 1.02, 0.06), Vector3(-0.30, 0.96, 0.06), Vector3(-0.16, 0.60, 0.06)]), 0.014, 7)
	for z: float in [-0.10, 0.22]:
		k.move(Vector3(-0.40, 0.62, z)).paint(Look.TAN, Kit.PAINT).box(Vector3(0.10, 0.44, 0.030), 0.010, 1)
	k.move(Vector3(-0.40, 0.90, -0.09), Vector3(90, 0, 0)).paint(Look.STEEL, Kit.STEEL).lathe([Vector2(0, 0), Vector2(0.115, 0), Vector2(0.115, 0.03), Vector2(0.085, 0.10), Vector2(0.085, 0.20), Vector2(0.115, 0.27), Vector2(0.115, 0.30), Vector2(0, 0.30)], 24, 20.0)
	k.move(Vector3(-0.06, 0.70, 0.06)).paint(Look.TAN, Kit.PAINT).box(Vector3(0.24, 0.16, 0.34), 0.020, 2)


## 출하구. 굴림대가 깔린 문턱과 문틀, 트럭이 없으면 내려오는 막대.
static func _gate(k: Kit, parts: Dictionary, dir: int) -> void:
	k.move(Vector3(0.05, 0.04, 0)).paint(Look.CHAR, Kit.CAST).box(Vector3(1.0, 0.08, 0.92), 0.012, 1)
	k.move(Vector3(0.05, 0.185, 0)).paint(Look.TAN, Kit.PAINT).box(Vector3(0.98, 0.23, 0.86), 0.016, 1)
	for i in 10:
		k.move(Vector3(-0.42 + i * 0.104, BELT_Y - 0.036, -0.37), Vector3(90, 0, 0)).paint(Look.STEEL, Kit.STEEL).rod(0.036, 0.74, 0.004, 12)
	for z: float in [-0.44, 0.44]:
		k.move(Vector3(0.06, 0.36, z)).paint(Look.OCHRE, Kit.PAINT).box(Vector3(1.08, 0.14, 0.09), 0.020, 2)
		k.move(Vector3(0.06, 0.36, z + 0.046 * signf(z)), Vector3(0, 0 if z > 0 else 180, 0)).hazard(1.0, 0.08)
	# 문틀
	for z: float in [-0.56, 0.56]:
		k.move(Vector3(0.52, 0.80, z)).paint(Look.IVORY, Kit.PAINT).box(Vector3(0.16, 1.60, 0.14), 0.024, 2)
		k.move(Vector3(0.52, 0.30, z * 1.13), Vector3(0, 0 if z > 0 else 180, 0)).hazard(0.15, 0.50)
	k.move(Vector3(0.52, 1.62, 0)).paint(Look.IVORY, Kit.PAINT).box(Vector3(0.24, 0.30, 1.32), 0.035, 3)
	k.move(Vector3(0.396, 1.62, 0), Vector3(0, -90, 0)).paint(Look.MINT_DEEP, Kit.PAINT).box(Vector3(0.80, 0.22, 0.012), 0.004, 1)
	k.move(Vector3(0.388, 1.62, 0), Vector3(0, -90, 0)).paint(Look.IVORY_LIGHT, Kit.PAINT).text("출 하", 0.17, 0.004)
	k.move(Vector3(0.52, 1.772, 0), Vector3(-90, -90, 0)).paint(Look.MINT_DEEP, Kit.PAINT).text("출 하", 0.20, 0.006)
	# 비닐 발
	k.move(Vector3(-0.24, BELT_Y + 0.002, 0), Vector3(0, turn(dir), 0)).paint(Look.IVORY_LIGHT, Kit.PAINT).slab(Kit.arrow(0.34, 0.42, 0.42), 0.0, 0.004)
	var bar := Kit.new()
	bar.move(Vector3(0, 0, 0)).paint(Look.IVORY_LIGHT, Kit.PAINT).box(Vector3(0.045, 0.075, 0.98), 0.012, 1)
	for i in 5:
		bar.move(Vector3(0, 0.0, -0.38 + i * 0.19)).paint(Look.OCHRE, Kit.PAINT).box(Vector3(0.049, 0.079, 0.085), 0.012, 1)
	_part(parts, &"bar", bar, Vector3(0.44, 0.52, 0))
	# 대기등: 트럭이 서 있으면 켜진다
	k.move(Vector3(0.44, 1.86, -0.50)).paint(Look.CHAR, Kit.CAST).rod(0.07, 0.03, 0.006, 16)
	var lamp := Kit.new()
	lamp.paint(Look.IVORY_LIGHT, Kit.PLASTIC).dome(0.058, 0.09, 18, 6)
	_part(parts, &"lamp", lamp, Vector3(0.44, 1.89, -0.50))


## 지하 벨트의 굴 어귀. dir 쪽으로 흐르는 입구는 뒤쪽이 트여 있고 앞쪽이 땅으로 내려간다. 출구는 같은 모양을 돌려 세운다.
## 경사로의 고무는 belt_layer가 다른 벨트와 같이 흘린다. 고무 발(curtain)은 물건이 지날 때 들썩인다.
static func _tunnel(k: Kit, parts: Dictionary, dir: int, out: bool) -> void:
	k.push(Vector3.ZERO, Vector3(0, turn(dir + (2 if out else 0)), 0))
	k.move(Vector3(0, 0.012, 0)).paint(Look.CHAR, Kit.CAST).box(Vector3(0.98, 0.024, 0.98), 0.008, 1)
	# 속은 캄캄하다
	k.move(Vector3.ZERO).paint(Look.BLACK.darkened(0.8), Kit.RUBBER).loaf(PackedVector2Array([Vector2(0.02, 0.02), Vector2(0.44, 0.02), Vector2(0.44, 0.16), Vector2(0.265, 0.56), Vector2(0.02, 0.56)]), 0.82, 0.0)
	# 두 옆벽: 어귀에서는 벨트 틀 높이, 안쪽은 지붕까지
	var side := Kit.round_poly(PackedVector2Array([Vector2(-0.50, 0.02), Vector2(0.485, 0.02), Vector2(0.485, 0.16), Vector2(0.29, 0.585), Vector2(-0.10, 0.585), Vector2(-0.16, 0.385), Vector2(-0.50, 0.385)]), 0.02, 2)
	for z: float in [-0.445, 0.445]:
		k.move(Vector3(0, 0, z)).paint(Look.MINT_DEEP, Kit.PAINT).loaf(side, 0.075, 0.010)
		k.move(Vector3(-0.30, 0.20, z + 0.040 * signf(z)), Vector3(0, 0 if z > 0 else 180, 0)).hazard(0.36, 0.09)
	# 지붕: 반반한 위와 땅으로 눕는 비탈
	k.fray = 0.035
	k.move(Vector3(0.095, 0.600, 0)).paint(Look.MINT_DEEP.darkened(0.18), Kit.PAINT).box(Vector3(0.42, 0.045, 0.985), 0.016, 2)
	k.move(Vector3(0.392, 0.378, 0), Vector3(0, 0, -65.0)).box(Vector3(0.49, 0.040, 0.955), 0.014, 2)
	k.fray = 0.0
	k.move(Vector3(0.306, 0.604, 0)).paint(Look.OCHRE, Kit.PAINT).box(Vector3(0.035, 0.052, 0.990), 0.010, 1)
	# 어귀의 빗금 이마
	k.move(Vector3(-0.112, 0.560, 0)).paint(Look.CHAR, Kit.CAST).box(Vector3(0.040, 0.11, 0.985), 0.010, 1)
	k.move(Vector3(-0.134, 0.560, 0), Vector3(0, -90, 0)).hazard(0.96, 0.085)
	# 지붕 위 큰 화살표. 입구는 굴 안으로, 출구는 굴 밖으로
	k.move(Vector3(0.095, 0.624, 0), Vector3(0, 180 if out else 0, 0)).paint(Look.IVORY_LIGHT, Kit.PLASTIC).slab(Kit.arrow(0.32, 0.52, 0.40), 0.0, 0.004)
	k.pop()
	var curtain := Kit.new()
	for i in 8:
		curtain.move(Vector3(0.006 * (i & 1), -0.155, (i - 3.5) * 0.098), Vector3(0, 0, 2.5 * sin(i * 2.3)))
		curtain.paint(Color("5d594f").darkened(0.16 * (i & 1)), Kit.RUBBER).box(Vector3(0.012, 0.31, 0.092), 0.004, 1)
	var spin := Basis.from_euler(Vector3(0, deg_to_rad(turn(dir + (2 if out else 0))), 0))
	_part(parts, &"curtain", curtain, spin * Vector3(-0.085, 0.525, 0))


## 땅속 길. 바닥에 칠한 점선이고 +x로 reach칸을 간다. 입구 칸 가운데가 원점이다.
static func tunnel_trail(reach: int) -> ArrayMesh:
	var key := "trail%d" % reach
	if not _cache.has(key):
		var k := Kit.new()
		k.paint(Look.IVORY_LIGHT.darkened(0.06), Kit.PLASTIC)
		var from := 0.56
		var to := reach - 0.56
		var n := maxi(1, int(round((to - from) / 0.25)))
		for i in n:
			var x := from + (i + 0.5) * (to - from) / n
			if i % 4 == 2 or n == 1:
				k.move(Vector3(x, 0.010, 0)).slab(Kit.chevron(0.15, 0.30, 0.075), 0.0, 0.0)
			else:
				k.move(Vector3(x, 0.010, 0)).slab(Kit.rounded_rect(0.13, 0.060, 0.01, 1), 0.0, 0.0)
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.roughness = 0.9
		_cache[key] = k.build(m)
	return _cache[key]


## 땅 위로 나가는 뒷문. 셔터(door)가 말려 올라가고, 앞의 나무 상자에 받은 물건이 쌓인다(heap). 상자 앞 판(tally)에 남은 자리를 표시한다.
static func _back_door(k: Kit, parts: Dictionary) -> void:
	k.move(Vector3(0.0, 0.012, 0)).paint(Look.CHAR, Kit.CAST).box(Vector3(0.98, 0.024, 0.98), 0.008, 1)
	# 문틀과 셔터 통
	k.fray = 0.040
	for z: float in [-0.57, 0.57]:
		k.move(Vector3(0.46, 0.78, z)).paint(Look.SLATE, Kit.PAINT).box(Vector3(0.18, 1.56, 0.13), 0.020, 2)
	k.move(Vector3(0.46, 1.56, 0)).paint(Look.SLATE, Kit.PAINT).box(Vector3(0.36, 0.30, 1.30), 0.050, 3)
	k.fray = 0.0
	for z: float in [-0.57, 0.57]:
		k.move(Vector3(0.366, 0.30, z), Vector3(0, -90, 0)).hazard(0.12, 0.44)
	_name_tag(k, "뒷문", Vector3(0.275, 1.56, 0), Vector3(0, -90, 0), 0.15)
	_name_tag(k, "뒷문", Vector3(0.46, 1.715, 0), Vector3(-90, 0, 0), 0.17)
	_name_tag(k, "뒷문", Vector3(0.46, 1.56, 0.660), Vector3.ZERO, 0.12)
	# 문 너머: 땅 위로 올라가는 계단이 어둠 속에 있다
	k.move(Vector3(0.60, 0.72, 0)).paint(Look.BLACK.darkened(0.7), Kit.RUBBER).box(Vector3(0.05, 1.42, 1.02), 0.0)
	for i in 4:
		k.move(Vector3(0.565 - i * 0.004, 0.09 + i * 0.20, 0)).paint(Look.CONCRETE.darkened(0.25 + 0.14 * i), Kit.CONCRETE).box(Vector3(0.05, 0.10, 1.00), 0.004, 1)
	# 나무 상자. 벨트보다 낮아서 물건이 굴러 떨어진다.
	k.move(Vector3(-0.09, 0.045, 0)).paint(Look.WOODY.darkened(0.25), Kit.WOOD).box(Vector3(0.78, 0.030, 0.84), 0.004, 1)
	for z: float in [-0.415, 0.415]:
		for i in 2:
			k.move(Vector3(-0.09, 0.115 + i * 0.125, z)).paint(Look.WOODY.darkened(0.06 * i), Kit.WOOD).box(Vector3(0.80, 0.105, 0.030), 0.005, 1)
	for x: float in [-0.48, 0.30]:
		for i in 2:
			k.move(Vector3(x, 0.115 + i * 0.125, 0)).paint(Look.WOODY.darkened(0.05 + 0.06 * i), Kit.WOOD).box(Vector3(0.030, 0.105, 0.80), 0.005, 1)
		for z: float in [-0.385, 0.385]:
			k.move(Vector3(x + (0.026 if x < 0 else -0.026), 0.175, z)).paint(Look.WOODY.darkened(0.2), Kit.WOOD).box(Vector3(0.040, 0.27, 0.045), 0.004, 1)
	var door := Kit.new()
	for i in 13:
		door.move(Vector3(0, -0.055 - i * 0.108, 0)).paint(Look.STEEL_DARK.lightened(0.10 * (i & 1)), Kit.PAINT).box(Vector3(0.034, 0.104, 1.02), 0.012, 1)
	door.move(Vector3(-0.02, -1.41, 0)).paint(Look.OCHRE, Kit.PAINT).box(Vector3(0.060, 0.050, 1.02), 0.012, 1)
	_part(parts, &"door", door, Vector3(0.44, 1.44, 0))
	# 잠겨 있는 동안 걸린 쇠사슬과 자물쇠
	var lock := Kit.new()
	for s: float in [-1.0, 1.0]:
		for i in 9:
			var t := (i + 0.5) / 9.0
			lock.move(Vector3(0, 0.30 * t - 0.03, s * 0.50 * t), Vector3(90 * (i & 1), 0, 58.0 * s)).paint(Look.STEEL, Kit.STEEL).ring(0.030, 0.009, 5, 10)
	lock.move(Vector3(-0.02, -0.10, 0)).paint(Color("b08a3a"), Kit.STEEL).box(Vector3(0.05, 0.13, 0.13), 0.014, 2)
	lock.move(Vector3(-0.02, -0.03, 0), Vector3(0, 0, 90)).paint(Look.STEEL, Kit.CHROME).ring(0.045, 0.012, 6, 14)
	_part(parts, &"lock", lock, Vector3(0.40, 0.72, 0))
	# 쌓이는 물건 더미
	var heap := Kit.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	for i in 14:
		var at := Vector3(-0.30 + 0.20 * (i % 4) + rng.randf_range(-0.03, 0.03), -0.02 + 0.035 * (i / 5) + rng.randf_range(0, 0.02), -0.28 + 0.19 * (i / 4) + rng.randf_range(-0.03, 0.03))
		heap.push(at, Vector3(rng.randf_range(-24, 24), rng.randf_range(0, 360), rng.randf_range(-24, 24)))
		match i % 3:
			0:
				heap.paint(Look.IVORY, Kit.PLASTIC).box(Vector3(0.24, 0.060, 0.23), 0.018, 1)
				heap.move(Vector3(-0.06, 0.050, 0)).paint(Look.IVORY_LIGHT, Kit.PLASTIC).box(Vector3(0.07, 0.045, 0.21), 0.018, 1)
				heap.move(Vector3(0.05, 0.034, 0.02)).paint(Look.CHAR, Kit.PLASTIC).box(Vector3(0.08, 0.010, 0.10), 0.0)
			1:
				heap.paint(Color("ef9257"), Kit.PLASTIC).ring(0.095, 0.024, 6, 16)
				heap.move(Vector3(0, 0.035, 0)).ring(0.090, 0.024, 6, 16)
			2:
				heap.paint(Look.STEEL.lightened(0.2), Kit.PLASTIC).lathe([Vector2(0.05, 0), Vector2(0.115, 0.05), Vector2(0.115, 0.065), Vector2(0.09, 0.065), Vector2(0.03, 0.03), Vector2(0, 0.045)], 16)
		heap.pop()
	_part(parts, &"heap", heap, Vector3(-0.09, 0.08, 0))
	# 상자 앞에 못질한 판. 무늬는 tally.gdshader가 그린다.
	k.move(Vector3(-0.09, 0.225, 0.446), Vector3(-14, 0, 0)).paint(Look.BLACK, Kit.PLASTIC).box(Vector3(0.74, 0.20, 0.014), 0.006, 1)
	var tally := Kit.new()
	tally.paint(Look.IVORY_LIGHT, Kit.PLASTIC).box(Vector3(0.70, 0.165, 0.002), 0.0)
	parts[&"tally"] = {"kit": tally, "at": Vector3(-0.09, 0.225, 0.446) + Basis.from_euler(Vector3(deg_to_rad(-14), 0, 0)) * Vector3(0, 0, 0.0085), "in": &"", "clear": false}
	# 문이 열리면 켜지는 등
	k.move(Vector3(0.30, 1.72, 0.50)).paint(Look.CHAR, Kit.CAST).rod(0.07, 0.03, 0.006, 16)
	var lamp := Kit.new()
	lamp.paint(Look.IVORY_LIGHT, Kit.PLASTIC).dome(0.058, 0.09, 18, 6)
	_part(parts, &"lamp", lamp, Vector3(0.30, 1.75, 0.50))
