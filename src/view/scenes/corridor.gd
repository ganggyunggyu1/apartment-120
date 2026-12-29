extends Node3D
## 101동 12층 복도. 90년대 복도식 아파트의 문 줄과 난간, 그 너머의 밤 동네.
## 진짜 101동 뒷벽(북쪽) 12층 자리에 같은 축척으로 세워서, 난간 밖에는 city.gd의 동네가 그대로 보인다.
## 안쪽 치수는 미터다. +x가 걸어가는 쪽, 문이 달린 벽이 z=0, 난간이 z=1.5. 우리 집 현관 가운데가 x=0이다.

const Kit := preload("res://src/view/mesh_kit.gd")
const Look := preload("res://src/view/look.gd")
const Shell := preload("res://src/view/shell.gd")
const Tower := preload("res://src/view/tower.gd")

const FILE := "res://src/view/scenes/corridor.gd"
const LAYER := 8                       ## 이 복도만 비추는 등이 보는 층. 공장 등은 닿지 않는다
const S := Tower.SCALE * Tower.FLOOR_H / 2.70    ## 1미터의 길이(칸)
const HOUSE := 91                      ## 1204호(아래에서 12층, 왼쪽에서 네 번째)
const PITCH := 5.9                     ## 한 집의 폭
const FROM := -11.0
const TO := 17.2                       ## 복도 끝
const HIGH := 2.42
const EDGE := 1.50                     ## 난간 안쪽
const LAMPS: Array[float] = [-5.75, 0.15, 6.05, 11.95, 16.2]

const LOW := Color("4b635d")
const PALE := Color("b7ae95")
const TILE := Color("77766e")
const DOOR := Color("46646a")

var camera := Camera3D.new()

var _panes: Array[ShaderMaterial] = []     # 집마다 부엌 창. 차례는 _build의 집 순서
var _button: Node3D
var _call: StandardMaterial3D              # 통화등
var _peep: StandardMaterial3D              # 현관 구멍
var _lamps: Array[OmniLight3D] = []
var _leak := OmniLight3D.new()
var _bulbs: ShaderMaterial
var _tv: ShaderMaterial


func _init() -> void:
	var at := Tower.place_of(HOUSE)
	var back := Tower.STAND.z - Tower.DEPTH * Tower.SCALE
	transform = Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * S), Vector3(at.x, at.y + 0.022, back - 0.050))
	var kits := Kit.stored("corridor", FILE, _kits)
	var skin := Look.new_surface(0.6, 0.95, 2.4)
	_bulbs = Look.new_surface(0.0, 0.0, 1.0)
	_mesh(kits[0], skin)
	_mesh(kits[1], _bulbs, false)
	_homes()
	_door_parts()
	_light()
	camera.fov = 56.0
	camera.near = 0.012
	camera.far = 420.0
	add_child(camera)


func _mesh(k: Kit, mat: Material, shadow := true) -> MeshInstance3D:
	var node := Shell.add_mesh(self, k, mat, shadow)
	node.layers = LAYER
	return node


# ---------------------------------------------------------------- 바깥이 부르는 것

## 눈의 자리와 바라보는 점(미터)
func look(eye: Vector3, at: Vector3, roll := 0.0) -> void:
	camera.position = eye
	camera.basis = Basis.looking_at(at - eye) * Basis(Vector3.BACK, roll)


## 벨. press는 눌린 정도, on은 통화등 밝기
func ring(press: float, on: float) -> void:
	_button.position.z = 0.088 - 0.013 * press
	_call.emission_energy_multiplier = 3.2 * on


## 현관 구멍. 0이면 누가 안에서 내다본다.
func peep(open: float) -> void:
	_peep.emission_energy_multiplier = 2.6 * open


## 우리 집 부엌 창에 비치는 사람. x는 창 안 자리 0~1, near는 유리에 가까운 정도
func shade(x: float, near: float, amount: float) -> void:
	_panes[1].set_shader_parameter("who", Vector3(x, near, amount))
	var inside := smoothstep(-0.15, 0.15, x) * (1.0 - smoothstep(0.85, 1.15, x))
	_leak.light_energy = 0.05 * (1.0 - 0.55 * inside * near * amount)


## 우리 집에 아무도 없다. 부엌 창과 현관 구멍이 어둡다.
func move_out() -> void:
	_panes[1].set_shader_parameter("level", 0.0)
	_leak.light_energy = 0.0
	peep(0.0)


func animate(t: float) -> void:
	# 저쪽 끝 등 하나가 떤다. 어느 집은 텔레비전만 켜 두었다.
	var weak := 0.35 if fposmod(t * 1.0, 3.7) < 0.09 or fposmod(t + 0.2, 3.7) < 0.05 else 1.0
	_lamps[3].light_energy = _lamps[2].light_energy * weak
	_tv.set_shader_parameter("level", 0.40 + 0.16 * sin(t * 7.0) * sin(t * 2.3) + 0.08 * sin(t * 17.0))


# ---------------------------------------------------------------- 빛

