extends "res://src/ui/sheet.gd"
## 설정. 바꾸는 즉시 acted(&"set_option", [이름, 값])을 보낸다. 처음 화면과 멈춤 메뉴에서 함께 쓴다.

signal acted(what: StringName, arg: Variant)
signal closed

const ON_OFF: Array = [[true, "켜짐"], [false, "꺼짐"]]
## [제목] 이거나 [이름, 글자, 고를 값들]. 값이 비었으면 0~100
const ROWS: Array[Array] = [
	["소리"],
	[&"master", "전체", []], [&"machine", "기계", []], [&"voice", "목소리", []], [&"music", "배경음", []],
	["화면"],
	[&"fullscreen", "화면 모드", [[false, "창 모드"], [true, "전체 화면"]]],
	[&"ui_scale", "글자 크기", [[100, "보통"], [125, "크게"]]],
	[&"render_scale", "화질", [[50, "낮음"], [75, "보통"], [100, "높음"], [200, "최대"]]],
	[&"edge_pan", "가장자리 스크롤", ON_OFF],
	[&"shake", "화면 흔들림", ON_OFF],
	["게임"],
	[&"slow_on_odd", "새 이상 현상", [[true, "1배속 전환"], [false, "배속 유지"]]],
	[&"freeze", "기계가 물들 때", [[true, "잠깐 멈춤"], [false, "계속 진행"]]],
	[&"stop_away", "창 전환 시", [[true, "일시정지"], [false, "계속 실행"]]],
	[&"anomalies", "이상 현상", ON_OFF],
]

## 화소가 이만큼을 넘지 않는 화면에서는 '높게'가 이미 다 그린 그림이라 '최대'를 안 보인다
const ENOUGH := preload("res://src/ui/sharp_viewport.gd").ENOUGH

const NOTES := {
	&"anomalies": "이상 현상 설정은 새 판부터 적용돼요",
	&"render_scale": "화면이 끊기면 낮추세요. 최대는 많이 느려져요",
}

var picks: Dictionary = {}
var _note := Kit.label("", 16, Kit.CREAM_SOFT)


func _init() -> void:
	super()
	shade_width = 1080.0
	dim = .28
	column.offset_top = 20
	column.offset_bottom = -20
	column.add_theme_constant_override("separation", 0)
	heading("설정", 40)
	for row in ROWS:
		if row.size() == 1:
			add(Kit.gap(8))
			add(Kit.label(row[0], 15, Kit.CREAM_SOFT))
			continue
		var pick := Pick.new(row[1], row[2])
		pick.changed.connect(func(value: Variant) -> void: acted.emit(&"set_option", [row[0], value]))
		pick.focus_entered.connect(func() -> void: _tell(row[0]))
		add(pick)
		picks[row[0]] = pick
	add(Kit.gap(8))
	_note.custom_minimum_size.y = 24
	add(_note)
	item("돌아가기", func() -> void: closed.emit(), "", 23)
	resized.connect(_fit_sharpness)


## values는 Settings.values
func open(values: Dictionary) -> void:
	for name: StringName in picks:
		(picks[name] as Pick).set_value(values[name])
	_fit_sharpness()
	visible = true
	focus_first()


func _tell(name: StringName) -> void:
	_note.text = NOTES.get(name, "")
	if name == &"render_scale" and not _is_dense():
		_note.text = _note.text.get_slice(".", 0)


func _fit_sharpness() -> void:
	var pick: Pick = picks[&"render_scale"]
	pick.values = ROWS.filter(func(row: Array) -> bool: return row[0] is StringName and row[0] == &"render_scale")[0][2].filter(
		func(pair: Array) -> bool: return pair[0] <= 100 or _is_dense())
	if pick.value != null and not _is_dense() and int(pick.value) > 100:  # 큰 화면에서 최대로 두고 작은 화면으로 옮겼다. 고른 값은 그대로 두고 '높게'로 보인다
		pick.set_value(100)
	pick.queue_redraw()


## 화소가 아주 많은 화면(맥북, 4K)인지
func _is_dense() -> bool:
	if not is_inside_tree():
		return true
	var real := size * get_viewport().get_final_transform().get_scale()
	return real.x * real.y > ENOUGH * 1.02
