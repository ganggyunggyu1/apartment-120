extends "res://tools/night/night.gd"
## 첫 밤을 여러 솜씨로 끝까지 해 보고 tools/scenarios에 명령 기록(.json)과 중간 판(.save.json)을 남긴다.
## 규칙이나 data/night1.json을 바꿨으면 다시 돌린다. 하나에 5~15초 걸리니 나눠 돌린다.
## Godot --headless --audio-driver Dummy --path . --script tests/make_scenarios.gd -- --only=night_good,night_avg
##
## 재생은 게임에 --auto=<이름>, 중간 판은 SimScenario.load_state("res://tools/scenarios/<이름>.save.json").

## 이름 -> [솜씨, 늦게 움직이는 틱, 중간 판 {이름: [트럭 번호, 온 뒤 초]}]
const NIGHTS := {
	"night_good": ["good", 400, {"truck5": [5, 40], "truck9": [9, 60]}],  # 잘하는 판
	"night_avg": ["avg", 400, {}],                                         # 보통 판
	"night_rough": ["avg", 700, {}],                                       # 늦게 움직여 빈집이 많은 판(모자란 납품)
	"night_neglect": ["neglect", 400, {"truck9_sick": [9, 60]}],           # 늘리기만 하고 내버려 둔 판
	"night_taint": ["taint", 400, {}],                                     # 마지막 차에만 물든 조립기를 쓰는 판
	"night_door": ["farm", 400, {}],                                       # 뒷문에 몰아 주는 판
	"one_left_alone": ["one", 400, {}],                                    # 첫 줄만 깔고 구경하는 판
}
## 예전 사진 도구가 부르는 이름. 같은 기록을 이름만 바꿔 둔다.
const OLD_NAMES := {
	"night_good": ["hand_clean", "three_with_filters"],
	"night_avg": ["two_with_filters"],
	"night_neglect": ["hand_neglect", "hand_spread", "two_assemblers"],
}


func _initialize() -> void:
	bal = Scenario.load_balance()
	var only := arg("only", ",".join(NIGHTS.keys())).split(",")
	for name in only:
		var spec: Array = NIGHTS[name]
		_slow = spec[1]
		snaps.clear()
		for shot: String in spec[2]:
			snaps.append(PackedStringArray([str(spec[2][shot][0]), str(spec[2][shot][1]), shot]))
		save_as = name
		_play(spec[0], 1994)
		for old: String in OLD_NAMES.get(name, []):
			DirAccess.copy_absolute("res://tools/scenarios/%s.json" % name, "res://tools/scenarios/%s.json" % old)
	quit()
