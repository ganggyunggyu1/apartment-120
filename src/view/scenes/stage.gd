extends Node3D
## 카메라를 잡고 트는 장면의 바탕. 제목(title_stage)과 완공(block_stage)이 이어받는다.
## 쓰는 순서: view.add_child(stage) -> start(view, arg) -> 매 장 advance(실제 시간) -> finished가 오면 치운다.
## 시간은 advance에서만 흐른다. 공장의 계산은 만지지 않는다.

signal finished

const CameraRig := preload("res://src/view/camera_rig.gd")
const Rig := CameraRig.Rig

var view: FactoryView
var time := 0.0
var _done := false
var _curtain: ColorRect


func start(p_view: FactoryView, _arg: Variant = null) -> void:
	view = p_view


func advance(delta: float) -> void:
	time += delta


## 넘기기. 끝 모습으로 바로 가서 finished를 보낸다.
func skip() -> void:
	end()


## 끝났다고 한 번만 알린다.
func end() -> void:
	if _done:
		return
	_done = true
	finished.emit()


## 3D 앞에 드리우는 어둠. 0이면 안 보인다. 글자는 다른 화면에 있어서 가리지 않는다.
func curtain(amount: float) -> void:
	if _curtain == null:
		var layer := CanvasLayer.new()
		layer.layer = 0
		add_child(layer)
		_curtain = ColorRect.new()
		_curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_curtain.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(_curtain)
	_curtain.color = Color(0.012, 0.018, 0.022, clampf(amount, 0.0, 1.0))
	_curtain.visible = amount > 0.0


## 네 점을 부드럽게 잇는 길. t는 0~1
static func glide(points: Array[Rig], t: float) -> Rig:
	var s := clampf(t, 0.0, 1.0) * (points.size() - 1)
	var i := mini(int(s), points.size() - 2)
	var w := s - i
	var a: Rig = points[maxi(i - 1, 0)]
	var b: Rig = points[i]
	var c: Rig = points[i + 1]
	var d: Rig = points[mini(i + 2, points.size() - 1)]
	return Rig.make(b.at.cubic_interpolate(c.at, a.at, d.at, w), cubic_interpolate(b.yaw, c.yaw, a.yaw, d.yaw, w),
		cubic_interpolate(b.pitch, c.pitch, a.pitch, d.pitch, w), exp(cubic_interpolate(log(b.far), log(c.far), log(a.far), log(d.far), w)))
