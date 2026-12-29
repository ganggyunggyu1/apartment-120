extends Node3D
## 공장에 사는 것들. 사무실 창의 윤 반장, 앞쪽 통로를 지나는 고양이, 트럭이 없는 동안 다녀가는 지게차, 흔들리는 등.
## 모두 공장 시계(render의 흐른 시간)로 움직여서 멈추면 같이 선다. 계산은 sim.truck만 읽는다.

const Kit := preload("res://src/view/mesh_kit.gd")
const Look := preload("res://src/view/look.gd")
const Shell := preload("res://src/view/shell.gd")
const Props := preload("res://src/view/props.gd")
const Truck := preload("res://src/view/truck.gd")
const Sim := preload("res://src/sim/factory_sim.gd")

const FILE := "res://src/view/life.gd"
## 고양이가 지나는 줄과 드나드는 끝
const CAT_Z := 12.07
## 앉아 쉬는 자리. 앞쪽 통로의 물건 사이 빈 데만 고른다
const CAT_SEATS: Array[float] = [9.12, 15.1, 5.2]
const CAT_EVERY := 74.0
const CAT_FIRST := 14.0
const CAT_PACE := 1.05
## 지게차가 다녀가는 데 걸리는 시간. 트럭이 올 때까지 이보다 넉넉히 남았을 때만 들어온다
const LIFT_TRIP := 17.0
const SWAY_AT: Array[Vector3] = [Vector3(-1.62, 2.86, 6.4), Vector3(21.9, 2.92, 7.4)]

var _clock := 0.0
var _window := ShaderMaterial.new()
var _cat := Node3D.new()
var _cat_parts := {}
var _cat_look: Material
var _lift := Node3D.new()
var _fork: Node3D
var _lift_time := -1.0
var _lift_wait := 0.0
var _swing: Array[Node3D] = []
var _bulbs: Array[SpotLight3D] = []
var _level := 1.0


func _init(shell: Shell) -> void:
	_build_window(shell.groups[&"back"])
	_build_cat()
	_build_lift()
	_build_swing(shell)


func setup() -> void:
	_clock = 0.0
	_lift_time = -1.0
	_lift_wait = 0.0
	_pose_cat()
	_lift.visible = false


func set_level(level: float) -> void:
	_level = level
	_window.set_shader_parameter("level", lerpf(0.25, 1.0, level))
	for b in _bulbs:
		b.light_energy = 5.0 * level


func animate(sim: Sim, delta: float) -> void:
	_clock += delta
	_window.set_shader_parameter("clock", _clock)
	_pose_cat()
	_run_lift(sim, delta)
	for i in _swing.size():
		var t := _clock * (1.55 + 0.17 * i)
		# 트럭이 지나가면 조금 더 흔들린다
		var push := 0.055 + 0.020 * sin(_clock * 0.31 + i)
		_swing[i].rotation = Vector3(push * sin(t), 0, push * 0.8 * sin(t * 0.83 + 1.3))


# ---------------------------------------------------------------- 사무실

func _build_window(back: Node3D) -> void:
	_window.shader = preload("res://src/view/shaders/office_window.gdshader")
	_window.set_shader_parameter("size", Props.OFFICE_SIZE)
	var quad := QuadMesh.new()
	quad.size = Props.OFFICE_SIZE
	quad.material = _window
	var node := MeshInstance3D.new()
	node.mesh = quad
	node.position = Props.OFFICE + Vector3(0, 0, 0.006)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	back.add_child(node)


# ---------------------------------------------------------------- 고양이

