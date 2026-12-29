class_name Hud
extends CanvasLayer
## 글자 화면 전부. 공장 그림(world)은 늘 화면 가득이고 글자판은 그 위 가장자리에만 얹는다.
## 늘 있는 것은 셋뿐이다: 왼쪽 위 트럭 판, 오른쪽 위 작은 띠, 아래 가운데 도구 띠. 말은 도구 띠 위 한 자리에만 뜬다.
## 누른 것은 acted(이름, 값) 하나로 Main에 알리고, 규칙은 Main과 FactorySim만 안다.

signal acted(what: StringName, arg: Variant)

const Kit := preload("res://src/ui/ui_kit.gd")
const Icons := preload("res://src/ui/icons.gd")
const Words := preload("res://src/ui/words.gd")
const SharpViewport := preload("res://src/ui/sharp_viewport.gd")
const TruckPlate := preload("res://src/ui/truck_plate.gd")
const CornerBar := preload("res://src/ui/corner_bar.gd")
const ToolBar := preload("res://src/ui/tool_bar.gd")
const MessageBox := preload("res://src/ui/message_box.gd")
const SidePanel := preload("res://src/ui/side_panel.gd")
const Overlay := preload("res://src/ui/overlay.gd")
const Guide := preload("res://src/ui/guide.gd")
const Sheet := preload("res://src/ui/sheet.gd")
const MenuPanel := preload("res://src/ui/menu_panel.gd")
const TitleScreen := preload("res://src/ui/title_screen.gd")
const EndingScreen := preload("res://src/ui/ending_screen.gd")
const SettingsPanel := preload("res://src/ui/settings_panel.gd")
const ChapterPanel := preload("res://src/ui/chapter_panel.gd")
const AskPanel := preload("res://src/ui/ask_panel.gd")
const StopSign := preload("res://src/ui/stop_sign.gd")
const Records := preload("res://src/ui/records.gd")

## 이만큼 막혀 있어야 이유를 띄운다(1.5초)
const STUCK_TICKS := 30
## 재료를 기다리거나 앞줄이 밀린 것은 잘 도는 공장에서도 잠깐씩 생긴다. 기계 한 바퀴(8초)보다 오래여야 띄운다
const SLOW_TICKS := 200
const LOOK_EVERY := 0.2
## 줄이 밀려 기다릴 뿐인 이유. 벨트와 장치에서는 띄우지 않는다
const QUEUED: Array[String] = ["앞이 꽉 찼어요", "보낼 곳이 없어요"]
const FACING := "앞 벨트 방향이 반대예요"
const EDGE := 16.0
## 완공 장면 앞뒤로 글자판을 걷고 돌려놓는 시간(초)
const CLEAR_SECONDS := 0.3
## 트럭이 떠나고 처음 받은 기계를 어디에 쓰는지
const GIFTS := {
	&"assembler": "조립기가 두 대면 두 배로 나와요",
	&"filter": "판별기는 이상한 물건을 골라내요. 이상한 말이 들리면 쓰세요",
	&"molder": "사출기를 하나 더 놓으면 케이스가 두 배로 나와요",
	&"winder": "권선기를 하나 더 놓으면 스피커가 두 배로 나와요",
	&"tester": "시험대가 밀리면 하나 더 놓고 나눠 보내세요",
}
const OVERTIME := "truck_10"            ## 야근을 시작하는 저장점(store.gd)
const HIDDEN_NOTE := "UI를 숨겼어요. H나 바닥을 누르면 돌아와요"

var world := SharpViewport.new()
var overlay := Overlay.new()
var truck := TruckPlate.new()
var corner := CornerBar.new()
var tools := ToolBar.new()
var message := MessageBox.new()
var side := SidePanel.new()
var stop := StopSign.new()
var menu := MenuPanel.new()
var title := TitleScreen.new()
var ending := EndingScreen.new()
var guide := Guide.new()
var settings := SettingsPanel.new()
var chapters := ChapterPanel.new()
var ask := AskPanel.new()
var records := Records.new()
## 이 칸의 시험대에서 말이 들린다. Main이 정한다. NOWHERE면 책상
var voice_cell := FactorySim.NOWHERE
## 그 말을 하는 물건의 번호. 실려 나가거나 버려지면 말풍선도 걷는다
var voice_item := -1
## 골라서 다시 할 트럭 목록을 주는 것. Main이 store.chapters를 넣는다. 판 중에도 늘어서 열 때마다 새로 읽는다
var list_chapters := func() -> Array[Dictionary]: return []

