extends Node3D
## 공장의 빛 전부. 환경, 등, 빛줄기, 먼지, 그리고 이상이 번질 때 등이 하나씩 나가는 일을 맡는다.
##
## 주된 빛은 왼쪽 뒤 높은 데서 비스듬히 내려오는 등 하나다. 앞에 끼운 그림(_pools) 덕분에 바닥에는 천장 형광등 여덟 개의 둥근 빛이 앉고,
## 그림자는 모두 한 방향으로 또렷하게 떨어진다. 물건 그림자는 이상 현상의 단서라 흐려지면 안 된다.
## 그림자 없는 작은 등은 shaders/pool.gdshaderinc가 한 번에 셈한다.

const Kit := preload("res://src/view/mesh_kit.gd")
const Look := preload("res://src/view/look.gd")
const Items := preload("res://src/view/item_models.gd")
const Shell := preload("res://src/view/shell.gd")
const Props := preload("res://src/view/props.gd")

## 아파트와 땅 위. 공장 등이 닿지 않는다
const ABOVE := 2
## 벨트 위 물건
const GOODS := 4

const KEY := 8.2
const KEY_ANGLE := 21.0
const KEY_AWAY := 40.0
const SKY := 0.21
const POOL := 9.0
const COOL := Color("e4f3ee")
const COLD := Color("a9cbe0")
const LAMP := Color("ffb35e")
## 형광등 여덟의 빛이 앉는 자리(x, z). 뒷벽 턱에 달린 등과 왼쪽부터 짝이 맞는다. shaders/pool.gdshaderinc와 같다
const POOLS: Array[Vector2] = [Vector2(2.6, 3), Vector2(2.6, 9), Vector2(7.6, 3), Vector2(7.6, 9), Vector2(12.6, 3), Vector2(12.6, 9), Vector2(17.6, 3), Vector2(17.6, 9)]
## 다 물들어도 이만큼은 남는다
const KEEP := 2
const DYING := 2.6      ## 떨다가 나갈 때까지(초)

var env := Environment.new()
var key := SpotLight3D.new()
var above := DirectionalLight3D.new()
var focus := SpotLight3D.new()
var bench := SpotLight3D.new()          ## 가운데 갓등
## 공장이 식은 정도 0~1
var mood := 0.0

## 새벽이 가까운 정도 0~1. 아파트에 닿는 하늘빛과 안개만 바꾼다. 공장 안은 그대로다
var dawn := 0.0

var _mood_goal := 0.0
var _alive := PackedByteArray([1, 1, 1, 1, 1, 1, 1, 1])
var _since := PackedFloat32Array([9, 9, 9, 9, 9, 9, 9, 9])   # 켜지거나 나가기 시작한 뒤 지난 시간
var _glow := PackedFloat32Array([1, 1, 1, 1, 1, 1, 1, 1])
var _tubes: Array[GeometryInstance3D] = []
var _shafts: Array[GeometryInstance3D] = []
var _warm: Array[GeometryInstance3D] = []
var _dust := ShaderMaterial.new()
var _floor: ShaderMaterial = null
var _baked := PackedByteArray()
var _level := 1.0
var _dim := 1.0
var _clock := 0.0