func _build_cat() -> void:
	_cat_look = Look.wall_solid()
	var fur := Color("3a3632")
	var pale := Color("cdbf9f")
	var kits := {}
	var body := Kit.new()
	body.paint(fur, Kit.SOFT)
	for i in 5:
		body.rock(Vector3(0.0, 0.0, 0.0) + Vector3(-0.10 + i * 0.05, 0.004 * (i % 2), 0), Vector3(0.062, 0.050 - 0.004 * absf(i - 2.0), 0.046), i + 1)
	body.paint(pale, Kit.SOFT).rock(Vector3(0.115, -0.018, 0), Vector3(0.028, 0.030, 0.030), 8)
	kits["body"] = body
	var head := Kit.new()
	head.paint(fur, Kit.SOFT).rock(Vector3(0.020, 0.012, 0), Vector3(0.050, 0.044, 0.046), 11)
	head.paint(pale, Kit.SOFT).rock(Vector3(0.058, -0.002, 0), Vector3(0.022, 0.018, 0.024), 12)
	for s: float in [-1.0, 1.0]:
		head.push(Vector3(0.012, 0.046, s * 0.026), Vector3(s * 14.0, 0, 0))
		head.paint(fur, Kit.SOFT).lathe([Vector2(0.018, 0), Vector2(0.001, 0.034)], 6, 20.0)
		head.pop()
		head.paint(Color("d8e08a"), Kit.GLOW).bead(Vector3(0.062, 0.020, s * 0.020), 0.0055)
	kits["head"] = head
	var leg := Kit.new()
	leg.move(Vector3(0, -0.095, 0)).paint(fur, Kit.SOFT).rod(0.012, 0.10, 0.003, 7)
	leg.move(Vector3(0.008, -0.095, 0)).paint(pale, Kit.SOFT).box(Vector3(0.034, 0.016, 0.026), 0.006, 1)
	for i in 4:
		kits["leg%d" % i] = leg
	var tail := Kit.new()
	tail.paint(fur, Kit.SOFT).tube(Kit.smooth(PackedVector3Array([Vector3(0, 0, 0), Vector3(-0.06, 0.05, 0.004), Vector3(-0.085, 0.13, 0.0), Vector3(-0.06, 0.20, -0.006)]), 5), 0.011, 6)
	kits["tail"] = tail
	var seats := {"body": Vector3(0, 0.150, 0), "head": Vector3(0.155, 0.195, 0), "tail": Vector3(-0.125, 0.165, 0),
		"leg0": Vector3(0.095, 0.120, 0.026), "leg1": Vector3(0.095, 0.120, -0.026), "leg2": Vector3(-0.095, 0.120, 0.026), "leg3": Vector3(-0.095, 0.120, -0.026)}
	for name: String in kits:
		var node := MeshInstance3D.new()
		node.mesh = (kits[name] as Kit).build(_cat_look)
		node.position = seats[name]
		_cat.add_child(node)
		_cat_parts[name] = node
	_cat.scale = Vector3.ONE * 1.25
	_cat.visible = false
	add_child(_cat)


## 왼쪽 벽 아래에서 나와 앞쪽 통로를 걷다가 가운데쯤 앉아 두리번거리고 선적대 뒤로 간다.
func _pose_cat() -> void:
	var t := fposmod(_clock - CAT_FIRST, CAT_EVERY) if _clock >= CAT_FIRST else -1.0
	var from := -2.45
	var stop := CAT_SEATS[maxi(0, int((_clock - CAT_FIRST) / CAT_EVERY)) % CAT_SEATS.size()]
	var to := 20.2
	var first := (stop - from) / CAT_PACE
	const REST := 6.0
	var last := (to - stop) / CAT_PACE
	_cat.visible = t >= 0.0 and t < first + REST + last
	if not _cat.visible:
		return
	var walk := 1.0
	var x := 0.0
	if t < first:
		x = from + t * CAT_PACE
	elif t < first + REST:
		x = stop
		walk = 0.0
	else:
		x = stop + (t - first - REST) * CAT_PACE
	var sit := 0.0
	if walk == 0.0:
		var r := t - first
		sit = smoothstep(0.0, 0.5, r) * (1.0 - smoothstep(REST - 0.5, REST, r))
	# 양 끝에서는 그늘로 스러지듯 작아진다
	var near := minf(smoothstep(from, from + 0.35, x), smoothstep(to, to - 0.35, x))
	_cat.scale = Vector3.ONE * 1.25 * maxf(near, 0.01)
	# 벨트와 물건 사이로 붙어 걷다가 앉을 자리에서만 앞으로 나온다
	var off := clampf((x - stop) / 0.80, -1.0, 1.0)
	_cat.position = Vector3(x, 0.0, CAT_Z + 0.40 * (1.0 - off * off) * (1.0 - off * off))
	_cat.rotation.y = lerpf(1.6 * off * (1.0 - off * off), -1.05, sit)
	var step := x * 14.0
	for i in 4:
		var swing := sin(step + [0.0, PI, PI * 0.9, -0.1 * PI][i]) * 0.55 * walk
		var leg: Node3D = _cat_parts["leg%d" % i]
		var side := 0.026 if i % 2 == 0 else -0.026
		if i < 2:
			# 앉으면 가슴이 들려 앞다리가 길게 선다
			leg.position = Vector3(lerpf(0.095, 0.088, sit), lerpf(0.120, 0.172, sit), side * lerpf(1.0, 0.8, sit))
			leg.scale = Vector3(1.0, lerpf(1.0, 1.52, sit), 1.0)
			leg.rotation.z = swing
		else:
			leg.position = Vector3(lerpf(-0.095, -0.062, sit), lerpf(0.120, 0.060, sit), side * lerpf(1.0, 1.7, sit))
			leg.rotation.z = lerpf(swing, 1.36, sit)
	var body: Node3D = _cat_parts["body"]
	body.position.y = 0.150 + 0.004 * sin(step * 2.0) * walk - 0.020 * sit
	body.rotation.z = 0.80 * sit
	var head: Node3D = _cat_parts["head"]
	head.position = Vector3(lerpf(0.155, 0.112, sit), lerpf(0.195, 0.268, sit) + 0.004 * sin(step * 2.0 + 0.8) * walk, 0)
	head.rotation.y = sit * 0.9 * sin(_clock * 0.9)
	var tail: Node3D = _cat_parts["tail"]
	tail.position = Vector3(-0.125, lerpf(0.165, 0.085, sit), 0)
	tail.rotation = Vector3(0.25 * sin(_clock * 2.1), 0, lerpf(0.0, 0.9, sit))


