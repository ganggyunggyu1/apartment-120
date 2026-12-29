extends "res://src/ui/sheet.gd"
## 처음 화면. 왼쪽에 제목과 고를 줄만 있고, 나머지는 혼자 돌아가는 공장과 그 위 아파트다.

signal acted(what: StringName, arg: Variant)
## 다른 쪽을 열어 달라고 한다. new_game, chapters, settings
signal asked(page: StringName)

const Words := preload("res://src/ui/words.gd")
const Logo := preload("res://src/ui/logo.gd")
const WIDTH := 520.0                    ## 글자가 가리는 폭. 카메라가 이 오른쪽을 본다

var saved := {}                         ## 이어 할 판의 머리. 비었으면 이어 하기를 안 보인다
var chapters: Array[Dictionary] = []    ## 골라서 다시 할 트럭들
var start_button: Item                  ## 맨 위 줄(이어 하기나 새로 하기)
var items: Dictionary = {}


func _init() -> void:
	super()
	shade_width = 980.0


func open(_options: Dictionary) -> void:
	if visible and not items.is_empty():
		return  # 설정을 바꿀 때마다 불린다
	clear()
	items.clear()
	add(Logo.new())
	add(Kit.gap(18))
	add(Kit.label("1994년, 신도시 아파트 밑 인터폰 공장", 21, Kit.CREAM_SOFT))
	add(Kit.gap(44))
	if not saved.is_empty():
		_line(&"resume", "이어하기", Words.saved(saved), func() -> void: acted.emit(&"resume", "now"))
	_line(&"new_game", "새로 하기", "", func() -> void: asked.emit(&"new_game"))
	if not chapters.is_empty():
		_line(&"chapters", "트럭 선택", "", func() -> void: asked.emit(&"chapters"))
	_line(&"settings", "설정", "", func() -> void: asked.emit(&"settings"))
	_line(&"quit", "끝내기", "", func() -> void: acted.emit(&"quit", null))
	start_button = items[&"resume"] if items.has(&"resume") else items[&"new_game"]
	start_button.strong = true
	visible = true
	focus_first(start_button)


func _line(name: StringName, text: String, note: String, action: Callable) -> void:
	items[name] = item(text, action, note, 27)