func _init() -> void:
	_build_env()
	var way := Vector3(Items.SHADOW_LEAN.x, -1.0, Items.SHADOW_LEAN.y).normalized()
	key.basis = Basis.looking_at(way)
	key.position = Vector3(10.4, 0, 6.0) - way * KEY_AWAY
	key.spot_range = KEY_AWAY * 2.4
	key.spot_attenuation = 0.0
	key.spot_angle = KEY_ANGLE
	key.spot_angle_attenuation = 0.4
	key.light_specular = 0.22
	key.light_cull_mask = 1 | GOODS
	key.shadow_caster_mask = 1 | GOODS
	key.shadow_enabled = true
	key.shadow_opacity = 0.95
	key.shadow_bias = 0.006
	key.shadow_normal_bias = 0.0
	key.shadow_blur = 0.6
	add_child(key)
	# 땅 위: 도시 불빛을 받은 밤하늘
	above.basis = Basis.looking_at(Vector3(0.75, -0.62, -0.42))
	above.light_color = Color("8fa9cf")
	above.light_cull_mask = ABOVE
	add_child(above)
	focus.light_color = Color("fff0d2")
	focus.spot_range = 9.0
	focus.spot_angle = 24.0
	focus.spot_angle_attenuation = 0.6
	focus.visible = false
	add_child(focus)
	bench.position = Props.LAMPS[2] + Vector3(0, -0.36, 0.98)
	bench.rotation_degrees = Vector3(-72, 180, 0)
	bench.light_color = LAMP
	bench.spot_range = 5.2
	bench.spot_angle = 62.0
	bench.spot_angle_attenuation = 0.8
	bench.spot_attenuation = 1.1
	bench.light_cull_mask = 1 | GOODS
	add_child(bench)
	_build_dust()
	_bake()


## 뒷벽 마디에 형광등 알과 빛줄기를 단다. 뒷벽이 걷히면 같이 사라진다. settle() 전에 부른다.
func hang(back: Node3D, floor_skin: ShaderMaterial) -> void:
	_floor = floor_skin
	var k := Kit.new()
	k.move(Vector3(-0.70, 0, 0), Vector3(0, 0, -90)).rod(0.026, 1.40, 0.004, 10)
	var tube := k.build()
	var skin := ShaderMaterial.new()
	skin.shader = preload("res://src/view/shaders/tube.gdshader")
	var air := ShaderMaterial.new()
	air.shader = preload("res://src/view/shaders/shaft.gdshader")
	air.set_shader_parameter("cloud", Look.cloud())
	for i in 8:
		var at := Props.tube_at(i)
		var node := _hang(back, tube, skin)
		node.position = at
		_tubes.append(node)
		var spot := POOLS[i]
		var sheet := _hang(back, _sheet(at, Vector3(lerpf(at.x, spot.x, 0.5), 0.25, minf(spot.y, 5.4)), 1.3, 3.6), air)
		_shafts.append(sheet)
	for at: Vector3 in Props.LAMPS:
		var from := at + Vector3(0, -0.42, 0.98)
		var cone := _hang(back, _sheet(from, from + Vector3(0, -1.75, 0.55), 0.42, 2.2), air)
		cone.set_instance_shader_parameter(&"tint", Vector3(1.0, 0.56, 0.22))
		_warm.append(cone)
	apply()


func _hang(parent: Node3D, mesh: Mesh, mat: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node


## 위는 좁고 아래는 넓은 빛 한 장. 앞에서 보는 눈을 향한다.
static func _sheet(top: Vector3, bottom: Vector3, narrow: float, wide: float) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	const N := 8
	for i in N + 1:
		var t := float(i) / N
		var c := top.lerp(bottom, t)
		var half := lerpf(narrow, wide, t) * 0.5
		for s in N + 1:
			var u := float(s) / N
			v.append(c + Vector3((u * 2.0 - 1.0) * half, 0, 0))
			uv.append(Vector2(u, t))
	for i in N:
		for s in N:
			var o := i * (N + 1) + s
			idx.append_array([o, o + 1, o + N + 2, o, o + N + 2, o + N + 1])
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _build_dust() -> void:
	_dust.shader = preload("res://src/view/shaders/dust.gdshader")
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	var node := MultiMeshInstance3D.new()
	node.multimesh = MultiMesh.new()
	node.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	node.multimesh.use_custom_data = true
	node.multimesh.mesh = quad
	node.multimesh.instance_count = 420
	node.material_override = _dust
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(Vector3(-3, 0, -2), Vector3(27, 4, 16))
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i in node.multimesh.instance_count:
		node.multimesh.set_instance_transform(i, Transform3D.IDENTITY)
		node.multimesh.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))
	add_child(node)


