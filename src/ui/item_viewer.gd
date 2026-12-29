extends Control
## 책상 위 물건 하나를 크게 놓고 마우스로 돌려 본다.

const Kit := preload("res://src/ui/ui_kit.gd")
const SharpViewport := preload("res://src/ui/sharp_viewport.gd")
const START := Vector2(-0.55, 0.42)
const FOV := 22.0

var _screen := SharpViewport.new()
var _pivot := Node3D.new()
var _model: Node3D
var _camera := Camera3D.new()
var _dragging := false


func _init() -> void:
	mouse_default_cursor_shape = Control.CURSOR_MOVE
	_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_screen)
	_screen.viewport.transparent_bg = true
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("8fa6a8")
	env.ambient_light_energy = .42
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world := WorldEnvironment.new()
	world.environment = env
	_screen.viewport.add_child(world)
	for one: Array in [[Vector3(-46, -52, 0), "ffe3bd", .95], [Vector3(-12, 140, 0), "8fc0c8", .45]]:
		var lamp := DirectionalLight3D.new()
		lamp.rotation_degrees = one[0]
		lamp.light_color = Color(one[1] as String)
		lamp.light_energy = one[2]
		_screen.viewport.add_child(lamp)
	_camera.fov = FOV
	_camera.near = .05
	for node: Node in [_camera, _pivot]:
		_screen.viewport.add_child(node)
	resized.connect(_fit)


## 칸이 세로로 길면 폭에, 가로로 길면 높이에 맞춘다. 어느 쪽으로 돌려도 잘리지 않는다.
func _fit() -> void:
	_camera.keep_aspect = Camera3D.KEEP_WIDTH if size.x < size.y else Camera3D.KEEP_HEIGHT


## 모형을 바꾼다. null이면 빈 책상.
func show_model(model: Node3D) -> void:
	if _model != null:
		_model.queue_free()
	_model = model
	_pivot.rotation = Vector3(-START.x, START.y, 0)
	if model == null:
		return
	_pivot.add_child(model)
	var bounds := _bounds(model, Transform3D.IDENTITY)
	model.position -= bounds.get_center()
	_camera.position.z = maxf(bounds.size.length(), .1) * .5 * 1.02 / sin(deg_to_rad(FOV * .5))


func turn(by: Vector2) -> void:
	_pivot.rotation.x = clampf(_pivot.rotation.x + by.y * .01, -1.5, 1.5)
	_pivot.rotation.y += by.x * .01


func angle() -> Vector3:
	return _pivot.rotation


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed
		accept_event()
	elif event is InputEventMouseMotion and _dragging:
		turn(event.relative)
		accept_event()


static func _bounds(node: Node, to_root: Transform3D) -> AABB:
	var out := AABB()
	var here := to_root
	if node is Node3D:
		here = to_root * (node as Node3D).transform
	if node is VisualInstance3D and not node is Light3D:
		out = here * (node as VisualInstance3D).get_aabb()
	for child in node.get_children():
		var box := _bounds(child, here)
		if box.has_surface() or box.size.length() > 0.0:
			out = box if out.size.length() == 0.0 else out.merge(box)
	return out
