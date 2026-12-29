extends SceneTree
## 화면 없는 규칙 검사. 실패가 하나라도 있으면 종료 코드 1.
## Godot --headless --path . --script tests/run_tests.gd -- --group=belt [--only=이름 일부]
## 묶음은 GROUPS. --group이 없으면 전부 도는데 1분이 넘으니 나눠 돌린다.

const GROUPS := ["belt", "machine", "anomaly", "truck", "command", "flow", "alone", "guide", "perf", "tunnel", "door", "save", "pulse", "many", "random", "play", "over"]


## 검사 도중 난 스크립트 오류도 실패로 센다.
class ErrorCatcher:
	extends Logger
	var errors: Array[String] = []

	func _log_error(_function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		if error_type != ERROR_TYPE_WARNING:
			errors.append("%s:%d %s %s" % [file, line, code, rationale])


func _initialize() -> void:
	var groups: Array = GROUPS
	var only := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--group="):
			groups = [arg.trim_prefix("--group=")]
		elif arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
	var catcher := ErrorCatcher.new()
	OS.add_logger(catcher)
	var failed := 0
	var ran := 0
	for group: String in groups:
		var script: GDScript = load("res://tests/test_%s.gd" % group) if GROUPS.has(group) else null
		if script == null or not script.can_instantiate():
			print("실패 %s: 묶음을 읽지 못했어요" % group)
			failed += 1
			continue
		for method in script.get_script_method_list():
			var name: String = method.name
			if not name.begins_with("test_") or (only != "" and not name.contains(only)):
				continue
			var kit: RefCounted = script.new()
			catcher.errors.clear()
			var start := Time.get_ticks_msec()
			kit.call(name)
			var fails: Array = kit.fails + catcher.errors.filter(func(e: String) -> bool:
				return not kit.allowed.any(func(part: String) -> bool: return e.contains(part)))
			if kit.checks == 0:
				fails.append("확인한 것이 없음")
			ran += 1
			failed += int(not fails.is_empty())
			print("%s %s.%s (확인 %d, %dms)" % ["실패" if fails else "통과", group, name, kit.checks, Time.get_ticks_msec() - start])
			for note: String in kit.notes:
				print("    ", note)
			for fail: String in fails.slice(0, 8):
				print("    - ", fail)
	print("검사 %d개, 실패 %d개" % [ran, failed])
	quit(1 if failed > 0 or ran == 0 else 0)