# ---------------------------------------------------------------- 지게차

func _build_lift() -> void:
	var kits := Kit.stored("lift", FILE, _lift_kits)
	for i in 2:
		var node := Shell.add_mesh(_lift, kits[i], Look.old())
		if i == 1:
			_fork = node
	_lift.visible = false
	add_child(_lift)


func _lift_kits() -> Array:
	var k := Kit.new()
	var body := Look.OCHRE
	# 앞(포크)은 +z
	k.move(Vector3(0, 0.36, -0.22)).paint(body, Kit.PAINT).box(Vector3(0.82, 0.42, 1.10), 0.07, 2)
	k.move(Vector3(0, 0.50, -0.80)).paint(body.darkened(0.12), Kit.PAINT).box(Vector3(0.84, 0.58, 0.26), 0.09, 2)
	k.move(Vector3(0, 0.60, -0.30)).paint(Look.BLACK, Kit.RUBBER).box(Vector3(0.44, 0.10, 0.42), 0.04, 2)
	k.move(Vector3(0, 0.80, -0.52), Vector3(-10, 0, 0)).box(Vector3(0.44, 0.36, 0.09), 0.04, 2)
	k.move(Vector3(0, 0.78, 0.16), Vector3(28, 0, 0)).paint(Look.CHAR, Kit.PLASTIC).ring(0.12, 0.014, 6, 20)
	k.paint(Look.CHAR, Kit.CAST)
	for x: float in [-0.36, 0.36]:
		k.home().tube(PackedVector3Array([Vector3(x, 0.55, 0.26), Vector3(x, 1.42, 0.10), Vector3(x, 1.42, -0.66), Vector3(x, 0.72, -0.82)]), 0.024, 7)
	for i in 5:
		k.move(Vector3(0, 1.425, 0.06 - i * 0.17)).box(Vector3(0.72, 0.018, 0.032), 0.0)
	k.move(Vector3(0, 0.40, 0.335)).hazard(0.70, 0.10)
	for z: float in [0.18, -0.62]:
		for x: float in [-0.38, 0.38]:
			k.move(Vector3(x - 0.07, 0.17, z), Vector3(0, 0, -90)).paint(Look.BLACK, Kit.RUBBER).rod(0.17, 0.14, 0.03, 20)
			k.move(Vector3(x - 0.075, 0.17, z), Vector3(0, 0, -90)).paint(Look.IVORY_DARK, Kit.PAINT).rod(0.085, 0.15, 0.01, 14)
	# 기둥
	k.paint(Look.STEEL_DARK, Kit.CAST)
	for x: float in [-0.24, 0.24]:
		k.move(Vector3(x, 0.86, 0.46)).box(Vector3(0.07, 1.56, 0.09), 0.008, 1)
	for y: float in [0.30, 1.00, 1.60]:
		k.move(Vector3(0, y, 0.45)).box(Vector3(0.48, 0.06, 0.05), 0.006, 1)
	k.move(Vector3(0.28, 1.45, 0.16)).paint(Color("ffb35c"), Kit.GLOW).box(Vector3(0.09, 0.07, 0.03), 0.008, 1)
	k.move(Vector3(-0.28, 1.45, 0.16)).box(Vector3(0.09, 0.07, 0.03), 0.008, 1)
	# 포크와 받침판에 쌓은 상자
	var f := Kit.new()
	f.paint(Look.STEEL_DARK, Kit.STEEL)
	f.move(Vector3(0, 0.20, 0.54)).box(Vector3(0.60, 0.26, 0.05), 0.006, 1)
	for x: float in [-0.19, 0.19]:
		f.move(Vector3(x, 0.075, 0.94)).box(Vector3(0.10, 0.030, 0.84), 0.006, 1)
	f.paint(Look.WOODY, Kit.WOOD)
	for x: float in [-0.36, 0.0, 0.36]:
		f.move(Vector3(x, 0.125, 1.00)).box(Vector3(0.09, 0.07, 0.80), 0.004, 1)
	for i in 5:
		f.move(Vector3(0, 0.170, 0.66 + i * 0.17)).box(Vector3(0.86, 0.022, 0.11), 0.003, 1)
	for spot: Vector3 in [Vector3(-0.20, 0.31, 0.83), Vector3(0.21, 0.31, 0.83), Vector3(-0.20, 0.31, 1.19), Vector3(0.21, 0.31, 1.19), Vector3(-0.18, 0.56, 0.86)]:
		f.move(spot).paint(Look.CARD, Kit.PAPER).box(Vector3(0.38, 0.24, 0.33), 0.008, 1)
		f.move(spot + Vector3(0, 0.1215, 0)).paint(Look.PAPER, Kit.PAPER).box(Vector3(0.05, 0.002, 0.33), 0.0)
	return [k, f]