var _root := Control.new()
var _options: Dictionary = {}
var _skip: Button
var _speaker := ""
var _said := ""
var _said_left := 0.0
var _notice := ""
var _notice_left := 0.0
var _notice_waits := false
var _step_seen := ""                   ## 마지막으로 보인 첫 줄 걸음
var _tally_due := false          # 한 동이 다 찼다. 다른 말이 끝나면 결말이 갈리는 수까지 얼마나 왔는지 말한다
var _look_left := 0.0
var _stuck: Dictionary = {}      # id -> {why, since(그 이유로 막히기 시작한 틱)}
var _playing := false
var _scene := false              # 결말 장면
var _hidden := false             # H로 글자를 숨겼다
var _hidden_left := 0.0          # 어떻게 돌아오는지 말해 줄 시간
var _away := 0.0                 # 완공 장면 동안 글자판을 걷은 정도 0~1
var _before: Dictionary = {}     # 이 판에서 떠난 트럭의 앞 기록 index -> 한 줄
var _scale := 1.0


func _init() -> void:
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = Kit.theme()
	add_child(_root)
	_root.resized.connect(_place)
	for part: Control in [world, overlay, side, truck, corner, stop, tools, message]:
		_root.add_child(part)
	for part: Control in [world, overlay, side]:
		part.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_skip = Kit.button("넘기기", func() -> void: acted.emit(&"skip_ending", null))
	_skip.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_skip.offset_left = -120
	_skip.offset_top = -62
	_skip.offset_right = -24
	_skip.offset_bottom = -24
	_root.add_child(_skip)
	for sheet: Control in [title, ending, menu, settings, chapters, ask]:
		sheet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		sheet.visible = false
		_root.add_child(sheet)
	chapters.records = records
	for page: Sheet in [settings, chapters, ask]:  # 쪽이 떠 있는 동안 그 밑의 차림표는 비킨다. Main이 바로 열 때도 있다.
		page.visibility_changed.connect(func() -> void: _under().column.visible = _page() == null)
	tools.slots[&"pause"] = corner.chips[&"pause"]  # 단추를 이름으로 찾을 수 있게 한데 모은다.

	tools.chosen.connect(func(type: StringName) -> void: acted.emit(&"tool", type))
	tools.acted.connect(func(what: StringName) -> void: acted.emit(what, null))
	corner.acted.connect(func(what: StringName) -> void: acted.emit(what, null))
	truck.neck_pressed.connect(func(id: int) -> void: acted.emit(&"look_at", id))
	message.chosen.connect(func(type: StringName) -> void: acted.emit(&"reward", type))
	for part: Control in [side, menu, title, settings, ask]:
		part.acted.connect(func(what: StringName, arg: Variant) -> void: acted.emit(what, arg))
	chapters.acted.connect(_choose_chapter)
	menu.asked.connect(open_page)
	title.asked.connect(open_page)
	settings.closed.connect(_close_page)
	chapters.closed.connect(_close_page)
	ask.closed.connect(_close_page)
	ending.again.connect(func() -> void: open_page(&"new_game"))
	ending.chapters_asked.connect(func() -> void: open_page(&"chapters"))
	ending.to_title.connect(func() -> void: acted.emit(&"title", null))
	ending.overtime_asked.connect(func() -> void: acted.emit(&"overtime", null))
	ending.overtime_again.connect(func() -> void: acted.emit(&"resume", OVERTIME))
	_show_play(false)


func _ready() -> void:
	records.keeps = not (DisplayServer.get_name() in ["headless", "embedded"] or Engine.is_embedded_in_editor())
	records.load_file()


# ---------------------------------------------------------------- 화면 바꾸기

## saved는 이어 할 판의 머리(없으면 빈 사전). 뜻은 store.gd
func show_title(options: Dictionary, saved := {}) -> void:
	_options = options
	title.saved = saved
	title.chapters = list_chapters.call()
	_show_play(false)
	title.items.clear()
	title.open(options)
	_place()


