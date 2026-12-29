extends Control
## 처음 화면, 메뉴, 설정, 결과가 함께 쓰는 바탕. 공장 그림을 그대로 둔 채 왼쪽을 어둡게 눌러 그 위에 글자만 얹는다.
## 상자를 그리지 않는다. 고르는 줄은 왼쪽 주황 막대 하나로 표시하고, 위아래 자판과 Enter로도 고른다.

const Kit := preload("res://src/ui/ui_kit.gd")
const Plate := preload("res://src/ui/plate.gd")
const LEFT := 88.0              ## 글자가 시작하는 자리
const RIGHT_EDGE := 48.0


## 고르는 한 줄
class Item:
	extends BaseButton
	var title := "":
		set(value):
			title = value
			_measure()
	var note := "":
		set(value):
			note = value
			_measure()
	var text_size := 25
	var strong := false         ## 굵게. 그 화면에서 하나만
	var wide := 0.0             ## 0이면 글자만큼

	func _init(p_title: String, p_note := "", p_size := 25, p_wide := 0.0) -> void:
		text_size = p_size
		wide = p_wide
		title = p_title
		note = p_note
		focus_mode = Control.FOCUS_ALL
		size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		mouse_entered.connect(func() -> void:
			if not disabled and focus_mode != Control.FOCUS_NONE:
				grab_focus())
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)

	func _measure() -> void:
		var width := Kit.width_of(title, text_size, true) + (Kit.width_of(note, 17, false, true) + 18 if note != "" else 0.0) + 24
		custom_minimum_size = Vector2(maxf(width, wide), roundf(text_size * 1.78))
		queue_redraw()

	func _draw() -> void:
		var on := has_focus()
		var ink := Kit.CREAM if on or strong else Color(Kit.CREAM, .74)
		if disabled:
			ink = Color(Kit.CREAM, .3)
		var middle := size.y * .5
		if on:
			draw_rect(Rect2(-18, middle - text_size * .5, 4, text_size), Kit.ORANGE)
		Kit.write(self, title, 0, middle, text_size, ink, on or strong)
		if note != "":
			var x := Kit.width_of(title, text_size, true) + 18
			Kit.write(self, note, x, middle + 1, 17, Color(Kit.CREAM_SOFT, .95), false, true)


## 이름과 값 한 줄. 좌우 자판이나 양쪽 화살표로 바꾼다.
class Pick:
	extends Control
	signal changed(value: Variant)
	const HEIGHT := 36.0
	var title: String
	var values: Array            ## [값, 글자]의 목록. 비었으면 0~100을 눈금 열 개로 그린다
	var value: Variant
	var value_x := 250.0
	var value_width := 230.0
	var _hot := 0                ## -1 왼쪽, 1 오른쪽 화살표

	func _init(p_title: String, p_values: Array = []) -> void:
		title = p_title
		values = p_values
		focus_mode = Control.FOCUS_ALL
		custom_minimum_size = Vector2(value_x + value_width, HEIGHT)
		size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		mouse_entered.connect(grab_focus)
		mouse_exited.connect(func() -> void:
			_hot = 0
			queue_redraw())
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)

	func set_value(to: Variant) -> void:
		value = to
		queue_redraw()

	func step(way: int, around := false) -> void:
		var to: Variant = value
		if values.is_empty():
			to = clampi(int(value) + way * 10, 0, 100)
		else:
			var at := 0
			for i in values.size():
				if values[i][0] == value:
					at = i
			at = posmod(at + way, values.size()) if around else clampi(at + way, 0, values.size() - 1)
			to = values[at][0]
		if to != value:
			set_value(to)
			changed.emit(to)

	func _gui_input(event: InputEvent) -> void:
		if event.is_action_pressed("ui_left", true):
			step(-1)
		elif event.is_action_pressed("ui_right", true):
			step(1)
		elif event.is_action_pressed("ui_accept"):
			step(1, true)
		elif event is InputEventMouseMotion:
			var before := _hot
			_hot = _side(event.position.x)
			if values.is_empty() and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
				_slide(event.position.x)
			if _hot != before:
				queue_redraw()
			return
		elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			var side := _side(event.position.x)
			if side != 0:
				step(side, values.size() == 2)
			elif values.is_empty():
				_slide(event.position.x)
			elif event.position.x >= value_x:
				step(1, true)
		else:
			return
		accept_event()

	func _side(x: float) -> int:
		if x < value_x:
			return 0
		return -1 if x < value_x + 30 else (1 if x > value_x + value_width - 30 else 0)

	func _slide(x: float) -> void:
		var part := (x - value_x - 38) / (value_width - 76)
		var to := clampi(ceili(part * 10.0) * 10, 0, 100)
		if part > -.1 and part < 1.1 and to != int(value):
			set_value(to)
			changed.emit(to)

	func _draw() -> void:
		var on := has_focus()
		var middle := size.y * .5
		var ink := Kit.CREAM if on else Color(Kit.CREAM, .74)
		if on:
			draw_rect(Rect2(-18, middle - 10, 4, 20), Kit.ORANGE)
		Kit.write(self, title, 0, middle, 19, ink, on)
		for way: int in [-1, 1]:
			var x := value_x + 14.0 if way < 0 else value_x + value_width - 14.0
			var can := not values.is_empty() or (int(value) > 0 if way < 0 else int(value) < 100)
			var shade := Color(Kit.CREAM, .2) if not can else (Kit.ORANGE if _hot == way else ink)
			draw_polyline(PackedVector2Array([Vector2(x - way * 3, middle - 6), Vector2(x + way * 3, middle), Vector2(x - way * 3, middle + 6)]), shade, 2.0, true)
		if values.is_empty():
			var pitch := (value_width - 76) / 10.0
			for i in 10:
				var lit := i * 10 < int(value)
				draw_rect(Rect2(value_x + 38 + i * pitch, middle - 7, pitch - 3, 14), ink if lit else Color(Kit.CREAM, .16))
			return
		for pair: Array in values:
			if pair[0] == value:
				Kit.write(self, pair[1], value_x, middle, 18, ink, false, false, HORIZONTAL_ALIGNMENT_CENTER, value_width)


