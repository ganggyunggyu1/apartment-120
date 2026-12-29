extends Node3D
## 공장과 그 둘레 전부: 지하 공장의 껍데기와 세간, 위의 땅과 아파트 세 동, 둘레 동네, 보관 선반, 트럭, 사는 것들. 카메라를 막는 면을 지운다.

const Kit := preload("res://src/view/mesh_kit.gd")
const Look := preload("res://src/view/look.gd")
const Items := preload("res://src/view/item_models.gd")
const Sim := preload("res://src/sim/factory_sim.gd")
const Shell := preload("res://src/view/shell.gd")
const Tower := preload("res://src/view/tower.gd")
const Street := preload("res://src/view/street.gd")
const Props := preload("res://src/view/props.gd")
const Truck := preload("res://src/view/truck.gd")
const Fx := preload("res://src/view/fx.gd")
const City := preload("res://src/view/city.gd")
const Life := preload("res://src/view/life.gd")
const Lighting := preload("res://src/view/lighting.gd")

## 해가 드리우는 그림자에서 빼는 층(아파트와 땅 위). 공장 바닥이 그늘지지 않게 한다.
const ABOVE := 2
## 벨트 위 물건이 있는 층. 경고등 빛이 부품을 물들여 이상처럼 보이지 않게 따로 둔다.
const GOODS := 4

var shell: Shell
var towers: Array[Tower] = []      ## 101, 102, 103동
var street: Street
var truck: Truck
var city: City
var life: Life
var fx: Fx = null

var _fans: Array[Node3D] = []
var _pulses: MultiMesh
var _pulse_clock := 0.0
var _shelf: Array[Node3D] = []
var _shelf_ids: Array = []
var _clock := 0.0


func _init() -> void:
	shell = Shell.new()
	add_child(shell)
	var high: Array[Node] = []
	for i in Tower.PLACES.size():
		towers.append(Tower.new(i))
		shell.groups[&"back"].add_child(towers[i])
		high.append_array(towers[i].find_children("*", "GeometryInstance3D", true, false))
	street = Street.new()
	for name: StringName in street.parts:
		shell.groups[name].add_child(street.parts[name])
		high.append_array((street.parts[name] as Node).find_children("*", "GeometryInstance3D", true, false))
	for node in high:
		(node as VisualInstance3D).layers = ABOVE
	var kits := Kit.stored("props", "res://src/view/props.gd", Props.kits)
	Shell.add_mesh(shell.groups[&"back"], kits[0], Look.wall())
	Shell.add_mesh(shell.groups[&"left"], kits[1], Look.wall())
	Shell.add_mesh(self, kits[2], Look.old())
	Shell.add_mesh(shell.groups[&"right"], kits[3], Look.wall())
	Shell.add_mesh(shell.groups[&"back"], kits[4], Look.wall(), false)
	life = Life.new(shell)
	add_child(life)
	city = City.new()
	add_child(city)
	_build_fans()
	_build_slots()
	_build_pulses()
	truck = Truck.new()
	add_child(truck)


## 등과 빛줄기를 달고 짓기를 끝낸다. factory_view가 한 번 부른다.
func finish(lighting: Lighting) -> void:
	lighting.hang(shell.groups[&"back"], shell.floor_skin)
	shell.settle()


func setup(sim: Sim) -> void:
	for t in towers:
		t.setup(sim)
	truck.setup(sim)
	life.setup()
	city.reset()
	_shelf_ids = []
	_clock = 0.0


## 창에 드러낸 집 수(세 동을 합쳐서)
func revealed() -> int:
	var out := 0
	for t in towers:
		out += t.revealed()
	return out


## 물든 결말에서 모든 창에 사람을 세운다. 0~1
func haunt(amount: float) -> void:
	for t in towers:
		t.haunt(amount)


