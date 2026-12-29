extends Node3D
## 결말. 정상 납품(scenes/ending_clean.gd)은 퇴근해서 우리 집 벨을 누르기까지, 모자란 납품은 같은 길인데 우리 집도 빈집이라 벨이 안 울린다.
## 물든 납품(scenes/ending_tainted.gd)은 빈 바닥에 공장이 저절로 다시 지어지기까지다.
## 야근 끝(scenes/ending_over.gd)은 불이 꺼진 공장에서 야근 트럭이 채운 단지로 올라가기까지다.
## 시간은 advance()에서만 흐른다. 소리는 audio_director가 ended 이벤트를 받고 같은 순간에 시작한다.
## 끝나면 finished를 한 번 보내고, 그 뒤로도 advance()를 부르면 결과 글자 뒤의 조용한 장면이 이어진다.

signal finished

const Clean := preload("res://src/view/scenes/ending_clean.gd")
const Tainted := preload("res://src/view/scenes/ending_tainted.gd")
const Over := preload("res://src/view/scenes/ending_over.gd")

## 벨이 울리는 시각. audio_director의 BELL_AT과 같다(소리 검사가 이 줄을 본다).
const BELL_AT := 6.8

var _tainted := false
var _scene: Node3D


func start(view: Node3D, kind: StringName) -> void:
	_tainted = kind == &"tainted"
	if _tainted:
		_scene = Tainted.new()
	elif kind in [&"over_tainted", &"over_short"]:
		_scene = Over.new()
		_scene.haunted = kind == &"over_tainted"
	else:
		_scene = Clean.new()
		_scene.bell_at = BELL_AT
		_scene.empty_home = kind == &"short"
	add_child(_scene)
	_scene.finished.connect(func() -> void: finished.emit())
	_scene.start(view)


func advance(delta: float) -> void:
	_scene.advance(delta)


## 넘기기. 결과 글자 뒤의 장면으로 바로 간다.
func skip() -> void:
	_scene.skip()


func length() -> float:
	if _scene is Over:
		return Over.length_of(_scene.haunted)
	return Tainted.LENGTH if _tainted else Clean.LENGTH


## 물든 결말의 남은 기록을 한꺼번에 다시 짓는다(검사용). 짓는 명령 수를 돌려준다.
func replay_all() -> int:
	return _scene.replay_all()


## 다시 지은 공장. id -> Building
func plan() -> Dictionary:
	return _scene.plan()
