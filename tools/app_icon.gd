extends Node
## 앱 그림에 쓸 게임 그림 두 장: 불 켜진 아파트와 책상에 놓인 인터폰. 창은 안 뜬다.
## python3 tools/render.py 40 res://tools/app_icon.tscn <폴더>   보통은 tools/make_app.py가 부른다.

const Viewer := preload("res://src/ui/item_viewer.gd")
const DeskItem := preload("res://src/view/desk_item.gd")
const SIDE := 1024


func _ready() -> void:
	RenderingServer.render_loop_enabled = false
	var out: String = OS.get_cmdline_user_args()[0]
	var town := SubViewport.new()
	town.size = Vector2i(SIDE, SIDE)
	town.own_world_3d = true
	town.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(town)
	var view := FactoryView.new()
	town.add_child(view)
	view.set_process(false)
	view.setup(SimScenario.load_state("res://tools/scenarios/truck9_sick.save.json"))
	view.look_from(Vector3(10.4, 4.6, -3.0), -9.0, 2.0, 15.5)
	for i in 60:
		view.advance(.1)
		view.render(0.0)
	await _save(town, out + "/town.png")
	var desk := SubViewport.new()
	desk.size = Vector2i(SIDE, SIDE)
	desk.transparent_bg = true
	desk.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(desk)
	var viewer := Viewer.new()
	desk.add_child(viewer)
	viewer.size = Vector2(SIDE, SIDE)
	var phone := DeskItem.new()
	phone.setup(FactorySim.Kind.PHONE, 0)
	viewer.show_model(phone)
	viewer.turn(Vector2(12, 8))
	viewer._screen.fit()
	await get_tree().process_frame
	await _save(viewer._screen.viewport, out + "/phone.png")
	get_tree().quit()


func _save(port: SubViewport, path: String) -> void:
	for i in 2:
		await get_tree().process_frame
		RenderingServer.force_draw(false)
	port.get_texture().get_image().save_png(path)
	print("저장 ", path)
