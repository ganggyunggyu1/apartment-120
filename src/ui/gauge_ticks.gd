extends Control
## 기계 눈금 3칸. 자홍은 글자판에서 여기와 이상한 집에만 쓴다.

const Kit := preload("res://src/ui/ui_kit.gd")

var taint := 0:
	set(value):
		if taint != value:
			taint = value
			queue_redraw()


func _init() -> void:
	custom_minimum_size = Vector2(66, 12)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var w := (size.x - 6.0) / 3.0
	for i in 3:
		draw_rect(Rect2(i * (w + 3.0), 0, w, size.y), Kit.GAUGE if i < taint else Color(Kit.CREAM, .18))
