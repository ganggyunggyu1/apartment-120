extends Node3D
## 김, 먼지, 불꽃. 공장 시계로 흘러서 멈추면 같이 멈춘다. 놓을 때 이는 먼지(dust)만 멈춘 동안에도 흐른다. 알갱이를 직접 셈하니 같은 장면은 늘 같은 그림이다.

const Look := preload("res://src/view/look.gd")

const MAX_PUFF := 260
const MAX_SPARK := 220

class Bit:
	extends RefCounted
	var at: Vector3
	var go: Vector3
	var age := 0.0
	var life := 1.0
	var size := 0.1
	var grow := 0.2
	var dense := 0.3
	var seed := 0.0
	var tint := 0.0
	var bright := 1.0
	var real := false     ## 실제 시간으로 흐른다

var _puffs: Array[Bit] = []
var _sparks: Array[Bit] = []
var _puff_mesh: MultiMesh
var _spark_mesh: MultiMesh
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	_rng.seed = 1994
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var m := ShaderMaterial.new()
	m.shader = preload("res://src/view/shaders/puff.gdshader")
	m.set_shader_parameter("cloud", Look.cloud())
	_puff_mesh = _layer(quad, m, MAX_PUFF)
	var s := ShaderMaterial.new()
	s.shader = preload("res://src/view/shaders/spark.gdshader")
	var streak := QuadMesh.new()
	streak.size = Vector2.ONE
	_spark_mesh = _layer(streak, s, MAX_SPARK)


func _layer(mesh: Mesh, mat: Material, most: int) -> MultiMesh:
	var node := MultiMeshInstance3D.new()
	node.multimesh = MultiMesh.new()
	node.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	node.multimesh.use_custom_data = true
	node.multimesh.mesh = mesh
	node.multimesh.instance_count = most
	node.multimesh.visible_instance_count = 0
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(Vector3(-8, -2, -16), Vector3(40, 30, 34))
	add_child(node)
	return node.multimesh


func clear() -> void:
	_puffs.clear()
	_sparks.clear()


func puff(at: Vector3, go: Vector3, size: float, grow: float, life: float, dense: float, tint: float = 0.0, bright: float = 1.0) -> void:
	if _puffs.size() >= MAX_PUFF:
		_puffs.pop_front()
	var b := Bit.new()
	b.at = at
	b.go = go
	b.size = size
	b.grow = grow
	b.life = life
	b.dense = dense
	b.tint = tint
	b.bright = bright
	b.seed = _rng.randf()
	_puffs.append(b)


## 멈춘 채 지어도 일어나는 먼지
func dust(at: Vector3, go: Vector3, size: float, grow: float, life: float, dense: float, bright: float = 0.8) -> void:
	puff(at, go, size, grow, life, dense, -1.0, bright)
	_puffs[-1].real = true


## 실제 흐른 시간만큼 dust를 흘린다. floor_layer.advance가 매 장 부른다.
func drift(delta: float) -> void:
	for b in _puffs:
		if b.real:
			_flow(b, delta)


static func _flow(b: Bit, delta: float) -> void:
	b.age += delta
	b.at += b.go * delta
	b.go *= exp(-delta * (3.4 if b.real else 1.6))
	b.go.y += delta * 0.10


## 한 점에서 count개가 튄다.
func burst(at: Vector3, count: int, speed: float) -> void:
	for i in count:
		if _sparks.size() >= MAX_SPARK:
			_sparks.pop_front()
		var b := Bit.new()
		b.at = at
		var a := _rng.randf() * TAU
		b.go = Vector3(cos(a), _rng.randf_range(0.2, 1.3), sin(a)) * speed * _rng.randf_range(0.4, 1.0)
		b.life = _rng.randf_range(0.18, 0.55)
		b.size = _rng.randf_range(0.010, 0.018)
		_sparks.append(b)


## 무거운 것이 내려앉을 때 둘레로 퍼지는 먼지
func thud(at: Vector3, half: float) -> void:
	var many := int(10 + half * 14.0)
	for i in many:
		var a := TAU * (i + _rng.randf() * 0.6) / many
		# 네모난 밑동 둘레에서 바깥으로
		var out := Vector3(cos(a), 0, sin(a))
		var edge := out / maxf(absf(out.x), absf(out.z)) * half
		dust(at + edge + Vector3(0, 0.12, 0), out * _rng.randf_range(1.4, 2.8) + Vector3(0, 0.45, 0), 0.24, 0.62, _rng.randf_range(0.5, 0.9), 0.80, 1.15)
		if i % 3 == 0:
			dust(at + edge * 0.95 + Vector3(0, 0.22, 0), out * 0.8 + Vector3(0, 0.95, 0), 0.26, 0.80, _rng.randf_range(0.8, 1.2), 0.45, 1.10)


func advance(delta: float, camera: Camera3D) -> void:
	var n := 0
	for i in range(_puffs.size() - 1, -1, -1):
		var b := _puffs[i]
		if not b.real:
			_flow(b, delta)
		if b.age >= b.life:
			_puffs.remove_at(i)
	for b in _puffs:
		var t := b.age / b.life
		var size := b.size + b.grow * sqrt(t)
		_puff_mesh.set_instance_transform(n, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * size), b.at))
		_puff_mesh.set_instance_custom_data(n, Color(b.dense * smoothstep(0.0, 0.12, t) * (1.0 - t) * (1.0 - t), b.seed, b.bright, b.tint))
		n += 1
	_puff_mesh.visible_instance_count = n
	n = 0
	var eye := camera.global_position if camera != null and camera.is_inside_tree() else Vector3(10, 20, 20)
	for i in range(_sparks.size() - 1, -1, -1):
		var b := _sparks[i]
		b.age += delta
		if b.age >= b.life:
			_sparks.remove_at(i)
			continue
		b.go.y -= 7.0 * delta
		b.at += b.go * delta
		if b.at.y < 0.02:
			b.at.y = 0.02
			b.go = b.go * Vector3(0.6, -0.4, 0.6)
	for b in _sparks:
		var t := b.age / b.life
		var along := b.go.normalized()
		var side := along.cross(eye - b.at).normalized()
		var long := clampf(b.go.length() * 0.05, 0.03, 0.16)
		_spark_mesh.set_instance_transform(n, Transform3D(Basis(side * b.size, along * long, side.cross(along)), b.at))
		_spark_mesh.set_instance_custom_data(n, Color(1.0 - t * t, 1.0 - t, 0, 0))
		n += 1
	_spark_mesh.visible_instance_count = n
