extends RefCounted
## 화면에 뜨는 문장을 만드는 곳. 맥박, 시간, 집 번호처럼 숫자가 섞인 말은 모두 여기서 짓는다.

const Icons := preload("res://src/ui/icons.gd")
const Keys := preload("res://src/play/keys.gd")
## 만드는 기계 -> 만드는 것, 재료를 내는 투입구
const LAST_TRUCK := 9          ## 첫 밤의 마지막 트럭. 뒤로는 야근이다
const RAW_FROM := {FactorySim.Kind.PELLET: &"source_pellet", FactorySim.Kind.WIRE: &"source_wire"}


## 받침이 있으면 with, 없으면 without을 붙인다. josa("사출기", "이", "가") -> "사출기가"
static func josa(word: String, with: String, without: String) -> String:
	var code := word.unicode_at(word.length() - 1) - 0xAC00
	return word + (with if code >= 0 and code < 11172 and code % 28 != 0 else without)


## 할 일에 쓸 도구를 아직 안 쥐었을 때. 무엇을 왜 하는지는 그대로 두고 어느 칸을 고를지만 끼워 넣는다.
## "사출기를 여기에 놓으세요" -> "4번 사출기를 골라 여기에 놓으세요"
static func with_tool(line: String, type: StringName) -> String:
	var object := josa(Icons.TOOL_NAMES[type], "을", "를")
	var slot := "%d번 %s" % [Keys.TOOLS.find(type) + 1, object]
	var parts := line.split(". ")
	var asks := parts.size() - 1
	for i in parts.size():
		if parts[i].ends_with("세요"):
			asks = i
			break
	var at := parts[asks].find(object + " ")
	if at >= 0:
		parts[asks] = parts[asks].left(at) + slot + " 골라" + parts[asks].substr(at + object.length())
	else:
		parts[asks] = slot + " 고르고 " + parts[asks]
	return ". ".join(parts)


## 맥박 한 줄. neck은 Pulse.neck()이 준 것. 말할 것이 없으면 "". 문구는 재설계 3-3 표를 따른다.
## sim을 주면 모자란 기계가 보관함에 있는지도 덧붙인다.
static func neck(told: Dictionary, sim: FactorySim = null) -> String:
	if told.is_empty():
		return ""
	var type := StringName(told.what)
	var name: String = Icons.TOOL_NAMES.get(type, "")
	var stock := 0
	if sim != null and sim.inventory.has(type):
		stock = (sim.inventory[type] as Array).size()
	match String(told.why):
		"blank":
			return "빈 판별기가 있어요. 이상한 걸 집어서 넣으세요"
		"tainted":
			# 트럭 판의 한 줄에 읽힐 크기로 들어가야 한다. 왜 바꾸는지는 처음 물들 때 안내가 말한다.
			if type == &"assembler":
				return "조립기가 다 물들었어요. " + ("보관함에 %d대 있어요" % stock if stock > 0 else "뒷문에서 새로 받으세요")
			if stock > 0:
				return "물든 %s부터 바꾸세요. 보관함에 %d대 있어요" % [name, stock]
			return "물든 %s부터 바꿔야 해요. 뒷문에서 새로 받으세요" % name
		"raw":
			return "%s 안 와요" % josa(FactorySim.KIND_NAMES[told.kind], "이", "가")
		"line":
			return "%s 조립기까지 못 가요. 벨트를 확인하세요" % josa(FactorySim.KIND_NAMES[told.kind], "이", "가")
		"full":
			return "인터폰이 앞에서 막혔어요"
		"none", "busy":
			var line := "시험대가 밀려요" if type == &"tester" else "%s 모자라요" % josa(name, "이", "가")
			return line + (". 보관함에 %d대 있어요" % stock if stock > 0 else "")
	return ""


