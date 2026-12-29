extends Node3D
## 놓기 전에 보여 주는 옅은 모습(PLACE), 잡아 둔 자리(PLAN), 고른 표시(MARK).
## 벨트는 줄 전체, 기계는 한 대. 옮기기와 붙이기, 잡아 둔 자리는 여러 대를 한꺼번에 보여 준다.

const Kit := preload("res://src/view/mesh_kit.gd")
const Look := preload("res://src/view/look.gd")
const Models := preload("res://src/view/machine_models.gd")
const BeltLayer := preload("res://src/view/belt_layer.gd")
const Sim := preload("res://src/sim/factory_sim.gd")

enum { PLACE, PLAN, MARK }

const MAX_CELLS := 240
const LINE := 0.05          ## 테두리 두께(칸)

var style := PLACE
var _belts: Array[BeltLayer] = []      # 놓을 수 있는 것, 없는 것
var _paints: Array[ShaderMaterial] = []
var _machine: Node3D
var _machine_key := ""
var _many: Node3D
var _edges: MultiMeshInstance3D
var _corners: MultiMeshInstance3D
var _fill: MultiMeshInstance3D
var _cross: MultiMeshInstance3D


func _init(new_style: int = PLACE) -> void:
	style = new_style
	for good in 2:
		var paint := ShaderMaterial.new()
		var belt := ShaderMaterial.new()
		if style == PLAN:
			paint.shader = preload("res://src/view/shaders/plan_paint.gdshader")
			belt.shader = paint.shader
		else:
			paint.shader = preload("res://src/view/shaders/ghost_paint.gdshader")
			belt.shader = preload("res://src/view/shaders/ghost_belt.gdshader")
			for m: ShaderMaterial in [paint, belt]:
				Look._dress(m)
				m.set_shader_parameter("good", 1.0 - good)
		_paints.append(_front(paint))
		var layer := BeltLayer.new()
		layer.set_material(_front(belt))
		layer.position.y = 0.012
		add_child(layer)
		_belts.append(layer)
	_machine = Node3D.new()
	add_child(_machine)
	_many = Node3D.new()
	add_child(_many)
	# 칸의 한 변. 잡아 둔 자리는 점선이다.
	var bar := Kit.new()
	bar.paint(Look.IVORY_LIGHT)
	if style == PLAN:
		for x: float in [-0.375, -0.125, 0.125, 0.375]:
			bar.move(Vector3(x, 0.02, 0.5 - LINE * 0.5)).box(Vector3(0.14, 0.004, LINE * 0.8), 0.0)
	else:
		bar.move(Vector3(0, 0.02, 0.5 - LINE * 0.5)).box(Vector3(1.0, 0.004, LINE), 0.0)
	_edges = _marks(bar, MAX_CELLS * 4, 0.92, 0.26)
	# 고른 상자의 네 귀는 두껍게 꺾는다
	var bracket := Kit.new()
	bracket.paint(Look.IVORY_LIGHT)
	bracket.move(Vector3(0.355, 0.024, 0.52)).box(Vector3(0.37, 0.004, 0.10), 0.0)
	bracket.move(Vector3(0.52, 0.024, 0.335)).box(Vector3(0.10, 0.004, 0.33), 0.0)
	_corners = _marks(bracket, MAX_CELLS * 4, 1.0, 0.55)
	var fill := Kit.new()
	fill.paint(Look.IVORY_LIGHT).move(Vector3(0, 0.016, 0)).box(Vector3(1.0, 0.002, 1.0), 0.0)
	_fill = _marks(fill, MAX_CELLS, 0.055, 0.055)
	var cross := Kit.new()
	cross.paint(Look.IVORY_LIGHT)
	for a: float in [45.0, -45.0]:
		cross.move(Vector3(0, 0.0, 0), Vector3(0, a, 0)).box(Vector3(0.62, 0.012, 0.075), 0.0)
	_cross = _marks(cross, MAX_CELLS, 0.9, 0.9)
	hide_all()


## 겹친 속이 비치지 않게 깊이부터 적는 재질을 앞에 붙인다.
static func _front(paint: ShaderMaterial) -> ShaderMaterial:
	var depth := ShaderMaterial.new()
	depth.shader = preload("res://src/view/shaders/ghost_depth.gdshader")
	depth.render_priority = 1
	paint.render_priority = 2
	depth.next_pass = paint
	return depth


