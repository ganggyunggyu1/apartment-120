extends RefCounted
## 손. 마우스와 트랙패드와 자판을 읽어 놓기, 끌기, 치우기, 집기로 바꾼다. 공장은 main.sim의 명령으로만 바꾼다.
## 놓을 자리를 정하고 놓는 일은 placing.gd, 여러 개 고르고 옮기고 붙이는 일은 picks.gd가 맡는다. 여기서는 어느 손놀림인지만 가린다.

const LOOK_SECONDS := 1.6  ## 맥박이 말한 기계를 비추는 시간
const Icons := preload("res://src/ui/icons.gd")
const Keys := preload("res://src/play/keys.gd")
const Picks := preload("res://src/play/picks.gd")
const Placing := preload("res://src/play/placing.gd")
const BeltPath := Placing.BeltPath
const MACHINES := Placing.MACHINES
## 휠 한 칸에 당기는 비율
const WHEEL_STEP := 1.16
const KEY_STEP := 1.35
## 트랙패드가 보내는 값 하나가 손가락이 간 몇 점인지. 맥은 점에 0.03을 곱해 보낸다. 바닥이 손가락에 붙어 다닌다
const PAN_POINTS := 33.0
## 누른 채 이만큼(글자 화면 좌표) 움직여야 끈 것으로 친다. 누르다 손이 떨린 것은 누른 것이다
const DRAG := 7.0
## 안 되는 까닭이 마우스 옆에 머무는 시간(초)과, 마우스가 이만큼 멀어지면 먼저 지우는 거리
const WHY_SECONDS := 1.8
const WHY_FAR := 90.0
## 화면 가장자리에서 이 안에 마우스가 있으면 화면을 옮긴다(설정에서 켰을 때)
const EDGE := 14.0

## 화면만 움직이는 일. 글자를 숨긴 채로도 한다
const CAMERA: Array[StringName] = [&"zoom", &"zoom_in", &"zoom_out", &"turn_view", &"home_view", &"follow", &"escape", &"look_at"]
## 누르고 있으면 되풀이하는 일
const REPEATS: Array[StringName] = [&"undo", &"redo", &"zoom"]

var main: Main
var picks: Picks
var placing: Placing
## 고른 도구. &""는 빈손, &"remove"는 치우기
var tool: StringName = &""
var selected := -1
var teaching := false

var _pointer := Vector2(-1, -1)
var _down := Vector2.INF         # 빈손으로 누른 화면 자리. 끌기 시작하면 INF
var _down_cell := FactorySim.NOWHERE
var _down_ground := Vector2.ZERO
var _put_at := FactorySim.NOWHERE # 방금 기계를 놓은 칸. 마우스가 떠나면 잊는다
var _touched := -1               # 벨트를 끌려고 누른 순간 마우스 밑에 있던 물건. 끌지 않고 떼면 그것을 집는다
var _ghost: Array[Dictionary] = []
var _erasing := false
var _erase_last := FactorySim.NOWHERE
var _panning := false
var _turning := false            # 화면을 돌리고 기울이는 중
var _ways := {}                  # 누르고 있는 옮기기 자판
var _gesture: Array = []         # 방금 받은 트랙패드 손짓
var _why := ""                   # 방금 안 된 까닭
var _why_left := 0.0
var _why_at := Vector2.ZERO
var _reveal := 0                 # 고른 기계가 카드에 가리는지 볼 때까지 남은 장
var _shown := -1                 # 가리는지 이미 본 기계

var dir: int:
	get: return placing.dir
	set(value): placing.dir = value
var _belt: BeltPath:
	get: return placing.belt
	set(value): placing.belt = value

var sim: FactorySim:
	get: return main.sim
var view: FactoryView:
	get: return main.view
var hud: Hud:
	get: return main.hud
var audio: AudioDirector:
	get: return main.audio


func _init(p_main: Main) -> void:
	main = p_main
	picks = Picks.new(p_main)
	placing = Placing.new(p_main)


## 새 판이나 다른 화면으로 갈 때. 들고 끌던 것을 모두 잊는다.
func clear() -> void:
	tool = &""
	selected = -1
	teaching = false
	_down = Vector2.INF
	_ghost.clear()
	_erasing = false
	_panning = false
	_turning = false
	_ways.clear()
	_why_left = 0.0
	_shown = -1
	placing.clear()
	picks.clear()


