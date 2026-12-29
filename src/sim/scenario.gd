class_name SimScenario
extends RefCounted
## data/night1.json과 tools/scenarios/*.json을 읽고, 명령을 제 틱에 넣어 준다.
## 시나리오 파일은 [{tick, cmd, ...}, ...] 목록이다. cmd 이름과 값은 FactorySim.command_log와 같다.
##
## 쓰는 법: var s := SimScenario.load_file(경로) -> 매 틱 s.pump(sim) -> sim.step()

const BALANCE_PATH := "res://data/night1.json"

var commands: Array = []
var cursor: int = 0
## 거절당한 명령. {tick, cmd, reason}
var refused: Array[Dictionary] = []


## 밸런스 숫자를 읽는다. FactorySim.new()의 첫 인자로 쓴다.
## easy는 "처음이에요". 파일의 easy.limits(트럭 번호 -> 틱)와 easy.overtime_limit(야근 트럭)으로 제한 시간을 바꾼다.
static func load_balance(path: String = BALANCE_PATH, easy := false) -> Dictionary:
	var out: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	if easy:
		var limits: Dictionary = out.get("easy", {}).get("limits", {})
		for number: String in limits:
			out["trucks"][int(number) - 1]["limit"] = limits[number]
		if out.has("overtime"):
			out["overtime"]["limit"] = out["easy"].get("overtime_limit", out["overtime"]["limit"])
	return out


## 저장 파일 머리에 넣는 숫자 파일의 지문. 숫자가 바뀐 판은 이어 하지 않는다.
static func balance_mark(path: String = BALANCE_PATH) -> String:
	return FileAccess.get_md5(path)


## 시나리오 파일을 읽는다. 못 읽으면 null.
static func load_file(path: String) -> RefCounted:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Array:
		return null
	var out := new()
	out.commands = parsed
	return out


## 지금 틱까지 온 명령을 전부 넣는다. step() 바로 앞에서 부른다. 넣은 개수를 돌려준다.
func pump(sim: RefCounted) -> int:
	var done := 0
	while cursor < commands.size() and int(commands[cursor]["tick"]) <= sim.tick:
		var c: Dictionary = commands[cursor]
		cursor += 1
		done += 1
		var result: Dictionary = sim.run_command(c)
		if not result.ok:
			refused.append({"tick": sim.tick, "cmd": c, "reason": result.reason})
	return done


## 남은 명령이 없는지.
func is_done() -> bool:
	return cursor >= commands.size()


## command_log를 시나리오 파일에 쓸 글로 바꾼다. 한 줄에 명령 하나.
static func to_text(log: Array[Dictionary]) -> String:
	var lines: Array[String] = []
	for entry in log:
		var line := entry.duplicate()
		line.erase("id")
		if line.has("cell"):
			line["cell"] = [line["cell"].x, line["cell"].y]
		if line.has("by"):
			line["by"] = [line["by"].x, line["by"].y]
		if line.has("cells"):
			line["cells"] = line["cells"].map(func(c: Vector2i) -> Array: return [c.x, c.y])
		lines.append("  " + JSON.stringify(line, "", false))
	return "[\n%s\n]\n" % ",\n".join(lines)


# ---------------------------------------------------------------- 판 하나를 통째로 담은 파일(tools/scenarios/*.save.json)

## 지금 판을 글 파일로 남긴다. 화면 확인용이고, 사람이 하던 판의 저장은 src/play/store.gd가 맡는다.
static func write_state(sim: FactorySim, path: String, easy := false, note := "") -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	var bytes := var_to_bytes(sim.to_dict())
	file.store_string(JSON.stringify({
		"note": note, "truck": int(sim.truck.index) + 1, "loaded": sim.truck.loaded, "tick": sim.tick, "easy": easy, "anomalies": sim.anomalies_on(),
		"houses": sim.houses.size() - sim.houses.count(FactorySim.HOUSE_NONE), "weird": sim.weird_houses(),
		"version": FactorySim.SAVE_VERSION, "mark": sim.balance_mark(), "size": bytes.size(),
		"state": Marshalls.raw_to_base64(bytes.compress(FileAccess.COMPRESSION_GZIP)),
	}, "  ", false) + "\n")
	return true


## write_state()의 파일로 공장을 되살린다. 못 읽거나 숫자가 바뀐 뒤면 null.
static func load_state(path: String) -> FactorySim:
	var head: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not head is Dictionary or not head.has_all(["state", "size", "easy", "anomalies"]):
		return null
	var raw := Marshalls.base64_to_raw(head.state).decompress(int(head.size), FileAccess.COMPRESSION_GZIP)
	var state: Variant = bytes_to_var(raw)
	var sim := FactorySim.new(load_balance(BALANCE_PATH, head.easy), 1994, head.anomalies)
	return sim if state is Dictionary and sim.from_dict(state) else null