## 보이는 데서는 진하게, 가린 데서는 옅게 그리는 바닥 표시
func _marks(kit: Kit, most: int, front: float, behind: float) -> MultiMeshInstance3D:
	var mats: Array[StandardMaterial3D] = []
	for a: float in [behind, front]:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(1.45, 1.36, 1.12, a)
		m.render_priority = 4 if a == front else 3
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.no_depth_test = a == behind
		mats.append(m)
		if front == behind:
			break
	if mats.size() == 2:
		mats[0].next_pass = mats[1]
	var node := MultiMeshInstance3D.new()
	node.multimesh = MultiMesh.new()
	node.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	node.multimesh.mesh = kit.build(mats[0])
	node.multimesh.instance_count = most
	node.multimesh.visible_instance_count = 0
	node.custom_aabb = AABB(Vector3(-4, -1, -4), Vector3(30, 6, 22))
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node


func hide_all() -> void:
	visible = false


## 고른 칸들의 바깥 둘레에 테두리를 두르고 네 귀를 꺾는다.
func show_cells(cells: Array[Vector2i]) -> void:
	visible = not cells.is_empty()
	if not visible:
		return
	for layer in _belts:
		layer.visible = false
	_machine.visible = false
	_many.visible = false
	_outline([cells], [])


## 여러 가지를 한꺼번에. 하나는 {type, cell, dir, reach, ok}. 놓을 수 없는 것만 빗금과 ×표가 된다.
func show_many(list: Array[Dictionary]) -> void:
	for child in _many.get_children():
		child.free()
	visible = not list.is_empty()
	if list.is_empty():
		return
	_machine.visible = false
	_many.visible = true
	var groups: Array = []
	var line: Array[Vector2i] = []
	var bad: Array[Vector2i] = []
	var belts := [{}, {}]
	var ramps := [[], []]
	var plan := []
	for p in list:
		var type: StringName = p.type
		var reach: int = p.get("reach", 0)
		var no := 0 if p.get("ok", true) else 1
		var cells := cells_of(type, p.cell, p.dir, reach)
		if no:
			bad.append_array(cells)
		elif type == &"belt":
			line.append_array(cells)
		else:
			groups.append(cells)
		var b := Sim.Building.new()
		b.type = type
		b.cell = p.cell
		b.dir = p.dir
		b.reach = reach
		b.size = Vector2i.ONE * _size_of(type)
		plan.append(b)
		if type == &"belt":
			belts[no][p.cell] = p.dir
			continue
		if type == &"tunnel":
			ramps[no].append_array(BeltLayer.ramps_of([b]))
		var size := _size_of(type)
		_dress_machine(_many, type, p.dir, reach, no, Vector3(p.cell.x + size * 0.5, 0.012, p.cell.y + size * 0.5))
	var feeders := BeltLayer.feeders_of(plan)
	for i in 2:
		_belts[i].visible = not belts[i].is_empty() or not ramps[i].is_empty()
		if _belts[i].visible:
			_belts[i].rebuild(belts[i], feeders, 0.0, false, {}, ramps[i])
	groups.append(line)
	_outline(groups, bad)


static func _size_of(type: StringName) -> int:
	return 2 if type in [&"molder", &"winder", &"assembler"] else 1


static func cells_of(type: StringName, cell: Vector2i, dir: int, reach: int) -> Array[Vector2i]:
	if type == &"tunnel" and reach > 0:
		return [cell, cell + Sim.DIRS[dir] * reach]
	var out: Array[Vector2i] = []
	for y in _size_of(type):
		for x in _size_of(type):
			out.append(cell + Vector2i(x, y))
	return out


func show_at(type: StringName, cells: Array[Vector2i], dirs: Array[int], ok: bool, around: Array, reach := 0) -> void:
	if cells.is_empty():
		hide_all()
		return
	visible = true
	_many.visible = false
	var no := 0 if ok else 1
	_belts[1 - no].visible = false
	var spots: Array[Vector2i] = []
	var dir: int = dirs[0] if not dirs.is_empty() else 0
	if type == &"belt":
		_machine.visible = false
		_belts[no].visible = true
		var plan: Array = around.duplicate()
		var mine := {}
		for i in cells.size():
			var b := Sim.Building.new()
			b.type = &"belt"
			b.cell = cells[i]
			b.dir = dirs[mini(i, dirs.size() - 1)]
			mine[b.cell] = b.dir
			plan.append(b)
		_belts[no].rebuild(mine, BeltLayer.feeders_of(plan), 0.0, false)
		spots = cells
	else:
		_machine.visible = true
		var size := _size_of(type)
		_show_machine(type, dir, reach, no)
		_machine.position = Vector3(cells[0].x + size * 0.5, 0.012, cells[0].y + size * 0.5)
		spots = cells_of(type, cells[0], dir, reach)
		_belts[no].visible = type == &"tunnel"
		if type == &"tunnel":
			var b := Sim.Building.new()
			b.type = type
			b.cell = cells[0]
			b.dir = dir
			b.reach = reach
			_belts[no].rebuild({}, {}, 0.0, false, {}, BeltLayer.ramps_of([b]) if reach > 0 else [[cells[0], dir, BeltLayer.RAMP_IN]])
	if ok:
		_outline([spots], [])
	else:
		_outline([], spots)