## 그 집의 자리. 카메라로 비출 때 쓴다. 야근의 집은 창 하나가 아니라 그 트럭(over_truck, 야근에서 몇 번째인지)이 채운 동의 가운데다
func home_place(house: int, over_truck := 0) -> Vector3:
	return Tower.place_of(house) if house < towers.size() * Tower.HOMES else city.next_door_place(over_truck)


## 그 집에 불이 켜졌거나 곧 켜질지. early만큼의 집이 남았으면 참이다. 야근의 집은 싣는 대로 켜져 있다
func is_home_lit(house: int, early := 0) -> bool:
	return house >= towers.size() * Tower.HOMES or revealed() >= house - early


## 동 하나를 비추기 좋은 가운데 자리
func block_place(block: int) -> Vector3:
	return Tower.xf(block) * Vector3(10.0, (Tower.FOOT + Tower.TOP) * 0.5, Tower.FRONT)


## 동 하나가 바라보는 쪽(라디안). 카메라를 정면에 세울 때 쓴다
func block_yaw(block: int) -> float:
	return deg_to_rad(Tower.YAWS[block])


## 공장 시계로 움직이는 것
func animate(sim: Sim, delta: float) -> void:
	_clock += delta
	var upto := Tower.delivered(sim)
	for t in towers:
		t.animate(sim, upto, delta)
		upto = mini(upto, t.first() + t.revealed()) if t.revealed() < Tower.HOMES else upto
	truck.animate(sim, delta)
	_sync_shelf(sim)
	for i in _fans.size():
		_fans[i].rotation.z = -_clock * [7.0, 6.1, 11.0][i % 3]
	_run_pulses(delta)
	life.animate(sim, delta)
	var lit := Vector3.ZERO
	for i in towers.size():
		lit[i] = towers[i].brightness()
	city.animate(int(sim.back.get("total", 0)), lit, delta)
	if sim.is_overtime():
		city.light_next_door(_overtime_homes(sim))
	if fx != null and delta > 0.0:
		if fmod(_clock, 0.22) < delta:
			fx.puff(Props.KETTLE + Vector3(0.27, -0.10, 0), Vector3(0.22, 0.42, 0.03), 0.05, 0.30, 1.3, 0.20)


## 야근 트럭마다 [채운 집의 비율, 그 가운데 이상한 집의 비율]. 지금 싣는 차도 실은 만큼 넣는다.
func _overtime_homes(sim: Sim) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var from := sim.shift_start()
	for index in range(sim.night_trucks(), int(sim.truck.index) + 1):
		var quota: int = sim.truck_spec(index).quota
		var homes := sim.houses.slice(from, from + quota)
		var odd := homes.count(Sim.HOUSE_WEIRD)
		var filled := odd + homes.count(Sim.HOUSE_OK)
		out.append(Vector2(filled / float(quota), odd / maxf(filled, 1.0)))
		from += quota
	return out


# ---------------------------------------------------------------- 카메라를 막는 면

## 카메라가 벽 바깥에 있으면 그 벽과 그 위의 것을 지운다. 매 장 부른다.
func clear_for(eye: Vector3, delta: float) -> void:
	var speed := 1.0 if delta <= 0.0 else 1.0 - exp(-delta * 7.0)
	var want := {
		&"back": smoothstep(0.3, -1.7, eye.z),
		&"left": smoothstep(-1.3, -3.2, eye.x),
		&"right": smoothstep(22.6, 24.6, eye.x),
	}
	# 위에서 내려다볼 때는 벽이 바닥을 가리지 않으니 그대로 둔다
	for name: StringName in want:
		var out: float = {&"back": Shell.Z0 - eye.z, &"left": Shell.X0 - eye.x, &"right": eye.x - Shell.X1}[name]
		var over := eye.y - Shell.GROUND
		var keep := 0.0
		if name != &"back" and out > 0.0:
			keep = smoothstep(2.6, 4.0, over / maxf(out, 0.01))
		var goal: float = float(want[name]) * (1.0 - keep)
		var now := shell.gone(name)
		# 반쯤 지운 채로 두면 벽에 점무늬가 남는다. 다 지우거나 다 세우고, 오가는 동안만 옅어진다
		goal = 1.0 if goal > (0.35 if now > 0.5 else 0.65) else 0.0
		shell.set_gone(name, goal if absf(goal - now) < 0.004 else lerpf(now, goal, speed))
	city.clear_for(eye, delta)


