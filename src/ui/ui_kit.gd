extends RefCounted
## 글자 화면의 색, 글꼴, 판과 단추 모양. 바탕은 둘(짙은 청록 PLATE, 크림 CREAM), 강조는 하나(주황 ORANGE)다.
## 늘 있는 계기는 짙은 판, 지금 말을 거는 것은 크림 판이다. 주황은 모자랄 때와 눌러야 할 것에만 쓴다.
## 자홍(GAUGE)은 물든 눈금과 이상한 집에만 쓴다.

const Plate := preload("res://src/ui/plate.gd")

const PLATE := Color("11191c")
const PLATE_UP := Color("223034")      ## 판 위에서 한 겹 올라온 것(가리킨 칸)
const PLATE_LINE := Color("51615f")
const CREAM := Color("ece3cd")
const CREAM_SOFT := Color("a9ada0")    ## 짙은 판 위의 덜 중요한 글자
const INK := Color("172023")
const INK_SOFT := Color("5b625c")      ## 크림 판 위의 덜 중요한 글자
const ORANGE := Color("f0913a")
const ORANGE_INK := Color("a8520c")    ## 크림 판 위에서 쓰는 주황
const GAUGE := Color("d0267f")

const CLEAR := 1.0                     ## 짙은 판의 불투명도. 조금이라도 비치면 뒤의 동 이름표가 숫자 밑으로 떠오른다

const TINY := 14
const SMALL := 16
const BODY := 18
const HEAD := 24

static var _fonts: Dictionary = {}
static var _theme: Theme


static func font(bold := false, digits := false) -> Font:
	var key := "%s%s" % [bold, digits]
	if _fonts.has(key):
		return _fonts[key]
	var path := "res://assets/fonts/Pretendard-%s.otf" % ("Bold" if bold else "Medium")
	var out: Font
	if ResourceLoader.exists(path):
		out = load(path)
	else:  # 아직 가져오기(--import)를 안 한 폴더에서도 글자가 나오게.
		var file := FontFile.new()
		file.data = FileAccess.get_file_as_bytes(path)
		out = file
	if digits:
		var fixed := FontVariation.new()
		fixed.base_font = out
		fixed.opentype_features = {TextServerManager.get_primary_interface().name_to_tag("tnum"): 1}
		out = fixed
	_fonts[key] = out
	return out


static func label(text: String, size := BODY, color := CREAM, bold := false, digits := false) -> Label:
	var out := Label.new()
	out.text = text
	out.add_theme_font_override("font", font(bold, digits))
	out.add_theme_font_size_override("font_size", size)
	out.add_theme_color_override("font_color", color)
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return out


static func width_of(text: String, size: int, bold := false, digits := false) -> float:
	return font(bold, digits).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


## 짙은 판
static func dark(pad_x := 0.0, pad_y := 0.0) -> StyleBox:
	return Plate.make(Color(PLATE, CLEAR), Color(PLATE_LINE, .8), pad_x, pad_y)


## 크림 판
static func cream(pad_x := 0.0, pad_y := 0.0) -> StyleBox:
	return Plate.make(CREAM, Color.TRANSPARENT, pad_x, pad_y)


static func panel(style: StyleBox) -> PanelContainer:
	var out := PanelContainer.new()
	out.add_theme_stylebox_override("panel", style)
	return out


## 짙은 판 위의 단추. strong이면 크림으로 채운다(그 판에서 하나만).
static func button(text: String, action: Callable, strong := false) -> Button:
	var out := Button.new()
	out.text = text
	out.theme = theme()
	out.focus_mode = Control.FOCUS_NONE
	if strong:
		out.theme_type_variation = &"StrongButton"
	out.pressed.connect(action)
	return out


static func theme() -> Theme:
	if _theme != null:
		return _theme
	_theme = Theme.new()
	_theme.default_font = font()
	_theme.default_font_size = BODY
	_buttons(&"Button", CREAM, Color(CREAM, .07), Color(PLATE_LINE, .9), Color(CREAM, .16))
	_theme.add_type(&"StrongButton")
	_theme.set_type_variation(&"StrongButton", &"Button")
	_buttons(&"StrongButton", INK, CREAM, Color.TRANSPARENT, Color("ffffff"))
	for type: StringName in [&"Button", &"StrongButton"]:
		_theme.set_stylebox("focus", type, Plate.make(Color.TRANSPARENT, ORANGE))
	return _theme


static func _buttons(type: StringName, ink: Color, fill: Color, line: Color, hot: Color) -> void:
	_theme.set_stylebox("normal", type, Plate.make(fill, line, 12, 8))
	_theme.set_stylebox("hover", type, Plate.make(hot, line, 12, 8))
	_theme.set_stylebox("pressed", type, Plate.make(CREAM, Color.TRANSPARENT, 12, 8))
	_theme.set_stylebox("hover_pressed", type, Plate.make(CREAM, Color.TRANSPARENT, 12, 8))
	_theme.set_stylebox("disabled", type, Plate.make(Color.TRANSPARENT, Color(PLATE_LINE, .45), 12, 8))
	for state: String in ["font_color", "font_hover_color", "font_focus_color"]:
		_theme.set_color(state, type, ink)
	_theme.set_color("font_pressed_color", type, INK)
	_theme.set_color("font_hover_pressed_color", type, INK)
	_theme.set_color("font_disabled_color", type, Color(CREAM_SOFT, .5))


static func rule(color := PLATE_LINE) -> ColorRect:
	var out := ColorRect.new()
	out.color = color
	out.custom_minimum_size.y = 1
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return out


static func gap(height: float) -> Control:
	var out := Control.new()
	out.custom_minimum_size.y = height
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return out


static func row(children: Array, space := 8) -> HBoxContainer:
	var out := HBoxContainer.new()
	out.add_theme_constant_override("separation", space)
	for child: Control in children:
		out.add_child(child)
	return out


## 낱말 가운데서 끊기지 않게 띄어쓰기에서만 줄을 바꾼다.
static func wrap(text: String, width: float, size: int) -> String:
	var lines: Array[String] = []
	for part in text.split("\n"):
		var line := ""
		for word in part.split(" "):
			var longer := word if line == "" else line + " " + word
			if line != "" and width_of(longer, size) > width:
				lines.append(line)
				line = word
			else:
				line = longer
		lines.append(line)
	return "\n".join(lines)


## 세로로 가운데 맞춘 글자. y는 가운데
static func write(on: CanvasItem, text: String, x: float, y: float, size: int, color: Color, bold := false, digits := false,
		align := HORIZONTAL_ALIGNMENT_LEFT, room := -1.0) -> void:
	var f := font(bold, digits)
	on.draw_string(f, Vector2(x, y + (f.get_ascent(size) - f.get_descent(size)) * .5), text, align, room, size, color)
