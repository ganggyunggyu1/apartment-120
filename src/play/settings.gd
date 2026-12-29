extends RefCounted
## 설정. user://settings.cfg에 판과 따로 적는다. 값의 뜻은 docs/구현계약.md의 설정 표에 있다.

const Store := preload("res://src/play/store.gd")
const DEFAULTS := {
	&"sound": true, &"master": 80, &"machine": 80, &"voice": 100, &"music": 60,
	&"fullscreen": false, &"ui_scale": 100, &"render_scale": 100,
	&"edge_pan": false, &"shake": true, &"slow_on_odd": true, &"freeze": true, &"stop_away": true, &"anomalies": true,
}
## 숫자 설정이 가질 수 있는 [가장 작은 값, 가장 큰 값]
const RANGES := {
	&"master": [0, 100], &"machine": [0, 100], &"voice": [0, 100], &"music": [0, 100],
	&"ui_scale": [100, 125], &"render_scale": [50, 200],
}

var values: Dictionary = DEFAULTS.duplicate()
var file := "user://settings.cfg"
## 검사할 때는 끈다. 끄면 읽지도 적지도 않는다
var keeps := true


## 파일이 없거나 깨졌으면 처음 값 그대로다.
func load_file() -> void:
	values = DEFAULTS.duplicate()
	var cfg := ConfigFile.new()
	if not keeps or not FileAccess.file_exists(file) or cfg.load(file) != OK:
		return
	for key: StringName in DEFAULTS:
		_take(key, cfg.get_value("settings", key, DEFAULTS[key]))


func save_file() -> bool:
	if not keeps:
		return false
	var cfg := ConfigFile.new()
	for key: StringName in DEFAULTS:
		cfg.set_value("settings", key, values[key])
	return Store.swap_in(file, cfg.encode_to_text().to_utf8_buffer())


func put(key: StringName, value: Variant) -> void:
	if _take(key, value):
		save_file()


## 종류가 맞을 때만 받고, 숫자는 범위 안으로 맞춘다.
func _take(key: StringName, value: Variant) -> bool:
	if not DEFAULTS.has(key):
		return false
	if DEFAULTS[key] is int and value is float:  # 막대로 고른 값은 소수로 온다.
		value = roundi(value)
	if typeof(value) != typeof(DEFAULTS[key]):
		return false
	values[key] = clampi(value, RANGES[key][0], RANGES[key][1]) if RANGES.has(key) else value
	return true
