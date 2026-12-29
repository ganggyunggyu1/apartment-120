extends Node3D
## 바닥에 놓인 것 전부: 벨트, 물건, 기계와 장치, 미리보기, 잡아 둔 자리, 고른 표시, 집게, 김과 불꽃.
## 계산을 읽기만 한다. FactoryView가 만들어 매 장 render()와 advance()를 부른다.

const Sim := preload("res://src/sim/factory_sim.gd")
const Look := preload("res://src/view/look.gd")
const Items := preload("res://src/view/item_models.gd")
const BeltLayer := preload("res://src/view/belt_layer.gd")
const ItemLayer := preload("res://src/view/item_layer.gd")
const BuildingVisual := preload("res://src/view/building_visual.gd")
const Claw := preload("res://src/view/claw.gd")
const Ghost := preload("res://src/view/ghost.gd")
const Fx := preload("res://src/view/fx.gd")

var sim: Sim
var belts: BeltLayer
var items: ItemLayer
var fx: Fx
var visuals: Dictionary = {}       # 건물 id -> BuildingVisual. 벨트는 없다
var claws: Array[Claw] = []

var _ghost: Ghost                  # 놓기 전 미리보기
var _plans: Ghost                  # 잡아 둔 자리
var _marks: Ghost                  # 고른 것
var _plans_seen: Array[Dictionary] = []
var _log_seen := -1
var _fresh: Dictionary = {}        # 이번에 놓인 건물 id
var _real := 0.0
var _footprint := Image.create(22, 14, false, Image.FORMAT_RG8)
var _contact := ImageTexture.create_from_image(_footprint)


func _init() -> void:
	belts = BeltLayer.new()
	add_child(belts)
	items = ItemLayer.new()
	items.on_gone = _item_gone
	add_child(items)
	fx = Fx.new()
	add_child(fx)
	_plans = Ghost.new(Ghost.PLAN)
	add_child(_plans)
	_marks = Ghost.new(Ghost.MARK)
	add_child(_marks)
	_ghost = Ghost.new()
	add_child(_ghost)


func setup(new_sim: Sim) -> void:
	Look.shader("floor").set_shader_parameter("footprint", _contact)
	sim = new_sim
	for v: BuildingVisual in visuals.values():
		v.queue_free()
	visuals.clear()
	for claw in claws:
		claw.queue_free()
	claws.clear()
	_fresh.clear()
	_log_seen = -1
	items.clear()
	items.visible = true
	belts.rebuild({}, {}, 0.0)
	fx.clear()
	clear_ghost()
	set_marks([])
	_plans_seen.clear()
	_plans.hide_all()
	_sync_buildings(false)
	items.follow(sim)


## 매 프레임 한 번. alpha는 틱 사이 0~1, clock은 공장 시계(초), flow는 공장 시계가 흐른 만큼, real은 실제로 흐른 만큼.
func render(alpha: float, clock: float, flow: float, real: float) -> void:
	_sync_buildings(true)
	_sync_plans()
	items.follow(sim)
	items.set_held(_held_items())
	var truck_here: bool = sim.truck.state == &"loading"
	for id: int in visuals:
		var v: BuildingVisual = visuals[id]
		v.animate(sim.buildings[id], alpha, clock, real, truck_here, flow, sim.back)
	BuildingVisual.tick_look(clock)
	items.draw(alpha, clock, flow)
	belts.set_travel(clock * Sim.TICKS_PER_SEC / float(Sim.UNITS), _real)


## 멈춰도 흐르는 연출(집게).
func advance(delta: float) -> void:
	_real += delta
	fx.drift(delta)
	for i in range(claws.size() - 1, -1, -1):
		var claw := claws[i]
		if claw.advance(delta):
			if claw.cargo != null:
				claw.cargo.queue_free()
			claw.queue_free()
			claws.remove_at(i)


func real_time() -> float:
	return _real


## 이번에 생긴 이벤트. 상태는 sim을 직접 읽으니 여기서는 한 번뿐인 연출만 만든다.
func on_events(events: Array[Dictionary]) -> void:
	for e in events:
		match StringName(e.type):
			&"placed":
				_fresh[e.id] = true
			&"tested":
				if e.said:
					var it: Sim.Item = sim.items.get(e.item_id)
					var b := sim.building_at(it.cell) if it != null else null
					if b != null and visuals.has(b.id):
						(visuals[b.id] as BuildingVisual).say(1.1)
			&"gauge", &"tainted", &"swallowed", &"taught":
				if visuals.has(e.id):
					(visuals[e.id] as BuildingVisual).poke()