func drop_all() -> void:
	clear()
	view.clear_ghost()


## 창이 뒤로 갔다. 떼는 신호가 안 오니 누르고 있던 것을 여기서 놓는다. 고른 것과 도구는 남는다.
func let_go() -> void:
	_cancel_drag()
	_stop_erase()
	_down = Vector2.INF
	_panning = false
	_turning = false
	_ways.clear()


## 무엇을 누른 채 끌고 있는지. 이때는 카메라를 가져가지 않는다.
func is_holding() -> bool:
	return is_working() or _panning or _turning or _down.is_finite()


## 바닥에 끌어서 놓거나 옮기거나 치우는 중인지
func is_working() -> bool:
	return placing.is_busy() or picks.moving or picks.box_from != FactorySim.NOWHERE or _erasing


## 매 장. 누르고 있는 자판으로 화면을 옮기고, 끌던 것과 미리보기를 마우스에 맞춘다.
func advance(delta: float) -> void:
	var way := _edge_way()
	for key: Key in _ways:
		way += Keys.WAYS[key]
	view.nudge(way, delta)
	_why_left -= delta
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_why_at = _pointer  # 끌면서 막힌 까닭은 손을 뗄 때까지 따라다닌다.
	elif _pointer.distance_to(_why_at) > WHY_FAR:
		_why_left = 0.0
	_update_ground()
	_drag()
	_update_pointer()
	_keep_card_clear()


# ---------------------------------------------------------------- 이름으로 부르는 일

## Main.act()가 판 안의 일을 넘긴다. 자판, 도구 판, 옆 판이 모두 이 이름을 쓴다.
func act(what: StringName, arg: Variant = null) -> void:
	if not what in CAMERA:  # 글자를 숨긴 채로는 화면만 움직인다. 공장을 만지면 글자가 돌아온다.
		_bring_text_back()
	match what:
		&"tool":
			# 첫 줄을 까는 동안 안내가 시킨 도구는 한 번 더 눌러도 놓지 않는다.
			choose_tool(&"" if tool == arg and not hud.guide.is_asking_for(arg) else arg)
		&"remove":
			choose_tool(&"" if tool == &"remove" else &"remove")
		&"pick_same":
			_pick_same()
		&"rotate":
			_rotate(1 if arg == null else int(arg))
		&"rotate_card":
			_rotate_building(selected_building(), 1)
		&"flip":
			var b := _building_under()
			_flip(b if b != null and b.type == &"filter" else selected_building())
		&"erase":
			_erase_key()
		&"remove_picked":
			if not picks.remove() and not _remove_card():
				deny("치울 것부터 고르세요")
		&"undo":
			if not _cancel_drag():  # 끌던 중이면 그 끌기만 없던 일로 한다.
				_step_back(main.history.undo(), "되돌릴 게 없어요")
		&"redo":
			_cancel_drag()
			_step_back(main.history.redo(), "다시 실행할 게 없어요", false)
		&"copy":
			if picks.copy(_cell_under()):
				hud.notice("복사했어요. %s+V로 붙여 넣으세요" % Keys.command(), 3.0)
			else:
				deny("복사할 것부터 고르세요")
		&"paste":
			_cancel_drag()
			if picks.paste_begin():
				choose_tool(&"", false)
			else:
				deny("%s+C로 먼저 복사하세요" % Keys.command())
		&"zoom":
			_pull(KEY_STEP if int(arg) > 0 else 1.0 / KEY_STEP, _middle())
		&"zoom_in":
			_pull(KEY_STEP, _middle())
		&"zoom_out":
			_pull(1.0 / KEY_STEP, _middle())
		&"turn_view":
			view.turn(int(arg))
		&"home_view":
			main.follow.stop()
			view.reset_camera()
		&"follow":
			main.follow_under(_item_under())
		&"escape":
			_escape()
		&"look_at":  # 값은 건물 번호. 맥박이 말한 기계로 간다
			_visit(arg)
		&"remove_card":
			_remove_card()
		&"scrap":
			_scrap(selected_building())
		&"close_card":
			selected = -1
		&"listen":
			if sim.hand != null:
				hud.voice_cell = FactorySim.NOWHERE
				audio.speak_item(sim.hand.mask)
		&"shelve":
			_say(sim.hand_to_shelf(), &"menu")
			teaching = false
		&"discard":
			_say(sim.discard_hand(), &"discard")
			teaching = false
		&"shelf":
			_take_from_shelf(arg)
		&"teach":
			_ask_to_teach()
		&"reward":
			_say(sim.choose_reward(arg), &"menu")


