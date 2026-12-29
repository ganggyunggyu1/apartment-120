extends PanelContainer
## 말이 뜨는 자리는 여기 하나다. 도구 띠 바로 위 가운데에 크림색 판 하나만 뜬다.
## 급한 차례: 보상 고르기, 알림, 안내, 반장 말. 보상을 고를 때는 말 밑에 고를 그림이 붙는다.

signal chosen(type: StringName)

const Kit := preload("res://src/ui/ui_kit.gd")
const Icons := preload("res://src/ui/icons.gd")
const Slot := preload("res://src/ui/tool_bar.gd").Slot
const MAX_WIDTH := 760.0
const CHOICE := "한 대 더 내줄게요. 하나 골라요"
const CHOICE_BACK := "상자는 비었고 기계가 놓여 있어요. 하나 고르세요"
const TIPS := {
	&"molder": "알갱이로 케이스", &"winder": "구리선으로 스피커", &"assembler": "인터폰 조립",
	&"tester": "벨 검사", &"filter": "이상한 것 분류",
}

var picks := HBoxContainer.new()     ## 고를 그림들
var text := ""                       ## 지금 보이는 말
var from_back := false               ## 뒷문이 내준 고르기

var _aside := Kit.label("", 16, Kit.INK_SOFT)    ## 할 일이 있을 때 반장이 한 말. 할 일 위에 작게 붙는다
var _speaker := Kit.label("", 17, Kit.INK_SOFT, true)
var _line := Kit.label("", 20, Kit.INK)
var _step := Kit.label("", 15, Kit.INK_SOFT, false, true)


func _init() -> void:
	add_theme_stylebox_override("panel", Kit.cream(20, 11))
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 6)
	add_child(column)
	_aside.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_aside)
	var row := Kit.row([_speaker, _line, _step], 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	_speaker.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_step.size_flags_vertical = Control.SIZE_SHRINK_END
	_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(row)
	picks.add_theme_constant_override("separation", 4)
	picks.alignment = BoxContainer.ALIGNMENT_CENTER
	picks.visible = false
	column.add_child(picks)


## 고를 수 있는 기계를 늘어놓는다.
func offer(types: Array) -> void:
	for old in picks.get_children():
		picks.remove_child(old)
		old.queue_free()
	for type: StringName in types:
		var slot := Slot.new(type, Icons.TOOL_NAMES[type], "")
		slot.pale = true
		slot.custom_minimum_size = Vector2(128, 104)
		slot.note = TIPS.get(type, "")
		slot.pressed.connect(func() -> void: chosen.emit(type))
		picks.add_child(slot)


## said는 반장 말(없으면 ""), told는 알림, advice는 안내. step은 안내 몇째인지("2 / 6")
## 반장이 말하는 동안에도 할 일은 그대로 읽혀야 한다. 둘 다 있으면 말은 위에 작게, 할 일은 아래에 크게 쓴다.
## hint는 할 일 위에 작게 붙는 말. 반장이 말하는 동안에는 비켜 준다. 알림이 떠 있어도 반장 말은 위에 남는다.
func show_lines(told: String, speaker: String, said: String, advice: String, step: String, choosing: bool, room: float, hint := "") -> void:
	var line := told
	var who := ""
	var count := ""
	var aside := ""
	if said != "":
		who = "" if said.begins_with(speaker) else speaker  # "윤 반장이에요"처럼 제 이름을 대면 이름표는 뗀다.
	if choosing:  # 고를 것이 떠 있으면 그 말만 한다.
		line = CHOICE_BACK if from_back else CHOICE
	if line == "" and advice != "":
		line = advice
		count = step
		aside = hint
	elif line == "":
		line = said
	if line != said and said != "" and not choosing:
		aside = (who + "  " if who != "" else "") + said
	if line != said:
		who = ""
	if line == "":
		if visible:
			visible = false
			text = ""
		return
	picks.visible = choosing
	if text != line or _speaker.text != who or _step.text != count or _aside.text != aside or not visible:
		text = line
		_line.text = Kit.wrap(line, minf(MAX_WIDTH, room - 120), 20)
		_speaker.text = who
		_speaker.visible = who != ""
		_step.text = count
		_step.visible = count != ""
		_aside.text = aside
		_aside.visible = aside != ""
	visible = true
	reset_size()