## 새 판. 안내도 처음부터 다시 본다.
func show_play(sim: FactorySim) -> void:
	guide = Guide.new()
	_hidden = false
	_away = 0.0
	_stuck.clear()
	_before.clear()
	_notice_left = 0.0
	_step_seen = ""
	_said_left = 0.0
	_tally_due = false
	_look_left = 0.0
	tools.calm()
	truck.start_over()
	overlay.speak(FactorySim.NOWHERE, "", 0.0)
	message.offer(sim.choice_types())
	_show_play(true)


## 결말 장면이 도는 동안. 자막과 넘기기만 남긴다.
func show_ending_scene() -> void:
	_show_play(false)
	_scene = true
	_said_left = 0.0  # 끝나면서 끊긴 말의 자막. 결말의 말은 조금 뒤에 나온다.
	_skip.visible = true


func show_result(kind: StringName, sim: FactorySim, trucks: Array[Dictionary], easy := false) -> void:
	_show_play(false)
	var rows: Array[Dictionary] = []
	for t in trucks:
		var row := t.duplicate()
		if not row.has("before"):
			row.before = _before.get(int(t.index), {})
		rows.append(row)
	var points: Array = list_chapters.call()
	ending.has_chapters = not points.is_empty()
	ending.has_overtime = points.any(func(one: Dictionary) -> bool: return one.chapter > Words.LAST_TRUCK and one.mine)
	var best := {}
	if sim.is_overtime():
		var loaded := 0
		for t in trucks:
			loaded += int(t.loaded) if int(t.index) >= sim.night_trucks() else 0
		best = records.put_overtime(easy, sim.anomalies_on(), loaded, int(sim.truck.index) + 1)
	ending.open(kind, sim, rows, best)


## Esc나 메뉴 단추. 메뉴에서 연 쪽(설정, 트럭 고르기)이 떠 있으면 그것부터 닫는다.
func toggle_menu(options: Dictionary) -> void:
	_options = options
	if _page() != null:
		_close_page()
	elif menu.visible:
		menu.visible = false
	else:
		menu.has_chapters = not list_chapters.call().is_empty()
		menu.refresh(options)
		menu.open()


## 처음 화면과 메뉴와 결과 화면이 함께 쓰는 쪽을 연다. new_game settings chapters
func open_page(page: StringName) -> void:
	match page:
		&"settings":
			settings.open(_options)
		&"chapters":
			chapters.open(list_chapters.call())
		&"new_game":
			var easy: Array[Array] = [
				["쉬움", &"start", true, "트럭이 조금 더 기다려요"],
				["보통", &"start", false],
			]
			ask.open("새로 하기", easy, "하던 판은 지워져요. 새로 할까요?" if title.visible and not title.saved.is_empty() else "")


## 지난 판의 저장점을 고르면 하던 판이 이어 하기에서 밀려난다. 그때만 한 번 묻는다.
func _choose_chapter(what: StringName, name: String) -> void:
	chapters.visible = false
	var losing := _playing or title.visible and not title.saved.is_empty()
	for one: Dictionary in list_chapters.call():
		if losing and name == "truck_%d" % one.chapter and not one.mine:
			var where := Words.chapter(one.chapter)
			ask.open("지난 판 %s부터 할까요?" % where, [["%s부터 다시 하기" % where, what, name]] as Array[Array],
				"지금 하던 판은 이어할 수 없게 돼요. 트럭 목록은 남아요.")
			return
	acted.emit(what, name)


func _page() -> Sheet:
	for page: Sheet in [settings, chapters, ask]:
		if page.visible:
			return page
	return null


func _close_page() -> void:
	for page: Sheet in [settings, chapters, ask]:
		page.visible = false
	var under := _under()
	if under.visible:
		under.focus_first()


func _under() -> Sheet:
	return menu if menu.visible else (ending if ending.visible else title)


func _show_play(on: bool) -> void:
	_playing = on
	_scene = false
	stop.visible = false
	for part: Control in [overlay, side, truck, corner, tools]:
		part.visible = on
		part.modulate.a = 1.0
	for sheet: Sheet in [title, ending, menu, settings, chapters, ask]:
		sheet.visible = false
		sheet.column.visible = true
	world.visible = true
	message.visible = false
	_skip.visible = false
	_place()