## 글자를 숨겨 두었으면 되돌린다. 되돌렸으면 true
func _bring_text_back() -> bool:
	if not hud.is_text_hidden():
		return false
	hud.hide_text(false)
	return true


func _visit(id: int) -> void:
	if sim.buildings.has(id):
		selected = id
		_shown = id  # 비추고 돌아오는 동안 카메라를 또 옮기지 않는다.
		view.focus_cell(sim.buildings[id].cell, LOOK_SECONDS)


func _middle() -> Vector2:
	return hud.safe_area().get_center()


## 도구를 든다. 보관함이 빈 기계도 들 수 있다. 놓으면 자리만 잡힌다.
func choose_tool(type: StringName, drop_picks := true) -> void:
	tool = type
	placing.clear()
	teaching = false
	if type != &"":
		selected = -1
	if drop_picks:
		picks.clear()


## 성공했으면 소리를 내고, 아니면 이유를 띄운다.
func _say(result: Dictionary, sound: StringName = &"") -> bool:
	if not result.ok:
		deny(result.reason)
	elif sound != &"":
		audio.play_ui(sound)
	return result.ok


## 안 되는 까닭을 말한다. 마우스가 바닥 위면 바로 그 옆에, 아니면(단추를 눌렀으면) 아래쪽 한 줄에.
func deny(reason: String) -> void:
	audio.play_ui(&"deny")
	if _on_world() and not hud.is_text_hidden():
		_why = reason
		_why_left = WHY_SECONDS
		_why_at = _pointer
	else:
		hud.notice(reason)


func _step_back(done: bool, reason: String, count := true) -> void:
	if not done:
		deny(reason)
		return
	picks.refresh()
	if count:
		main.undone()


## 마우스 밑에 있는 것(잡아 둔 자리도)과 같은 도구를 같은 방향으로 든다. 빈 바닥이면 내려놓는다.
func _pick_same() -> void:
	var b := _building_under()
	if b != null and not Picks.FIXED.has(b.type):
		choose_tool(b.type)
		dir = b.dir
		placing.reach = b.reach if b.reach > 0 else placing.reach
	else:
		var p := sim.plan_at(_cell_under())
		choose_tool(p.get("type", &""))
		if p.is_empty():
			return
		dir = p.dir
	placing.dir_fixed = true


func selected_building() -> FactorySim.Building:
	return sim.buildings.get(selected)


# ---------------------------------------------------------------- 놓기, 돌리기, 치우기

## 가리킨 자리에 든 것을 놓는다. 마지막 한 대를 놓았으면 도구를 내려놓는다.
func _place_here() -> void:
	var plan := placing.aim(tool, _place_cell())
	if not placing.put(plan):
		return
	_put_at = _place_cell()
	if plan.way == Placing.Way.LATER or placing.left(tool) != 0:
		return
	hud.guide.look(sim)  # 다음에 할 일이 벨트면 바로 쥐여 준다. 빈손으로 끌면 아무 일도 안 일어난다.
	choose_tool(&"belt" if hud.guide.tool == &"belt" else &"")


func _commit_belt() -> void:
	var path := placing.belt
	if path.cells.size() == 1 and (sim.building_at(path.cells[0]) != null or _touched >= 0):  # 끌지 않고 누르기만 했으면 빈손처럼 집거나 본다.
		placing.drop()
		if _touched >= 0 or sim.building_at(path.cells[0]).type != &"belt":
			_look_at(path.cells[0], _touched)
		return
	placing.belt_end()


