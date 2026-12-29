extends Control
## 멈춘 동안 위 가운데에 뜨는 판. 멈췄다는 것과 어떻게 푸는지를 늘 보여 주고, 한동안 손을 안 대면 테두리가 한 번 밝아진다.

const Kit := preload("res://src/ui/ui_kit.gd")
const Plate := preload("res://src/ui/plate.gd")
const TITLE := "일시정지"
const LINE := "멈춘 채로 지을 수 있어요. 스페이스를 누르면 풀려요"
const HEIGHT := 40.0
const PAD := 16.0
## 이만큼 손을 안 대면 한 번 더 눈에 띄게 한다(초)
const REMIND := 5.0
const FLASH := 1.2

var _still := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	size = Vector2(PAD * 2 + 30 + Kit.width_of(TITLE, 20, true) + 14 + Kit.width_of(LINE, 16), HEIGHT)


func _ready() -> void:
	visibility_changed.connect(func() -> void: _still = 0.0)


func _input(event: InputEvent) -> void:
	if event is InputEventKey or event is InputEventMouse:
		_still = 0.0


func _process(delta: float) -> void:
	if visible:
		_still += delta
		queue_redraw()


func _draw() -> void:
	var late := fposmod(_still, REMIND) if _still >= REMIND else INF
	var glow := sin(PI * late / FLASH) if late < FLASH else 0.0
	Plate.draw_on(self, Rect2(Vector2.ZERO, size).grow(glow * 3.0), Kit.CREAM, Color(Kit.ORANGE, glow))
	var middle := HEIGHT * .5
	for x: float in [PAD, PAD + 9]:
		draw_rect(Rect2(x, middle - 8, 5, 16), Kit.ORANGE_INK)
	Kit.write(self, TITLE, PAD + 26, middle, 20, Kit.INK, true)
	Kit.write(self, LINE, PAD + 26 + Kit.width_of(TITLE, 20, true) + 14, middle, 16, Kit.INK_SOFT)