# ---------------------------------------------------------------- 빛

func set_level(level: float) -> void:
	life.set_level(level)


func _build_fans() -> void:
	var spots: Array[Vector3] = []
	for v: Vector3 in Props.VENTS:
		spots.append(v + Vector3(0, 0, 0.092))
	for i in spots.size():
		var k := Kit.new()
		k.move(Vector3(0, 0, 0), Vector3(90, 0, 0)).paint(Look.CHAR, Kit.CAST).rod(0.055, 0.03, 0.008, 16)
		for b in 5:
			k.move(Vector3.ZERO, Vector3(0, 0, b * 72.0))
			k.push(Vector3.ZERO, Vector3(0, 0, b * 72.0))
			k.move(Vector3(0.145, 0, 0.008), Vector3(28, 0, 0)).paint(Look.STEEL, Kit.PAINT).box(Vector3(0.19, 0.105, 0.008), 0.003, 1)
			k.pop()
		var node := Shell.add_mesh(shell.groups[&"back"], k, Look.wall())
		node.position = spots[i]
		_fans.append(node)
	# 살이 앞을 가린다
	var g := Kit.new()
	for v: Vector3 in spots:
		for r: float in [0.09, 0.17, 0.25]:
			g.move(v + Vector3(0, 0, 0.045), Vector3(90, 0, 0)).paint(Look.STEEL_DARK, Kit.CAST).ring(r, 0.006, 5, 28)
		for i in 8:
			g.move(v + Vector3(0, 0, 0.045), Vector3(0, 0, i * 22.5)).box(Vector3(0.52, 0.008, 0.008), 0.0)
	Shell.add_mesh(shell.groups[&"back"], g, Look.wall())
	# 세워 둔 큰 선풍기
	var f := Kit.new()
	var at := Vector3(17.35, 0, Shell.Z0 + 0.62)
	f.move(at).paint(Look.CHAR, Kit.CAST).rod(0.27, 0.05, 0.015, 26)
	f.move(at).paint(Look.STEEL, Kit.CHROME).rod(0.026, 1.10, 0.004, 12)
	f.move(at + Vector3(0, 1.22, -0.16), Vector3(90, 0, 0)).paint(Look.MINT_DEEP, Kit.PAINT).rod(0.10, 0.20, 0.03, 20)
	for ring: Array in [[0.40, 0.10], [0.40, 0.0], [0.28, 0.13], [0.15, 0.145], [0.28, -0.04], [0.15, -0.05]]:
		f.move(at + Vector3(0, 1.22, ring[1]), Vector3(90, 0, 0)).paint(Look.STEEL, Kit.CHROME).ring(ring[0], 0.008, 5, 32)
	for i in 12:
		var a := TAU * i / 12.0
		f.home().tube(PackedVector3Array([at + Vector3(cos(a) * 0.40, 1.22 + sin(a) * 0.40, 0.05), at + Vector3(cos(a) * 0.28, 1.22 + sin(a) * 0.28, 0.13), at + Vector3(cos(a) * 0.05, 1.22 + sin(a) * 0.05, 0.15)]), 0.005, 4)
	Shell.add_mesh(shell.groups[&"back"], f, Look.wall())
	var blade := Kit.new()
	blade.move(Vector3(0, 0, -0.02), Vector3(90, 0, 0)).paint(Look.CHAR, Kit.PLASTIC).rod(0.06, 0.06, 0.012, 16)
	for b in 4:
		blade.push(Vector3.ZERO, Vector3(0, 0, b * 90.0))
		blade.move(Vector3(0.20, 0.02, 0.0), Vector3(24, 0, 0)).paint(Look.MINT, Kit.PLASTIC).box(Vector3(0.30, 0.19, 0.012), 0.005, 1)
		blade.pop()
	var spin := Shell.add_mesh(shell.groups[&"back"], blade, Look.wall())
	spin.position = at + Vector3(0, 1.22, 0.04)
	_fans.append(spin)