func _light() -> void:
	for i in LAMPS.size():
		var l := OmniLight3D.new()
		l.position = Vector3(LAMPS[i], HIGH - 0.24, 0.80)
		l.light_color = Color("ffe0b6")
		l.light_cull_mask = LAYER
		l.shadow_caster_mask = LAYER
		l.omni_range = 5.6 * S
		l.omni_attenuation = 0.9
		l.light_energy = 0.30
		l.light_specular = 0.5
		l.shadow_enabled = i in [1, 2]
		l.shadow_bias = 0.012
		l.shadow_normal_bias = 0.6
		l.shadow_blur = 1.4
		add_child(l)
		_lamps.append(l)
	# 우리 집 부엌 창에서 새는 빛
	_leak.position = Vector3(1.98, 1.62, 0.34)
	_leak.light_color = Color("ffcb92")
	_leak.light_cull_mask = LAYER
	_leak.omni_range = 1.9 * S
	_leak.omni_attenuation = 0.8
	_leak.light_specular = 0.0
	add_child(_leak)
	# 이 뒤편에서는 이웃 동의 등진 면만 보인다. 공장 쪽 밤빛이 닿지 않아 까맣게 죽지 않게 조금 받쳐 준다
	var far := DirectionalLight3D.new()
	far.basis = Basis.looking_at(Vector3(0.95, -0.30, -0.80))
	far.light_color = Color("8fa9cf")
	far.light_energy = 0.34
	far.light_cull_mask = 2
	far.light_specular = 0.1
	add_child(far)
	# 바깥 밤빛이 난간과 천장 끝을 훑는다
	var night := DirectionalLight3D.new()
	night.basis = Basis.looking_at(Vector3(0.45, -0.38, -1.0))
	night.light_color = Color("7f9ccb")
	night.light_energy = 0.16
	night.light_cull_mask = LAYER
	night.light_specular = 0.3
	add_child(night)


# ---------------------------------------------------------------- 집마다 다른 것

func _homes() -> void:
	# [방 불 세기, 색]. 0이 앞집(왼쪽), 1이 우리 집
	var rooms: Array[Array] = [[0.0, Color("ffc98a")], [0.92, Color("ffb765")], [0.62, Color("dfeee4")], [0.45, Color("6f9fd8")], [0.0, Color("ffc98a")]]
	for i in rooms.size():
		var m := ShaderMaterial.new()
		m.shader = preload("res://src/view/scenes/pane.gdshader")
		m.set_shader_parameter("level", rooms[i][0])
		m.set_shader_parameter("tone", rooms[i][1])
		m.set_shader_parameter("ratio", 1.64 / 1.02)
		m.set_shader_parameter("seed", float(i) * 1.7)
		_panes.append(m)
		var quad := QuadMesh.new()
		quad.size = Vector2(1.64, 1.02)
		quad.material = m
		var node := MeshInstance3D.new()
		node.mesh = quad
		node.layers = LAYER
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.position = Vector3((i - 1) * PITCH + 1.98, 1.56, -0.055)
		add_child(node)
	_tv = _panes[3]