var column := VBoxContainer.new()
## 왼쪽 어둠이 끝나는 자리. 여기서부터 공장이 그대로 보인다
var shade_width := 900.0
## 화면 전체를 이만큼 더 어둡게
var dim := .0

var _shade: GradientTexture2D


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var colors := Gradient.new()
	colors.offsets = PackedFloat32Array([0.0, .45, .72, 1.0])
	colors.colors = PackedColorArray([Color(Kit.PLATE, .97), Color(Kit.PLATE, .93), Color(Kit.PLATE, .55), Color(Kit.PLATE, 0)])
	_shade = GradientTexture2D.new()
	_shade.gradient = colors
	_shade.width = 512
	_shade.height = 1
	column.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	column.offset_left = LEFT
	column.offset_right = LEFT + 560
	column.offset_top = 40
	column.offset_bottom = -40
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 2)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(column)


func _draw() -> void:
	if dim > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(Kit.PLATE, dim))
	draw_texture_rect(_shade, Rect2(0, 0, shade_width, size.y), false)


func add(node: Control) -> Control:
	column.add_child(node)
	return node


func heading(text: String, text_size := 44) -> Label:
	return add(Kit.label(text, text_size, Kit.CREAM, true)) as Label


func item(text: String, action: Callable, note := "", text_size := 25) -> Item:
	var out := Item.new(text, note, text_size)
	out.pressed.connect(action)
	add(out)
	return out


func clear() -> void:
	for old in column.get_children():
		column.remove_child(old)
		old.queue_free()


## 고를 수 있는 첫 줄에 불을 준다. 줄들은 위아래로 돈다.
func focus_first(prefer: Control = null) -> void:
	var line: Array[Control] = []
	_gather(column, line)
	for i in line.size():
		line[i].focus_neighbor_top = line[i].get_path_to(line[posmod(i - 1, line.size())])
		line[i].focus_neighbor_bottom = line[i].get_path_to(line[(i + 1) % line.size()])
		line[i].focus_previous = line[i].focus_neighbor_top
		line[i].focus_next = line[i].focus_neighbor_bottom
	if prefer != null and line.has(prefer):
		prefer.grab_focus()
	elif not line.is_empty():
		line[0].grab_focus()


func _gather(from: Node, into: Array[Control]) -> void:
	for child in from.get_children():
		if child is Control and (child as Control).visible:
			if (child as Control).focus_mode == Control.FOCUS_ALL and not (child is BaseButton and (child as BaseButton).disabled):
				into.append(child)
			_gather(child, into)
