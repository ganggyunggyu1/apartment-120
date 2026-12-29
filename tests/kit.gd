extends RefCounted
## 검사 묶음의 공통 도구. 묶음은 이 파일을 상속하고 test_로 시작하는 함수를 둔다.

const Sim := preload("res://src/sim/factory_sim.gd")
const Scenario := preload("res://src/sim/scenario.gd")

const E := 0
const S := 1
const W := 2
const N := 3
const P := Sim.Kind

var checks := 0
var fails: Array[String] = []
var notes: Array[String] = []
## 일부러 깨진 것을 읽힐 때 엔진이 내는 오류. 이 글이 들어 있으면 실패로 안 센다.
var allowed: Array[String] = []


func ok(condition: bool, what: String) -> bool:
	checks += 1
	if not condition:
		fails.append(what)
	return condition


func eq(got: Variant, want: Variant, what: String) -> bool:
	return ok(got == want, "%s: %s가 나와야 하는데 %s" % [what, want, got])


## 0.5초쯤 걸리는 읽기를 한 번만 한다. 고쳐 쓰는 검사는 복사본을 받는다.
func balance() -> Dictionary:
	return Scenario.load_balance().duplicate(true)


func new_sim(anomalies := false, seed_value := 1994) -> Sim:
	return Sim.new(balance(), seed_value, anomalies)


func at(x: int, y: int) -> Vector2i:
	return Vector2i(x, y)


## 보관함에 더 넣는다.
func give(sim: Sim, type: StringName, count := 1, taint := 0) -> void:
	for i in count:
		sim._stock_add(type, taint, 0)


func put(sim: Sim, type: StringName, x: int, y: int, dir: int) -> Sim.Building:
	var r := sim.place(type, at(x, y), dir)
	ok(r.ok, "%s (%d,%d)에 놓기: %s" % [type, x, y, r.reason])
	return sim.building_at(at(x, y))


## 꺾이는 점들을 이어 벨트를 놓는다. 마지막 칸은 last_dir을 본다.
func belts(sim: Sim, corners: Array, last_dir: int) -> void:
	var path: Array[Vector2i] = [corners[0]]
	for i in range(1, corners.size()):
		var step: Vector2i = (corners[i] - corners[i - 1]).sign()
		while path[-1] != corners[i]:
			path.append(path[-1] + step)
	for i in path.size():
		var dir: int = Sim.DIRS.find(path[i + 1] - path[i]) if i + 1 < path.size() else last_dir
		put(sim, &"belt", path[i].x, path[i].y, dir)


## 물건을 만들어 그 칸에 넣는다. 못 받으면 null.
func feed(sim: Sim, cell: Vector2i, side: int, kind: int, mask := 0, tested := false) -> Sim.Item:
	var b := sim.building_at(cell)
	var it := Sim.Item.new()
	it.kind = kind
	it.mask = mask
	it.tested = tested
	if b == null or not sim._accepts(b, it, side):
		return null
	it.id = sim._next_item_id
	sim._next_item_id += 1
	sim._created[kind] += 1
	sim._conjured[kind] += 1  # 검사에서 끼워 넣은 것이라 재료를 쓰지 않았다.
	sim._deliver(b, it, side)
	return it


## 틱마다 개수 합을 보며 돌린다. 어긋난 첫 틱을 적는다.
func run(sim: Sim, ticks: int) -> void:
	for i in ticks:
		sim.step()
		if not balanced(sim):
			return


func balanced(sim: Sim) -> bool:
	var book := sim.ledger()
	checks += 1
	if not book.ok:
		fails.append("%d틱에 개수가 안 맞음: %s" % [sim.tick, book.problems])
	return book.ok


## 이벤트 가운데 한 종류만.
func only(events: Array[Dictionary], type: StringName) -> Array[Dictionary]:
	return events.filter(func(e: Dictionary) -> bool: return e.type == type)


## 상태 전체를 글로. 두 판이 같은지 볼 때 쓴다.
func snapshot(sim: Sim, with_items := true) -> String:
	var out: Array = [sim.inventory, sim.stored_filters, _plans_of(sim)]
	var ids := sim.buildings.keys()
	ids.sort()
	for id: int in ids:
		var b: Sim.Building = sim.buildings[id]
		out.append([id, b.type, b.cell, b.dir, b.reach, b.taint, b.taught, b.flipped])
		if with_items:
			out.append([b.progress, b.duration, b.in_buf, b.lane.map(func(it: Sim.Item) -> int: return it.id)])
	if with_items:
		out.append_array([sim.tick, sim.truck, sim.houses, sim.ledger(), sim.pending_choice, sim.ending(), sim.back, sim.records])
		out.append([sim.hand.id if sim.hand != null else 0, sim.shelf.map(func(it: Sim.Item) -> int: return it.id if it != null else 0)])
		var item_ids := sim.items.keys()
		item_ids.sort()
		for id: int in item_ids:
			var it: Sim.Item = sim.items[id]
			out.append([id, it.kind, it.mask, it.cell, it.pos, it.from_dir, it.to_dir, it.reversing, it.tested])
	return str(out)


## 잡아 둔 자리. 놓이는 차례도 되돌리기 뒤에 같아야 해서 순서 그대로 본다.
func _plans_of(sim: Sim) -> Array:
	return sim.plans.map(func(p: Dictionary) -> String: return str([p.cell, p.type, p.dir, p.get("flipped", false)]))


## 기록 파일을 읽는다. 없으면 실패로 적고 빈 기록을 준다.
func scenario(name: String) -> Scenario:
	var player: Scenario = Scenario.load_file("res://tools/scenarios/%s.json" % name)
	ok(player != null, "%s.json을 읽음" % name)
	return player if player != null else Scenario.new()


## 기록한 명령을 다른 공장에서 그대로 다시 한다. 거절당한 명령을 돌려준다.
func replay(from: Sim, to: Sim, by_text := false) -> Array[Dictionary]:
	var player := Scenario.new()
	player.commands = JSON.parse_string(Scenario.to_text(from.command_log)) if by_text else from.command_log.duplicate(true)
	while to.tick < from.tick:
		player.pump(to)
		to.step()
	player.pump(to)
	return player.refused
