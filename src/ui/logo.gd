extends Control
## 제목 글자. 120은 밤에 불 켜진 창으로 쓴다. 창 하나는 다른 색이다.

const Kit := preload("res://src/ui/ui_kit.gd")
const PANE := Vector2(13, 12)
const PITCH := Vector2(16, 16)
const DIGITS: Array[Array] = [
	[".##.", "###.", ".##.", ".##.", ".##.", ".##.", "####"],
	["####", "...#", "...#", "####", "#...", "#...", "####"],
	["####", "#..#", "#..#", "#..#", "#..#", "#..#", "####"],
]
const BETWEEN := 20.0
const ODD := Vector3i(2, 3, 4)       ## 다른 색 창. 글자, 가로, 세로
const OPEN_SECONDS := 1.6            ## 아래층부터 불이 다 켜지는 데 걸리는 시간

var _age := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(500, PITCH.y * 7 + 6)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_age += delta
	if _age < OPEN_SECONDS + 4.0 or fposmod(_age, 9.0) < 1.6:
		queue_redraw()


func _draw() -> void:
	var x := 0.0
	for n in DIGITS.size():
		var rows: Array = DIGITS[n]
		for y in rows.size():
			for i in 4:
				if rows[y][i] != "#":
					continue
				var on := clampf((_age - _when(n, i, y)) * 6.0, 0.0, 1.0)
				var color := Kit.CREAM
				if Vector3i(n, i, y) == ODD:
					color = Kit.GAUGE.lightened(.12)
					if _age > OPEN_SECONDS + 2.0:  # 가끔 아주 천천히 어두워졌다가 돌아온다.
						on = 1.0 - .55 * sin(clampf(fposmod(_age, 9.0) / 1.5, 0.0, 1.0) * PI)
				draw_rect(Rect2(Vector2(x + i * PITCH.x, y * PITCH.y), PANE), Color(color, lerpf(.1, 1.0, on)))
		x += PITCH.x * 4 + BETWEEN
	Kit.write(self, "세대", x - 4, PITCH.y * 3.5 - 1, 115, Kit.CREAM, true)


## 창마다 불이 켜지는 때. 아래층이 먼저다.
func _when(n: int, i: int, y: int) -> float:
	return ((6 - y) * .55 + float((n * 7 + i * 5 + y * 3) % 6) * .4) / 5.3 * OPEN_SECONDS * .8