func _dot(at: Vector3, r: float, c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Look.CHAR
	m.roughness = 0.3
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = 0.0
	var k := Kit.new()
	k.move(Vector3.ZERO, Vector3(90, 0, 0)).rod(r, 0.004, 0.0015, 20)
	_mesh(k, m, false).position = at
	return m


## 움직이거나 켜지는 것: 벨 단추, 통화등, 현관 구멍
func _door_parts() -> void:
	var b := Kit.new()
	b.move(Vector3(0, 0, -0.02), Vector3(90, 0, 0)).paint(Look.IVORY_LIGHT, Kit.PLASTIC).rod(0.024, 0.022, 0.006, 28)
	b.move(Vector3(0, 0, 0.0025), Vector3(90, 0, 0)).paint(Look.OCHRE, Kit.PLASTIC).ring(0.0125, 0.0014, 6, 24)
	_button = _mesh(b, Look.new_surface(0.0, 0.2, 2.0))
	_button.position = Vector3(BELL.x, BELL.y - 0.052, 0.088)
	_call = _dot(BELL + Vector3(0.036, 0.083, 0.068), 0.0052, Color("ffcf8a"))
	_peep = _dot(Vector3(0, 1.49, 0.052), 0.0115, Color("ffd9a0"))
	_peep.emission_energy_multiplier = 2.6


# ---------------------------------------------------------------- 짓기

const BELL := Vector3(-0.74, 1.40, 0.0)


func _kits() -> Array:
	var k := Kit.new()
	var lit := Kit.new()
	_shell(k)
	for i in range(-1, 4):
		_front(k, i)
	for x in LAMPS:
		k.move(Vector3(x, HIGH - 0.035, 0.80)).paint(Look.STEEL, Kit.CHROME).rod(0.150, 0.035, 0.008, 28)
		lit.paint(Color("ffdcab"), Kit.GLOW).move(Vector3(x, HIGH - 0.125, 0.80)).lathe([Vector2(0.0, 0.0), Vector2(0.075, 0.008), Vector2(0.120, 0.040), Vector2(0.132, 0.092)], 26, 70.0)
	_end(k, lit)
	_things(k)
	return [k, lit]


## 바닥, 벽, 천장, 난간. 집과 집 사이마다 보와 기둥이 지나가 깊이가 읽힌다.
func _shell(k: Kit) -> void:
	var mid := (FROM + TO) * 0.5
	var long := TO - FROM
	# 벽: 아래는 어두운 칠, 위는 미색. 사이에 띠
	for i in range(-2, 4):
		var x0 := i * PITCH - 1.45
		var hole := [x0 + 2.58, x0 + 4.28]     # 부엌 창
		k.paint(LOW, Kit.PAINT)
		Shell.block(k, Vector3(x0, 0, -0.16), Vector3(x0 + PITCH, 1.02, 0))
		k.paint(PALE, Kit.CONCRETE)
		Shell.block(k, Vector3(x0, 1.02, -0.16), Vector3(hole[0], HIGH, 0))
		Shell.block(k, Vector3(hole[1], 1.02, -0.16), Vector3(x0 + PITCH, HIGH, 0))
		Shell.block(k, Vector3(hole[0], 2.10, -0.16), Vector3(hole[1], HIGH, 0))
	k.paint(Look.IVORY_DARK, Kit.PAINT)
	Shell.block(k, Vector3(FROM, 1.005, 0), Vector3(TO, 1.035, 0.006))
	k.paint(Look.CHAR, Kit.PAINT)
	Shell.block(k, Vector3(FROM, 0, 0), Vector3(TO, 0.10, 0.012), 0.003)
	# 바닥: 인조석 판과 놋쇠 줄눈, 난간 밑 물길
	var x := FROM
	var n := 0
	while x < TO:
		k.paint(TILE.darkened(0.05 * ((n * 7) % 3)), Kit.CONCRETE)
		Shell.block(k, Vector3(x, -0.24, -0.1), Vector3(minf(x + PITCH * 0.25, TO), 0.0, EDGE - 0.16))
		k.move(Vector3(x, 0.0008, (EDGE - 0.2) * 0.5)).paint(Color("8d7a4c"), Kit.STEEL).box(Vector3(0.008, 0.002, EDGE - 0.2), 0.0)
		x += PITCH * 0.25
		n += 1
	k.paint(TILE.darkened(0.45), Kit.CONCRETE)
	Shell.block(k, Vector3(FROM, -0.24, EDGE - 0.16), Vector3(TO, -0.035, EDGE + 0.02))
	# 천장
	k.paint(PALE.darkened(0.08), Kit.CONCRETE)
	Shell.block(k, Vector3(FROM, HIGH, -0.16), Vector3(TO, HIGH + 0.26, EDGE + 0.16))
	Shell.block(k, Vector3(FROM, HIGH - 0.16, EDGE + 0.02), Vector3(TO, HIGH, EDGE + 0.16), 0.01)
	# 난간벽과 손잡이
	k.paint(PALE.darkened(0.14), Kit.CONCRETE)
	Shell.block(k, Vector3(FROM, -0.24, EDGE), Vector3(TO, 0.98, EDGE + 0.14), 0.008)
	k.paint(Look.CONCRETE.lightened(0.05), Kit.CONCRETE)
	Shell.block(k, Vector3(FROM, 0.98, EDGE - 0.03), Vector3(TO, 1.04, EDGE + 0.17), 0.012)
	k.paint(Color("55605d"), Kit.PAINT)
	k.home().tube(PackedVector3Array([Vector3(FROM, 1.20, EDGE + 0.07), Vector3(TO, 1.20, EDGE + 0.07)]), 0.022, 10)
	x = FROM + 0.4
	while x < TO:
		k.move(Vector3(x, 1.03, EDGE + 0.07)).rod(0.012, 0.17, 0.0, 8)
		x += PITCH / 6.0
	for i in range(-2, 4):
		x = i * PITCH - 1.45
		# 보와 기둥, 빗물관
		k.paint(PALE.darkened(0.05), Kit.CONCRETE)
		Shell.block(k, Vector3(x - 0.10, HIGH - 0.20, 0), Vector3(x + 0.10, HIGH, EDGE + 0.1), 0.01)
		Shell.block(k, Vector3(x - 0.10, 0.9, EDGE + 0.005), Vector3(x + 0.10, HIGH, EDGE + 0.135), 0.01)
		k.move(Vector3(x + 0.24, -0.04, EDGE - 0.055)).paint(Color("8f948c"), Kit.PLASTIC).rod(0.045, HIGH + 0.04, 0.002, 16)
		for y: float in [0.35, 1.75]:
			k.move(Vector3(x + 0.24, y, EDGE - 0.055)).paint(Look.STEEL_DARK, Kit.STEEL).rod(0.049, 0.03, 0.003, 16)
	# 가스관: 천장 밑을 따라가며 집마다 내려온다
	k.paint(Look.OCHRE.darkened(0.12), Kit.PAINT)
	k.home().tube(PackedVector3Array([Vector3(FROM, HIGH - 0.27, 0.055), Vector3(TO, HIGH - 0.27, 0.055)]), 0.020, 10)


## 한 집의 앞: 현관문, 벨, 부엌 창과 방범살, 계량기, 연통. i=0이 우리 집이다.
func _front(k: Kit, i: int) -> void:
	var number := 1204 - i
	k.push(Vector3(i * PITCH, 0, 0))
	# 문틀과 철문
	k.paint(Color("7d8682"), Kit.PAINT)
	Shell.block(k, Vector3(-0.53, 0, -0.02), Vector3(-0.455, 2.10, 0.045), 0.006)
	Shell.block(k, Vector3(0.455, 0, -0.02), Vector3(0.53, 2.10, 0.045), 0.006)
	Shell.block(k, Vector3(-0.53, 2.03, -0.02), Vector3(0.53, 2.10, 0.045), 0.006)
	k.paint(Look.STEEL, Kit.STEEL)
	Shell.block(k, Vector3(-0.46, 0, -0.02), Vector3(0.46, 0.022, 0.06), 0.004)
	var c: Color = DOOR
	k.move(Vector3(0, 1.025, 0.012)).paint(c, Kit.PAINT).box(Vector3(0.905, 2.0, 0.05), 0.005, 2)
	for p: Array in [[1.44, 0.90], [0.52, 0.66]]:
		k.move(Vector3(0, p[0], 0.0385)).paint(c.lightened(0.06), Kit.PAINT).box(Vector3(0.66, p[1], 0.008), 0.004, 2)
		k.move(Vector3(0, p[0], 0.0435)).paint(c.darkened(0.05), Kit.PAINT).box(Vector3(0.58, float(p[1]) - 0.08, 0.004), 0.002, 1)
	# 손잡이와 보조 자물쇠
	k.move(Vector3(-0.37, 1.00, 0.040)).paint(Color("b3ab95"), Kit.PLASTIC).box(Vector3(0.062, 0.22, 0.010), 0.004, 2)
	k.move(Vector3(-0.37, 1.03, 0.044), Vector3(90, 0, 0)).rod(0.016, 0.040, 0.003, 16)
	k.move(Vector3(-0.37, 1.03, 0.084), Vector3(90, 0, 0)).lathe([Vector2(0.016, 0), Vector2(0.034, 0.010), Vector2(0.036, 0.026), Vector2(0.024, 0.036), Vector2(0, 0.038)], 24, 60.0)
	k.move(Vector3(-0.37, 0.945, 0.046), Vector3(90, 0, 0)).paint(Look.CHAR, Kit.CAST).rod(0.008, 0.002, 0.0, 12)
	k.move(Vector3(-0.375, 1.27, 0.040)).paint(Color("a3966f"), Kit.PLASTIC).box(Vector3(0.075, 0.105, 0.030), 0.008, 2)
	k.move(Vector3(-0.375, 1.27, 0.055), Vector3(90, 0, 0)).paint(Look.STEEL, Kit.PLASTIC).rod(0.017, 0.006, 0.002, 18)
	# 경첩, 현관 구멍 테, 우유 넣는 구멍, 호수판
	for y: float in [0.30, 1.05, 1.80]:
		k.move(Vector3(0.462, y - 0.05, 0.048)).paint(Look.STEEL_DARK, Kit.STEEL).rod(0.011, 0.10, 0.002, 12)
	k.move(Vector3(0, 1.49, 0.046), Vector3(90, 0, 0)).paint(Color("c9b98a"), Kit.CHROME).ring(0.0145, 0.0038, 8, 24)
	k.move(Vector3(0, 0.30, 0.046)).paint(Color("a4a89f"), Kit.PAINT).box(Vector3(0.30, 0.13, 0.008), 0.004, 1)
	k.move(Vector3(0, 0.292, 0.051)).paint(Look.STEEL_DARK, Kit.STEEL).box(Vector3(0.25, 0.085, 0.006), 0.003, 1)
	k.move(Vector3(0, 1.80, 0.046)).paint(Look.IVORY_LIGHT, Kit.PLASTIC).box(Vector3(0.225, 0.088, 0.010), 0.004, 2)
	k.move(Vector3(0, 1.80, 0.0515)).paint(Look.CHAR, Kit.PAPER).text(str(number), 0.058, 0.002)
	# 바깥 초인종: 공장에서 만드는 바로 그 물건의 짝이다
	k.push(BELL)
	k.move(Vector3(0, 0, 0.034)).paint(Look.IVORY, Kit.PLASTIC).box(Vector3(0.122, 0.215, 0.064), 0.014, 4)
	k.move(Vector3(0, 0.0, 0.0665)).paint(Look.IVORY_DARK, Kit.PLASTIC).box(Vector3(0.102, 0.194, 0.002), 0.001, 1)
	for r in 5:
		for s in 6:
			k.move(Vector3((s - 2.5) * 0.0125, 0.045 + (r - 2) * 0.0125, 0.0668), Vector3(90, 0, 0)).paint(Look.BLACK, Kit.RUBBER).slab(Kit.circle(0.0036, 8), 0.0, 0.0012)
	k.move(Vector3(0, -0.052, 0.066), Vector3(90, 0, 0)).paint(Look.STEEL, Kit.PLASTIC).ring(0.029, 0.0030, 8, 30)
	if i != 0:
		k.move(Vector3(0, -0.052, 0.066), Vector3(90, 0, 0)).paint(Look.IVORY_LIGHT, Kit.PLASTIC).rod(0.024, 0.020, 0.006, 24)
	k.home().paint(Look.IVORY_DARK, Kit.PLASTIC).tube(PackedVector3Array([Vector3(0, 0.10, 0.010), Vector3(0, 0.62, 0.010), Vector3(0.12, 0.70, 0.010), Vector3(0.26, 0.70, 0.010)]), 0.006, 6)
	k.pop()
	# 부엌 창: 알루미늄 틀, 가운데 겹친 창살, 바깥 방범살
	k.push(Vector3(1.98, 1.56, 0))
	k.paint(Color("a4a89f"), Kit.PAINT)
	for y: float in [-0.525, 0.525]:
		k.move(Vector3(0, y, -0.03)).box(Vector3(1.72, 0.045, 0.10), 0.004, 1)
	for x: float in [-0.835, 0.835]:
		k.move(Vector3(x, 0, -0.03)).box(Vector3(0.05, 1.09, 0.10), 0.004, 1)
	k.move(Vector3(0.02, 0, -0.032)).box(Vector3(0.048, 1.02, 0.030), 0.003, 1)
	k.move(Vector3(-0.42, -0.02, -0.040)).box(Vector3(0.84, 0.018, 0.012), 0.0)
	k.paint(PALE.lightened(0.05), Kit.CONCRETE).move(Vector3(0, -0.58, 0.045)).box(Vector3(1.90, 0.055, 0.16), 0.008, 1)
	k.paint(Color("8d928c"), Kit.PAINT)
	for y: float in [-0.46, -0.02, 0.46]:
		k.move(Vector3(0, y, 0.085)).box(Vector3(1.80, 0.022, 0.006), 0.0)
	for s in 13:
		k.move(Vector3(-0.84 + s * 0.14, -0.50, 0.092)).rod(0.0070, 1.0, 0.0, 8)
	for x: float in [-0.88, 0.88]:
		for y: float in [-0.46, 0.46]:
			k.move(Vector3(x, y, 0.045)).box(Vector3(0.022, 0.030, 0.09), 0.0)
	k.pop()
	# 가스 계량기와 내려온 관, 전기 계량기함, 수도 계량기 문
	k.push(Vector3(3.62, 0, 0))
	k.home().paint(Look.OCHRE.darkened(0.12), Kit.PAINT).tube(Kit.smooth(PackedVector3Array([Vector3(-0.07, HIGH - 0.27, 0.055), Vector3(-0.07, 1.78, 0.055), Vector3(-0.07, 1.62, 0.075)]), 4), 0.013, 8)
	k.home().tube(Kit.smooth(PackedVector3Array([Vector3(0.07, 1.62, 0.075), Vector3(0.07, 1.80, 0.055), Vector3(0.20, 1.86, 0.04), Vector3(0.20, 1.86, -0.02)]), 4), 0.013, 8)
	k.move(Vector3(0, 1.50, 0.095)).paint(Color("a9aea6"), Kit.PAINT).box(Vector3(0.21, 0.25, 0.13), 0.025, 3)
	k.move(Vector3(0, 1.545, 0.162)).paint(Look.BLACK, Kit.GLASS).box(Vector3(0.125, 0.050, 0.006), 0.002, 1)
	k.move(Vector3(0, 1.45, 0.161)).paint(Look.IVORY_LIGHT, Kit.PAPER).box(Vector3(0.09, 0.05, 0.002), 0.0)
	k.pop()
	k.move(Vector3(-1.16, 1.62, 0.030)).paint(Color("8b948d"), Kit.PAINT).box(Vector3(0.36, 0.46, 0.065), 0.008, 2)
	k.move(Vector3(-1.16, 1.67, 0.065)).paint(Look.BLACK, Kit.GLASS).box(Vector3(0.20, 0.17, 0.004), 0.002, 1)
	k.move(Vector3(-1.02, 1.45, 0.066), Vector3(90, 0, 0)).paint(Look.CHAR, Kit.CAST).rod(0.012, 0.008, 0.002, 12)
	k.move(Vector3(0.80, 0.36, 0.008)).paint(LOW.lightened(0.10), Kit.PAINT).box(Vector3(0.42, 0.46, 0.022), 0.004, 1)
	k.move(Vector3(0.80, 0.42, 0.0205)).paint(PALE, Kit.PAPER).text("수도", 0.055, 0.002, false)
	# 보일러 연통
	k.home().paint(Color("a7aaa3"), Kit.PAINT).tube(Kit.smooth(PackedVector3Array([Vector3(3.10, 1.98, -0.02), Vector3(3.10, 1.98, 0.14), Vector3(3.10, 1.93, 0.20), Vector3(3.10, 1.84, 0.21)]), 5), 0.048, 16)
	k.move(Vector3(3.10, 1.98, 0.004), Vector3(90, 0, 0)).rod(0.082, 0.010, 0.003, 22)
	k.pop()


## 복도 끝: 벽, 비상구 문, 층수, 소화전
func _end(k: Kit, lit: Kit) -> void:
	k.push(Vector3(TO, 0, 0))
	k.paint(LOW, Kit.PAINT)
	Shell.block(k, Vector3(-0.02, 0, -0.1), Vector3(0.16, 1.02, EDGE + 0.14))
	k.paint(PALE, Kit.CONCRETE)
	Shell.block(k, Vector3(-0.02, 1.02, -0.1), Vector3(0.16, HIGH, EDGE + 0.14))
	k.move(Vector3(-0.035, 1.02, 0.72)).paint(Color("7d8682"), Kit.PAINT).box(Vector3(0.05, 2.04, 1.0), 0.006, 1)
	k.move(Vector3(-0.062, 1.0, 0.72)).paint(Color("5d6b67"), Kit.PAINT).box(Vector3(0.012, 1.96, 0.88), 0.004, 1)
	lit.push(Vector3(TO, 0, 0))
	lit.move(Vector3(-0.075, 2.20, 0.72)).paint(Color("4fae7c"), Kit.GLOW).box(Vector3(0.05, 0.13, 0.36), 0.004, 1)
	lit.pop()
	k.move(Vector3(-0.030, 1.62, 1.33), Vector3(0, -90, 0)).paint(LOW, Kit.PAINT).text("12", 0.26, 0.004)
	k.pop()
	# 소화전은 끝에서 한 집 앞 벽에 있다
	k.push(Vector3(2.0 * PITCH - 0.98 - 0.35, 0, 0))
	k.move(Vector3(0, 0.62, 0.05)).paint(Color("8f2f26"), Kit.PAINT).box(Vector3(0.62, 0.98, 0.11), 0.010, 2)
	k.move(Vector3(0, 0.60, 0.107)).paint(Color("a4382c"), Kit.PAINT).box(Vector3(0.55, 0.84, 0.010), 0.004, 1)
	k.move(Vector3(0, 0.86, 0.114)).paint(Look.IVORY_LIGHT, Kit.PAPER).text("소화전", 0.085, 0.002)
	k.move(Vector3(0.22, 0.60, 0.115)).paint(Look.STEEL, Kit.CHROME).box(Vector3(0.02, 0.10, 0.018), 0.004, 1)
	k.pop()
	lit.move(Vector3(2.0 * PITCH - 1.33, 1.23, 0.02), Vector3(90, 0, 0)).paint(Color("d8452f"), Kit.GLOW).lathe([Vector2(0.055, 0), Vector2(0.050, 0.03), Vector2(0.030, 0.052), Vector2(0, 0.058)], 20, 60.0)


## 집집이 내놓은 세간
func _things(k: Kit) -> void:
	_bicycle(k, Vector3(4.85, 0, EDGE - 0.26))
	_jars(k, Vector3(-3.35, 0, EDGE - 0.32))
	_jars(k, Vector3(9.5, 0, EDGE - 0.34))
	_plants(k, 1.75)
	_plants(k, 7.6)
	# 배달 온 우유 주머니, 전단, 신문
	for d: float in [0.0, PITCH]:
		k.push(Vector3(d + 0.24, 0.92, 0.055), Vector3(0, 0, 2))
		k.paint(Color("c8bd9a"), Kit.SOFT).loaf(Kit.round_poly(PackedVector2Array([Vector2(-0.075, 0), Vector2(0.075, 0), Vector2(0.066, -0.20), Vector2(-0.066, -0.20)]), 0.03, 3), 0.05, 0.018)
		k.home().tube(PackedVector3Array([Vector3(-0.055, 0, 0), Vector3(-0.02, 0.09, 0), Vector3(0.02, 0.09, 0), Vector3(0.055, 0, 0)]), 0.004, 6)
		k.move(Vector3(0, -0.10, 0.026)).paint(Color("4f6f8a"), Kit.PAPER).text("우유", 0.05, 0.001)
		k.pop()
	k.move(Vector3(0.10, 1.13, 0.0465), Vector3(0, 0, -3)).paint(Color("c9a64a"), Kit.PAPER).box(Vector3(0.13, 0.065, 0.001), 0.0)
	k.move(Vector3(0.26, 1.21, 0.0465), Vector3(0, 0, 2)).paint(Color("b9c1b4"), Kit.PAPER).box(Vector3(0.10, 0.14, 0.001), 0.0)
	k.move(Vector3(PITCH - 0.02, 1.12, 0.0465), Vector3(0, 0, 4)).paint(Color("b85a44"), Kit.PAPER).box(Vector3(0.15, 0.06, 0.001), 0.0)
	k.move(Vector3(PITCH * 1.0 - 0.1, 0.02, 0.34), Vector3(0, 24, 0)).paint(Look.PAPER, Kit.PAPER).box(Vector3(0.28, 0.018, 0.20), 0.004, 1)
	# 우리 집 문 앞: 깔개, 우산, 세발자전거 대신 작은 운동화 한 켤레
	k.move(Vector3(0, 0.008, 0.36)).paint(Color("5a4a3a"), Kit.RUBBER).box(Vector3(0.74, 0.014, 0.44), 0.006, 1)
	for s: float in [-0.055, 0.055]:
		k.push(Vector3(0.62 + s, 0.0, 0.20), Vector3(0, 90 + s * 90.0, 0))
		k.paint(Look.IVORY_LIGHT, Kit.RUBBER).loaf(Kit.round_poly(PackedVector2Array([Vector2(-0.08, 0), Vector2(0.09, 0), Vector2(0.09, 0.022), Vector2(-0.08, 0.026)]), 0.012, 3), 0.070, 0.008)
		k.paint(Color("8c3b33"), Kit.SOFT).loaf(Kit.round_poly(PackedVector2Array([Vector2(-0.078, 0.02), Vector2(0.082, 0.02), Vector2(0.075, 0.042), Vector2(0.01, 0.062), Vector2(-0.04, 0.078), Vector2(-0.078, 0.076)]), 0.016, 3), 0.062, 0.014)
		k.pop()
	k.push(Vector3(1.10, 0.0, 0.10), Vector3(-6, 0, -5))
	k.paint(Color("2f3d4a"), Kit.SOFT).move(Vector3(0, 0.10, 0)).lathe([Vector2(0.006, 0), Vector2(0.030, 0.12), Vector2(0.040, 0.44), Vector2(0.020, 0.56), Vector2(0.008, 0.60)], 10, 40.0)
	k.move(Vector3.ZERO).paint(Look.STEEL, Kit.CHROME).rod(0.005, 0.82, 0.0, 8)
	k.home().paint(Color("4a2e1c"), Kit.WOOD).tube(Kit.smooth(PackedVector3Array([Vector3(0, 0.78, 0), Vector3(0, 0.88, 0), Vector3(0.035, 0.92, 0), Vector3(0.07, 0.88, 0), Vector3(0.07, 0.84, 0)]), 4), 0.011, 8)
	k.pop()
	# 옆집: 접은 상자와 김치통, 비와 쓰레받기
	k.move(Vector3(8.75, 0.33, 0.10), Vector3(-7, 0, 0)).paint(Look.CARD, Kit.PAPER).box(Vector3(0.52, 0.66, 0.05), 0.004, 1)
	for i in 2:
		k.move(Vector3(-2.35 + i * 0.02, 0.16 + i * 0.29, 0.22), Vector3(0, i * 7.0, 0)).paint([Color("7d3f34"), Color("b9b39d")][i], Kit.PLASTIC).box(Vector3(0.44, 0.27, 0.30), 0.03, 3)
		k.move(Vector3(-2.35 + i * 0.02, 0.30 + i * 0.29, 0.22), Vector3(0, i * 7.0, 0)).paint(Look.IVORY_DARK, Kit.PLASTIC).box(Vector3(0.46, 0.03, 0.32), 0.012, 2)
	k.push(Vector3(13.4, 0, 0.07), Vector3(-4, 0, 4))
	k.paint(Look.WOODY, Kit.WOOD).move(Vector3(0, 0.28, 0)).rod(0.011, 0.95, 0.002, 8)
	k.paint(Color("6d7b45"), Kit.FOLIAGE).loaf(PackedVector2Array([Vector2(-0.15, 0.0), Vector2(0.15, 0.0), Vector2(0.04, 0.34), Vector2(-0.04, 0.34)]), 0.05, 0.01)
	k.pop()


## 난간에 기대 세운 자전거
func _bicycle(k: Kit, at: Vector3) -> void:
	k.push(at, Vector3(9, 0, 0))
	var paint := Color("3c5a78")
	for x: float in [-0.52, 0.52]:
		k.move(Vector3(x, 0.33, 0), Vector3(90, 0, 0)).paint(Look.CHAR, Kit.RUBBER).ring(0.315, 0.019, 8, 36)
		k.move(Vector3(x, 0.33, 0), Vector3(90, 0, 0)).paint(Look.STEEL, Kit.CHROME).ring(0.288, 0.008, 6, 36)
		k.move(Vector3(x, 0.33, -0.03), Vector3(90, 0, 0)).rod(0.022, 0.06, 0.003, 12)
		for s in 10:
			var a := TAU * s / 10.0
			k.home().tube(PackedVector3Array([Vector3(x, 0.33, 0), Vector3(x + cos(a) * 0.285, 0.33 + sin(a) * 0.285, 0)]), 0.0022, 4, false)
	k.paint(paint, Kit.PAINT)
	for line: Array in [
			[Vector3(-0.52, 0.33, 0), Vector3(-0.02, 0.30, 0)], [Vector3(-0.52, 0.33, 0), Vector3(-0.17, 0.72, 0)], [Vector3(-0.02, 0.30, 0), Vector3(-0.20, 0.80, 0)],
			[Vector3(-0.02, 0.30, 0), Vector3(0.36, 0.68, 0)], [Vector3(-0.17, 0.72, 0), Vector3(0.34, 0.76, 0)], [Vector3(0.52, 0.33, 0), Vector3(0.32, 0.88, 0)]]:
		k.home().tube(PackedVector3Array(line), 0.014, 8)
	k.move(Vector3(-0.21, 0.83, 0)).paint(Look.CHAR, Kit.RUBBER).box(Vector3(0.24, 0.05, 0.12), 0.024, 3)
	k.home().paint(Look.STEEL, Kit.CHROME).tube(Kit.smooth(PackedVector3Array([Vector3(0.20, 0.97, -0.24), Vector3(0.32, 0.98, -0.18), Vector3(0.33, 0.93, 0.0), Vector3(0.32, 0.98, 0.18), Vector3(0.20, 0.97, 0.24)]), 4), 0.010, 8)
	k.home().tube(PackedVector3Array([Vector3(0.32, 0.86, 0), Vector3(0.325, 0.94, 0)]), 0.012, 8)
	# 짐받이와 앞바구니
	k.move(Vector3(-0.60, 0.70, 0)).box(Vector3(0.36, 0.014, 0.13), 0.004, 1)
	for x: float in [0.44, 0.52, 0.60, 0.68]:
		k.home().tube(PackedVector3Array([Vector3(x, 0.90, -0.12), Vector3(x, 0.70, -0.10), Vector3(x, 0.70, 0.10), Vector3(x, 0.90, 0.12)]), 0.0032, 5, false)
	for y: float in [0.72, 0.81, 0.90]:
		k.home().tube(PackedVector3Array([Vector3(0.42, y, -0.12), Vector3(0.70, y, -0.12), Vector3(0.70, y, 0.12), Vector3(0.42, y, 0.12), Vector3(0.42, y, -0.12)]), 0.0032, 5, false)
	k.pop()


## 장독 셋과 뚜껑
func _jars(k: Kit, at: Vector3) -> void:
	for p: Array in [[Vector3.ZERO, 1.0], [Vector3(0.46, 0, 0.05), 0.78], [Vector3(0.80, 0, -0.03), 0.56]]:
		var s: float = p[1]
		k.push(at + p[0], Vector3.ZERO, Vector3.ONE * s)
		k.paint(Color("4a2a1c"), Kit.PLASTIC)
		k.move(Vector3.ZERO).lathe([Vector2(0.13, 0), Vector2(0.20, 0.10), Vector2(0.235, 0.26), Vector2(0.215, 0.42), Vector2(0.165, 0.50), Vector2(0.175, 0.53)], 28, 60.0)
		k.paint(Color("3b2118"), Kit.PLASTIC)
		k.move(Vector3(0, 0.515, 0)).lathe([Vector2(0.205, 0.0), Vector2(0.200, 0.025), Vector2(0.10, 0.062), Vector2(0.035, 0.070), Vector2(0.030, 0.10), Vector2(0, 0.105)], 28, 50.0)
		k.pop()


## 난간 위 화분과 스티로폼 상자 텃밭
func _plants(k: Kit, x: float) -> void:
	k.push(Vector3(x, 0, EDGE - 0.22))
	k.move(Vector3(0, 0.12, 0)).paint(Color("cfcbbd"), Kit.SOFT).box(Vector3(0.52, 0.24, 0.32), 0.02, 2)
	k.move(Vector3(0, 0.235, 0)).paint(Color("3a2c22"), Kit.CONCRETE).box(Vector3(0.46, 0.02, 0.26), 0.0)
	for i in 26:
		var p := Vector3(-0.20 + 0.4 * fposmod(i * 0.618, 1.0), 0.24, -0.10 + 0.2 * fposmod(i * 0.377, 1.0))
		var lean := Vector3(sin(i * 2.1) * 0.07, 0.20 + 0.10 * fposmod(i * 0.73, 1.0), cos(i * 1.7) * 0.06)
		k.home().paint(Color("4f7a3a"), Kit.FOLIAGE).tube(PackedVector3Array([p, p + lean * 0.6, p + lean + Vector3(lean.x * 0.6, -0.01, lean.z * 0.6)]), 0.0045, 4)
	k.pop()
	for i in 2:
		var at := Vector3(x + 0.55 + i * 0.34, 1.04, EDGE + 0.07)
		k.move(at).paint(Color("9a5a3c"), Kit.PLASTIC).lathe([Vector2(0.055, 0), Vector2(0.080, 0.12), Vector2(0.088, 0.12), Vector2(0.088, 0.145), Vector2(0.0, 0.140)], 20, 30.0)
		for s in 7:
			var a := TAU * s / 7.0 + i
			var tip := Vector3(cos(a) * 0.12, 0.13 + 0.10 * fposmod(s * 0.47, 1.0), sin(a) * 0.10)
			k.home().paint(Color("456f43"), Kit.FOLIAGE).tube(PackedVector3Array([at + Vector3(0, 0.13, 0), at + Vector3(tip.x * 0.5, 0.13 + tip.y * 0.8, tip.z * 0.5), at + Vector3(tip.x, 0.13 + tip.y * 0.7, tip.z)]), 0.013, 5)