## 굴에서 뒤로 들어와 상자 한 판을 내려다 놓고(보관실은 앞쪽) 다시 나간다. 트럭이 오기 전에 반드시 비켜 준다.
func _run_lift(sim: Sim, delta: float) -> void:
	var away: bool = sim.truck.state == &"away"
	var left := float(sim.truck.get("ticks_to_next", 0)) / Sim.TICKS_PER_SEC
	if not away:
		_lift_wait = 0.0
		if _lift_time >= 0.0 and _lift_time < LIFT_TRIP:
			_lift_time = maxf(_lift_time, LIFT_TRIP - 3.0)
	else:
		_lift_wait += delta
		if _lift_time < 0.0 and _lift_wait > 4.5 and left > LIFT_TRIP + 3.0 and (int(sim.truck.index) % 2 == 1 or left > 50.0):
			_lift_time = 0.0
	if _lift_time < 0.0:
		_lift.visible = false
		return
	_lift_time += delta
	if _lift_time >= LIFT_TRIP:
		_lift_time = -1.0
		_lift.visible = false
		return
	var t := _lift_time
	var into := smoothstep(0.0, 5.2, t) - smoothstep(LIFT_TRIP - 5.2, LIFT_TRIP, t)
	var z := lerpf(Truck.GONE_Z, 4.4, into)
	_lift.visible = true
	_lift.position = Vector3(21.9, Truck.road(z) + 0.004 * sin(_clock * 44.0), z)
	_fork.position.y = 0.30 * smoothstep(5.4, 6.6, t) * (1.0 - smoothstep(8.4, 9.8, t)) + 0.10


# ---------------------------------------------------------------- 흔들리는 등

func _build_swing(shell: Shell) -> void:
	for i in SWAY_AT.size():
		var at := SWAY_AT[i]
		var side := -1.0 if i == 0 else 1.0
		var arm := Kit.new()
		var wall := Shell.X0 if i == 0 else Shell.X1
		arm.paint(Look.CHAR, Kit.CAST)
		arm.home().tube(PackedVector3Array([Vector3(wall, at.y, at.z), at + Vector3(0, 0, 0)]), 0.022, 7)
		arm.home().tube(PackedVector3Array([Vector3(wall, at.y - 0.5, at.z), Vector3(lerpf(wall, at.x, 0.6), at.y, at.z)]), 0.015, 6)
		arm.move(Vector3(wall - side * 0.015, at.y - 0.22, at.z)).box(Vector3(0.03, 0.70, 0.12), 0.006, 1)
		var group: Node3D = shell.groups[&"left" if i == 0 else &"right"]
		Shell.add_mesh(group, arm, Look.wall(), false)
		var pivot := Node3D.new()
		pivot.position = at
		group.add_child(pivot)
		var k := Kit.new()
		k.paint(Look.BLACK, Kit.RUBBER).tube(PackedVector3Array([Vector3.ZERO, Vector3(0, -0.42, 0)]), 0.008, 5)
		k.move(Vector3(0, -0.60, 0)).paint(Look.MINT_DEEP, Kit.PAINT).lathe([Vector2(0.23, 0.0), Vector2(0.235, 0.012), Vector2(0.09, 0.13), Vector2(0.05, 0.19), Vector2(0.045, 0.21)], 24, 40.0)
		k.home().paint(Color("ffc27a"), Kit.GLOW).bead(Vector3(0, -0.585, 0), 0.052)
		Shell.add_mesh(pivot, k, Look.wall(), false)
		var bulb := SpotLight3D.new()
		bulb.position = Vector3(0, -0.56, 0)
		bulb.rotation_degrees = Vector3(-90, 0, 0)
		bulb.light_color = Color("ffa24a") if i == 0 else Color("ffc890")
		bulb.spot_range = 5.0
		bulb.spot_angle = 58.0
		bulb.spot_angle_attenuation = 0.7
		bulb.spot_attenuation = 1.0
		bulb.light_specular = 0.3
		pivot.add_child(bulb)
		_swing.append(pivot)
		_bulbs.append(bulb)
