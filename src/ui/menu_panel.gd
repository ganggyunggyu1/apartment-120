extends "res://src/ui/sheet.gd"
## 멈춤 메뉴. 열려 있는 동안 공장이 멈춘다. 조작표도 여기서 본다.

signal acted(what: StringName, arg: Variant)
## 다른 쪽을 열어 달라고 한다. settings, chapters
signal asked(page: StringName)

const Keys := preload("res://src/play/keys.gd")

var items: Dictionary = {}
var has_chapters := false
var _leave: Item
var _first := GridContainer.new()
var _help := GridContainer.new()
var _more: Item


func _init() -> void:
	super()
	shade_width = 1240.0
	dim = .28
	heading("일시정지", 52)
	add(Kit.gap(16))
	items[&"menu"] = item("계속하기", func() -> void: acted.emit(&"menu", null))
	items[&"settings"] = item("설정", func() -> void: asked.emit(&"settings"))
	items[&"chapters"] = item("트럭 선택", func() -> void: asked.emit(&"chapters"))
	_leave = item("저장하고 처음 화면으로", func() -> void: acted.emit(&"title", null))
	items[&"title"] = _leave
	add(Kit.gap(18))
	_first.columns = 2
	_first.add_theme_constant_override("h_separation", 22)
	_first.add_theme_constant_override("v_separation", 5)
	for pair in Keys.FIRST_HELP:
		_first.add_child(Kit.label(pair[0], 18, Kit.CREAM))
		_first.add_child(Kit.label(pair[1], 18, Kit.CREAM_SOFT))
	add(_first)
	add(Kit.gap(6))
	_more = item("전체 조작 보기", func() -> void: _unfold(not _help.visible), "", 18)
	items[&"help"] = _more
	_help.visible = false
	_help.columns = 4
	_help.add_theme_constant_override("h_separation", 16)
	_help.add_theme_constant_override("v_separation", 4)
	var rows := Keys.help()
	var half := ceili(rows.size() / 2.0)
	for i in half:
		for at: int in [i, i + half]:
			var pair: Array = rows[at] if at < rows.size() else ["", ""]
			_help.add_child(Kit.label(pair[0], 15, Kit.CREAM))
			var does := Kit.label(pair[1], 15, Kit.CREAM_SOFT)
			does.custom_minimum_size.x = 150
			_help.add_child(does)
	add(_help)


func refresh(_options: Dictionary) -> void:
	(items[&"chapters"] as Item).visible = has_chapters


## 조작을 다 펴면 큰 넷은 비킨다. 같은 말을 두 번 하지 않는다.
func _unfold(on: bool) -> void:
	_help.visible = on
	_first.visible = not on
	_more.title = "조작 접기" if on else "전체 조작 보기"


func open() -> void:
	_unfold(false)
	column.visible = true
	visible = true
	focus_first()
