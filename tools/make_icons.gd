extends Node
## 도구 띠에 쓸 기계 미리 보기를 뽑는다. 바탕은 투명하고 256×256이다.
## python3 tools/render.py 58 res://tools/make_icons.tscn [이름 …] → assets/icons/<이름>.png
## 모형을 고쳤으면 다시 돌린다. 새 이름을 더했을 때만 --import를 한 번 한다.

const Sim := preload("res://src/sim/factory_sim.gd")
const Look := preload("res://src/view/look.gd")
const Models := preload("res://src/view/machine_models.gd")
const BeltLayer := preload("res://src/view/belt_layer.gd")
const Visual := preload("res://src/view/building_visual.gd")

const SIZE := 256
## 두 배로 그려서 줄인다. 가장자리가 매끈해진다.
const OVER := 3
const ALL: Array[StringName] = [&"belt", &"tunnel", &"splitter", &"molder", &"winder", &"assembler", &"tester", &"filter", &"trash"]

var stage: SubViewport
var camera: Camera3D
var holder: Node3D


func _ready() -> void:
	RenderingServer.render_loop_enabled = false
	await get_tree().process_frame
	_build_stage()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/icons"))
	var names: Array[StringName] = []
	for arg in OS.get_cmdline_user_args():
		names.append(StringName(arg))
	for type in names if not names.is_empty() else ALL:
		await _draw(type)
	get_tree().quit()


func _build_stage() -> void:
	stage = SubViewport.new()
	stage.size = Vector2i.ONE * SIZE * OVER
	stage.own_world_3d = true
	stage.transparent_bg = true
	stage.msaa_3d = Viewport.MSAA_4X
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(stage)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("c9d6da")
	env.ambient_light_energy = 0.75
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 1.6
	camera = Camera3D.new()
	camera.environment = env
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	stage.add_child(camera)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color("fff0d8")
	sun.light_energy = 2.1
	sun.shadow_enabled = true
	sun.rotation_degrees = Vector3(-52, -38, 0)
	stage.add_child(sun)
	var back := DirectionalLight3D.new()
	back.light_color = Color("9fc3cf")
	back.light_energy = 0.7
	back.rotation_degrees = Vector3(-20, 150, 0)
	stage.add_child(back)
	holder = Node3D.new()
	stage.add_child(holder)


func _draw(type: StringName) -> void:
	for child in holder.get_children():
		child.free()
	var b := Sim.Building.new()
	b.type = type
	b.cell = Vector2i.ZERO
	b.size = Vector2i(2, 2) if type in [&"molder", &"winder", &"assembler"] else Vector2i.ONE
	b.dir = 0
	b.reach = 2 if type == &"tunnel" else 0
	b.last_out = 0
	if b.size.x == 2:
		b.duration = 100
		b.progress = 40
	var list: Array = [b]
	if type == &"belt":
		for i in 1:
			var more := Sim.Building.new()
			more.type = &"belt"
			more.cell = Vector2i(1 + i, 0)
			more.dir = 0
			list.append(more)
	var belts := BeltLayer.new()
	holder.add_child(belts)
	belts.show_buildings(list, 0.0, false)
	belts.set_travel(0.0, 0.0)
	if type != &"belt":
		var v := Visual.new()
		holder.add_child(v)
		v.setup(b, false)
		for i in 40:
			v.animate(b, 0.0, i * 0.05, 0.05, false)
	await get_tree().process_frame
	# 모형이 꽉 차게 카메라를 맞춘다
	var box := AABB()
	for node: Node in holder.find_children("*", "VisualInstance3D", true, false):
		if node is Light3D or not (node as VisualInstance3D).is_visible_in_tree():
			continue
		var one := (node as VisualInstance3D).global_transform * (node as VisualInstance3D).get_aabb()
		if one.size == Vector3.ZERO:
			continue
		box = one if box.size == Vector3.ZERO else box.merge(one)
	if type == &"tunnel":
		box.position.y = 0.0
		box.size.y = 0.66
	camera.rotation_degrees = Vector3(-33, 26, 0)
	var basis := camera.global_basis
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	for i in 8:
		var p := box.get_endpoint(i)
		var q := Vector2(p.dot(basis.x), p.dot(basis.y))
		low = low.min(q)
		high = high.max(q)
	var mid := (low + high) * 0.5
	camera.size = maxf(high.x - low.x, high.y - low.y) * 1.04
	camera.global_position = basis.x * mid.x + basis.y * mid.y + basis.z * 20.0
	await get_tree().process_frame
	RenderingServer.force_draw(false)
	RenderingServer.force_draw(false)
	var img := stage.get_texture().get_image()
	if img == null:
		print("그림 없음(headless)")
		return
	img.convert(Image.FORMAT_RGBA8)
	img = _fit(img)
	var path := "res://assets/icons/%s.png" % type
	img.save_png(path)
	print("저장 %s" % path)


## 빈 둘레를 잘라 내고 네모 한가운데에 고르게 앉힌다.
func _fit(img: Image) -> Image:
	var used := img.get_used_rect()
	var side := int(maxi(used.size.x, used.size.y) * 1.07)
	var out := Image.create(side, side, false, Image.FORMAT_RGBA8)
	out.blit_rect(img, used, (Vector2i(side, side) - used.size) / 2)
	out.premultiply_alpha()
	out.resize(SIZE, SIZE, Image.INTERPOLATE_LANCZOS)
	# 곱한 색을 되돌린다
	for y in SIZE:
		for x in SIZE:
			var c := out.get_pixel(x, y)
			if c.a > 0.003:
				out.set_pixel(x, y, Color(minf(c.r / c.a, 1.0), minf(c.g / c.a, 1.0), minf(c.b / c.a, 1.0), c.a))
	return out