## 옮기거나 붙이는 중이면 그것을, 든 도구를 여기 놓을 수 있으면 도구를, 아니면 마우스 밑의 것을 돌린다.
func _rotate(steps: int) -> void:
	if picks.rotate(steps):
		audio.play_ui(&"place")
		return
	var b := _building_under()
	var holds := not tool in [&"", &"remove"]
	var here := _place_cell()
	var aimed: bool = holds and tool != &"belt" and here != FactorySim.NOWHERE and placing.aim(tool, here).ok
	if b != null and not aimed and not placing.is_busy():
		_rotate_building(b, steps)
	elif holds:
		dir = (placing.facing(tool, here) if here != FactorySim.NOWHERE else dir) + steps & 3
		placing.dir_fixed = true
	elif selected_building() != null:
		_rotate_building(selected_building(), steps)
	else:
		deny("돌릴 것부터 고르세요")


func _rotate_building(b: FactorySim.Building, steps: int) -> void:
	if b == null:
		return
	main.history.begin()
	_say(sim.rotate_at(b.cell, (b.dir + steps) & 3), &"place")
	main.history.end()


func _flip(b: FactorySim.Building) -> void:
	if b == null or b.type != &"filter":
		deny("판별기부터 고르세요")
		return
	main.history.begin()
	_say(sim.flip_filter(b.cell), &"place")
	main.history.end()


func _remove_card() -> bool:
	var b := selected_building()
	if b == null:
		return false
	main.history.begin()
	_say(sim.remove_at(b.cell))
	main.history.end()
	selected = -1
	return true


## 버린 기계는 되돌릴 수 없다.
func _scrap(b: FactorySim.Building) -> void:
	if b != null and _say(sim.scrap_at(b.cell)):
		selected = -1
		main.history.forget_redo()


## X. 고른 것이 있으면 고른 것을, 없으면 마우스 밑의 것부터 치운다. 누른 채 움직이면 이어서 치운다.
func _erase_key() -> void:
	if placing.is_busy() or picks.is_busy() or picks.remove():
		return
	_start_erase()


func _start_erase() -> void:
	var cell := _cell_under()
	if cell == FactorySim.NOWHERE or _erasing:
		return
	_erasing = true
	_erase_last = cell
	main.history.begin()
	var b := sim.building_at(cell)
	if b != null:
		_say(sim.remove_at(cell))
		if not FactorySim.FREE.has(b.type):
			_stop_erase()
	elif not sim.plan_at(cell).is_empty():
		sim.unplan(cell)


## 이어서 치울 때는 벨트, 지하 벨트, 분배기, 폐기구처럼 얼마든지 다시 놓는 것과 잡아 둔 자리만 지운다. 기계는 하나씩만 치워진다.
func _erase_to(cell: Vector2i) -> void:
	if cell == FactorySim.NOWHERE or cell == _erase_last:
		return
	for at in BeltPath.between(_erase_last, cell):
		var b := sim.building_at(at)
		if b == null:
			sim.unplan(at)
		elif FactorySim.FREE.has(b.type):
			sim.remove_at(at)
	_erase_last = cell


func _stop_erase() -> void:
	if _erasing:
		main.history.end()
	_erasing = false


## 끌고 있던 것(벨트, 지하 벨트, 옮기기, 상자)만 그만둔다. 끌던 것이 없으면 false
func _cancel_drag() -> bool:
	if placing.is_busy():
		placing.drop()
	elif picks.moving or picks.box_from != FactorySim.NOWHERE:
		picks.drop()
	else:
		return false
	return true


# ---------------------------------------------------------------- 손, 책상, 선반

func _grab(item_id: int) -> void:
	if sim.hand != null:
		deny("손에 든 것부터 내려놓으세요")
		return
	if _say(sim.grab(item_id), &"menu"):
		selected = -1


func _take_from_shelf(index: int) -> void:
	if sim.shelf[index] == null:
		return
	if sim.hand != null and sim.shelf.has(null):
		sim.hand_to_shelf()
	if _say(sim.shelf_to_hand(index), &"menu"):
		selected = -1


func _filters() -> Array[FactorySim.Building]:
	var out: Array[FactorySim.Building] = []
	for b: FactorySim.Building in sim.buildings.values():
		if b.type == &"filter":
			out.append(b)
	return out


