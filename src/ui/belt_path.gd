extends RefCounted
## 벨트를 한 번 끄는 동안의 길. 지나온 칸만 기억하고, 놓을 때 할 일을 plan()으로 뽑는다.
## 좌표 g는 칸 중심이 정수인 바닥 좌표다. (3.0, 5.0)이 칸 (3,5)의 한가운데.

const FactorySim := preload("res://src/sim/factory_sim.gd")
const DIRS := FactorySim.DIRS
## 가던 줄에서 옆 줄로 넘어가려면 이만큼 벗어나야 한다. 손이 조금 떨려도 줄이 반듯하다.
const STICK := 0.64

const PLACE := &"place"
const ROTATE := &"rotate"
const KEEP := &"keep"
## 지하 벨트. reach만큼 건너간다. over가 참이면 cell에, over_out이 참이면 나오는 칸에 있던 벨트를 치우고 놓는다
const DIVE := &"dive"

const TOO_FAR := "지하 벨트는 네 칸까지 이어져요"

var cells: Array[Vector2i] = []
## 마지막 plan()이 알리는 말. 없으면 ""
var why := ""
## 마지막 plan()에서 지하로 내려간 횟수
var dives := 0


func _init(start: Vector2i) -> void:
	cells.append(start)


## 마우스가 g로 갔다. 빨리 움직여 칸을 건너뛰어도 사이를 채우고, 온 길로 되돌아가면 줄어든다. 길이 바뀌면 true.
func move_to(g: Vector2) -> bool:
	var goal := _goal(g)
	if goal == cells[-1]:
		return false
	var way := heading()
	var gap := (goal - cells[-1]).abs()
	var first := way % 2 if way >= 0 else (0 if gap.x >= gap.y else 1)
	for axis: int in [first, 1 - first]:  # 가던 쪽으로 끝까지 간 다음 한 번만 꺾는다.
		while cells[-1][axis] != goal[axis]:
			var next := cells[-1]
			next[axis] += signi(goal[axis] - next[axis])
			_enter(next)
	return true


## 마지막으로 움직인 방향. 아직 한 칸이면 -1.
func heading() -> int:
	return DIRS.find(cells[-1] - cells[-2]) if cells.size() > 1 else -1


func _goal(g: Vector2) -> Vector2i:
	var last := cells[-1]
	var goal := last
	g = _keep_inside(Vector2(last), g)
	var way := heading()
	for axis in 2:
		var slack := 0.5 if way < 0 or way % 2 == axis else STICK
		if absf(g[axis] - last[axis]) > slack:
			goal[axis] = roundi(g[axis])
	return goal


## 바닥 밖으로 나가면 나간 자리에서 멈춘다. 도구 판까지 내려가도 벽을 따라 미끄러지지 않는다.
static func _keep_inside(from: Vector2, g: Vector2) -> Vector2:
	var part := 1.0
	var high := Vector2(FactorySim.COLS, FactorySim.ROWS) - Vector2(.51, .51)
	for axis in 2:
		if g[axis] > high[axis]:
			part = minf(part, (high[axis] - from[axis]) / (g[axis] - from[axis]))
		elif g[axis] < -.49:
			part = minf(part, (-.49 - from[axis]) / (g[axis] - from[axis]))
	return from.lerp(g, part)


func _enter(cell: Vector2i) -> void:
	var seen := cells.rfind(cell)
	if seen >= 0:
		cells.resize(seen + 1)
	else:
		cells.append(cell)


## 이 길대로 놓으면 할 일. [{act, cell, dir}]. 기계와 장치가 있는 칸은 건너뛰어 양쪽으로 이어진다.
## click_dir은 한 칸만 눌렀을 때의 방향, fixed_dir이면 사람이 고른 방향이라 바꾸지 않는다. deep(Shift)이면 기계 밑으로도 지난다.
## 못 건너는 줄을 만나면 그 앞에서 길을 자른다. 그 까닭과, 마지막 벨트가 막힌 구멍을 볼 때의 말은 why에 남는다.
func plan(sim: FactorySim, click_dir: int, fixed_dir := false, deep := false) -> Array[Dictionary]:
	why = ""
	dives = 0
	var path := cells.duplicate()
	if _ends_at_exit(sim, path):  # 나오는 곳까지 거꾸로 끌었다. 흐르는 쪽으로 뒤집는다.
		path.reverse()
	var out: Array[Dictionary] = []
	var skip := 0
	for i in path.size():
		if skip > 0:
			skip -= 1
			continue
		var cell: Vector2i = path[i]
		var came: int = DIRS.find(cell - path[i - 1]) if i > 0 else -1
		var goes: int = DIRS.find(path[i + 1] - cell) if i + 1 < path.size() else -1
		var b := sim.building_at(cell)
		var dive := _dive_from(sim, path, i, deep)
		why = dive.get("why", why)
		if dive.has("reach"):
			dives += 1
			skip = dive.reach
			var step := {"act": DIVE, "cell": cell, "dir": goes, "reach": dive.reach, "over": b != null}
			if dive.over_out:
				step["over_out"] = true
			out.append(step)
		if dive.has("why"):
			return out  # 바로 앞 칸까지 놓으면 가로지를 줄로 새어 든다. 한 칸 떨어져서 멈춘다.
		if dive.has("reach"):
			continue
		if b == null:
			var dir := goes
			if dir < 0:
				dir = _last_dir(sim, cell, came, click_dir, fixed_dir)
			out.append({"act": PLACE, "cell": cell, "dir": dir})
		elif b.type == &"belt":
			var dir := goes
			if dir < 0:  # 끝이 있던 벨트면 그 벨트로 들어간다. 마주 볼 때만 돌린다.
				dir = came if came >= 0 and b.dir == (came + 2) & 3 else b.dir
			out.append({"act": KEEP if dir == b.dir else ROTATE, "cell": cell, "dir": dir})
		elif why == "" and came >= 0 and _passes_through(sim, path, i):
			why = "Shift를 누르고 드래그하면 기계 밑으로 지나가요"
	if why == "" and not out.is_empty():
		why = _shut(sim, out[-1])
	return out