# ---------------------------------------------------------------- 세기

## 공장 등 밝기. 1이면 평소, 0이면 창밖 빛만 남는다.
func set_level(level: float) -> void:
	_level = level
	apply()


## 한 대를 비추는 동안 둘레를 어둡게 한다.
func set_dim(dim: float) -> void:
	_dim = dim
	apply()


## 이상이 번진 정도(0~1). 오르면 물든 기계(spots, 칸 자리)와 가까운 형광등부터 떨다가 나가고 남은 빛이 식는다.
func set_mood(amount: float, spots: PackedVector2Array = PackedVector2Array(), at_once := false) -> void:
	_mood_goal = clampf(amount, 0.0, 1.0)
	var want := roundi(_mood_goal * (POOLS.size() - KEEP))
	var dead := _alive.count(0)
	while dead != want:
		var pick := -1
		var best := INF
		for i in POOLS.size():
			if (_alive[i] == 1) != (dead < want):
				continue
			var near := float(posmod(i * 5 + 3, 8)) * 0.01 + 40.0
			for s in spots:
				near = minf(near, s.distance_to(POOLS[i]) + float(i) * 0.001)
			if dead > want:
				near = -near
			if near < best:
				best = near
				pick = i
		if pick < 0:
			break
		_alive[pick] = 0 if dead < want else 1
		_since[pick] = 0.0
		dead = _alive.count(0)
	if at_once:
		mood = _mood_goal
		_since.fill(9.0)
		_step_tubes()
		apply()


func advance(delta: float) -> void:
	_clock += delta
	mood = move_toward(mood, _mood_goal, delta * 0.12)
	for i in _since.size():
		_since[i] += delta
	_step_tubes()
	apply()


func _step_tubes() -> void:
	var now := PackedByteArray()
	now.resize(8)
	for i in 8:
		var t := _since[i]
		var g := 1.0
		if _alive[i] == 0:
			# 몇 번 떨고 나간다. 나간 뒤에도 아주 가끔 한 번 튄다
			g = 0.0 if t > DYING else (0.12 if sin(t * 41.0) * sin(t * 13.0 + i) > 0.12 else 0.9) * (1.0 - 0.4 * t / DYING)
			if t > DYING and fposmod(_clock + i * 3.7, 17.0) < 0.07:
				g = 0.35
		elif t < 0.9:
			g = 0.15 if sin(t * 38.0) > 0.0 else 0.9
		elif i == 5 and fposmod(_clock, 11.3) < 0.10:
			g = 0.55
		_glow[i] = g
		# 바닥의 둥근 빛은 켜졌는지 나갔는지만 따른다
		now[i] = 0 if _alive[i] == 0 and t > DYING * 0.55 else 1
	if now != _baked:
		_bake(now)


func apply() -> void:
	var l := _level * _dim
	key.light_energy = KEY * l * (1.0 - 0.16 * mood)
	key.light_color = COOL.lerp(COLD, mood)
	above.light_energy = lerpf(0.34, 0.95, dawn)
	above.light_color = Color("8fa9cf").lerp(Color("b4c3d6"), dawn)
	env.fog_light_energy = lerpf(0.20, 0.42, dawn)
	bench.light_energy = 6.5 * l
	env.background_energy_multiplier = SKY * lerpf(0.14, 1.0, l) * (1.0 - 0.22 * mood)
	env.adjustment_saturation = lerpf(1.12, 0.74, mood)
	var flick := 1.0
	var t := fposmod(_clock, 9.0)
	if t < 0.9:
		flick = 0.25 + 0.75 * absf(sin(t * 23.0) * sin(t * 7.0))
	RenderingServer.global_shader_parameter_set(&"pool_level", POOL * l)
	RenderingServer.global_shader_parameter_set(&"lamp_level", l)
	RenderingServer.global_shader_parameter_set(&"lamp_flick", flick)
	RenderingServer.global_shader_parameter_set(&"mood", mood)
	for i in _tubes.size():
		_tubes[i].set_instance_shader_parameter(&"glow", _glow[i] * l)
		_shafts[i].set_instance_shader_parameter(&"glow", _glow[i] * l)
	for i in _warm.size():
		_warm[i].set_instance_shader_parameter(&"glow", 1.9 * l * (1.0 - smoothstep(WARM_OUT[i] - 0.03, WARM_OUT[i], mood)) * (flick if i == 3 else 1.0))
	_dust.set_shader_parameter("level", l)
	if _floor != null:
		var row := PackedFloat32Array()
		for g in _glow:
			row.append(g * l)
		_floor.set_shader_parameter("tubes", row)