## 판별기가 하나면 바로 가르치고, 여럿이면 고르게 한다.
func _ask_to_teach() -> void:
	var filters := _filters()
	if filters.is_empty():
		deny("판별기부터 바닥에 놓으세요")
	elif filters.size() == 1:
		_teach(filters[0])
	else:
		choose_tool(&"")
		teaching = true
		hud.notice("등록할 판별기를 누르세요", 5.0)


func _teach(b: FactorySim.Building) -> void:
	if _say(sim.teach(b.cell)):
		teaching = false
		hud.notice("이제 %s을 옆 출구로 보내요" % Icons.ODD_NAMES[b.taught], 4.0)


# ---------------------------------------------------------------- 마우스가 가리키는 것

## 바닥 좌표(칸 중심이 정수)를 화면 좌표로 바꾸는 식을 글자판에 넘긴다.
func _update_ground() -> void:
	hud.overlay.ground_at = func(g: Vector2) -> Vector2:
		var p := view.floor_to_screen(g + Vector2(0.5, 0.5))
		return hud.world.to_outside(p) if p.is_finite() else p


## 마우스가 가리키는 바닥 자리(칸 중심이 정수). 하늘을 가리키면 INF
func ground_under() -> Vector2:
	return view.screen_to_floor(hud.world.to_inside(_pointer)) - Vector2(0.5, 0.5)


## 글자판에 가리지 않은 바닥 칸. 아니면 NOWHERE.
func _cell_under() -> Vector2i:
	var ground := ground_under()
	if not ground.is_finite() or not _on_world():
		return FactorySim.NOWHERE
	var cell := Vector2i(ground.round())
	return cell if Picks.FLOOR.has_point(cell) else FactorySim.NOWHERE


func _on_world() -> bool:
	return hud.safe_area().has_point(_pointer) and main.get_viewport().gui_get_hovered_control() == null


func _building_under() -> FactorySim.Building:
	return sim.building_at(_cell_under())


func _item_under() -> int:
	return view.item_at(hud.world.to_inside(_pointer)) if _on_world() else -1


## 벨트를 든 채 가리킨 물건. 물건은 벨트 높이만큼 떠 있어서 그 뒤의 빈 칸 위로 보이기도 한다.
## 빈 칸에서는 이미 이상한 것이 드러난 물건에 바로 닿았을 때만 친다. 멀쩡한 것까지 치면 붐비는 줄 뒤에 벨트를 못 놓는다.
func _item_on_belt(cell: Vector2i) -> int:
	var bare := sim.building_at(cell) == null
	if not _on_world() or bare and sim.hand != null:
		return -1
	var id := view.item_at(hud.world.to_inside(_pointer), bare)
	return id if not bare or _looks_odd(sim.items.get(id)) else -1


## 눈이나 귀로 이미 이상한 줄 알 수 있는 물건인지. 말하는 것은 시험대에서 말하기 전에는 모른다.
func _looks_odd(it: FactorySim.Item) -> bool:
	return it != null and (it.mask & ~FactorySim.TALK != 0 or it.mask != 0 and it.tested)


func _place_cell() -> Vector2i:
	return placing.cell_for(tool, _cell_under(), ground_under())


## 끌고 있는 것을 마우스 자리로 옮긴다. 자판으로 화면을 옮기는 동안에도 맞게 매 장 부른다.
func _drag() -> void:
	var ground := ground_under()
	if not ground.is_finite():
		return
	if placing.belt != null:
		if placing.belt.move_to(ground):
			audio.play_ui(&"place")
	elif placing.tunnel != FactorySim.NOWHERE:
		if placing.tunnel_to(ground):
			audio.play_ui(&"place")
	elif picks.moving:
		picks.move_to(ground)
	elif picks.pasting:
		picks.paste_to(ground)
	elif picks.box_from != FactorySim.NOWHERE:
		picks.box_drag(Vector2i(ground.round()).clamp(Vector2i.ZERO, Picks.FLOOR.size - Vector2i.ONE))
	elif _erasing:
		_erase_to(_cell_under())


func _update_pointer() -> void:
	var overlay := hud.overlay
	overlay.pointer = _pointer - overlay.global_position
	overlay.pointer_text = ""
	overlay.hover = {}
	overlay.targets.clear()
	if teaching:
		for b in _filters():
			overlay.targets.append({"cell": b.cell, "size": b.size})
	if picks.box_from != FactorySim.NOWHERE:
		overlay.targets.append(picks.box())
	_preview(overlay)
	if _why_left > 0.0:
		overlay.pointer_text = _why