## i에서 지하로 내려가야 하는지. 바로 앞에 곧게 가로지를 벨트가 있을 때다. deep(Shift)이면 벨트가 아니라 기계 밑으로도 간다.
## 내려갈 일이 없으면 {}, 갈 수 있으면 {reach, over_out}, 가로질러야 하는데 못 가면 {why}. 나오자마자 꺾으면 나온 데까지만 놓으니 셋 다 있다.
static func _dive_from(sim: FactorySim, path: Array[Vector2i], i: int, deep: bool) -> Dictionary:
	if i + 2 >= path.size():
		return {}
	var here := sim.building_at(path[i])
	var way := path[i + 1] - path[i]
	var dir: int = DIRS.find(way)
	if (here != null and here.type != &"belt") or not _is_under(sim, path, i + 1, way, deep):
		return {}
	var last := FactorySim.REACH_MAX
	for k in range(2, path.size() - i):
		if path[i + k] - path[i + k - 1] != way:
			return {"why": "지하 벨트는 꺾을 수 없어요"} if k <= last else {"why": TOO_FAR}
		if k > last:
			return {"why": TOO_FAR}
		if _is_under(sim, path, i + k, way, deep):
			continue
		var b := sim.building_at(path[i + k])
		# 건너편에 이어 갈 벨트가 이미 있으면 그 첫 칸이 출구가 된다.
		var joins := b != null and b.type == &"belt" and b.dir == dir
		if b != null and not joins:
			return {"why": "반대편에 나올 빈칸이 없어요"}
		var next := i + k + 1
		if next < path.size() and path[next] - path[i + k] != way:
			return {"reach": k, "over_out": b != null, "why": "지하 벨트는 나와서 한 칸은 직진해야 해요"}
		if next + 1 < path.size() and _is_under(sim, path, next, way, deep):
			continue  # 나오자마자 또 줄이다. 한 번에 더 멀리 간다.
		return {"reach": k, "over_out": b != null}
	return {"why": "반대편에 나올 빈칸이 없어요"}


## path의 k번째 칸 밑으로 지나야 하는지. 가로지르는 다른 줄이거나, deep일 때는 같은 쪽으로 가는 벨트만 빼고 무엇이든. 길의 마지막 칸은 들어가려는 곳이라 아니다.
static func _is_under(sim: FactorySim, path: Array[Vector2i], k: int, way: Vector2i, deep: bool) -> bool:
	if k + 1 >= path.size() or path[k + 1] - path[k] != way:
		return false
	var b := sim.building_at(path[k])
	if b == null:
		return false
	var dir: int = DIRS.find(way)
	if b.type == &"belt":
		return b.dir % 2 != dir % 2 or (deep and b.dir != dir)
	return deep or b.type == &"tunnel"


## i의 기계나 장치에 들어가서 곧게 빠져나가는 길인지. 들어간 칸에서만 참이다.
static func _passes_through(sim: FactorySim, path: Array[Vector2i], i: int) -> bool:
	var b := sim.building_at(path[i])
	var way := path[i] - path[i - 1]
	if sim.building_at(path[i - 1]) == b:
		return false
	for k in range(i + 1, path.size()):
		if path[k] - path[k - 1] != way:
			return false
		if sim.building_at(path[k]) != b:
			return true
	return false


## 마지막 벨트가 물건을 넣을 수 없는 구멍을 보고 있으면 그 까닭.
static func _shut(sim: FactorySim, last: Dictionary) -> String:
	var from: Vector2i = last.cell + DIRS[last.dir] * int(last.get("reach", 0))
	var to: Vector2i = from + DIRS[last.dir]
	var b := sim.building_at(to)
	if b == null:
		return ""
	if b.type == &"tunnel" and to != b.cell:
		return "지하 벨트 출구예요"
	if b.size != Vector2i.ONE and sim.out_cell(b) == from:
		return "기계 출구예요"
	return ""


