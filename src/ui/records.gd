extends RefCounted
## 트럭마다 가장 빨리 채운 기록과 바로 앞 기록. 저장점에서 다시 할 때 앞 기록 옆에 새 기록을 나란히 둔다.
## 한 줄은 {loaded, quota, ticks}. 야근은 가장 많이 실은 것 {loaded, truck}만 남기고, "처음이에요"와 "해 봤어요", 이상 현상을 켠 판과 끈 판을 따로 둔다.
## user://records.cfg에 적고, 검사용 실행에서는 읽지도 적지도 않는다.

var file := "user://records.cfg"
var keeps := true
var _last: Dictionary = {}
var _over: Dictionary = {}     ## _kind가 준 이름 -> {loaded, truck}


func load_file() -> void:
	var from := ConfigFile.new()
	if not keeps or from.load(file) != OK:
		return
	for key in from.get_section_keys("last") if from.has_section("last") else PackedStringArray():
		var value: Variant = from.get_value("last", key)
		if value is Dictionary and (value as Dictionary).has_all(["loaded", "quota", "ticks"]):
			_last[int(key)] = value
	for key in from.get_section_keys("overtime") if from.has_section("overtime") else PackedStringArray():
		var value: Variant = from.get_value("overtime", key)
		if value is Dictionary and (value as Dictionary).has_all(["loaded", "truck"]):
			_over[key] = value


## 트럭 index의 앞 기록. 없으면 빈 사전
func last(index: int) -> Dictionary:
	return _last.get(index, {})


## 새 기록을 넣고 앞 기록을 돌려준다.
func put(index: int, loaded: int, quota: int, ticks: int) -> Dictionary:
	var before := last(index)
	_last[index] = {"loaded": loaded, "quota": quota, "ticks": ticks}
	_write()
	return before


static func _kind(easy: bool, anomalies: bool) -> String:
	return ("easy" if easy else "normal") + ("" if anomalies else "_plain")


## 가장 많이 실은 야근 {loaded, truck}. 없으면 빈 사전
func best_overtime(easy: bool, anomalies: bool) -> Dictionary:
	return _over.get(_kind(easy, anomalies), {})


## 끝난 야근을 넣고 그 앞까지의 최고 기록을 돌려준다.
func put_overtime(easy: bool, anomalies: bool, loaded: int, truck: int) -> Dictionary:
	var before := best_overtime(easy, anomalies)
	if before.is_empty() or loaded > int(before.loaded):
		_over[_kind(easy, anomalies)] = {"loaded": loaded, "truck": truck}
		_write()
	return before


func _write() -> void:
	if not keeps:
		return
	var to := ConfigFile.new()
	for key: int in _last:
		to.set_value("last", str(key), _last[key])
	for key: String in _over:
		to.set_value("overtime", key, _over[key])
	to.save(file)


## a가 b보다 나은지. 더 많이 실었거나, 같이 싣고 더 빨리 떠났으면 낫다.
static func better(a: Dictionary, b: Dictionary) -> bool:
	return a.loaded > b.loaded or (a.loaded == b.loaded and a.ticks < b.ticks)