## 공장이 그려지는 구역에서 늘 있는 판이 안 가리는 네모(글자 화면 좌표). 카메라가 이 가운데를 본다.
## 위쪽 구석의 두 판은 창밖 하늘과 아파트 쪽에만 걸려서 빼지 않는다.
func safe_area() -> Rect2:
	var whole := _root.size
	if title.visible:
		return Rect2(TitleScreen.WIDTH, 0, maxf(whole.x - TitleScreen.WIDTH, 1), whole.y)
	if ending.visible or _hidden or not _playing:
		return Rect2(Vector2.ZERO, whole)
	return Rect2(0, 0, whole.x, maxf(whole.y - ToolBar.HEIGHT - ToolBar.MARGIN, 1))


## 지금 정말로 안 가린 네모. 가려진 칸을 비켜 보일 때 쓴다.
func open_area() -> Rect2:
	var out := safe_area()
	if _playing and not _hidden:
		out = out.grow_side(SIDE_LEFT, -side.covered())
		if message.visible:
			out.size.y = maxf(message.position.y, 1)
	return out


## 열려 있는 동안 공장이 멈추는 판이 있는지
func is_blocking() -> bool:
	return menu.visible or settings.visible or chapters.visible or ask.visible


## H. 판과 글자를 모두 걷고 공장만 남긴다.
func hide_text(on: bool) -> void:
	_hidden = on
	_hidden_left = 5.0 if on else 0.0
	_show_plates()


## 늘 있는 판들. 메뉴가 떠 있거나 글자를 숨겼으면 걷는다. 완공 장면에서는 서서히 걷었다가 돌려놓는다.
func _show_plates(paused := false) -> void:
	var on := _playing and not _hidden and not is_blocking() and _away < 1.0
	for part: Control in [overlay, side, truck, corner, tools]:
		part.visible = on
		part.modulate.a = 1.0 - _away
	stop.visible = on and paused and _away <= 0.0
	if not on:
		message.visible = false


func is_text_hidden() -> bool:
	return _hidden


## 글자 크기 1.0 또는 1.25. 글자 화면 전체를 다시 앉힌다. 공장 그림은 그대로다.
func set_text_scale(times: float) -> void:
	_scale = times
	if is_inside_tree():
		get_window().content_scale_factor = times


func _place() -> void:
	var whole := _root.size
	truck.position = Vector2(EDGE, EDGE)
	corner.position = Vector2(whole.x - corner.size.x - EDGE, EDGE).round()
	# 트럭 판과 오른쪽 띠 사이의 가운데. 좁은 창에서는 트럭 판 밑으로 내린다.
	var left := truck.position.x + truck.size.x + EDGE
	var room := corner.position.x - EDGE - left
	stop.position = (Vector2(clampf((whole.x - stop.size.x) * .5, left, left + room - stop.size.x), EDGE) if room >= stop.size.x
			else Vector2((whole.x - stop.size.x) * .5, EDGE + TruckPlate.TALL_HEIGHT + TruckPlate.BUDGET_HEIGHT + 12)).round()
	tools.position = Vector2((whole.x - tools.size.x) * .5, whole.y - ToolBar.HEIGHT - ToolBar.MARGIN).round()
	_place_message()
	world.fit()


func _place_message() -> void:
	var foot := _root.size.y - (ToolBar.HEIGHT + ToolBar.MARGIN + 10 if _playing else 40.0)
	message.position = Vector2((_root.size.x - message.size.x) * .5, foot - message.size.y).round()


## 처음 화면과 결과 화면에서는 Esc를 여기서 듣는다. 판 중의 Esc는 hands.gd가 듣는다.
func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and _page() != null and not menu.visible:
		_close_page()
		get_viewport().set_input_as_handled()


# ---------------------------------------------------------------- 매 프레임