# ---------------------------------------------------------------- 묻기

## 화면 점 가까이에 있는 물건의 id. 없으면 -1. 기계 뒤에 가린 물건과 땅속 물건은 집지 않는다.
func item_at(p: Vector2, camera: Camera3D, reach: float) -> int:
	var blockers: Array[AABB] = []
	var testers: Array[AABB] = []
	for v: BuildingVisual in visuals.values():
		var box := v.bulk()
		if box.size != Vector3.ZERO:
			(testers if v.type == &"tester" else blockers).append(box)
	var found := items.pick(p, camera, reach, blockers + testers)
	if found >= 0:
		return found
	# 시험대에서 이상한 말을 하는 동안에도 집을 수 있다. 멀쩡한 것까지 집히면 시험대를 못 누른다.
	found = items.pick(p, camera, reach, blockers)
	return found if found >= 0 and sim.items.has(found) and sim.items[found].mask != 0 else -1


## 물건이 지금 그려진 자리. 바닥에 없으면 유한하지 않은 값. 따라가기에 쓴다.
func item_place(id: int) -> Vector3:
	var tr: ItemLayer.Track = items.tracks.get(id)
	return tr.shown if tr != null else Vector3(INF, INF, INF)


## 그 칸에 놓인 것의 윗부분 가운데. 빈 칸이면 칸 가운데.
func label_place(cell: Vector2i) -> Vector3:
	var b := sim.building_at(cell) if sim != null else null
	if b == null or not visuals.has(b.id):
		return Vector3(cell.x + 0.5, 0, cell.y + 0.5)
	return (visuals[b.id] as BuildingVisual).label_point()


# ---------------------------------------------------------------- 미리보기와 표시

## 놓기 전에 옅게 보여 준다. 벨트는 여러 칸을 한 번에. ok가 false면 어두운 빗금과 ×표다. reach는 지하 벨트만 쓴다.
func set_ghost(type: StringName, cells: Array[Vector2i], dirs: Array[int], ok: bool, reach := 0) -> void:
	var around: Array = sim.buildings.values() if sim != null else []
	_ghost.show_at(type, cells, dirs, ok, around, reach)


## 여러 가지를 한꺼번에(옮기기, 붙이기, 자리 잡기). 하나는 {type, cell, dir, reach, ok}.
func set_ghosts(list: Array[Dictionary]) -> void:
	_ghost.show_many(list)


func clear_ghost() -> void:
	_ghost.hide_all()


## 고른 칸에 테두리를 두른다. 빈 목록이면 지운다.
func set_marks(cells: Array[Vector2i]) -> void:
	_marks.show_cells(cells)


## 끌어 옮기는 동안 원래 자리의 기계를 살짝 들어 둔다. 빈 목록이면 내려놓는다.
func set_lifted(cells: Array[Vector2i]) -> void:
	for v: BuildingVisual in visuals.values():
		v.lifted = v.cell in cells


func _sync_plans() -> void:
	if sim.plans == _plans_seen:
		return
	_plans_seen = sim.plans.duplicate(true)
	var list: Array[Dictionary] = []
	for p in sim.plans:
		list.append({"type": p.type, "cell": p.cell, "dir": p.dir, "reach": p.get("reach", 0), "ok": true})
	_plans.show_many(list)


# ---------------------------------------------------------------- 건물 맞추기

func _sync_buildings(animated: bool) -> void:
	if sim.command_log.size() == _log_seen and visuals.size() + belts.count == sim.buildings.size():
		return
	_log_seen = sim.command_log.size()
	show_plan(sim.buildings, animated, true)


