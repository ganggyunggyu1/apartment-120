extends Node3D
## 책상에서 돌려 보는 모형. 원점은 물건 가운데이고 폭은 약 1이다. 이 노드나 부모를 마음대로 돌리면 된다.
## 말하는 재료는 떨고, 그림자 없는 것은 깔판에 그림자가 없고, 거꾸로 가는 것은 가만히 두면 천천히 등을 돌린다.

const Items := preload("res://src/view/item_models.gd")
const Kit := preload("res://src/view/mesh_kit.gd")
const Look := preload("res://src/view/look.gd")
const Sim := preload("res://src/sim/factory_sim.gd")

const SCALE := 2.06
const HALF_THICK := 0.085
const MAT := Vector2(1.34, 1.30)   ## 초록 고무 깔판
const TURN_AFTER := 1.4            ## 가만히 두면 이만큼 뒤에 돌아선다(초)
const TURN_SPEED := 0.55           ## 라디안/초

var kind := 0
var mask := 0
var _body: MeshInstance3D
var _shade: MeshInstance3D
var _time := 0.0
var _still := 0.0
var _last := Basis.IDENTITY
var _creep := 0.0
var _laid := INF


func setup(item_kind: int, item_mask: int) -> void:
	kind = item_kind
	mask = item_mask
	_body = MeshInstance3D.new()
	_body.name = "Body"
	_body.mesh = Items.mesh(kind, true)
	_body.scale = Vector3.ONE * SCALE
	_body.position.y = -HALF_THICK * SCALE
	_body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_body)
	# 깔판은 윗면뿐이라 아래에서 보면 비쳐서 물건 바닥이 보인다.
	var k := Kit.new()
	k.paint(Color("5f7f72")).slab(Kit.rounded_rect(MAT.x, MAT.y, 0.07, 6), 0.0, 0.0)
	var mat := MeshInstance3D.new()
	mat.name = "Mat"
	mat.mesh = k.build(Look.fresh())
	mat.position.y = -HALF_THICK * SCALE - 0.012
	mat.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mat)
	if not mask & Sim.NOSHADOW:
		_shade = MeshInstance3D.new()
		_shade.name = "Shadow"
		_shade.position.y = -HALF_THICK * SCALE - 0.006
		_shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_shade)
		_lay_shadow(0.0)


## 깔판 위에만 그림자를 눕힌다. 깔판 밖은 빈 곳이라 잘라 낸다.
func _lay_shadow(spin: float) -> void:
	if absf(spin - _laid) < 0.02:
		return
	_laid = spin
	var outline := Items.shadow_outline(kind, spin)
	for i in outline.size():
		outline[i] *= SCALE
	var parts := Geometry2D.intersect_polygons(outline, Kit.rounded_rect(MAT.x, MAT.y, 0.07, 6))
	if parts.is_empty():
		return
	if not Geometry2D.is_polygon_clockwise(parts[0]) == Geometry2D.is_polygon_clockwise(outline):
		parts[0].reverse()
	var k := Kit.new()
	k.slab(parts[0], 0.0, 0.0)
	_shade.mesh = k.build(Look.shadow())


func _process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	_time += delta
	var offset := Vector3.ZERO
	var shake := Vector3.ZERO
	if mask & Sim.TALK and kind != Sim.Kind.PHONE:
		var n := _time * 61.0
		var burst := 0.5 + 0.5 * sin(_time * 5.0)
		offset = Vector3(0.026 * sin(n), 0.016 * absf(sin(n * 0.8)), 0.022 * cos(n * 1.3)) * burst
		shake = Vector3(0.03 * cos(n * 1.1), 0.05 * sin(n * 0.9), 0.03 * sin(n * 1.2)) * burst
	if mask & Sim.REVERSE and kind == Sim.Kind.PHONE:
		var now := global_basis if is_inside_tree() else basis
		if now.is_equal_approx(_last):
			_still += delta
		else:
			_still = 0.0
			_last = now
		if _still > TURN_AFTER:
			# 앞을 보고 있으면 등을 돌릴 때까지 조금씩 돈다
			var left := wrapf(PI - now.orthonormalized().get_euler().y - _creep, -PI, PI)
			_creep += clampf(left, -TURN_SPEED * delta, TURN_SPEED * delta) * (0.6 + 0.4 * sin(_time * 7.0))
	_body.basis = Basis.from_euler(shake + Vector3(0, _creep, 0)).scaled(Vector3.ONE * SCALE)
	_body.position = _body.basis * Vector3(0, -HALF_THICK, 0) + offset
	if _shade != null:
		_shade.position.x = offset.x
		_shade.position.z = offset.z
		_lay_shadow(_creep)
