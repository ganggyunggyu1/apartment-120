extends "res://src/ui/sheet.gd"
## 트럭 선택. 그 트럭이 막 들어온 때로 돌아간다. 고르면 acted(&"resume", "truck_3")을 보낸다.

signal acted(what: StringName, arg: Variant)
signal closed

const Words := preload("res://src/ui/words.gd")

var records: RefCounted      ## records.gd. 있으면 앞 기록을 옆에 적는다
var rows: Array[Item] = []


func _init() -> void:
	super()
	shade_width = 1080.0
	dim = .28


## list는 Store.chapters()가 준 [{chapter, head, mine}]
func open(list: Array[Dictionary]) -> void:
	clear()
	rows.clear()
	heading("트럭 선택", 40)
	add(Kit.label("고른 트럭이 막 도착했을 때로 돌아가요.", 18, Kit.CREAM_SOFT))
	add(Kit.gap(20))
	for one in list:
		var chapter: int = one.chapter
		var parts: Array[String] = []
		if not one.get("mine", true):
			parts.append("지난 판")
		if chapter > Words.LAST_TRUCK:
			parts.append("끝낸 공장 그대로")
			var best: Dictionary = records.best_overtime(one.head.get("easy", false), one.head.get("anomalies", true)) if records != null else {}
			if not best.is_empty():
				parts.append("최고 %d대" % best.loaded)
		else:
			parts.append("%d집" % one.head.get("houses", 0) if one.head.get("houses", 0) > 0 else "처음부터")
			if int(one.head.get("weird", 0)) > 0:
				parts.append("이상한 집 %d" % one.head.weird)
			var before: Dictionary = records.last(chapter - 1) if records != null else {}
			if not before.is_empty():
				parts.append("이전 %d대, %s" % [before.loaded, Words.took(before.ticks)])
		rows.append(item(Words.chapter(chapter), func() -> void: acted.emit(&"resume", "truck_%d" % chapter), "  ·  ".join(parts), 23))
	if list.is_empty():
		add(Kit.label("아직 고를 트럭이 없어요.", 20, Kit.CREAM))
	add(Kit.gap(16))
	item("돌아가기", func() -> void: closed.emit(), "", 23)
	visible = true
	focus_first(rows.back() if not rows.is_empty() else null)
