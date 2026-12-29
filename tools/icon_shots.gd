extends Node
## 선반과 보상에 쓸 물건 다섯(pellet, wire, case, speaker, phone)과 뒷문, 출하구 그림을 실제 모형에서 찍어 assets/icons/*.png로 남긴다.
## 도구 띠의 기계 아홉은 tools/make_icons.gd가 뽑는다. 모형이 바뀌면 다시 돌린다.
## python3 tools/render.py 55 res://tools/icon_shots.tscn [--only=phone,gate] [--out=res://shots/icons]
## 새 그림을 넣은 뒤에는 Godot --headless --path . --import 를 한 번 한다.

const FloorLayer := preload("res://src/view/floor_layer.gd")
const Sim := preload("res://src/sim/factory_sim.gd")
const Items := preload("res://src/view/item_models.gd")

const SIZE := 384
const PAD := 10
## 공장의 작업등이 닿지 않는 먼 곳에 세운다. 빛은 여기 것만 받는다.
const AT := Vector3(-300, 0, -300)
const MACHINES: Array[StringName] = [&"back_door", &"gate"]
const THINGS := {&"pellet": 0, &"wire": 1, &"case": 2, &"speaker": 3, &"phone": 4}

var out := "res://assets/icons"
var stage := SubViewport.new()
var camera := Camera3D.new()
var holder := Node3D.new()


func _ready() -> void:
	RenderingServer.render_loop_enabled = false
	var only: PackedStringArray = []
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=").split(",")
		elif arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	stage.size = Vector2i(SIZE, SIZE) * 2
	stage.transparent_bg = true
	stage.own_world_3d = true
	stage.msaa_3d = Viewport.MSAA_8X
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(stage)
	_light()
	camera.fov = 20.0
	camera.near = 1.0
	camera.far = 60.0
	stage.add_child(camera)
	holder.position = AT
	stage.add_child(holder)
	await _thing(&"phone", THINGS[&"phone"])  # 첫 장은 셰이더가 덜 준비돼 비어 나온다
	for type in MACHINES:
		if only.is_empty() or only.has(type):
			await _machine(type)
	for name: StringName in THINGS:
		if only.is_empty() or only.has(name):
			await _thing(name, THINGS[name])
	get_tree().quit()


func _light() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("9fb6b4")
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world := WorldEnvironment.new()
	world.environment = env
	stage.add_child(world)
	for one: Array in [[Vector3(-48, 38, 0), "ffe9c8", 1.45, true], [Vector3(-20, -140, 0), "8fc0c8", 0.8, false], [Vector3(-14, -30, 0), "fff3df", 0.5, false]]:
		var lamp := DirectionalLight3D.new()
		lamp.rotation_degrees = one[0]
		lamp.light_color = Color(one[1] as String)
		lamp.light_energy = one[2]
		lamp.shadow_enabled = one[3]
		lamp.directional_shadow_max_distance = 40.0
		stage.add_child(lamp)


func _machine(type: StringName) -> void:
	var layer := FloorLayer.new()
	holder.add_child(layer)
	var b := Sim.Building.new()
	b.id = 1
	b.type = type
	layer.show_plan({1: b}, false, false)
	for v in layer.visuals.values():
		for i in 3:
			v.animate(b, 1.0, 0.7 + i * .1, .1, false, .1)
	await _shoot(type, layer, -28.0, 34.0)


func _thing(name: StringName, kind: int) -> void:
	var body := MeshInstance3D.new()
	body.mesh = Items.mesh(kind, true)
	holder.add_child(body)
	await _shoot(name, body, 18.0, 52.0)


func _bounds(node: Node, to: Transform3D) -> AABB:
	var out_box := AABB()
	if node is Node3D and not (node as Node3D).visible or node is MultiMeshInstance3D:
		return out_box
	var here := to * (node as Node3D).transform if node is Node3D else to
	if node is VisualInstance3D and not node is Light3D and (node as VisualInstance3D).visible:
		out_box = here * (node as VisualInstance3D).get_aabb()
	for child in node.get_children():
		var box := _bounds(child, here)
		if box.size.length() > 0.0:
			out_box = box if out_box.size.length() == 0.0 else out_box.merge(box)
	return out_box


func _shoot(name: StringName, node: Node3D, turn: float, tilt: float, room := 1.18) -> void:
	await get_tree().process_frame
	var box := _bounds(node, Transform3D.IDENTITY)
	var middle := AT + box.get_center()
	var basis := Basis.from_euler(Vector3(deg_to_rad(-tilt), deg_to_rad(turn), 0))
	var far := box.size.length() * .5 / tan(deg_to_rad(camera.fov * .5)) * room + 0.5
	camera.near = 0.05
	camera.transform = Transform3D(basis, middle + basis.z * far)
	await get_tree().process_frame
	for i in 2:
		RenderingServer.force_draw(false)
	var image := stage.get_texture().get_image()
	image.convert(Image.FORMAT_RGBA8)
	var used := image.get_used_rect()
	if not used.has_area():
		print("빈 그림 ", name)
		node.queue_free()
		return
	var edge := maxi(used.size.x, used.size.y)
	var canvas := Image.create_empty(edge, edge, false, Image.FORMAT_RGBA8)
	canvas.blit_rect(image, used, (Vector2i(edge, edge) - used.size) / 2)
	canvas.resize(SIZE - PAD * 2, SIZE - PAD * 2, Image.INTERPOLATE_LANCZOS)
	var final := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	final.blit_rect(canvas, Rect2i(Vector2i.ZERO, canvas.get_size()), Vector2i(PAD, PAD))
	final.fix_alpha_edges()
	final.save_png("%s/%s.png" % [out, name])
	print("%s %s" % [name, used])
	node.queue_free()
	await get_tree().process_frame