## 건물 목록(id -> Building)대로 화면을 맞춘다. 결말이 공장을 다시 지을 때도 쓴다.
func show_plan(plan: Dictionary, animated: bool, with_claw: bool) -> void:
	# 테두리 한 칸을 비워 바깥 통로까지 그늘이 이어진다. 배치가 바뀔 때만 갱신한다.
	_footprint.fill(Color.BLACK)
	for b: Sim.Building in plan.values():
		var ink := Color(0.73, 0, 0) if b.type == &"belt" else Color(1, 1 if b.size.x > 1 else 0, 0)
		for cell in sim.cells_of(b):
			if Rect2i(0, 0, 20, 12).has_point(cell):
				_footprint.set_pixelv(cell + Vector2i.ONE, ink)
	_contact.update(_footprint)
	for id: int in visuals.keys():
		if not plan.has(id):
			_lift_away(visuals[id], animated and with_claw)
			visuals.erase(id)
	for b: Sim.Building in plan.values():
		if b.type == &"belt":
			continue
		var v: BuildingVisual = visuals.get(b.id)
		if v == null:
			v = BuildingVisual.new()
			v.fx = fx
			add_child(v)
			var drop := animated and (_fresh.has(b.id) or not with_claw)
			v.setup(b, drop)
			visuals[b.id] = v
			if drop and with_claw:
				_add_claw(Claw.Job.DROP, v.position, 1.95 if b.size.x == 2 else 1.35, b.size.x * 0.62, null)
		else:
			var from := v.cell
			v.sync(b)
			if animated and with_claw and v.cell != from:
				_add_claw(Claw.Job.CARRY, v.position, 1.95 if b.size.x == 2 else 1.35, b.size.x * 0.62, null)
				claws[-1].follow = v
	_fresh.clear()
	var added := belts.show_buildings(plan.values(), _real, animated)
	if animated:
		for i in mini(added.size(), 12):
			fx.dust(Vector3(added[i].x + 0.5, 0.10, added[i].y + 0.5), Vector3(0, 0.15, 0.2), 0.35, 0.7, 0.55, 0.22)


## 판이 시작할 때 놓여 있던 것. 결말이 여기서부터 다시 짓는다.
func first_buildings() -> Array[Sim.Building]:
	var out: Array[Sim.Building] = []
	for b in sim.first_buildings():
		out.append(copy_building(b))
	return out


static func copy_building(b: Sim.Building) -> Sim.Building:
	var out := Sim.Building.new()
	for name: String in ["id", "type", "cell", "size", "dir", "duration", "flipped", "reach"]:
		out.set(name, b.get(name))
	return out


func _lift_away(v: BuildingVisual, animated: bool) -> void:
	if animated:
		_add_claw(Claw.Job.LIFT, v.position, 1.95 if v.size.x == 2 else 1.35, v.size.x * 0.62, v)
	else:
		v.queue_free()


func _add_claw(job: int, at: Vector3, height: float, width: float, cargo: Node3D) -> void:
	var claw := Claw.new()
	claw.setup(width)
	claw.job = job as Claw.Job
	claw.cargo = cargo
	claw.position = at + Vector3(0, height, 0)
	claw.rest_y = height
	add_child(claw)
	claws.append(claw)


## 물건이 벨트에서 사라질 때. 집었으면 집게가 들고 올라가고, 폐기구면 뚜껑이 흔들린다.
func _item_gone(tr: ItemLayer.Track, next: Sim.Building, grabbed: bool) -> void:
	if grabbed:
		var held := Node3D.new()
		var body := MeshInstance3D.new()
		body.mesh = Items.mesh(tr.kind)
		body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.position.y = tr.shown.y
		held.add_child(body)
		held.position = Vector3(tr.shown.x, 0, tr.shown.z)
		add_child(held)
		_add_claw(Claw.Job.LIFT, held.position, 0.78, 0.44, held)
	elif next != null and visuals.has(next.id):
		(visuals[next.id] as BuildingVisual).poke()


## 막혀서 못 내보낸 완성품은 배출구에 걸친 채로 보인다.
func _held_items() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for b: Sim.Building in sim.buildings.values():
		if b.out_item == null:
			continue
		var target := BeltLayer.out_cell(b)
		var way := Vector2(Sim.DIRS[b.dir])
		var edge := Vector2(target) + Vector2(0.5, 0.5) - way * 0.5
		var peek := 0.02 if sim.building_at(target) == null else -0.17
		out.append({"kind": b.out_item.kind, "mask": b.out_item.mask, "id": b.out_item.id, "at": edge + way * peek, "yaw": -PI * 0.5 * b.dir})
	return out