# ---------------------------------------------------------------- 배관을 타고 올라가는 신호

func _build_pulses() -> void:
	var node := MultiMeshInstance3D.new()
	node.multimesh = MultiMesh.new()
	node.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	var k := Kit.new()
	k.paint(Color("ffb45a"), Kit.GLOW)
	k.move(Vector3(0, -0.15, 0)).lathe([Vector2(0.050, 0), Vector2(0.066, 0.06), Vector2(0.066, 0.24), Vector2(0.050, 0.30)], 14, 60.0)
	node.multimesh.mesh = k.build(Look.wall())
	node.multimesh.instance_count = 4 * 5
	node.multimesh.visible_instance_count = 0
	node.custom_aabb = AABB(Vector3(-3, 0, -8), Vector3(26, 24, 12))
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.layers = ABOVE
	shell.groups[&"back"].add_child(node)
	_pulses = node.multimesh


## 트럭이 떠나고 창에 불이 들어오는 동안 배관으로 빛이 올라간다.
func _run_pulses(delta: float) -> void:
	if towers.any(func(t: Tower) -> bool: return t.filling()):
		_pulse_clock = minf(_pulse_clock + delta, 100.0) if _pulse_clock > 0.0 else 0.001
	else:
		_pulse_clock = 0.0
	if _pulse_clock <= 0.0:
		_pulses.visible_instance_count = 0
		return
	var n := 0
	for pair in 4:
		var path := Props.riser(pair)
		var most := Tower.floor_y(towers[0].revealed() / 8 + 1)
		for i in 5:
			var s := _pulse_clock * 5.5 - i * 1.7 - pair * 0.4
			if s < 0.0:
				continue
			s = fposmod(s, 13.0)
			for q in path.size() - 1:
				var length := path[q].distance_to(path[q + 1])
				if s <= length:
					var way := (path[q + 1] - path[q]).normalized()
					var p := path[q] + way * s
					if p.y < most + 0.3:
						_pulses.set_instance_transform(n, Transform3D(Kit._facing(way), p))
						n += 1
					break
				s -= length
	_pulses.visible_instance_count = n


# ---------------------------------------------------------------- 보관 선반

func _build_slots() -> void:
	for i in 6:
		var slot := Node3D.new()
		slot.position = Vector3(Props.SHELF_X - 0.953 + (i % 3) * 0.953, Props.SHELF_Y + 0.005 + (1 - i / 3) * 0.77, Shell.Z0 + 0.34)
		shell.groups[&"back"].add_child(slot)
		_shelf.append(slot)


func _sync_shelf(sim: Sim) -> void:
	var ids: Array = []
	for it: Sim.Item in sim.shelf:
		ids.append(it.id if it != null else 0)
	if ids != _shelf_ids:
		_shelf_ids = ids
		for i in _shelf.size():
			for child in _shelf[i].get_children():
				child.queue_free()
			var it: Sim.Item = sim.shelf[i]
			if it == null:
				continue
			var body := MeshInstance3D.new()
			body.mesh = Items.mesh(it.kind, true)
			body.name = "Body"
			if it.mask & Sim.NOSHADOW:
				body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_shelf[i].add_child(body)
			_shelf[i].set_meta("shake", it.mask & Sim.TALK and it.kind != Sim.Kind.PHONE)
	for slot in _shelf:
		if slot.get_child_count() > 0 and slot.get_meta("shake", false):
			var n := _clock * 61.0
			(slot.get_child(0) as Node3D).position = Vector3(0.022 * sin(n), 0.014 * absf(sin(n * 0.8)), 0.018 * cos(n * 1.3))