## look은 Main._look()이 준다. 이름마다 뜻은 docs/구현계약.md의 look 표에 있다.
func refresh(sim: FactorySim, look: Dictionary, delta: float) -> void:
	if not _playing:
		return
	var clear: bool = look.get("clear", false)
	_away = move_toward(_away, 1.0 if clear else 0.0, delta / CLEAR_SECONDS)
	_show_plates(look.paused)
	_look_left -= delta
	if _look_left <= 0.0:
		_look_left = LOOK_EVERY
		guide.look(sim)
		_look_for_reasons(sim)
		if guide.step != _step_seen:  # 한 걸음 나아갔으면 앞의 알림을 걷고 다음 할 일을 바로 보인다.
			if _step_seen != "" and guide.is_first_line():
				_notice_left = 0.0
			_step_seen = guide.step
	overlay.marks = guide.marks
	overlay.route = guide.route
	var wanted: Vector2 = look.item_at.call(guide.item) if guide.item >= 0 else Vector2.INF
	if wanted.is_finite():
		overlay.marks = [{"cell": wanted + Vector2(.5, .5) - Vector2(.27, .27), "size": Vector2(.54, .54)}]  # 네모는 칸 모서리부터 잰다
	if look.focusing:  # 물든 기계를 비추는 동안에는 다른 자리를 가리키지 않는다.
		overlay.marks = []
		overlay.route = []
	overlay.label_at = look.label_at
	overlay.selected = {"cell": look.card.cell, "size": look.card.size} if look.card != null else {}
	overlay.door = _door(sim)
	var pointing: StringName = &"" if look.focusing else guide.tool
	truck.refresh(sim, look.paused, look.get("pulse", {}), delta)
	corner.refresh(look.paused, look.get("speed", 1.0), pointing)
	tools.refresh(sim, look.tool, pointing)
	side.top = side.TOP + (truck.BUDGET_HEIGHT if sim.is_overtime() else 0.0)
	side.refresh(sim, look.card, look.make_model)
	overlay.keep_out = side.taken()
	overlay.corners_taken = [truck.get_rect(), corner.get_rect(), tools.get_rect()]
	var choosing: bool = sim.pending_choice and not look.focusing
	if _away <= 0.0 and not (_notice_waits and choosing):  # 완공 장면이 끝나고 마저 보여 준다.
		_notice_left -= delta
	if _tally_due and _notice_left <= 0.0 and _away <= 0.0 and not sim.pending_choice and sim.truck.state != &"done":
		_tally_due = false
		notice(Words.tally(sim), 7.0)
	var advice := _advice(look.tool)
	if clear and not is_blocking():
		message.show_lines("", _speaker, _said if _said_left > 0.0 else "", "", "", false, _root.size.x)
	elif _hidden and not is_blocking():
		_hidden_left -= delta
		message.show_lines(HIDDEN_NOTE if _hidden_left > 0.0 else "", "", "", "", "", false, _root.size.x)
	elif not is_blocking():
		message.show_lines(_notice if _notice_left > 0.0 else "", _speaker, _said if _said_left > 0.0 else "", advice,
			guide.step, choosing, _root.size.x, guide.hint)
	overlay.tell_one = not message.visible
	overlay.told_below = message.text if message.visible else ""
	_place_message()


## 할 일에 쓸 도구를 아직 안 쥐었으면 몇 번을 고를지도 같이 말한다.
func _advice(held: StringName) -> String:
	if guide.tool == held or not Icons.TOOL_NAMES.has(guide.tool) or (guide.marks.is_empty() and guide.route.is_empty()):
		return guide.text
	return Words.with_tool(guide.text, guide.tool)


## 결말 장면에서도 부른다.
func advance(delta: float) -> void:
	_said_left -= delta
	if _scene:
		message.show_lines("", _speaker, _said if _said_left > 0.0 else "", "", "", false, _root.size.x)
		_place_message()


func on_events(events: Array[Dictionary]) -> void:
	guide.on_events(events)
	for e in events:
		match e.type:
			&"placed", &"removed", &"rotated", &"moved", &"planned", &"unplanned":
				_look_left = 0.0
			&"reward":
				tools.flash(e["items"])
				_tell_reward(e["items"])
			&"choice_offered":
				message.from_back = e.get("from", &"") == &"back"
			&"truck_left":
				_before[int(e.index)] = records.put(int(e.index), int(e.loaded), int(e.quota), int(e.ticks))
			&"block_done":
				_tally_due = true
			&"shipped":
				if not e.counted:
					notice("방금 실은 한 대가 집계에서 빠졌어요", 4.0)
		if voice_item >= 0 and e.get("item_id", -1) == voice_item and e.type in [&"shipped", &"trashed", &"swallowed", &"reversed"]:
			voice_item = -1
			overlay.hush()


## 소리 담당이 보내는 자막. 제품이 한 말은 시험대 위나 책상에, 반장 말은 아래 말 자리에 띄운다.
func subtitle(speaker: String, text: String, seconds: float) -> void:
	if speaker == "인터폰" and _playing:
		if voice_cell == FactorySim.NOWHERE:
			side.heard(text)
		else:
			overlay.speak(voice_cell, text, seconds + .6)
		return
	_speaker = speaker
	_said = text
	_said_left = seconds


