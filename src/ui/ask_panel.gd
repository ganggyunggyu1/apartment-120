extends "res://src/ui/sheet.gd"
## 하나 묻고 고르게 한다(처음인지, 하던 판을 지울지).

signal acted(what: StringName, arg: Variant)
signal closed


func _init() -> void:
	super()
	shade_width = 980.0


## choices는 [글자, 부를 이름, 값, 덧붙일 말(없어도 됨)]의 목록. 고르면 acted를 보내고 닫힌다. Esc나 돌아가기는 그냥 닫힌다.
## text가 두 문장이면 마지막 문장을 크게 쓰고 앞 문장은 까닭으로 그 밑에 둔다.
func open(text: String, choices: Array[Array], under := "") -> void:
	clear()
	var cut := text.rfind(". ")
	if cut > 0:
		under = text.left(cut + 1) + (" " + under if under != "" else "")
		text = text.substr(cut + 2)
	heading(text, 40)
	if under != "":
		add(Kit.label(Kit.wrap(under, 540, 19), 19, Kit.CREAM_SOFT))
	add(Kit.gap(24))
	for one in choices:
		item(one[0], func() -> void:
			visible = false
			acted.emit(one[1], one[2]), one[3] if one.size() > 3 else "", 27)
	add(Kit.gap(12))
	item("돌아가기", func() -> void: closed.emit(), "", 23)
	visible = true
	focus_first()