## 지금 놓거나 떼면 생길 일을 보인다. 가리킨 것의 이름도 여기서 붙인다.
func _preview(overlay: Hud.Overlay) -> void:
	if placing.belt != null:
		_show_plan(placing.belt_ghost(placing.belt), overlay)
		return
	if picks.moving or picks.pasting:
		_show_plan(picks.ghost(), overlay)
		return
	var cell := _place_cell()
	if placing.tunnel != FactorySim.NOWHERE:
		cell = placing.tunnel
	if cell == FactorySim.NOWHERE or picks.is_busy() or _panning or _turning:
		_show_ghost([])
	elif tool == &"" or tool == &"remove" or _can_teach_at(cell) or (tool == &"belt" and (sim.building_at(cell) != null or sim.hand == null and _item_on_belt(cell) >= 0)):
		_show_ghost([])
		_hover(cell)
	elif tool == &"belt":
		_show_plan(placing.belt_ghost(BeltPath.new(cell)), overlay)
	else:
		var plan := placing.aim(tool, cell)
		if cell != _put_at:
			_put_at = FactorySim.NOWHERE
		elif not plan.ok:  # 방금 놓은 자리다. 마우스를 옮기기 전에는 못 놓는다고 하지 않는다.
			_show_ghost([])
			return
		var one: Array[Dictionary] = [plan]
		_show_ghost(one)
		overlay.pointer_text = plan.why


func _show_plan(plan: Dictionary, overlay: Hud.Overlay) -> void:
	_show_ghost(plan.list)
	overlay.pointer_text = plan.why


## 미리보기. 달라졌을 때만 화면에 알린다.
func _show_ghost(list: Array[Dictionary]) -> void:
	if list == _ghost:
		return
	_ghost = list
	if list.is_empty():
		view.clear_ghost()
	else:
		view.set_ghosts(list)


func _hover(cell: Vector2i) -> void:
	var b := sim.building_at(cell)
	var p := sim.plan_at(cell) if b == null else {}
	var item := _item_under() if tool != &"remove" and sim.hand == null else -1
	if item >= 0 and sim.items.has(item):
		var it: FactorySim.Item = sim.items[item]
		var at := Vector2(sim.item_point(it)) / FactorySim.UNITS - Vector2(.25, .25)
		hud.overlay.hover = {"cell": at, "size": Vector2(.5, .5), "text": FactorySim.KIND_NAMES[it.kind]}
	elif b != null and (tool == &"remove" or b.type != &"belt"):
		var text: String = Icons.TOOL_NAMES[b.type]
		if b.type == &"filter" and b.taught != 0:
			text += ", " + Icons.ODD_NAMES[b.taught]
		hud.overlay.hover = {"cell": Vector2(b.cell), "size": Vector2(b.size), "text": text, "at": b.cell}
	elif not p.is_empty():
		hud.overlay.hover = {"cell": Vector2(p.cell), "size": Vector2(Picks.size_of(p.type)), "text": "%s 자리" % Icons.TOOL_NAMES[p.type]}


## 고른 기계가 막 뜬 카드에 가리면 가린 만큼만 비켜 보인다. 카드가 자리를 잡은 다음 장에 한 번 본다.
func _keep_card_clear() -> void:
	if selected != _shown:
		_shown = selected
		_reveal = 2
	if _reveal <= 0 or view.is_focusing():
		return
	_reveal -= 1
	var b := selected_building()
	if _reveal > 0 or b == null:
		return
	var open := hud.open_area().grow(-24.0)
	var pixels := Rect2(hud.world.to_inside(open.position), open.size * hud.world.pixels)
	for at: Vector2i in [b.cell, b.cell + b.size - Vector2i.ONE]:
		view.reveal(at, pixels)


## 마우스가 화면 가장자리에 붙었으면 그쪽. 설정에서 켰을 때만
func _edge_way() -> Vector2:
	if not main.options[&"edge_pan"] or _panning or _turning:
		return Vector2.ZERO
	var whole := main.get_viewport().get_visible_rect()
	if not whole.has_point(_pointer):
		return Vector2.ZERO
	var out := Vector2.ZERO
	for axis in 2:
		if _pointer[axis] <= EDGE:
			out[axis] = -1.0
		elif _pointer[axis] >= whole.size[axis] - EDGE:
			out[axis] = 1.0
	return out