## 한 줄 알림. 고를 것이 떠 있으면 알림이 안 보이니, waits면 고를 때까지 기다린다.
func notice(text: String, seconds := 2.5, waits := false) -> void:
	_notice = text
	_notice_left = seconds
	_notice_waits = waits


## 때가 지난 알림을 거둔다.
func take_back(text: String) -> void:
	if _notice == text:
		_notice_left = 0.0


func _tell_reward(items: Array) -> void:
	var counts := {}
	for type: StringName in items:
		counts[type] = counts.get(type, 0) + 1
	var parts: Array[String] = []
	for type: StringName in counts:
		parts.append(Icons.TOOL_NAMES[type] + (" %d대" % counts[type] if counts[type] > 1 else ""))
	if parts.is_empty():
		return
	var lines: Array[String] = ["새로 받음: " + ", ".join(parts)]
	for type: StringName in counts:  # 처음 받은 기계는 어디에 쓰는지도 말한다.
		if GIFTS.has(type) and guide.tell_once(StringName("gift_%s" % type)):
			lines.append(GIFTS[type])
	notice("\n".join(lines), 6.0 + 2.5 * (lines.size() - 1))


## 열린 뒷문 옆 글자 "뒷문 4 / 10"
func _door(sim: FactorySim) -> Dictionary:
	if not sim.back.get("open", false):
		return {}
	for b: FactorySim.Building in sim.buildings.values():
		if b.type == &"back_door":
			return {"cell": b.cell, "text": "뒷문 %d / %d" % [sim.back.held, sim.back.price]}
	return {}


func _look_for_reasons(sim: FactorySim) -> void:
	var out: Array[Dictionary] = []
	var told := {}  # 마주 본 벨트 둘 가운데 하나에만 말한다.
	for b: FactorySim.Building in sim.buildings.values():
		var reason := _reason(sim, b)
		if reason == "":
			_stuck.erase(b.id)
			continue
		if not _stuck.has(b.id) or _stuck[b.id].why != reason:
			_stuck[b.id] = {"why": reason, "since": sim.tick}
		var slow: bool = QUEUED.has(reason) or sim.status(b).state == &"wait"
		if sim.tick - int(_stuck[b.id].since) < (SLOW_TICKS if slow else STUCK_TICKS):
			continue
		if reason == FACING:
			told[b.id] = true
			if told.has(sim.building_at(b.cell + FactorySim.DIRS[b.dir]).id):
				continue
		out.append({"cell": b.cell, "size": b.size, "text": reason, "since": _stuck[b.id].since})
	overlay.reasons = out


## 화면에 띄울 만한 이유만 고른다. 줄이 밀려 기다리는 것은 기계에서만 말한다.
func _reason(sim: FactorySim, b: FactorySim.Building) -> String:
	if b.type in [&"gate", &"trash", &"back_door"]:
		return ""
	var status := sim.status(b)
	var state: StringName = status.state
	if guide.is_first_line() and status.reason != FACING:  # 첫 줄은 안내가 하나씩 시킨다. 아직 안 이은 데가 막힌 것은 당연하다.
		return ""
	if state == &"blocked":
		if QUEUED.has(status.reason) and (b.size == Vector2i.ONE or sim.truck.state != &"loading" or _is_behind(sim, b)):
			return ""  # 트럭이 없는 동안 밀리는 것은 당연하고, 앞 기계가 서서 밀린 것은 앞 기계가 말한다.
		return status.reason
	if guide.text != "":  # 안내가 할 일을 말하는 동안은 막힌 것만.
		return ""
	if state == &"wait" and b.size != Vector2i.ONE:
		return status.reason
	return status.reason if state == &"idle" and b.type in [&"source_pellet", &"source_wire"] else ""


## b가 내보낸 물건이 줄을 따라 처음 닿는 기계도 서 있는지.
func _is_behind(sim: FactorySim, b: FactorySim.Building) -> bool:
	var seen := {}
	var next := sim.building_at(sim.out_cell(b))
	while next != null and not seen.has(next.id):
		if next.size != Vector2i.ONE:
			return sim.status(next).reason != ""
		seen[next.id] = true
		next = sim.building_at(sim.out_cell(next))
	return false