## 묶음마다 바깥 둘레만 그린다. bad의 칸에는 ×표.
func _outline(groups: Array, bad: Array[Vector2i]) -> void:
	var edges := 0
	var corners := 0
	var fills := 0
	var most := _edges.multimesh.instance_count
	for group: Array in groups:
		var inside := {}
		for cell: Vector2i in group:
			inside[cell] = true
		for cell: Vector2i in inside:
			var at := Vector3(cell.x + 0.5, 0, cell.y + 0.5)
			if style == MARK and fills < MAX_CELLS:
				_fill.multimesh.set_instance_transform(fills, Transform3D(Basis.IDENTITY, at))
				fills += 1
			for d in 4:
				# 막대와 귀는 +z 변과 (+x, +z) 귀를 기준으로 만들었다
				var basis := Basis(Vector3.UP, deg_to_rad(Models.turn(d - 1)))
				var out: Vector2i = Sim.DIRS[d]
				var next: Vector2i = Sim.DIRS[(d + 3) & 3]
				if inside.has(cell + out) or edges >= most:
					continue
				_edges.multimesh.set_instance_transform(edges, Transform3D(basis, at))
				edges += 1
				if style == MARK and not inside.has(cell + next) and corners < most:
					_corners.multimesh.set_instance_transform(corners, Transform3D(basis, at))
					corners += 1
	_edges.multimesh.visible_instance_count = edges
	_corners.multimesh.visible_instance_count = corners
	_fill.multimesh.visible_instance_count = fills
	var n := mini(bad.size(), MAX_CELLS)
	for i in n:
		_cross.multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(bad[i].x + 0.5, Models.BELT_Y + 0.04, bad[i].y + 0.5)))
	_cross.multimesh.visible_instance_count = n


func _show_machine(type: StringName, dir: int, reach: int, no: int) -> void:
	var key := "%s%d/%d/%d" % [type, dir, reach, no]
	if key == _machine_key:
		return
	_machine_key = key
	for child in _machine.get_children():
		child.free()
	_dress_machine(_machine, type, dir, reach, no, Vector3.ZERO)


func _dress_machine(parent: Node3D, type: StringName, dir: int, reach: int, no: int, origin: Vector3) -> void:
	var shape := Models.shape(type, dir)
	var paint := _paints[no]
	_add(parent, shape.body, origin, paint)
	if type == &"tunnel":
		if reach <= 0:
			return
		_add(parent, Models.shape(&"tunnel_out", dir).body, origin + Models.way(dir) * reach, paint)
		var trail := _add(parent, Models.tunnel_trail(reach), origin + Vector3(0, 0.004, 0), null)
		trail.rotation_degrees.y = Models.turn(dir)
		return
	if _size_of(type) == 2:
		for i in 3:
			_add(parent, Models.lamp_mesh(), origin + Models.lamp_at(i), paint)
	var nodes := {}
	for name: StringName in shape.parts:
		var part: Dictionary = shape.parts[name]
		var at: Vector3 = part.at
		if type == &"filter" and name == &"flap":
			continue
		if type == &"filter" and name == &"side":
			at = Models.way(dir + 1) * 0.37 + at
		var under: Node3D = nodes.get(part.in, parent)
		var node := _add(under, part.mesh, at + (origin if under == parent else Vector3.ZERO), paint)
		nodes[name] = node
		if type == &"filter" and name == &"side":
			node.rotation_degrees.y = Models.turn(dir + 1)
		if type == &"filter" and String(name).begins_with("reel"):
			node.rotation_degrees.x = -34.0
		if type == &"tester" and name == &"wave":
			node.rotation_degrees.x = -30.0
		if type == &"splitter":
			node.rotation_degrees.y = Models.turn(dir)


func _add(parent: Node3D, mesh: Mesh, at: Vector3, paint: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = paint
	node.position = at
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node