# ---------------------------------------------------------------- 입력

## 끌기는 글자판 위로 지나가도 이어져야 해서 Main._input()에서 먼저 본다.
func input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_pointer = event.position
		placing.deep = event.shift_pressed
		if _turning:
			view.orbit(event.relative * hud.world.pixels)
		elif _panning:
			view.pan(event.relative * hud.world.pixels)
		elif _down.is_finite() and _pointer.distance_to(_down) > DRAG:
			_begin_drag()
		_drag()
	elif event is InputEventMouseButton and not event.pressed:
		_pointer = event.position
		_release(event.button_index)
	elif event is InputEventKey:
		var key := Keys.key_of(event)
		if key == KEY_SHIFT:
			placing.deep = event.pressed
		elif event.is_command_or_control_pressed():
			_ways.clear()  # 맥은 Command를 누른 동안 다른 자판을 뗀 신호를 안 보낸다.
		if not event.pressed:
			_ways.erase(key)
			if key == KEY_X:
				_stop_erase()


## 글자판이 안 가져간 입력.
func unhandled(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		_pointer = event.position
		main.watch.touched()
		_press(event)
	elif event is InputEventGesture and _is_echo(event):
		return
	elif event is InputEventPanGesture:
		main.watch.touched()
		if event.alt_pressed:
			view.orbit(-event.delta * PAN_POINTS * hud.world.pixels)
		else:
			view.pan(-event.delta * PAN_POINTS * hud.world.pixels)
	elif event is InputEventMagnifyGesture:
		main.watch.touched()
		_pull(event.factor, event.position)
	elif event is InputEventKey and event.pressed:
		var said := Keys.read(event)
		if event.echo and (said.is_empty() or not said[0] in REPEATS):
			return
		main.watch.touched()
		if not said.is_empty():
			main.act(said[0], said[1])
		elif Keys.WAYS.has(Keys.key_of(event)) and not event.is_command_or_control_pressed():
			_ways[Keys.key_of(event)] = true


## Godot 4.8은 트랙패드 손짓 하나를 잇달아 두 번 보낸다. 그대로 쓰면 화면이 손가락보다 두 배로 간다. 바로 앞 것과 똑같으면 메아리로 본다.
func _is_echo(event: InputEventGesture) -> bool:
	var now := [Engine.get_process_frames(), event.position, event.delta if event is InputEventPanGesture else event.get("factor")]
	if now == _gesture:
		_gesture = []
		return true
	_gesture = now
	return false


func _press(event: InputEventMouseButton) -> void:
	match event.button_index:
		MOUSE_BUTTON_LEFT:
			_update_ground()
			if event.alt_pressed:
				_turning = true
			elif picks.pasting:
				_drag()
				picks.paste_at()
			elif event.shift_pressed and not tool in [&"belt", &"tunnel"]:
				_begin_box()
			else:
				_press_left()
		MOUSE_BUTTON_RIGHT:
			if picks.pasting:
				picks.drop()
			elif not _cancel_drag():
				_start_erase()
		MOUSE_BUTTON_MIDDLE:
			_panning = true
		MOUSE_BUTTON_WHEEL_UP:
			_pull(_wheel(event), _pointer)
		MOUSE_BUTTON_WHEEL_DOWN:
			_pull(1.0 / _wheel(event), _pointer)


## 휠을 빨리 굴리면 더 당긴다.
func _wheel(event: InputEventMouseButton) -> float:
	return pow(WHEEL_STEP, clampf(event.factor, .6, 3.0) if event.factor > 0.0 else 1.0)


## Shift를 누르고 끌면 상자로 고르고, 누르기만 하면 하나를 넣거나 뺀다.
func _begin_box() -> void:
	var cell := _cell_under()
	if cell != FactorySim.NOWHERE:
		choose_tool(&"", false)
		selected = -1
		picks.box_begin(cell)


func _press_left() -> void:
	var cell := _cell_under()
	if tool != &"" and _bring_text_back():
		return
	if _can_teach_at(cell):
		_teach(sim.building_at(cell))
		return
	match tool:
		&"":
			_down = _pointer
			_down_cell = cell
			_down_ground = ground_under()
			if _item_under() >= 0:  # 움직이는 물건은 누른 순간 집는다. 떼기를 기다리면 지나가 버린다.
				_down = Vector2.INF
				_look_at(cell, _item_under())
		&"remove":
			_start_erase()
		&"belt":
			if cell != FactorySim.NOWHERE:
				placing.belt_begin(cell)
				_touched = _item_on_belt(cell)
		&"tunnel":
			if cell != FactorySim.NOWHERE:
				placing.tunnel_begin(cell)
		_:
			if cell != FactorySim.NOWHERE:
				_place_here()


## 빈손으로 누른 채 움직였다. 기계나 고른 것 위면 그것을 옮기고, 아니면 화면을 옮긴다.
func _begin_drag() -> void:
	var b := sim.building_at(_down_cell)
	if b != null and Picks.FIXED.has(b.type):
		deny(Picks.STUCK)
	elif not picks.move_begin(_down_cell, _down_ground):
		_panning = true
		view.pan((_pointer - _down) * hud.world.pixels)
	else:
		selected = -1
	_down = Vector2.INF


## 빈손으로 누르기만 했다. 기계면 카드를 열고, 잡아 둔 자리면 고르고, 빈 바닥이면 고른 것을 놓는다.
func _click(cell: Vector2i) -> void:
	if _bring_text_back():
		return
	picks.clear()
	if _look_at(cell, -1):
		return
	selected = -1
	var p := sim.plan_at(cell)
	if not p.is_empty():
		picks.spots.append(p.cell)
		picks.show()
		hud.notice("%s 자리예요. X를 누르면 지워요" % Icons.TOOL_NAMES[p.type], 3.0)


## 물건을 든 채 판별기를 가리키면 어떤 도구를 골랐든 가르치려는 것으로 본다.
func _can_teach_at(cell: Vector2i) -> bool:
	var b := sim.building_at(cell)
	return sim.hand != null and b != null and b.type == &"filter"


## 물건 집기, 기계 보기 순서로 본다. 누를 것이 없으면 false.
func _look_at(cell: Vector2i, item: int) -> bool:
	var b := sim.building_at(cell)
	if item >= 0 and sim.items.has(item):
		_grab(item)
	elif b != null:
		selected = b.id
	else:
		return false
	return true


func _release(button: MouseButton) -> void:
	match button:
		MOUSE_BUTTON_LEFT:
			if _turning:
				_turning = false
			elif placing.belt != null:
				_drag()
				_commit_belt()
			elif placing.tunnel != FactorySim.NOWHERE:
				_drag()
				var plan := placing.aim(&"tunnel", placing.tunnel)
				placing.drop()
				placing.put(plan)
				placing.dir_fixed = false
			elif picks.moving:
				_drag()
				picks.move_end()
			elif picks.box_from != FactorySim.NOWHERE:
				_drag()
				picks.box_end()
			elif _down.is_finite():
				_click(_down_cell)
			_down = Vector2.INF
			_stop_erase()
			_panning = false
		MOUSE_BUTTON_RIGHT:
			_stop_erase()
		MOUSE_BUTTON_MIDDLE:
			_panning = false


## Esc는 하고 있던 일을 하나씩 내려놓고, 더 없으면 메뉴를 연다.
func _escape() -> void:
	if hud.menu.visible:
		main.toggle_menu()
	elif hud.is_text_hidden():
		hud.hide_text(false)
	elif _cancel_drag():
		pass
	elif picks.pasting or not picks.is_empty():
		picks.clear()
	elif sim.hand != null and sim.shelf.has(null):  # 집은 것이 있으면 메뉴보다 먼저 선반에 놓는다.
		act(&"shelve")
	elif tool != &"" or teaching:
		choose_tool(&"")
	elif selected >= 0:
		selected = -1
	elif main.follow.is_on():
		main.follow.stop()
	else:
		main.toggle_menu()


## 휠과 두 손가락 벌리기. 단계 없이 부드럽게 당긴다.
func _pull(factor: float, around: Vector2) -> void:
	view.dolly(factor, hud.world.to_inside(around))
