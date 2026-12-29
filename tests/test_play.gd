extends "res://tests/kit.gd"
## 화면 없이 볼 수 있는 것: 시계, 설정 파일, 저장 파일, 기록 파일
## 사용자의 진짜 설정과 저장은 건드리지 않는다. user://check_rules 안에서만 쓰고 끝나면 지운다.

const Clock := preload("res://src/play/clock.gd")
const Settings := preload("res://src/play/settings.gd")
const Store := preload("res://src/play/store.gd")
const Records := preload("res://src/ui/records.gd")
const FOLDER := "user://check_rules"


func _clean() -> void:
	var dir := DirAccess.open(FOLDER)
	if dir != null:
		for name in dir.get_files():
			dir.remove(name)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(FOLDER))


## 1배와 3배, 느린 화면과 빠른 화면에서 같은 명령을 넣으면 끝 상태가 같다.
func test_speed_does_not_change_the_result() -> void:
	var ends := {}
	for spec: Array in [[1.0, 1.0 / 60.0], [3.0, 1.0 / 60.0], [2.0, 1.0 / 144.0], [3.0, 1.0 / 20.0]]:
		var sim := new_sim(true)
		var player := scenario("night_good")
		var clock := Clock.new()
		clock.speed = spec[0]
		var frames := 0
		while sim.tick < 6000:
			clock.feed(spec[1], false)
			frames += 1
			while sim.tick < 6000 and clock.take():
				player.pump(sim)
				sim.step()
		var seconds: float = frames * float(spec[1])
		ok(absf(seconds - 300.0 / spec[0]) < 1.0, "%d배로 300초가 %.1f초" % [spec[0], seconds])
		ends[str(spec)] = snapshot(sim)
	var all := ends.values()
	ok(all.all(func(s: String) -> bool: return s == all[0]), "네 판의 끝 상태가 같음")


func test_clock_stops() -> void:
	var clock := Clock.new()
	clock.feed(1.0, true)
	eq(clock.take(), false, "멈추면 안 감")
	clock.feed(10.0, false)
	var steps := 0
	while clock.take():
		steps += 1
	eq(steps, Clock.MAX_STEPS, "오래 멈췄다 와도 여덟 틱까지만 몰아 감")


func _settings(text: Variant) -> Settings:
	_clean()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(FOLDER))
	var out := Settings.new()
	out.file = FOLDER + "/settings.cfg"
	if text != null:
		var file := FileAccess.open(out.file, FileAccess.WRITE)
		file.store_buffer(text if text is PackedByteArray else (text as String).to_utf8_buffer())
		file.close()
	out.load_file()
	return out


func test_settings_file() -> void:
	eq(_settings(null).values, Settings.DEFAULTS, "파일이 없으면 처음 값")
	eq(_settings("").values, Settings.DEFAULTS, "빈 파일")
	eq(_settings("[settings]\nmaster=\"크게\"\nshake=3\n").values, Settings.DEFAULTS, "종류가 다른 값은 처음 값")
	eq(_settings("[settings]\nmaster=30\n").values[&"master"], 30, "멀쩡한 값은 읽음")
	allowed.append("ConfigFile")
	eq(_settings("[settings\nmaster=30\n=={{").values, Settings.DEFAULTS, "깨진 파일")
	var one := _settings(null)
	one.put(&"voice", 40)
	var two := Settings.new()
	two.file = one.file
	two.load_file()
	eq(two.values[&"voice"], 40, "적은 것을 다시 읽음")
	_clean()


func _records(text: Variant = null) -> Records:
	var out := Records.new()
	out.file = FOLDER + "/records.cfg"
	if text != null:
		_clean()
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(FOLDER))
		var at := FileAccess.open(out.file, FileAccess.WRITE)
		at.store_string(text)
		at.close()
	out.load_file()
	return out


func test_records_file() -> void:
	var old := _records("[last]\n2={\n\"loaded\": 24,\n\"quota\": 24,\n\"ticks\": 1900\n}\n")
	eq([old.last(2).ticks, old.best_overtime(false, true), old.best_overtime(true, true)], [1900, {}, {}], "야근이 없던 때의 파일도 오류 없이 읽음")
	eq(old.put_overtime(false, true, 210, 11), {}, "첫 야근은 앞 기록이 없음")
	eq(old.put_overtime(false, true, 323, 13).loaded, 210, "더 많이 실으면 앞 최고를 돌려주고 바꿈")
	eq(old.put_overtime(false, true, 300, 13).loaded, 323, "덜 실으면 그대로")
	old.put_overtime(true, true, 235, 12)
	eq(old.put_overtime(false, false, 334, 13), {}, "이상 현상을 끈 판의 기록은 따로 둠")
	var again := _records()
	eq([again.best_overtime(false, true), again.best_overtime(true, true).loaded, again.best_overtime(false, false).loaded, again.best_overtime(true, false), again.last(2).loaded],
			[{"loaded": 323, "truck": 13}, 235, 334, {}, 24], "적은 것을 다시 읽음")
	_clean()


func _store() -> Store:
	_clean()
	var store := Store.new()
	store.folder = FOLDER
	return store


func test_store_round_trip() -> void:
	var store := _store()
	eq([store.read("now"), store.now_head(), store.chapters()], [{}, {}, [] as Array[Dictionary]], "저장이 없을 때")
	var sim := Scenario.load_state("res://tools/scenarios/truck5.save.json")
	ok(store.save(sim, {"camera": 1}, false, 5), "저장")
	var data := store.read("now")
	eq([data.play, data.head.truck, data.head.houses], [{"camera": 1}, 5, 108], "머리")
	eq(store.chapters().map(func(c: Dictionary) -> int: return c.chapter), [5], "5번 트럭 저장점")
	ok(snapshot(store.revive(data)) == snapshot(sim), "되살린 판이 같음")
	_clean()


## 반쯤 잘리거나 한 글자가 바뀐 파일은 이어 하기에 안 나온다. 원래 파일이 멀쩡하면 다시 읽힌다.
func test_store_refuses_broken_files() -> void:
	var store := _store()
	var sim := Scenario.load_state("res://tools/scenarios/truck9.save.json")
	ok(store.save(sim, {}, false), "저장")
	var path := FOLDER + "/now.sav"
	var good := FileAccess.get_file_as_bytes(path)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var put_back := func(bytes: PackedByteArray) -> Dictionary:
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_buffer(bytes)
		file.close()
		return store.read("now")
	for size: int in [0, 1, 3, 40, good.size() / 2, good.size() - 1]:
		eq(put_back.call(good.slice(0, size)), {}, "%d바이트까지만 쓰인 파일" % size)
	for i in 60:
		var bad := good.duplicate()
		var spot := rng.randi_range(0, bad.size() - 1)
		bad[spot] = bad[spot] ^ (1 << rng.randi_range(0, 7))
		eq(put_back.call(bad), {}, "%d번째 바이트가 바뀐 파일" % spot)
	eq(put_back.call(PackedByteArray([7, 0, 0, 0]) + good), {}, "앞에 다른 것이 붙은 파일")
	ok(not (put_back.call(good) as Dictionary).is_empty(), "멀쩡한 파일은 다시 읽힘")
	_clean()