## 끝 칸이 흘러나오는 곳인지. 기계의 나가는 칸이나, 있던 줄의 끝이다.
## 있던 줄 위를 거슬러 끈 것은 그 줄을 돌리려는 것이고, 시작 칸도 흘러나오던 줄이면 어느 쪽인지 알 수 없어서 그대로 둔다.
static func _ends_at_exit(sim: FactorySim, path: Array[Vector2i]) -> bool:
	if path.size() < 2:
		return false
	var b := sim.building_at(path[-1])
	if b == null or b.type == &"splitter" or not _feeds(sim, b, path[-2]):
		return false
	return b.type != &"belt" or (sim.building_at(path[-2]) == null and not _feeds(sim, sim.building_at(path[0]), path[1]))


## 곧게 가로지르는 칸들. 이 줄 밑으로 지하 벨트가 지난다.
func crossed(sim: FactorySim) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for i in range(1, cells.size() - 1):
		var way := cells[i] - cells[i - 1]
		var b := sim.building_at(cells[i])
		if b != null and b.type == &"belt" and way == cells[i + 1] - cells[i] and DIRS.find(way) % 2 != b.dir % 2:
			out.append(cells[i])
	return out


## 기계를 놓을 때 볼 쪽. 나가는 칸이 벽이나 다른 것에 막히면 빈 쪽을 고른다. 다 막혔으면 그대로.
static func open_dir(sim: FactorySim, cell: Vector2i, extent: Vector2i, dir: int) -> int:
	var b := FactorySim.Building.new()
	b.cell = cell
	b.size = extent
	for turn: int in [0, 1, 3, 2]:
		b.dir = (dir + turn) & 3
		var out := sim.out_cell(b)
		if Rect2i(0, 0, FactorySim.COLS, FactorySim.ROWS).has_point(out) and sim.building_at(out) == null:
			return b.dir
	return dir


## b가 cell로 물건을 내보내는지. 출하구와 폐기구는 어느 쪽을 보고 놓여 있어도 내보내는 것이 없다.
static func _feeds(sim: FactorySim, b: FactorySim.Building, cell: Vector2i) -> bool:
	return b != null and not b.type in [&"gate", &"trash", &"back_door"] and sim.out_cell(b) == cell


## 한 칸만 놓을 때 볼 쪽.
static func single_dir(sim: FactorySim, cell: Vector2i, dir: int) -> int:
	return _last_dir(sim, cell, -1, dir, false)


## 마지막 칸이 볼 쪽. 앞이 비었고 옆에 받아 줄 기계가 하나뿐이면 그쪽으로 꺾는다.
static func _last_dir(sim: FactorySim, cell: Vector2i, came: int, click_dir: int, fixed_dir: bool) -> int:
	if came < 0 and fixed_dir:
		return click_dir
	var dir := came
	if dir < 0:
		dir = click_dir
		for d in 4:
			var feeder := sim.building_at(cell + DIRS[d])
			if _feeds(sim, feeder, cell):
				dir = feeder.dir
				break
	if sim.building_at(cell + DIRS[dir]) != null:
		return dir
	var turn := -1
	for d: int in [(dir + 1) & 3, (dir + 3) & 3]:
		if takes_from(sim, sim.building_at(cell + DIRS[d]), d, cell):
			if turn >= 0:
				return dir
			turn = d
	return turn if turn >= 0 else dir


## b가 d 쪽으로 가는 물건을 받을 만한 곳인지. 벨트는 아직 아무것도 안 들어오는 첫 칸만 친다.
static func takes_from(sim: FactorySim, b: FactorySim.Building, d: int, from: Vector2i) -> bool:
	if b == null or b.type in [&"source_pellet", &"source_wire"]:
		return false
	var side := (d + 2) & 3
	if b.type in [&"gate", &"trash", &"splitter", &"back_door"]:
		return true
	if side == b.dir or (b.type == &"filter" and side == sim.filter_side_dir(b)):
		return false
	if b.type == &"belt":
		for k in 4:
			var n := sim.building_at(b.cell + DIRS[k])
			if b.cell + DIRS[k] != from and _feeds(sim, n, b.cell):
				return false
	return true


## 두 칸 사이를 이은 칸들. a는 빼고 b까지. 치우기를 끌 때 쓴다.
static func between(a: Vector2i, b: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var steps := maxi(absi(b.x - a.x), absi(b.y - a.y)) * 2
	for i in range(1, steps + 1):
		var cell := Vector2i(Vector2(a).lerp(Vector2(b), float(i) / steps).round())
		if cell != a and (out.is_empty() or out[-1] != cell):
			out.append(cell)
	return out