## 맥박이 말한 곳의 건물 번호. 없으면 -1
static func neck_place(told: Dictionary, sim: FactorySim) -> int:
	if told.is_empty():
		return -1
	if told.has("id") and sim.buildings.has(told.id):
		return told.id
	var type := StringName(told.what)
	match String(told.why):
		"raw":
			type = RAW_FROM[told.kind]
		"line", "full":
			type = &"assembler"
	for b: FactorySim.Building in sim.buildings.values():
		if b.type == type:
			return b.id
	return -1


## 트럭 index가 떠나면 받는 것. "사출기, 권선기", "시험대, 고른 것 하나". 없으면 ""
static func reward(sim: FactorySim, index: int) -> String:
	if not has_truck(sim, index):
		return ""
	var spec := sim.reward_spec(index)
	var parts: Array[String] = []
	for key: String in spec.get("items", {}):
		var count := int(spec.items[key])
		parts.append(Icons.TOOL_NAMES[StringName(key)] + (" %d대" % count if count > 1 else ""))
	if int(spec.get("choices", 0)) > 0:
		parts.append("하나 선택")
	return ", ".join(parts)


## 이 판에 오는 트럭인지. 야근이면 끝이 없다
static func has_truck(sim: FactorySim, index: int) -> bool:
	return index >= 0 and (index < sim.night_trucks() or sim.is_overtime())


## 한 동이 다 찼을 때 하는 말. 결말이 갈리는 수까지 얼마나 왔는지
static func tally(sim: FactorySim) -> String:
	if not sim.anomalies_on():
		return "지금까지 빈집 %d곳이에요. %d곳이 되면 정상 납품이 안 돼요" % [sim.empty_houses(), sim.empty_limit()]
	return "지금까지 이상한 집 %d곳, 빈집 %d곳이에요\n이상한 집 %d곳이나 빈집 %d곳이 되면 정상 납품이 안 돼요" % [
		sim.weird_houses(), sim.empty_houses(), sim.weird_limit(), sim.empty_limit()]


## 트럭 index가 실어 갈 대수. 없는 트럭이면 0
static func quota(sim: FactorySim, index: int) -> int:
	return sim.truck_spec(index).quota if has_truck(sim, index) else 0


## "0:42", "12:05"
static func clock(seconds: int) -> String:
	return "%d:%02d" % [seconds / 60, seconds % 60]


## 걸린 시간. "56초", "2분 5초"
static func took(ticks: int) -> String:
	var seconds := roundi(float(ticks) / FactorySim.TICKS_PER_SEC)
	if seconds < 60:
		return "%d초" % seconds
	return "%d분" % (seconds / 60) if seconds % 60 == 0 else "%d분 %d초" % [seconds / 60, seconds % 60]


## 저장한 판 한 줄. "7번 트럭, 158집", "야근 11번 트럭, 80집"
static func saved(head: Dictionary) -> String:
	return ("야근 " if head.get("over", false) else "") + "%d번 트럭, %d집" % [head.get("truck", 1), head.get("houses", 0)]


## 저장점 이름. "3번 트럭", "야근"
static func chapter(number: int) -> String:
	return "야근" if number > LAST_TRUCK else "%d번 트럭" % number


## 야근을 시작할 때 하는 말. 언제 끝나는지
static func overtime(sim: FactorySim) -> String:
	if not sim.anomalies_on():
		return "야근이에요. 트럭이 계속 와요\n트럭이 떠날 때 빈집이 %d곳이면 끝나요" % sim.empty_limit()
	return "야근이에요. 트럭이 계속 와요\n트럭이 떠날 때 이상한 집 %d곳이나 빈집 %d곳이 되면 끝나요" % [sim.weird_limit(), sim.empty_limit()]


## 집 번호 i(0부터)를 "102동 1503호"로
static func house(i: int) -> String:
	var within := i % FactorySim.HOUSES_PER_BLOCK
	return "%d동 %d%02d호" % [101 + i / FactorySim.HOUSES_PER_BLOCK, within / 8 + 1, within % 8 + 1]


static func percent(value: int) -> String:
	return "%d%%" % value