## shaders/pool.gdshaderinc의 WALL_OUT과 같다
const WARM_OUT: Array[float] = [0.30, 0.62, 2.0, 0.16, 0.82]


## 멀리 물러나면 안개가 공장을 덮지 않게 시작 거리를 민다.
func see_from(far: float) -> void:
	env.fog_depth_begin = maxf(52.0, far * 1.25)
	env.fog_depth_end = env.fog_depth_begin + 190.0


## 주된 빛 앞에 끼우는 그림. 등 아래는 밝고 사이와 가장자리는 어둡다. 나간 등의 자리는 비운다.
func _bake(on := PackedByteArray([1, 1, 1, 1, 1, 1, 1, 1])) -> void:
	_baked = on
	const N := 128
	var img := Image.create(N, N, false, Image.FORMAT_RGB8)
	var reach := tan(deg_to_rad(KEY_ANGLE))
	var lit := on.count(1)
	for y in N:
		for x in N:
			var way := key.basis * Vector3(((x + 0.5) / N * 2.0 - 1.0) * reach, (1.0 - (y + 0.5) / N * 2.0) * reach, -1.0)
			var hit := key.position - way * ((key.position.y - 0.4) / way.y)
			var glow := 0.0
			for i in 8:
				if on[i] == 1:
					var d := Vector2((hit.x - POOLS[i].x) * 0.95, (hit.z - POOLS[i].y) * 0.79)
					glow += exp(-d.length_squared() / 3.8)
			# 짓는 자리 안은 어디나 벨트와 물건이 읽힐 만큼은 밝다
			var inside := smoothstep(1.8, -0.9, maxf(maxf(-hit.x, hit.x - 20.0), maxf(-hit.z, hit.z - 12.0)))
			# 등이 나간 만큼 바탕을 조금 올려 어두워도 벨트는 읽히게 한다
			var v := clampf(lerpf(0.04, 0.15 + 0.014 * (8 - lit), inside) + lerpf(0.42, 0.80, inside) * glow, 0.0, 1.0)
			img.set_pixel(x, y, Color(v * lerpf(0.80, 1.0, v), v * lerpf(0.95, 1.0, v), v))
	img.generate_mipmaps()
	# 먼저 끼운 그림을 새 그림이 들어간 뒤까지 쥐고 있어야 엔진이 투덜대지 않는다
	var last := key.light_projector
	key.light_projector = ImageTexture.create_from_image(img)
	last = null


func _build_env() -> void:
	var sky := Sky.new()
	var m := ShaderMaterial.new()
	m.shader = preload("res://src/view/shaders/sky.gdshader")
	sky.sky_material = m
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	env.sky = sky
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 1.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.12
	# 구석 그늘(SSAO)은 2ms를 쓰는데 이 어둠에서는 있으나 없으나 같은 그림이라 켜지 않는다. 닿은 자리의 어둠은 contact 재질이 맡는다
	env.ssao_enabled = false
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_strength = 1.0
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 1.1
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color(0.150, 0.165, 0.195)
	env.fog_light_energy = 0.20
	env.fog_density = 0.94
	env.fog_depth_curve = 1.0
	env.fog_sky_affect = 0.0
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.12
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
