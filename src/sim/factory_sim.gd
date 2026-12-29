class_name FactorySim
extends RefCounted
## 공장 계산. 화면, 시간, 전역 난수를 모른다. 정수만 쓴다.
## 같은 balance, 같은 시드, 같은 명령 기록이면 결과가 항상 같다.
##
## 쓰는 순서: 명령(place 등) -> step() -> take_events()를 되풀이한다.
## 한 틱 안의 순서: 벨트와 장치(아래쪽부터) -> 되돌아오는 인터폰 -> 기계와 투입구 -> 트럭.

const TICKS_PER_SEC := 20
## 바닥 칸 수, 한 칸의 길이(단위), 물건 사이 간격(단위)
const COLS := 20
const ROWS := 12
const UNITS := 10
const GAP := 5

enum Kind { PELLET, WIRE, CASE, SPEAKER, PHONE }

const TALK := 1
const NOSHADOW := 2
const REVERSE := 4

## houses 칸 값
const HOUSE_NONE := 0
const HOUSE_OK := 1
const HOUSE_WEIRD := 2
const HOUSE_EMPTY := 3
## 한 동의 집 수. 집 i는 i / 120번째 동(101동부터)이고, 동 안에서는 아래층 왼쪽부터 찬다
const HOUSES_PER_BLOCK := 120

## 방향 0=동, 1=남, 2=서, 3=북
const DIRS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]
const NOWHERE := Vector2i(-1, -1)

const KIND_NAMES: Array[String] = ["알갱이", "구리선", "케이스", "스피커", "인터폰"]
const TYPE_NAMES := {
	&"belt": "벨트", &"tunnel": "지하 벨트", &"splitter": "분배기", &"trash": "폐기구", &"molder": "사출기", &"winder": "권선기",
	&"assembler": "조립기", &"tester": "시험대", &"filter": "판별기", &"source_pellet": "알갱이 투입구",
	&"source_wire": "구리선 투입구", &"gate": "출하구", &"back_door": "뒷문",
}

const _KIND_BY_KEY := {
	"pellet": Kind.PELLET, "wire": Kind.WIRE, "case": Kind.CASE,
	"speaker": Kind.SPEAKER, "phone": Kind.PHONE,
}
const _MASK_BY_KEY := {"talk": TALK, "noshadow": NOSHADOW, "reverse": REVERSE}
const _KIND_COUNT := 5
const _LAST := UNITS - 1
const _CENTER := UNITS / 2 - 1
const _TICK_NONE := -1

enum _Role { BELT, MACHINE, TESTER, SPLITTER, FILTER, TRASH, SOURCE, GATE, TUNNEL, BACK }
## 개수 제한이 없는 것. 보관함에 안 들어간다.
const FREE: Array[StringName] = [&"belt", &"tunnel", &"splitter", &"trash"]
## 지하 벨트의 입구에서 출구까지 거리(칸)
const REACH_MIN := 2
const REACH_MAX := 5

const _ROLES := {
	&"belt": _Role.BELT, &"molder": _Role.MACHINE, &"winder": _Role.MACHINE,
	&"assembler": _Role.MACHINE, &"tester": _Role.TESTER, &"splitter": _Role.SPLITTER,
	&"filter": _Role.FILTER, &"trash": _Role.TRASH, &"source_pellet": _Role.SOURCE,
	&"source_wire": _Role.SOURCE, &"gate": _Role.GATE,
	&"tunnel": _Role.TUNNEL, &"back_door": _Role.BACK,
}


## 바닥에 놓인 것 하나.
class Building:
	extends RefCounted
	var id: int
	var type: StringName
	var cell: Vector2i            ## 왼쪽 위 칸
	var size: Vector2i = Vector2i.ONE
	var dir: int                  ## 나가는 쪽
	var taint: int = 0            ## 눈금 0~3. 3이면 물들었다
	var progress: int = 0         ## 만들거나 시험하는 중인 틱. duration이 되면 끝
	var duration: int = 0
	var in_ids: Dictionary = {}   ## in_buf와 나란히 가는 물건 번호. 따라가기에만 쓴다
	var in_buf: Dictionary = {}   ## 재료 칸. Kind -> Array[int](들어온 물건의 이상 비트, 들어온 순서). 만드는 중인 재료도 끝날 때까지 여기 있다
	var out_item: Item = null     ## 들고 있는 완성품. 투입구는 내보낼 재료
	var taught: int = 0           ## 판별기가 배운 종류. 없으면 0
	var flipped: bool = false     ## 판별기 옆길. false면 나가는 쪽의 오른쪽, true면 왼쪽
	var lane: Array[Item] = []    ## 위에 있는 물건. 앞선 것이 0번. 되돌아오는 인터폰은 안 들어 있다
	# 아래는 계산 안에서만 쓴다.
	var role: int = 0
	var need: Dictionary = {}
	var makes: int = 0
	var last_in: int = 3
	var last_out: int = 3
	var reach: int = 0            ## 지하 벨트의 입구에서 출구까지 칸 수. 다른 것은 0
	var ahead: int = -1           ## 나가는 칸의 _grid 번호. 바닥 밖이면 -1. _rebuild_order()가 채운다


## 물건 하나.
## 칸 안의 자리: pos 0~4는 from_dir 변에서 가운데로, 5~9는 가운데에서 to_dir 변으로 간다.
## from_dir은 들어온 변, to_dir은 나갈 변의 방향이다. 동쪽으로 흐르는 곧은 벨트라면 from_dir=2, to_dir=0.
## reversing이면 pos가 9에서 0으로 줄어든다. 식은 item_point() 참고.
class Item:
	extends RefCounted
	var id: int
	var kind: int
	var mask: int = 0             ## TALK, NOSHADOW, REVERSE를 더한 값
	var cell: Vector2i = Vector2i(-1, -1)
	var pos: int = 0
	var from_dir: int = 0
	var to_dir: int = 0
	var reversing: bool = false
	var tested: bool = false
	# 아래는 계산 안에서만 쓴다.
	var calm: bool = false        ## 판별기가 골라내서 더는 돌아서지 않는다
	var in_side: int = 0
	var travel: int = 0
	var trail: Array[Vector3i] = []
	var stamp: int = -1


## 묶음 섞기. size개마다 정확히 1개가 걸리고 자리는 시드로 정한다.
class Bag:
	extends RefCounted
	var mask: int
	var kind: int
	var size: int
	var from_truck: int           ## 이 번호(0부터)의 트럭이 도착하면 시작
	var opener: int = -1          ## 시작할 때 조립기로 가는 줄에서 하나를 골라 이상품으로 바꿀 종류. -1이면 없음
	var early: bool = false       ## 앞당길 하나를 아직 못 골랐다
	var or_made: int = 0          ## 인터폰을 이만큼 만들어도 시작한다. 0이면 안 본다
	var started: bool = false
	var count: int = 0
	var slot: int = 0
	var state: int = 0

	func start() -> void:
		if not started:
			started = true
			early = opener >= 0
			_refill()

	func draw() -> int:
		if not started:
			return 0
		var hit := count == slot
		early = early and not hit
		count += 1
		if count >= size:
			_refill()
		return mask if hit else 0

	func _refill() -> void:
		count = 0
		state = (state * 1103515245 + 12345) & 0x7fffffff
		slot = (state >> 8) % size


## 지금까지 지난 틱
var tick: int = 0
## id -> Building. 투입구와 출하구도 들어 있다
var buildings: Dictionary = {}
## id -> Item. 벨트, 시험대, 분배기, 판별기 위에 있는 것만
var items: Dictionary = {}
## type -> Array[int] 눈금 목록(작은 것부터). 벨트는 무제한이라 없다
var inventory: Dictionary = {}
## 보관함에 있는 판별기가 기억하는 종류. 뒤에 있는 것부터 나온다(가장 나중에 치운, 배운 판별기)
var stored_filters: Array[int] = []
## 손에 든 물건. 없으면 null
var hand: Item = null
## 선반 6칸. Item 또는 null
var shelf: Array = []
## {index 0부터, quota, loaded, ticks_left(-1은 제한 없음), state(&"loading" &"away" &"done"), ticks_to_next, since(도착한 틱)}
## 트럭이 떠나 있는 동안(&"away") index, quota, loaded는 방금 떠난 트럭의 값이다
var truck: Dictionary = {}
## 트럭 물량을 모두 더한 만큼(첫 밤 360칸). 0 아직, 1 정상, 2 이상, 3 빈집. 실리는 순간 1이나 2가 되고, 모자란 집은 트럭이 떠날 때 3이 된다
## 야근에서는 트럭이 올 때마다 그 물량만큼 뒤에 늘어난다
var houses: PackedInt32Array = PackedInt32Array()
## 고를 보상이 남아 있는지
var pending_choice: bool = false
## 뒷문. {open, held(이번 상자에 담긴 수), price(다음 기계까지 필요한 수), total, paid}
var back: Dictionary = {}
## 자리만 잡아 둔 기계. [{type, cell, dir}]. 옆길을 뒤집은 판별기면 flipped도 있다. 기계가 들어오는 대로 놓인다
var plans: Array[Dictionary] = []
## 떠난 트럭의 기록. [{index, loaded, quota, ticks(서 있던 시간), weird(이상한 집), tick(떠난 때)}]
var records: Array[Dictionary] = []
## 성공한 명령만 {tick, cmd, ...}로 쌓인다. cmd는 함수 이름과 같다. run_command()에 그대로 넣을 수 있다
var command_log: Array[Dictionary] = []

var _balance: Dictionary
var _anomalies_on: bool
var _grid: Array[Building] = []
var _order: Array[Building] = []
var _workers: Array[Building] = []
var _order_dirty := true
var _reversing: Array[Item] = []
var _events: Array[Dictionary] = []
var _undo: Array[Dictionary] = []
var _redo: Array[Dictionary] = []     ## 되돌린 명령. 뒤에 있는 것부터 다시 한다
var _redoing := false
var _next_building_id := 1
var _next_item_id := 1
var _next_plan_id := 1
var _bags: Dictionary = {}
var _choices_left := 0
var _house_base := 0
var _shift_from := 0         ## 이번 근무의 첫 집. 첫 밤은 0이고 야근을 시작하면 그때까지의 집 수가 된다
var _voice_count := 0
var _ending: StringName = &""
var _seen_odd := 0           ## 바닥에 한 번이라도 나온 이상 비트
var _lessons := 0            ## 배울 틈을 주려고 시험대가 오래 붙잡은 인터폰 수
var _lesson_next := -1       ## 놓치고 실려 간 다음, 이 틱이 지나면 하나 더 들려준다. -1이면 없음

var _source_specs: Dictionary = {}
var _machine_specs: Dictionary = {}
var _buffer_batches: int
var _taint_limit: int
var _tainted_speed: int
var _test_ticks: int
var _talk_test_ticks: int
var _lesson_ticks: int
var _lesson_count: int
var _lesson_gap: int
var _voice_every: int
var _reverse_after: int
var _reverse_ticks: int

var _created := _zeros()
var _conjured := _zeros()
var _used := _zeros()
var _trashed := _zeros()
var _swallowed := _zeros()
var _shipped := _zeros()
var _uncounted := _zeros()
var _given := _zeros()


## balance는 data/balance.json을 읽은 값(SimScenario.load_balance()). anomalies_on이 false면 이상 현상이 전혀 안 나온다.
func _init(balance: Dictionary, seed: int = 1994, anomalies_on: bool = true) -> void:
	_balance = balance
	_anomalies_on = anomalies_on
	_buffer_batches = int(balance["buffer_batches"])
	_taint_limit = int(balance["taint_limit"])
	_tainted_speed = int(balance["tainted_speed"])
	_test_ticks = int(balance["tester"]["ticks"])
	_talk_test_ticks = int(balance["tester"]["talk_ticks"])
	_lesson_ticks = int(balance["tester"].get("lesson_ticks", _talk_test_ticks))
	_lesson_count = int(balance["tester"].get("lessons", 0))
	_lesson_gap = int(balance["tester"].get("lesson_gap", 0))
	_voice_every = int(balance["voice_every"])
	_reverse_after = int(balance["reverse"]["after_units"])
	_reverse_ticks = int(balance["reverse"]["ticks_per_unit"])
	_grid.resize(COLS * ROWS)
	shelf.resize(int(balance["shelf"]))

	for key: String in balance["sources"]:
		var spec: Dictionary = balance["sources"][key]
		_source_specs[StringName(key)] = {"makes": _KIND_BY_KEY[spec["kind"]], "ticks": int(spec["every"])}
	for key: String in balance["machines"]:
		var spec: Dictionary = balance["machines"][key]
		var need := {}
		for part: String in spec["need"]:
			need[_KIND_BY_KEY[part]] = int(spec["need"][part])
		_machine_specs[StringName(key)] = {
			"need": need, "makes": _KIND_BY_KEY[spec["make"]], "ticks": int(spec["ticks"]),
		}
	if anomalies_on:
		for key: String in balance["anomalies"]:
			var spec: Dictionary = balance["anomalies"][key]
			var bag := Bag.new()
			bag.mask = _MASK_BY_KEY[spec.get("mask", key)]
			bag.kind = _KIND_BY_KEY[spec["in"]]
			bag.size = int(spec["one_in"])
			bag.from_truck = int(spec["from_truck"]) - 1
			bag.opener = _KIND_BY_KEY.get(spec.get("opener", ""), -1)
			bag.or_made = int(spec.get("or_made", 0))
			var slot := bag.kind
			while _bags.has(slot):  # 같은 재료에 다른 이상이 하나 더 섞인다.
				slot += _KIND_COUNT
			bag.state = (seed * 2654435761 + bag.mask * 40503 + 1 + slot / _KIND_COUNT * 63352) & 0x7fffffff
			_bags[slot] = bag

	for type: StringName in _ROLES:
		if not FREE.has(type) and not _is_fixed(type):
			inventory[type] = [] as Array[int]
	for key: String in balance["start_inventory"]:
		for i in int(balance["start_inventory"][key]):
			_stock_add(StringName(key), 0, 0)
	for spec: Dictionary in balance["fixed"] + balance["start_buildings"]:
		var b := _new_building(StringName(spec["type"]), _to_cell(spec["cell"]), int(spec["dir"]))
		b.id = _next_building_id
		_next_building_id += 1
		_put_on_floor(b)

	var total := 0
	for spec: Dictionary in balance["trucks"]:
		total += int(spec["quota"])
	houses.resize(total)
	var door: Dictionary = balance.get("back_door", {})
	back = {"open": false, "held": 0, "price": int(door.get("price", 0)), "total": 0, "paid": 0}
	_events.clear()  # 처음부터 놓여 있던 것은 이벤트로 알리지 않는다. buildings를 읽으면 된다.
	truck = {"index": 0, "quota": 0, "loaded": 0, "ticks_left": _TICK_NONE, "state": &"away", "ticks_to_next": 0, "since": 0}
	_truck_arrives(0)


# ---------------------------------------------------------------- 시간

## 1틱(1/20초) 흐른다. 끝난 뒤에 불러도 되고, 공장은 계속 돌지만 출하는 안 된다.
func step() -> void:
	tick += 1
	if _order_dirty:
		_rebuild_order()
	for b in _order:
		match b.role:
			_Role.BELT, _Role.TUNNEL:
				if not b.lane.is_empty():
					_step_belt(b)
			_Role.MACHINE, _Role.SOURCE:
				if b.out_item != null:
					_push_out(b)
			_Role.SPLITTER:
				if not b.lane.is_empty():
					_step_splitter(b)
			_Role.FILTER:
				if not b.lane.is_empty():
					_step_filter(b)
			_Role.TESTER:
				if not b.lane.is_empty():
					_step_tester(b)
	if not _reversing.is_empty():
		_step_reversing()
	for b in _workers:
		if b.out_item == null:
			_work(b)
	_step_truck()


## 그동안 생긴 이벤트를 꺼낸다. 읽으면 비워진다.
func take_events() -> Array[Dictionary]:
	var out := _events
	_events = []
	return out


# ---------------------------------------------------------------- 명령

## 놓을 수 있는지만 본다. {ok, reason}
func can_place(type: StringName, cell: Vector2i, dir: int, reach := 0) -> Dictionary:
	if not _ROLES.has(type) or _is_fixed(type):
		return _no("이건 못 놓아요")
	var reason := _spot_reason(type, cell, dir, reach)
	if reason != "":
		return _no(reason)
	if not FREE.has(type) and (inventory[type] as Array).is_empty():
		return _no("보관함에 남은 게 없어요")
	return {"ok": true, "reason": ""}


## 놓는다. 보관함에 여러 대면 눈금이 적은 것부터 나온다. {ok, reason, id}
func place(type: StringName, cell: Vector2i, dir: int, reach := 0) -> Dictionary:
	var can := can_place(type, cell, dir, reach)
	if not can.ok:
		can["id"] = 0
		return can
	var b := _new_building(type, cell, posmod(dir, 4))
	b.reach = reach if type == &"tunnel" else 0
	if not FREE.has(type):
		_stock_take(b)
	b.id = _next_building_id
	_next_building_id += 1
	var covered := _put_on_floor(b)
	_did({"what": &"place", "id": b.id, "plans": covered}, {"cmd": "place", "type": type, "cell": cell, "dir": b.dir, "reach": b.reach}, b.id)
	return {"ok": true, "reason": "", "id": b.id}


## 치운다. 눈금을 지닌 채 보관함으로 가고, 위나 안에 있던 물건은 버린 것이 된다.
func remove_at(cell: Vector2i) -> Dictionary:
	var b := building_at(cell)
	var reason := _fixed_reason(b)
	if reason != "":
		return _no(reason)
	_did({
		"what": &"remove", "id": b.id, "type": b.type, "cell": b.cell, "dir": b.dir,
		"taint": b.taint, "taught": b.taught, "flipped": b.flipped, "reach": b.reach,
	}, {"cmd": "remove_at", "cell": cell}, b.id)
	_take_off_floor(b)
	return {"ok": true, "reason": "", "id": b.id}


## 기계를 폐기한다. 보관함으로 돌아오지 않고 되돌릴 수도 없다.
## 1번 트럭은 제한 시간도 보상도 없이 기다리니, 그동안 하나뿐인 기계는 못 버린다. 버리면 판이 안 끝난다.
func scrap_at(cell: Vector2i) -> Dictionary:
	var b := building_at(cell)
	var reason := _fixed_reason(b)
	if reason != "":
		return _no(reason)
	if FREE.has(b.type):
		return _no("이건 치우면 돼요")
	if truck.index == 0 and truck.state == &"loading" and b.role in [_Role.MACHINE, _Role.TESTER] and _count_of(b.type) == 1:
		return _no("하나뿐이라 지금은 못 버려요")
	_log({"cmd": "scrap_at", "cell": cell, "id": b.id})
	_clear_contents(b)
	_lift(b)
	_events.append({"type": &"scrapped", "id": b.id, "what": b.type, "cell": b.cell})
	return {"ok": true, "reason": "", "id": b.id}


## 나가는 쪽을 dir로 바꾼다. 위에 있는 물건은 그대로 남는다.
func rotate_at(cell: Vector2i, dir: int) -> Dictionary:
	var b := building_at(cell)
	var reason := _fixed_reason(b)
	if reason != "":
		return _no(reason)
	dir = posmod(dir, 4)
	if b.dir == dir:
		return _no("이미 그쪽을 보고 있어요")
	if b.role == _Role.TUNNEL:
		return _no("지하 벨트는 치우고 다시 놓으세요")
	_did({"what": &"rotate", "id": b.id, "dir": b.dir}, {"cmd": "rotate_at", "cell": cell, "dir": dir}, b.id)
	_turn(b, dir)
	return {"ok": true, "reason": "", "id": b.id}


## 판별기가 골라낸 것을 보내는 옆길을 반대쪽으로 바꾼다.
func flip_filter(cell: Vector2i) -> Dictionary:
	var b := building_at(cell)
	if b == null or b.role != _Role.FILTER:
		return _no("판별기가 아니에요")
	_did({"what": &"flip", "id": b.id}, {"cmd": "flip_filter", "cell": cell}, b.id)
	_flip(b)
	return {"ok": true, "reason": "", "id": b.id}


## 벨트나 장치 위의 물건을 손에 든다. 되돌아오는 인터폰도 집을 수 있다.
func grab(item_id: int) -> Dictionary:
	if hand != null:
		return _no("이미 들고 있어요")
	var it: Item = items.get(item_id)
	if it == null:
		return _no("집을 게 없어요")
	if _is_buried(it):
		return _no("땅속을 지나는 중이에요")
	_take_from_floor(it)
	hand = it
	_log({"cmd": "grab", "item_id": item_id})
	return {"ok": true, "reason": ""}


## 손에 든 물건을 선반 빈칸에 둔다. {ok, reason, index}
func hand_to_shelf() -> Dictionary:
	if hand == null:
		return _no("손에 든 게 없어요")
	var index := shelf.find(null)
	if index < 0:
		return _no("선반이 꽉 찼어요")
	shelf[index] = hand
	hand = null
	_log({"cmd": "hand_to_shelf"})
	return {"ok": true, "reason": "", "index": index}


## 선반의 물건을 손에 든다.
func shelf_to_hand(index: int) -> Dictionary:
	if hand != null:
		return _no("이미 들고 있어요")
	if index < 0 or index >= shelf.size() or shelf[index] == null:
		return _no("선반이 비어 있어요")
	hand = shelf[index]
	shelf[index] = null
	_log({"cmd": "shelf_to_hand", "index": index})
	return {"ok": true, "reason": ""}


## 손에 든 물건을 버린다.
func discard_hand() -> Dictionary:
	if hand == null:
		return _no("손에 든 게 없어요")
	_trashed[hand.kind] += 1
	hand = null
	_log({"cmd": "discard_hand"})
	return {"ok": true, "reason": ""}


## 손에 든 이상품을 cell의 판별기에 가르친다. {ok, reason, mask}
## 두 종류가 겹친 물건이면 아직 어느 판별기도 배우지 않은 종류를 먼저 배운다.
## 가르친 물건은 선반으로, 자리가 없으면 버린 것으로 간다.
func teach(cell: Vector2i) -> Dictionary:
	var b := building_at(cell)
	if b == null or b.role != _Role.FILTER:
		return _no("판별기가 아니에요")
	if hand == null:
		return _no("손에 든 게 없어요")
	if hand.mask == 0:
		return _no("멀쩡한 물건이에요")
	var known := _known_lessons()
	b.taught = _lesson_from(hand.mask)
	for it in b.lane:
		_route_filter(b, it)
	if b.taught & ~known:
		_show_lesson(b)
	var index := shelf.find(null)
	if index >= 0:
		shelf[index] = hand
	else:
		_trashed[hand.kind] += 1
	hand = null
	_log({"cmd": "teach", "cell": cell, "id": b.id})
	_events.append({"type": &"taught", "id": b.id, "mask": b.taught})
	return {"ok": true, "reason": "", "mask": b.taught}


## 없는 기계의 자리를 잡아 둔다. 트럭이나 뒷문에서 그 기계가 들어오는 순간 그 자리에 놓인다.
func plan(type: StringName, cell: Vector2i, dir: int, flipped := false) -> Dictionary:
	if not _ROLES.has(type) or _is_fixed(type):
		return _no("이건 못 놓아요")
	if FREE.has(type):
		return _no("이건 바로 놓을 수 있어요")
	var reason := _floor_reason(cell, _size_of(type))
	if reason != "":
		return _no(reason)
	if _plan_over(Rect2i(cell, _size_of(type))) != null:
		return _no("이미 자리를 잡아 뒀어요")
	var p := {"type": type, "cell": cell, "dir": posmod(dir, 4), "id": _next_plan_id}
	_next_plan_id += 1
	var c := {"cmd": "plan", "type": type, "cell": cell, "dir": posmod(dir, 4)}
	if flipped and type == &"filter":
		p["flipped"] = true
		c["flipped"] = true
	_add_plan(p)
	_did({"what": &"plan", "id": 0, "plan": p.id}, c)
	_fill_plans()
	return {"ok": true, "reason": ""}


## 잡아 둔 자리를 지운다. cell은 그 자리가 차지한 칸 아무 데나 된다.
func unplan(cell: Vector2i) -> Dictionary:
	var p := plan_at(cell)
	if p.is_empty():
		return _no("잡아 둔 자리가 없어요")
	_did({"what": &"unplan", "id": 0, "plans": [p]}, {"cmd": "unplan", "cell": cell})
	_drop_plan(p)
	return {"ok": true, "reason": ""}


## 그 칸에 잡아 둔 자리 {type, cell, dir, id}. 뒤집힌 판별기면 flipped도 있다. 없으면 빈 사전.
func plan_at(cell: Vector2i) -> Dictionary:
	var p: Variant = _plan_over(Rect2i(cell, Vector2i.ONE))
	return p if p != null else {}


func _plan_over(area: Rect2i) -> Variant:
	for p: Dictionary in plans:
		if area.intersects(Rect2i(p.cell, _size_of(p.type))):
			return p
	return null


func _plan_with(id: int) -> Dictionary:
	for p in plans:
		if p.id == id:
			return p
	return {}


## 지웠다 되돌리거나 옮겨도 처음 잡은 차례를 지킨다. 들어온 기계는 그 차례로 놓인다.
func _add_plan(p: Dictionary) -> void:
	plans.append(p)
	plans.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.id < b.id)
	_events.append({"type": &"planned", "what": p.type, "cell": p.cell, "dir": p.dir})


func _drop_plan(p: Dictionary) -> void:
	plans.erase(p)
	_events.append({"type": &"unplanned", "what": p.type, "cell": p.cell})


## 들어온 기계를 잡아 둔 차례대로 놓는다. 다 물든 기계는 저절로 놓지 않는다.
func _fill_plans() -> void:
	for p: Dictionary in plans.duplicate():
		var stock: Array = inventory[p.type]
		if stock.is_empty() or int(stock[0]) >= _taint_limit:
			continue
		plans.erase(p)
		var b := _new_building(p.type, p.cell, p.dir)
		_stock_take(b)
		b.flipped = p.get("flipped", false)
		b.id = _next_building_id
		_next_building_id += 1
		_put_on_floor(b)
		for r in _undo:
			if r.what == &"plan" and r.plan == p.id:  # 이제 자리 잡기를 되돌리면 놓인 기계가 보관함으로 돌아간다.
				r.what = &"place"
				r.id = b.id
			elif r.what == &"move":  # 자리일 때 옮긴 것을 되돌리면 놓인 기계가 옮기기 전 자리로 간다.
				for old: Dictionary in (r.held as Array).duplicate():
					if old.id == p.id:
						r.held.erase(old)
						r.ids.append(b.id)
						r.from.append(Vector3i(old.cell.x, old.cell.y, old.dir))


## 여러 개를 그대로 옮긴다. 눈금, 배운 것, 기계 속 재료를 지니고 간다. 벨트와 장치 위에 있던 물건은 버린 것이 된다.
## 고른 칸에 잡아 둔 자리가 있으면 같이 간다.
func move(cells: Array[Vector2i], by: Vector2i) -> Dictionary:
	var group := _group_of(cells)
	var held := _plans_in(cells)
	if _has_fixed(group):
		return _no("이건 옮길 수 없어요")
	if (group.is_empty() and held.is_empty()) or by == Vector2i.ZERO:
		return _no("옮길 게 없어요")
	var spots: Array[Vector3i] = []
	for b in group:
		spots.append(Vector3i(b.cell.x + by.x, b.cell.y + by.y, b.dir))
	for p in held:
		spots.append(Vector3i(p.cell.x + by.x, p.cell.y + by.y, p.dir))
	return _shift(group, held, spots, {"cmd": "move", "cells": cells.duplicate(), "by": by})


## 여러 개를 한 덩어리로 시계 방향 90도씩 돌린다. 지하 벨트와 잡아 둔 자리도 같이 돌고, 지니고 가는 것은 move()와 같다.
func turn(cells: Array[Vector2i], steps := 1) -> Dictionary:
	var group := _group_of(cells)
	var held := _plans_in(cells)
	if _has_fixed(group):
		return _no("이건 옮길 수 없어요")
	if (group.is_empty() and held.is_empty()) or posmod(steps, 4) == 0:
		return _no("돌릴 게 없어요")
	var clip: Array[Dictionary] = []
	for b in group:
		clip.append({"type": b.type, "cell": b.cell, "dir": b.dir, "reach": b.reach})
	for p in held:
		clip.append({"type": p.type, "cell": p.cell, "dir": p.dir, "reach": 0})
	var corner: Vector2i = clip[0].cell
	for one in clip:
		for at in _cells_at(one.cell, _size_of(one.type), one.dir, one.reach):
			corner = corner.min(at)
	for one in clip:
		one.cell -= corner
	for i in posmod(steps, 4):
		clip = turn_clip(clip)
		var extent := clip_size(clip)
		corner += Vector2i((extent.y - extent.x) / 2, (extent.x - extent.y) / 2)
	var spots: Array[Vector3i] = []
	for one in clip:
		spots.append(Vector3i(corner.x + one.cell.x, corner.y + one.cell.y, one.dir))
	return _shift(group, held, spots, {"cmd": "turn", "cells": cells.duplicate(), "steps": posmod(steps, 4)})


## 고른 칸에 있는 것들. 같은 것은 한 번만 센다.
func _group_of(cells: Array[Vector2i]) -> Array[Building]:
	var group: Array[Building] = []
	for at in cells:
		var b := building_at(at)
		if b != null and not group.has(b):
			group.append(b)
	return group


func _plans_in(cells: Array[Vector2i]) -> Array[Dictionary]:
	var held: Array[Dictionary] = []
	for at in cells if not plans.is_empty() else [] as Array[Vector2i]:
		var p := plan_at(at)
		if not p.is_empty() and not held.has(p):
			held.append(p)
	return held


func _has_fixed(group: Array[Building]) -> bool:
	return group.any(func(b: Building) -> bool: return _is_fixed(b.type))


## group과 잡아 둔 자리 held를 spots(x, y, 방향. group 다음에 held 차례)로 한꺼번에 옮긴다. 하나라도 막히면 아무것도 안 바뀐다.
func _shift(group: Array[Building], held: Array[Dictionary], spots: Array[Vector3i], c: Dictionary) -> Dictionary:
	var reason := _shift_reason(group, held, spots)
	if reason != "":
		return _no(reason)
	var r := {"what": &"move", "id": group[0].id if not group.is_empty() else 0, "ids": [], "from": [], "held": held}
	for b in group:
		r.ids.append(b.id)
		r.from.append(Vector3i(b.cell.x, b.cell.y, b.dir))
	r["plans"] = _carry(group, held, spots)
	_did(r, c)
	return {"ok": true, "reason": "", "count": group.size() + held.size()}


func _shift_reason(group: Array[Building], held: Array[Dictionary], spots: Array[Vector3i]) -> String:
	var taken := {}
	for i in spots.size():
		var is_plan := i >= group.size()
		var size := _size_of(held[i - group.size()].type) if is_plan else group[i].size
		var to := Vector2i(spots[i].x, spots[i].y)
		for at in _cells_at(to, size, spots[i].z, 0 if is_plan else group[i].reach):
			if at.x < 0 or at.y < 0 or at.x >= COLS or at.y >= ROWS:
				return "공장 밖이에요"
			var there := building_at(at)
			if taken.has(at) or (there != null and not group.has(there)):
				return "다른 게 놓여 있어요"
			if is_plan and not plan_at(at).is_empty() and not held.has(plan_at(at)):
				return "이미 자리를 잡아 뒀어요"
			taken[at] = true
	return ""


## 들어서 새 자리에 놓는다. 깔려서 없어진 자리들을 돌려준다.
func _carry(group: Array[Building], held: Array[Dictionary], spots: Array[Vector3i]) -> Array[Dictionary]:
	var covered: Array[Dictionary] = []
	for p in held:
		_drop_plan(p)
	for b in group:
		_spill(b)
		_lift(b)
	for i in group.size():
		var b := group[i]
		var by := Vector2i(spots[i].x, spots[i].y) - b.cell
		var turned := b.dir != spots[i].z
		b.cell += by
		b.dir = spots[i].z
		covered.append_array(_put_on_floor(b, false))
		if by != Vector2i.ZERO or not turned:
			_events.append({"type": &"moved", "id": b.id, "what": b.type, "cell": b.cell, "by": by})
		if turned:
			_events.append({"type": &"rotated", "id": b.id, "dir": b.dir})
	for i in held.size():
		var to := spots[group.size() + i]
		var p := held[i].duplicate()  # 옮기기 전 것은 되돌릴 때 쓴다.
		p.cell = Vector2i(to.x, to.y)
		p.dir = to.z
		_add_plan(p)
	return covered


## 위에 얹힌 물건만 버린다. 기계 속 재료와 완성품은 그대로다.
func _spill(b: Building) -> void:
	for it in b.lane:
		items.erase(it.id)
		_trashed[it.kind] += 1
	b.lane.clear()
	if b.role == _Role.TESTER:
		b.progress = 0
	_drop_reversing(b)


## 되돌아오던 인터폰이 b 위에 있으면 버린 것으로 센다.
func _drop_reversing(b: Building) -> void:
	for it: Item in _reversing.duplicate():
		if building_at(it.cell) == b:
			_reversing.erase(it)
			items.erase(it.id)
			_trashed[it.kind] += 1


# ---------------------------------------------------------------- 여러 개를 한꺼번에

## 상자 안에 조금이라도 걸친 것들의 칸. 잡아 둔 자리도 들어간다. 투입구, 출하구, 뒷문은 빠진다.
func cells_in(area: Rect2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for b: Building in buildings.values():
		if not _is_fixed(b.type):
			var mine := cells_of(b)
			if mine.any(func(at: Vector2i) -> bool: return area.has_point(at)):
				out.append_array(mine)
	for p in plans:
		if area.intersects(Rect2i(p.cell, _size_of(p.type))):
			out.append_array(_cells_at(p.cell, _size_of(p.type), 0, 0))
	return out


## 고른 칸에 있는 것과 잡아 둔 자리를 모두 치운다. 되돌리기는 하나에 한 칸이라 undo_to()로 묶는다. {ok, reason, count}
func remove_many(cells: Array[Vector2i]) -> Dictionary:
	var count := 0
	for b in _group_of(cells):
		count += int(remove_at(b.cell).ok)
	for at in cells:
		if not plan_at(at).is_empty():
			count += int(unplan(at).ok)
	if count == 0:
		return _no("치울 게 없어요")
	return {"ok": true, "reason": "", "count": count}


## 고른 칸에 있는 것과 잡아 둔 자리를 베낀다. [{type, cell(왼쪽 위에서 잰 자리), dir, reach, flipped}]
## 판별기가 배운 것과 눈금은 안 따라간다. 배운 것은 물건 하나에서 와야 한다.
func copy(cells: Array[Vector2i]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for b in _group_of(cells):
		if not _is_fixed(b.type):
			out.append({"type": b.type, "cell": b.cell, "dir": b.dir, "reach": b.reach, "flipped": b.flipped})
	for at in cells:
		var p := plan_at(at)
		if not p.is_empty() and not out.any(func(one: Dictionary) -> bool: return one.cell == p.cell):
			out.append({"type": p.type, "cell": p.cell, "dir": p.dir, "reach": 0, "flipped": p.get("flipped", false)})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.cell.y * COLS + a.cell.x < b.cell.y * COLS + b.cell.x)
	return _to_corner(out)


## 베낀 것을 시계 방향으로 90도 돌린 새 목록. 왼쪽 위가 다시 (0,0)이 된다.
static func turn_clip(clip: Array[Dictionary]) -> Array[Dictionary]:
	var high := clip_size(clip).y
	var out: Array[Dictionary] = []
	for one in clip:
		var turned := one.duplicate()
		turned.cell = Vector2i(high - one.cell.y - _size_of(one.type).y, one.cell.x)
		turned.dir = (int(one.dir) + 1) & 3
		out.append(turned)
	return out


## 베낀 것이 차지하는 가로와 세로(칸).
static func clip_size(clip: Array[Dictionary]) -> Vector2i:
	var most := Vector2i.ZERO
	for one in clip:
		for at in _cells_at(one.cell, _size_of(one.type), one.dir, one.get("reach", 0)):
			most = most.max(at + Vector2i.ONE)
	return most


static func _to_corner(clip: Array[Dictionary]) -> Array[Dictionary]:
	var least := Vector2i(COLS, ROWS)
	for one in clip:
		for at in _cells_at(one.cell, _size_of(one.type), one.dir, one.get("reach", 0)):
			least = least.min(at)
	for one in clip:
		one.cell -= least
	return clip


## 베낀 것의 왼쪽 위를 cell에 대고 붙이면 어떻게 되는지. {ok, reason, ghosts, short}
## ghosts는 [{type, cell, dir, reach, ok}]라 미리보기에 그대로 넘긴다. short는 모자란 기계 {종류: 수}이고 그만큼은 자리만 잡는다.
## 똑같은 것이 이미 놓인 칸은 넘어간다. 한 곳이라도 막히면 아무것도 안 붙인다.
func check_paste(clip: Array[Dictionary], cell: Vector2i) -> Dictionary:
	var ghosts: Array[Dictionary] = []
	var need := {}
	var reason := ""
	var fresh := 0
	for one in clip:
		var g := {"type": one.type, "cell": one.cell + cell, "dir": one.dir, "reach": one.get("reach", 0), "ok": true}
		if not _is_there(g):
			var why := _spot_reason(one.type, g.cell, g.dir, g.reach)
			if why == "" and not FREE.has(one.type) and _plan_over(Rect2i(g.cell, _size_of(one.type))) != null:
				why = "이미 자리를 잡아 뒀어요"
			g.ok = why == ""
			if reason == "" or why == "공장 밖이에요":
				reason = why
			fresh += 1
			if not FREE.has(one.type):
				need[one.type] = need.get(one.type, 0) + 1
		ghosts.append(g)
	if fresh == 0:
		reason = "붙여 넣을 게 없어요" if clip.is_empty() else "이미 똑같이 놓여 있어요"
	var short := {}
	for type: StringName in need:
		var lack: int = need[type] - (inventory[type] as Array).size()
		if lack > 0:
			short[type] = lack
	return {"ok": reason == "", "reason": reason, "ghosts": ghosts, "short": short}


## 붙인다. 기계는 보관함에 있는 만큼 놓고 모자란 것은 자리만 잡는다. 기록에는 place, flip_filter, plan이 하나씩 남는다.
## {ok, reason, placed, planned, short}. 모자랐으면 ok여도 reason에 알릴 말이 있다.
func paste(clip: Array[Dictionary], cell: Vector2i) -> Dictionary:
	var can := check_paste(clip, cell)
	if not can.ok:
		return {"ok": false, "reason": can.reason, "placed": 0, "planned": 0, "short": can.short}
	var placed := 0
	var planned := 0
	for i in clip.size():
		var g: Dictionary = can.ghosts[i]
		if _is_there(g):
			continue
		var flipped: bool = clip[i].get("flipped", false) and g.type == &"filter"
		var stocked: bool = FREE.has(g.type) or not (inventory[g.type] as Array).is_empty()
		if stocked and place(g.type, g.cell, g.dir, g.reach).ok:
			placed += 1
			if flipped:
				flip_filter(g.cell)
		elif plan(g.type, g.cell, g.dir, flipped).ok:
			planned += 1
	return {"ok": placed + planned > 0, "reason": short_words(can.short), "placed": placed, "planned": planned, "short": can.short}


## "조립기 2대가 모자라요. 자리만 잡아 둘게요". 모자란 것이 없으면 "".
static func short_words(short: Dictionary) -> String:
	if short.is_empty():
		return ""
	var parts: Array[String] = []
	for type: StringName in short:
		parts.append("%s %d대" % [TYPE_NAMES[type], short[type]])
	return "%s가 모자라요. 자리만 잡아 둘게요" % ", ".join(parts)


## 그 자리에 똑같은 것이 이미 놓였거나 잡혀 있는지.
func _is_there(g: Dictionary) -> bool:
	var b := building_at(g.cell)
	if b != null:
		return b.type == g.type and b.cell == g.cell and b.dir == g.dir and b.reach == g.reach
	var p := plan_at(g.cell)
	return not p.is_empty() and p.type == g.type and p.cell == g.cell and p.dir == g.dir


## 고르는 보상을 받는다. 고를 수 있는 종류는 choice_types().
func choose_reward(type: StringName) -> Dictionary:
	if not pending_choice:
		return _no("지금은 고를 보상이 없어요")
	if not choice_types().has(type):
		return _no("이건 못 골라요")
	_choices_left -= 1
	pending_choice = _choices_left > 0
	_stock_add(type, 0, 0)
	_log({"cmd": "choose_reward", "type": type})
	_fill_plans()
	_events.append({"type": &"reward", "items": [type]})
	return {"ok": true, "reason": ""}


# ---------------------------------------------------------------- 야근

## 정상 납품으로 끝난 밤인지. 그때만 야근을 이어서 할 수 있다.
func can_overtime() -> bool:
	return _ending == &"clean" and not is_overtime() and _balance.has("overtime")


## 야근 중이거나 야근이 끝난 판인지.
func is_overtime() -> bool:
	return _shift_from > 0


## 야근을 시작한다. 공장은 그대로 두고 트럭이 이어서 온다. 이상한 집과 빈집은 여기서부터 새로 센다.
## 구석에 물든 조립기가 하나 놓여 있다. 그 앞에 한 일은 되돌릴 수 없다(그 자리에 다른 것이 놓였을 수 있다).
func start_overtime() -> Dictionary:
	if not can_overtime():
		return _no("정상 납품으로 끝낸 밤에만 할 수 있어요")
	var over: Dictionary = _balance["overtime"]
	_ending = &""
	_shift_from = _house_base
	_undo.clear()
	_redo.clear()
	truck.state = &"away"
	truck.ticks_to_next = int(over["first_gap"])
	_log({"cmd": "start_overtime"})
	_events.append({"type": &"overtime_started", "index": int(truck.index) + 1, "quota": truck_spec(int(truck.index) + 1).quota,
		"machine": _leave_in_corner(StringName(over["machine"]))})
	_give_reward(over["start"])
	return {"ok": true, "reason": "", "undo": 0}


## 물든 기계를 오른쪽 위 구석부터 빈자리를 찾아 놓고 그 번호를 돌려준다. 나오는 칸도 비어 있어서, 잇기 전에는 아무 데도 안 간다.
## 자리가 없거나 이상 현상을 끈 판이면 보관함에 넣고 0. 끈 판에서는 멀쩡한 기계다.
func _leave_in_corner(type: StringName) -> int:
	for y in ROWS - 1:
		for x in range(COLS - 2, -1, -1) if _anomalies_on else []:
			var b := _new_building(type, Vector2i(x, y), 1)
			var out := out_cell(b)
			if _floor_reason(b.cell, b.size) == "" and _plan_over(Rect2i(b.cell, b.size)) == null and out.y < ROWS and building_at(out) == null and plan_at(out).is_empty():
				b.taint = _taint_limit
				b.id = _next_building_id
				_next_building_id += 1
				_put_on_floor(b, false)  # 사람이 놓은 것이 아니라 놓았다고 알리지 않는다.
				return b.id
	_stock_add(type, _taint_limit if _anomalies_on else 0, 0)
	return 0


## 첫 밤의 트럭 수. 이 번호(0부터)부터 야근 트럭이다.
func night_trucks() -> int:
	return (_balance["trucks"] as Array).size()


## 트럭 index가 실어 갈 대수와 시간. {quota, limit(-1은 제한 없음), gap(떠나고 다음 트럭까지)}. 야근 트럭은 끝없이 조금씩 는다.
func truck_spec(index: int) -> Dictionary:
	var past := index - night_trucks()
	var spec: Dictionary = _balance["trucks"][index] if past < 0 else _balance["overtime"]
	return {"quota": int(spec["quota"]) + (int(spec["step"]) * past if past >= 0 else 0), "limit": int(spec["limit"]),
		"gap": int(spec.get("gap", _balance["truck_gap"]))}


## 트럭 index가 떠나면 받는 것. {items, choices}
func reward_spec(index: int) -> Dictionary:
	return _balance["rewards"][index] if index < night_trucks() else _balance["overtime"]["reward"]


# ---------------------------------------------------------------- 되돌리기와 다시 하기

## 마지막 놓기, 치우기, 돌리기, 뒤집기, 옮기기, 자리 잡기와 지우기를 되돌린다. 떨어진 물건은 돌아오지 않는다. {ok, reason, undone}
func undo() -> Dictionary:
	var stuck: Array[Dictionary] = []
	while not _undo.is_empty():
		var r: Dictionary = _undo.pop_back()
		if _undo_one(r):
			_undone(r)
			return {"ok": true, "reason": "", "undone": r.what}
		stuck.push_front(r)
	_undo = stuck  # 실패는 명령 기록에 안 남는다. 버리면 다시 틀 때 결과가 달라진다.
	return _no("되돌릴 게 없어요")


## 되돌릴 수 있는 기록의 수. 손놀림 하나를 시작하기 전에 적어 두었다가 undo_to()에 넘긴다.
func undo_depth() -> int:
	return _undo.size()


## 기록이 depth개만 남을 때까지 되돌린다. 끌어 놓은 벨트 한 줄처럼 여러 명령을 한 번에 되돌릴 때 쓴다. {ok, reason, count}
## 마지막에 되돌리지 못한 기록이 있으면 그것은 남아서 depth보다 많을 수 있다.
func undo_to(depth: int) -> Dictionary:
	var count := 0
	var stuck: Array[Dictionary] = []
	while _undo.size() > maxi(depth, 0):
		var r: Dictionary = _undo.pop_back()
		if _undo_one(r):
			_undone(r)
			count += 1
			stuck.clear()
		else:
			stuck.push_front(r)
	_undo.append_array(stuck)
	if count == 0:
		return _no("되돌릴 게 없어요")
	return {"ok": true, "reason": "", "count": count}


## 되돌린 것을 하나 다시 한다. 그 사이 막힌 것은 건너뛴다. 명령 기록에는 처음 했을 때와 같은 명령으로 남는다. {ok, reason, redone}
## 되돌린 뒤에 놓거나 치우면 다시 할 것이 지워진다.
func redo() -> Dictionary:
	while not _redo.is_empty():
		var c: Dictionary = _redo.pop_back()
		_redoing = true
		var done := run_command(c)
		_redoing = false
		if done.ok:
			return {"ok": true, "reason": "", "redone": c.cmd}
	return _no("다시 실행할 게 없어요")


## 다시 할 것의 수. undo_to()로 여러 개를 되돌리기 전에 적어 두었다가 redo_to()에 넘기면 그만큼 다시 한다.
func redo_depth() -> int:
	return _redo.size()


## 다시 할 것이 depth개만 남을 때까지 다시 한다. {ok, reason, count}
func redo_to(depth: int) -> Dictionary:
	var count := 0
	while _redo.size() > maxi(depth, 0):
		count += int(redo().ok)
	if count == 0:
		return _no("다시 실행할 게 없어요")
	return {"ok": true, "reason": "", "count": count}


## 되돌릴 수 있는 일을 하나 적는다. r은 되돌릴 때 볼 것, c는 다시 할 때 넣을 명령이다.
func _did(r: Dictionary, c: Dictionary, id := 0) -> void:
	r["cmd"] = c
	_undo.append(r)
	if not _redoing:
		_redo.clear()
	var line := c.duplicate()
	if id > 0:
		line["id"] = id
	_log(line)


func _undone(r: Dictionary) -> void:
	_redo.append(r.cmd)
	_log({"cmd": "undo"})


## 기록이나 시나리오의 명령 하나를 실행한다. cell은 Vector2i와 [x, y] 둘 다 된다.
func run_command(c: Dictionary) -> Dictionary:
	var cell := _to_cell(c.get("cell", NOWHERE))
	match String(c.get("cmd", "")):
		"place":
			return place(StringName(c["type"]), cell, int(c["dir"]), int(c.get("reach", 0)))
		"plan":
			return plan(StringName(c["type"]), cell, int(c["dir"]), c.get("flipped", false))
		"move", "turn":
			var cells: Array[Vector2i] = []
			for at: Variant in c["cells"]:
				cells.append(_to_cell(at))
			return move(cells, _to_cell(c["by"])) if String(c["cmd"]) == "move" else turn(cells, int(c["steps"]))
		"unplan":
			return unplan(cell)
		"remove_at":
			return remove_at(cell)
		"scrap_at":
			return scrap_at(cell)
		"rotate_at":
			return rotate_at(cell, int(c["dir"]))
		"flip_filter":
			return flip_filter(cell)
		"grab":
			return grab(int(c["item_id"]))
		"hand_to_shelf":
			return hand_to_shelf()
		"shelf_to_hand":
			return shelf_to_hand(int(c["index"]))
		"discard_hand":
			return discard_hand()
		"teach":
			return teach(cell)
		"choose_reward":
			return choose_reward(StringName(c["type"]))
		"start_overtime":
			return start_overtime()
		"undo":
			return undo()
		"redo":
			return redo()
	return _no("모르는 명령이에요")


# ---------------------------------------------------------------- 저장

## 저장하는 것의 모양이 바뀌면 올린다. 다른 번호의 저장은 안 읽는다.
const SAVE_VERSION := 3
const SAVE_ITEM: Array[StringName] = [&"id", &"kind", &"mask", &"cell", &"pos", &"from_dir", &"to_dir", &"reversing", &"tested",
	&"calm", &"in_side", &"travel", &"trail", &"stamp"]
const SAVE_BUILDING: Array[StringName] = [&"taint", &"progress", &"duration", &"taught", &"flipped", &"last_in", &"last_out"]
const SAVE_BAG: Array[StringName] = [&"early", &"started", &"count", &"slot", &"state"]
const SAVE_PLAIN: Array[StringName] = [&"tick", &"inventory", &"stored_filters", &"truck", &"houses", &"pending_choice", &"back", &"plans",
	&"records", &"command_log", &"_undo", &"_redo", &"_next_plan_id", &"_next_building_id", &"_next_item_id", &"_choices_left", &"_house_base", &"_voice_count", &"_ending",
	&"_created", &"_conjured", &"_used", &"_trashed", &"_swallowed", &"_shipped", &"_uncounted", &"_given", &"_seen_odd", &"_lessons", &"_lesson_next", &"_shift_from"]
## 나중에 더한 것. 앞 판의 저장에는 없으니 없으면 처음 값으로 둔다. 새로 더한 이상 묶음도 그렇다.
const SAVE_LATER: Array[StringName] = [&"_lessons", &"_lesson_next", &"_shift_from"]
## 숫자를 고치기 앞 판의 지문. 그때의 저장도 이어 한다. 숫자를 또 고치면 고치기 앞의 것을 여기 더한다. 둘씩 차례로 "해 봤어요", "처음이에요"
const OLD_MARKS: Array[String] = ["df92a4cb4ccf4e737c65395c2f73e661", "a8abea5138a3db611181542c87c197d0",
	"93b07fba02b7f85eb35f3440fdf988b5", "1dd2dbf08e3195bdb4ec305e2cef4a8c"]  # 뒤의 둘은 야근을 더하기 앞


## 지금 상태 전부. 객체가 없어서 var_to_bytes()에 그대로 넣을 수 있다. balance는 안 담고 지문만 적는다.
func to_dict() -> Dictionary:
	var out := {"version": SAVE_VERSION, "mark": balance_mark(), "plain": {}, "bags": {}, "items": [], "buildings": [], "reversing": [], "shelf": [], "hand": _pack(hand, SAVE_ITEM)}
	for key in SAVE_PLAIN:
		var value: Variant = get(key)
		out.plain[key] = value.duplicate(true) if value is Array or value is Dictionary else value
	for kind: int in _bags:
		out.bags[kind] = _pack(_bags[kind], SAVE_BAG)
	for it: Item in items.values():
		out.items.append(_pack(it, SAVE_ITEM))
	for it in _reversing:
		out.reversing.append(it.id)
	for it: Item in shelf:
		out.shelf.append(_pack(it, SAVE_ITEM))
	for b: Building in buildings.values():
		var d := _pack(b, SAVE_BUILDING)
		d.merge({"id": b.id, "type": b.type, "cell": b.cell, "dir": b.dir, "reach": b.reach, "in_buf": b.in_buf.duplicate(true), "in_ids": b.in_ids.duplicate(true),
			"out_item": _pack(b.out_item, SAVE_ITEM), "lane": b.lane.map(func(it: Item) -> int: return it.id)})
		out.buildings.append(d)
	return out


## 이 판이 쓰는 숫자의 지문. "처음이에요"와 "해 봤어요"도 서로 다르다.
func balance_mark() -> String:
	return JSON.stringify(_balance, "", true).md5_text()


## 이 저장을 이어 할 수 없는 까닭. 괜찮으면 "".
func save_problem(d: Dictionary) -> String:
	if d.get("version") != SAVE_VERSION or (d.get("mark") != balance_mark() and not OLD_MARKS.has(d.get("mark"))):
		return "버전이 달라서 이 판은 이어할 수 없어요"
	var same := d.has_all(["plain", "bags", "items", "buildings", "reversing", "shelf", "hand"])
	same = same and d.plain is Dictionary and d.bags is Dictionary and _bags.has_all(d.bags.keys())
	same = same and _bags.keys().all(func(slot: int) -> bool: return d.bags.has(slot) or slot >= _KIND_COUNT)
	same = same and d.shelf is Array and d.shelf.size() == shelf.size()
	for key: StringName in SAVE_PLAIN if same else []:
		if d.plain.has(key):
			same = same and (typeof(d.plain[key]) == typeof(get(key)) or key == &"_ending")
		else:
			same = same and SAVE_LATER.has(key)
	return "" if same else "저장 파일을 읽을 수 없어요"


## to_dict()의 값으로 되돌린다. 같은 balance로 새로 만든 FactorySim에서 부른다.
## 판 번호나 숫자가 다르거나 깨진 저장이면 아무것도 안 바꾸고 false. 까닭은 save_problem()이 말한다.
func from_dict(d: Dictionary) -> bool:
	if save_problem(d) != "":
		return false
	for key in SAVE_PLAIN:
		if not d.plain.has(key):
			continue
		var value: Variant = d.plain[key]
		if value is Array:
			(get(key) as Array).assign((value as Array).duplicate(true))
		else:
			set(key, value.duplicate(true) if value is Dictionary else value)
	for kind: int in d.bags:
		_unpack(_bags[kind], d.bags[kind])
	for slot: int in _bags:  # 앞 판에서 이미 지나간 트럭의 묶음은 지금부터 시작한다.
		if not d.bags.has(slot) and int(truck.index) >= (_bags[slot] as Bag).from_truck:
			(_bags[slot] as Bag).start()
	items.clear()
	for one: Dictionary in d.items:
		items[one.id] = _unpack(Item.new(), one)
	_reversing.clear()
	for id: int in d.reversing:
		_reversing.append(items[id])
	for i in shelf.size():
		shelf[i] = _unpack(Item.new(), d.shelf[i])
	hand = _unpack(Item.new(), d.hand)
	buildings.clear()
	_grid.fill(null)
	for one: Dictionary in d.buildings:
		var b := _new_building(one.type, one.cell, one.dir)
		b.reach = one.reach
		b.id = one.id
		buildings[b.id] = b
		for at in cells_of(b):
			_grid[at.y * COLS + at.x] = b
		for key in SAVE_BUILDING:
			b.set(key, one[key])
		for kind: int in one.in_buf:
			var stock: Array[int] = []
			stock.assign(one.in_buf[kind])
			b.in_buf[kind] = stock
			var ids: Array[int] = []
			ids.assign(one.in_ids.get(kind, []))
			b.in_ids[kind] = ids
		b.out_item = _unpack(Item.new(), one.out_item)
		for id: int in one.lane:
			b.lane.append(items[id])
	_order_dirty = true
	_events.clear()
	return true


func _pack(from: Object, keys: Array[StringName]) -> Dictionary:
	var out := {}
	if from != null:
		for key in keys:
			var value: Variant = from.get(key)
			out[key] = value.duplicate() if value is Array else value
	return out


func _unpack(to: Object, d: Dictionary) -> Object:
	if d.is_empty():
		return null
	for key: StringName in d:
		if d[key] is Array:
			(to.get(key) as Array).assign(d[key])
		else:
			to.set(key, d[key])
	return to


# ---------------------------------------------------------------- 묻기

## 그 칸에 있는 것. 2×2 기계는 네 칸 어디를 물어도 나온다. 없거나 바닥 밖이면 null.
func building_at(cell: Vector2i) -> Building:
	if cell.x < 0 or cell.y < 0 or cell.x >= COLS or cell.y >= ROWS:
		return null
	return _grid[cell.y * COLS + cell.x]


## 판이 시작할 때 놓여 있던 것(투입구, 출하구, 뒷문, 사출기). 번호도 그때 것이다. 이어 한 판에서도 결말이 처음부터 다시 지을 수 있다.
func first_buildings() -> Array[Building]:
	var out: Array[Building] = []
	out.assign(new(_balance, 1, false).buildings.values())
	return out


## 만든 것이나 지나간 것이 나가는 칸. 바닥 밖일 수도 있다.
func out_cell(b: Building) -> Vector2i:
	return _exit_edge(b) + DIRS[b.dir]


## 판별기가 골라낸 것을 보내는 방향.
func filter_side_dir(b: Building) -> int:
	return (b.dir + (3 if b.flipped else 1)) & 3


## 물건의 바닥 위치. 한 칸이 10이고 칸 (x,y)의 중심이 (x*10+5, y*10+5)다.
func item_point(it: Item) -> Vector2i:
	var center := it.cell * UNITS + Vector2i(GAP, GAP)
	if it.pos < GAP:
		return center + DIRS[it.from_dir] * (GAP - it.pos)
	return center + DIRS[it.to_dir] * (it.pos - GAP)


## 고르는 보상의 종류 목록.
func choice_types() -> Array[StringName]:
	var out: Array[StringName] = []
	for key: String in _balance["choice_types"]:
		out.append(StringName(key))
	return out


## 이상 현상을 켠 판인지.
func anomalies_on() -> bool:
	return _anomalies_on


## 지금까지 바닥에 한 번이라도 나온 이상 종류(TALK, NOSHADOW, REVERSE를 더한 값).
func seen_odd() -> int:
	return _seen_odd


## 이번 근무(첫 밤이나 야근)에 나온 이상한 집이 몇 집인지.
func weird_houses() -> int:
	return _count_houses(HOUSE_WEIRD)


## 이번 근무에 못 채운 빈집이 몇 집인지.
func empty_houses() -> int:
	return _count_houses(HOUSE_EMPTY)


## 이번 근무에 온 트럭이 실었거나 비워 둔 채 떠난 집이 모두 몇 집인지.
func filled_houses() -> int:
	return houses.size() - _shift_from - _count_houses(HOUSE_NONE)


## 이번 근무의 첫 집 번호. 첫 밤은 0
func shift_start() -> int:
	return _shift_from


func _count_houses(state: int) -> int:
	return houses.slice(_shift_from).count(state) if is_overtime() else houses.count(state)


## 이상한 집이 이만큼이면 물든 납품이다. 야근은 여기서 끝난다.
func weird_limit() -> int:
	return int(_balance["tainted_ending_houses"])


## 빈집이 이만큼이면 모자란 납품이다. 야근은 여기서 끝난다.
func empty_limit() -> int:
	return int(_balance["short_ending_houses"])


## 빈집이 기준을 넘었는지. 이상한 집까지 기준을 넘었으면 물든 납품이 먼저다.
func falls_short() -> bool:
	return empty_houses() >= empty_limit() and not _is_overrun()


func _is_overrun() -> bool:
	return _anomalies_on and weird_houses() >= weird_limit()


## 왜 멈췄는지. {state: &"run"|&"wait"|&"blocked"|&"idle", reason}. reason은 화면에 그대로 띄울 한 줄이고 없으면 "".
func status(b: Building) -> Dictionary:
	match b.role:
		_Role.MACHINE:
			if b.out_item != null:
				return _stuck_status(b.out_item, _exit_edge(b), b.dir)
			if b.taint >= _taint_limit:
				return _state(&"run", "물들어서 재료 없이 돌아가요")
			var missing: Array[String] = []
			for kind: int in b.need:
				if _stock_of(b, kind) < b.need[kind]:
					missing.append(KIND_NAMES[kind])
			if missing.is_empty():
				return _state(&"run")
			return _state(&"wait", "%s 안 와요" % _subject(missing))
		_Role.SOURCE:
			if b.out_item == null:
				return _state(&"run")
			if building_at(out_cell(b)) == null:
				return _state(&"idle", "벨트를 이으세요")
			return _stuck_status(b.out_item, _exit_edge(b), b.dir)
		_Role.GATE:
			if truck.state == &"loading":
				return _state(&"run")
			return _state(&"idle" if truck.state == &"done" else &"wait",
				"" if truck.state == &"done" else "다음 트럭을 기다려요")
		_Role.TRASH:
			return _state(&"idle")
		_Role.BACK:
			return _state(&"idle", "" if back.open else "뒷문이 아직 잠겨 있어요")
	if b.lane.is_empty():
		if b.role == _Role.FILTER and b.taught == 0:
			return _state(&"idle", "아직 등록한 게 없어요")
		return _state(&"idle")
	var head := b.lane[0]
	if b.role == _Role.SPLITTER and head.pos == _CENTER:
		return _state(&"blocked", "보낼 곳이 없어요")
	if b.role in [_Role.BELT, _Role.TUNNEL] and head.pos >= _last_of(b) - GAP and _is_facing(b):
		return _stuck_status(head, _exit_edge(b), head.to_dir)
	if head.pos < _last_of(b) or (b.role == _Role.TESTER and b.progress < b.duration):
		return _state(&"run")
	return _stuck_status(head, _exit_edge(b), head.to_dir)


## 재료와 제품이 어디로 갔는지. 배열은 Kind 순서로 5칸이다.
## 종류마다 created = used + shipped + uncounted + trashed + swallowed + floor + held + hand 여야 ok.
func ledger() -> Dictionary:
	var problems: Array[String] = []
	var on_floor := _zeros()
	var held := _zeros()
	var in_hand := _zeros()
	for it: Item in items.values():
		on_floor[it.kind] += 1
	var laned := _reversing.size()
	for b: Building in buildings.values():
		laned += b.lane.size()
		if b.out_item != null:
			held[b.out_item.kind] += 1
		for kind: int in b.in_buf:
			held[kind] += (b.in_buf[kind] as Array).size()
	if laned != items.size():
		problems.append("벨트 위 %d개, 목록 %d개" % [laned, items.size()])
	if hand != null:
		in_hand[hand.kind] += 1
	for it: Item in shelf:
		if it != null:
			in_hand[it.kind] += 1
	for kind in _KIND_COUNT:
		var gone := _used[kind] + _shipped[kind] + _uncounted[kind] + _trashed[kind] + _swallowed[kind] + _given[kind]
		var here := on_floor[kind] + held[kind] + in_hand[kind]
		if _created[kind] != gone + here:
			problems.append("%s: 나온 것 %d, 간 곳 %d" % [KIND_NAMES[kind], _created[kind], gone + here])
	for spec: Dictionary in _machine_specs.values():
		var honest: int = _created[spec.makes] - _conjured[spec.makes]
		for kind: int in spec.need:
			if _used[kind] != honest * int(spec.need[kind]):
				problems.append("%s: 쓴 것 %d, 만든 %s %d" % [KIND_NAMES[kind], _used[kind], KIND_NAMES[spec.makes], honest])
	var lit := houses.count(HOUSE_OK) + houses.count(HOUSE_WEIRD)
	if lit != _shipped[Kind.PHONE]:
		problems.append("실은 인터폰 %d, 채운 집 %d" % [_shipped[Kind.PHONE], lit])
	return {
		"ok": problems.is_empty(), "problems": problems,
		"created": _created.duplicate(),       # 투입구에서 나왔거나 기계가 만든 것
		"conjured": _conjured.duplicate(),     # 그중 물든 기계가 재료 없이 만든 것
		"used": _used.duplicate(),             # 만드는 데 쓴 것
		"shipped": _shipped.duplicate(),       # 대수에 잡힌 출하
		"uncounted": _uncounted.duplicate(),   # 실렸지만 대수에 안 잡힌 것(그림자 없음)
		"trashed": _trashed.duplicate(),       # 버린 것
		"given": _given.duplicate(),           # 뒷문으로 보낸 것
		"swallowed": _swallowed.duplicate(),   # 조립기가 되삼킨 것
		"floor": on_floor, "held": held, "hand": in_hand,  # 벨트 위, 기계 안, 손과 선반
	}


## 끝나기 전에는 &"", 끝나면 &"clean"(정상), &"tainted"(이상한 집이 많음), &"short"(빈집이 많음) 가운데 하나.
## 야근을 시작하면 다시 &""이고, 끝나면 &"over_tainted"나 &"over_short"다.
func ending() -> StringName:
	return _ending


# ---------------------------------------------------------------- 벨트와 장치

func _step_belt(b: Building) -> void:
	var lane := b.lane
	var head := lane[0]
	var last := (b.reach + 1) * UNITS - 1
	if head.pos >= last:
		if _is_shut(b):
			if lane[-1].pos == last - GAP * (lane.size() - 1):
				return  # 앞도 막히고 뒤도 빈틈없이 붙어 있어서 움직일 것이 없다.
		elif _push(_exit_edge(b), head, b.dir):
			lane.remove_at(0)
	# 두 줄이 마주 보면 서쪽과 북쪽으로 가던 줄이 칸 가운데에서 멈춘다. 둘 다 끝까지 가면 물건이 겹친다.
	var limit := last - GAP if head.pos == last - GAP and b.dir >= 2 and _is_facing(b) else last
	var turned: Item = null
	for it in lane:
		if it.pos < limit and it.stamp != tick:
			it.pos += 1
			if it.mask & REVERSE and _walked(it):
				turned = it
		limit = it.pos - GAP
	if turned != null:
		lane.erase(turned)
		_turn_back(turned)


## 앞에 아무것도 없거나 앞 벨트의 들머리가 찼는지. 넘길 수 있는지 다 따져 보기 전에 먼저 거른다.
func _is_shut(b: Building) -> bool:
	if b.ahead < 0:
		return true
	var t := _grid[b.ahead]
	if t == null:
		return true
	return (t.role == _Role.BELT or t.role == _Role.TUNNEL) and not t.lane.is_empty() and t.lane[-1].pos < GAP


## 이 위에서 물건이 갈 수 있는 끝. 지하 벨트는 입구부터 출구까지가 한 칸처럼 길다.
func _last_of(b: Building) -> int:
	return (b.reach + 1) * UNITS - 1


## 바로 앞 벨트가 이쪽으로 흐르는지. 서로 못 넘기고 맞서 있다.
func _is_facing(b: Building) -> bool:
	var to := out_cell(b)
	var t := building_at(to)
	return t != null and t.role in [_Role.BELT, _Role.TUNNEL] and t.dir == (b.dir + 2) & 3 and _exit_edge(t) == to


## 분배기: 가운데까지 온 물건을 받을 수 있는 이웃에게 돌아가며 보낸다.
func _step_splitter(b: Building) -> void:
	var it := b.lane[0]
	if it.stamp == tick:
		return
	if it.pos == _CENTER:
		var d := _pick_way(b, it)
		if d < 0:
			return
		it.to_dir = d
	elif it.pos >= _LAST:
		var t := building_at(b.cell + DIRS[it.to_dir])
		if _push(b.cell, it, it.to_dir):
			b.last_out = it.to_dir
			b.lane.clear()
		elif t == null or _is_mouth(t, b.cell, it.to_dir) or not _accepts(t, it, (it.to_dir + 2) & 3):
			if _pick_way(b, it) >= 0:  # 가던 길이 막혔고 다른 길이 비었다. 되돌아 나온다.
				it.from_dir = it.to_dir
				it.pos = 0
		return
	it.pos += 1
	if it.mask & REVERSE and _walked(it):
		b.lane.clear()
		_turn_back(it)


## 물든 기계는 재료를 받아 버리기만 하니, 다른 데가 다 찼을 때만 고른다.
func _pick_way(b: Building, it: Item) -> int:
	var spare := -1
	for k in range(1, 5):
		var d := (b.last_out + k) & 3
		if d == it.in_side:
			continue
		var t := building_at(b.cell + DIRS[d])
		if t == null or _is_mouth(t, b.cell, d) or not _accepts(t, it, (d + 2) & 3):
			continue
		if t.taint < _taint_limit:
			return d
		if spare < 0:
			spare = d
	return spare


func _step_filter(b: Building) -> void:
	var it := b.lane[0]
	if it.stamp == tick:
		return
	if it.pos >= _LAST:
		if _push(b.cell, it, it.to_dir):
			b.lane.clear()
		return
	it.pos += 1
	if it.mask & REVERSE and _walked(it):
		b.lane.clear()
		_turn_back(it)


## 시험대: 들어온 뒤 duration 틱이 지나면 나간다. 가운데에 멈춰 있는 동안이 시험이다.
func _step_tester(b: Building) -> void:
	var it := b.lane[0]
	if it.stamp == tick:
		return
	if b.progress < b.duration:
		b.progress += 1
		var pos := mini(b.progress, maxi(GAP, b.progress - (b.duration - UNITS)))
		pos = mini(pos, _LAST)
		if pos > it.pos:
			it.pos = pos
			if it.mask & REVERSE and _walked(it):
				b.lane.clear()
				b.progress = 0
				_turn_back(it)
				return
		if b.progress == GAP and not it.tested:
			it.tested = true
			_events.append({"type": &"tested", "item_id": it.id, "mask": it.mask, "said": _says(it)})
	if b.progress >= b.duration and _push(b.cell, it, it.to_dir):
		b.lane.clear()
		b.progress = 0


func _says(it: Item) -> bool:
	if it.mask & TALK:
		return true
	if truck.index == 0:
		return true
	_voice_count += 1
	return _voice_count % _voice_every == 1 % _voice_every


## 판별기 위의 물건이 나갈 쪽을 정한다.
func _route_filter(b: Building, it: Item) -> void:
	if it.mask & b.taught:
		it.to_dir = filter_side_dir(b)
		it.calm = true
	else:
		it.to_dir = b.dir


## from에서 d 쪽으로 가면 t의 나오는 구멍인지. 기계는 나오는 한 칸만, 지하 벨트는 출구 칸 전체가 막혀 있다.
func _is_mouth(t: Building, from: Vector2i, d: int) -> bool:
	if t.reach > 0:
		return t.cell != from + DIRS[d]
	return t.role == _Role.MACHINE and out_cell(t) == from


## from 칸에 있는 물건을 d 쪽 이웃에게 넘긴다. 넘어갔으면 true.
func _push(from: Vector2i, it: Item, d: int) -> bool:
	var t := building_at(from + DIRS[d])
	if t == null:
		return false
	if _is_mouth(t, from, d):
		return false
	var side := (d + 2) & 3
	if not _accepts(t, it, side) or _must_yield(t, side):
		return false
	_deliver(t, it, side)
	return true


func _push_out(b: Building) -> void:
	if _push(_exit_edge(b), b.out_item, b.dir):
		b.out_item = null


func _accepts(t: Building, it: Item, side: int) -> bool:
	return _takes(t, it, side) and _has_room(t, it)


## 자리는 빼고, 이 종류를 이 변으로 받는 곳인지.
func _takes(t: Building, it: Item, side: int) -> bool:
	match t.role:
		_Role.SPLITTER, _Role.TRASH:
			return true
		_Role.BELT, _Role.TUNNEL:
			return side != t.dir
		_Role.BACK:
			return back.open and it.mask != 0
		_Role.FILTER:
			return side != t.dir and side != filter_side_dir(t)
		_Role.TESTER:
			return it.kind == Kind.PHONE and side != t.dir
		_Role.MACHINE:
			return t.need.has(it.kind)
		_Role.GATE:
			return it.kind == Kind.PHONE and it.tested and truck.state == &"loading" and truck.loaded < truck.quota
	return false


func _has_room(t: Building, it: Item) -> bool:
	match t.role:
		_Role.BELT, _Role.TUNNEL:
			return t.lane.is_empty() or t.lane[-1].pos >= GAP
		_Role.SPLITTER, _Role.FILTER, _Role.TESTER:
			return t.lane.is_empty()
		_Role.MACHINE:
			return t.taint >= _taint_limit or _stock_of(t, it.kind) < int(t.need[it.kind]) * _buffer_batches
	return true


## 여러 줄이 한 칸으로 모일 때 번갈아 들어가게 한다. 지난번에 넣은 변의 다음 변부터 차례다.
func _must_yield(t: Building, side: int) -> bool:
	if t.role in [_Role.MACHINE, _Role.TRASH, _Role.GATE, _Role.BACK]:
		return false
	for k in range(1, 5):
		var s := (t.last_in + k) & 3
		if s == side:
			return false
		var n := building_at(t.cell + DIRS[s])
		if n != null and _waits_for(n, t, s):
			return true
	return false


func _waits_for(n: Building, t: Building, side: int) -> bool:
	var it: Item = null
	var target := NOWHERE
	if n.role == _Role.MACHINE or n.role == _Role.SOURCE:
		it = n.out_item
		target = out_cell(n)
	elif not n.lane.is_empty() and n.lane[0].pos >= _last_of(n):
		it = n.lane[0]
		target = _exit_edge(n) + DIRS[it.to_dir]
	return it != null and target == t.cell and _takes(t, it, side)


func _deliver(t: Building, it: Item, side: int) -> void:
	match t.role:
		_Role.TRASH:
			items.erase(it.id)
			_trashed[it.kind] += 1
			_events.append({"type": &"trashed", "id": t.id, "item_id": it.id, "mask": it.mask, "kind": it.kind})
			return
		_Role.GATE:
			items.erase(it.id)
			_ship(it)
			return
		_Role.BACK:
			items.erase(it.id)
			_give_back(it)
			return
		_Role.MACHINE:
			items.erase(it.id)
			_events.append({"type": &"consumed", "id": t.id, "item_id": it.id, "kind": it.kind})
			if t.taint >= _taint_limit:
				_trashed[it.kind] += 1  # 재료가 필요 없지만 받아 버려서 줄이 안 막힌다.
				return
			if not t.in_buf.has(it.kind):
				t.in_buf[it.kind] = [] as Array[int]
				t.in_ids[it.kind] = [] as Array[int]
			(t.in_buf[it.kind] as Array).append(it.mask)
			(t.in_ids[it.kind] as Array).append(it.id)
			if it.mask != 0:
				_gauge_up(t)
			return
	if it.mask & ~_seen_odd:
		_note_odd(it)
	items[it.id] = it
	it.cell = t.cell
	it.pos = 0
	it.stamp = tick
	it.from_dir = side
	it.in_side = side
	it.to_dir = t.dir
	t.last_in = side
	if it.mask & REVERSE and not it.calm:
		var first := it.trail.is_empty()
		it.trail.append(Vector3i(t.cell.x, t.cell.y, side))
		if not first and _walked(it):
			_turn_back(it)  # 다섯째 칸에 닿는 순간이라 여기 있는 판별기는 이미 늦다.
			return
	t.lane.append(it)
	match t.role:
		_Role.FILTER:
			_route_filter(t, it)
		_Role.SPLITTER:
			it.to_dir = (side + 2) & 3
		_Role.TESTER:
			t.progress = 0
			t.duration = UNITS if it.tested else (_talk_ticks() if it.mask & TALK else _test_ticks)


## 말하는 인터폰을 시험대가 붙잡는 틱. 말하는 것을 배운 판별기가 하나도 없으면 처음 몇 대는 집어 볼 틈이 있게 오래 붙잡는다.
func _talk_ticks() -> int:
	if not _is_teaching():
		return _talk_test_ticks
	_lessons += 1
	return _lesson_ticks


func _is_teaching() -> bool:
	return _lessons < _lesson_count and _known_lessons() & TALK == 0


## 처음 말하는 것을 놓치면 다음 것이 5분 뒤에나 온다. 그래서 시험대로 오는 정상 인터폰 하나를 말하게 한다.
## 묶음에서 나올 하나를 앞당긴 것이라 비율은 그대로고, 기계 눈금은 안 오른다. 올 것이 없으면 1초 뒤에 또 본다.
func _talk_again() -> void:
	if not _is_teaching():
		_lesson_next = -1
		return
	var goals: Array[int] = []
	for b: Building in buildings.values():
		if b.role == _Role.TESTER:
			goals.append(b.id)
	for bag: Bag in _bags.values():
		if bag.mask == TALK and bag.started and _turn_nearest(bag, Kind.PHONE, _cells_to(Kind.PHONE, TALK, goals)):
			_lesson_next = -1
			return


## 그 종류의 이상이 바닥에 처음 나왔다고 한 번만 알린다.
func _note_odd(it: Item) -> void:
	_events.append({"type": &"first_odd", "mask": it.mask & ~_seen_odd, "item_id": it.id})
	_seen_odd |= it.mask


# ---------------------------------------------------------------- 거꾸로 가는 것

## 1단위 갔다고 적는다. 돌아설 때가 됐으면 true.
func _walked(it: Item) -> bool:
	if it.kind != Kind.PHONE or it.calm:
		return false
	it.travel += 1
	return it.travel >= _reverse_after


func _turn_back(it: Item) -> void:
	it.reversing = true
	it.stamp = tick
	it.from_dir = it.trail[-1].z
	_reversing.append(it)
	_events.append({"type": &"reversed", "item_id": it.id})


func _step_reversing() -> void:
	for it: Item in _reversing.duplicate():
		if tick - it.stamp < _reverse_ticks:
			continue
		it.stamp = tick
		if it.pos > 0:
			it.pos -= 1
			continue
		var here: Vector3i = it.trail.pop_back()
		var back := building_at(Vector2i(here.x, here.y) + DIRS[here.z])
		if it.trail.is_empty():
			_reversing.erase(it)
			items.erase(it.id)
			if back != null and back.type == &"assembler":
				_swallowed[it.kind] += 1
				_gauge_up(back)
				_events.append({"type": &"swallowed", "id": back.id, "item_id": it.id})
			else:
				_trashed[it.kind] += 1
			continue
		var prev := it.trail[-1]
		# 지나온 길이 그대로일 때만 돌아간다. 그 자리에 다른 길이가 놓였으면 떨어진다.
		if back == null or not _is_path(back) or back.cell != Vector2i(prev.x, prev.y) or _exit_edge(back) != Vector2i(here.x, here.y) + DIRS[here.z]:
			_reversing.erase(it)
			items.erase(it.id)
			_trashed[it.kind] += 1
			continue
		it.cell = back.cell
		it.pos = _last_of(back)
		it.from_dir = prev.z
		it.to_dir = (here.z + 2) & 3


## 지하 벨트의 땅속 구간에 있어서 손이 안 닿는지.
func _is_buried(it: Item) -> bool:
	var b := building_at(it.cell)
	return b != null and b.reach > 0 and it.pos >= UNITS and it.pos < b.reach * UNITS


func _is_path(b: Building) -> bool:
	return b.role in [_Role.BELT, _Role.TUNNEL, _Role.SPLITTER, _Role.FILTER, _Role.TESTER]


# ---------------------------------------------------------------- 기계와 투입구

func _work(b: Building) -> void:
	var tainted := b.taint >= _taint_limit
	if b.role == _Role.MACHINE and not tainted:
		for kind: int in b.need:
			if _stock_of(b, kind) < b.need[kind]:
				return
	b.progress += 1
	if b.progress < b.duration:
		return
	b.progress = 0
	var it := Item.new()
	it.id = _next_item_id
	_next_item_id += 1
	it.kind = b.makes
	_created[it.kind] += 1
	var from: Array[int] = []
	if tainted:
		it.mask = TALK
		_conjured[it.kind] += 1
	else:
		for kind: int in b.need:
			var stock: Array = b.in_buf[kind]
			for i in int(b.need[kind]):
				it.mask |= int(stock.pop_front())
				if not (b.in_ids.get(kind, []) as Array).is_empty():
					from.append((b.in_ids[kind] as Array).pop_front())
			_used[kind] += int(b.need[kind])
		var slot := it.kind
		while _bags.has(slot):
			it.mask |= (_bags[slot] as Bag).draw()
			slot += _KIND_COUNT
	b.out_item = it
	if b.role == _Role.MACHINE:
		_events.append({"type": &"made", "id": b.id, "item_mask": it.mask, "item_id": it.id, "kind": it.kind, "from_ids": from})
	_push_out(b)


func _gauge_up(b: Building) -> void:
	if b.taint >= _taint_limit:
		return
	b.taint += 1
	_events.append({"type": &"gauge", "id": b.id, "taint": b.taint})
	if b.taint < _taint_limit:
		return
	_drop_buffer(b)
	b.duration = _duration_of(b)
	_events.append({"type": &"tainted", "id": b.id})


func _duration_of(b: Building) -> int:
	if b.role == _Role.SOURCE:
		return _source_specs[b.type].ticks
	if b.role != _Role.MACHINE:
		return 0
	var ticks: int = _machine_specs[b.type].ticks
	return ticks / _tainted_speed if b.taint >= _taint_limit else ticks


func _stock_of(b: Building, kind: int) -> int:
	return (b.in_buf[kind] as Array).size() if b.in_buf.has(kind) else 0


# ---------------------------------------------------------------- 트럭과 집

func _ship(it: Item) -> void:
	if it.mask & NOSHADOW:
		_uncounted[it.kind] += 1
		_events.append({"type": &"shipped", "item_id": it.id, "mask": it.mask, "counted": false, "house": -1})
		return
	var house: int = _house_base + truck.loaded
	houses[house] = HOUSE_WEIRD if it.mask != 0 else HOUSE_OK
	_shipped[it.kind] += 1
	truck.loaded += 1
	_events.append({"type": &"shipped", "item_id": it.id, "mask": it.mask, "counted": true, "house": house})
	if it.mask & TALK and _lesson_next < 0 and _is_teaching():
		_lesson_next = tick + _lesson_gap


func _step_truck() -> void:
	if tick % TICKS_PER_SEC == 0:
		for bag: Bag in _bags.values():
			if bag.early:
				_turn_first(bag)
			elif not bag.started and bag.or_made > 0 and _created[Kind.PHONE] - _conjured[Kind.PHONE] >= bag.or_made:
				bag.start()
				_events.append({"type": &"early_odd", "mask": bag.mask})
				_turn_first(bag)
		if _lesson_next >= 0 and tick >= _lesson_next and truck.state == &"loading":
			_talk_again()
	if truck.state == &"loading":
		if truck.ticks_left > 0:
			truck.ticks_left -= 1
		if truck.loaded >= truck.quota or truck.ticks_left == 0:
			_truck_leaves()
	elif truck.state == &"away":
		truck.ticks_to_next -= 1
		if truck.ticks_to_next <= 0:
			_truck_arrives(truck.index + 1)


func _truck_arrives(index: int) -> void:
	var spec := truck_spec(index)
	truck.index = index
	truck.quota = spec.quota
	truck.loaded = 0
	truck.ticks_left = spec.limit
	truck.state = &"loading"
	truck.ticks_to_next = 0
	truck.since = tick
	if is_overtime():
		for i in spec.quota:
			houses.append(HOUSE_NONE)
	_events.append({"type": &"truck_arrived", "index": index, "quota": truck.quota})
	for bag: Bag in _bags.values():
		if index >= bag.from_truck and not bag.started:
			bag.start()
			_turn_first(bag)
	var door: Dictionary = _balance.get("back_door", {})
	if _anomalies_on and not door.is_empty() and index >= int(door["from_truck"]) - 1 and not back.open:
		back.open = true
		_events.append({"type": &"back_opened"})


## 줄에 밀린 재료가 많으면 새 이상품이 한 트럭 넘게 늦게 나온다. 그래서 그 종류가 시작되면
## 조립기까지 이어진 줄에서 조립기에 가장 가까운 부품 하나를 이상품으로 바꾼다.
## 첫 묶음에서 나올 하나를 앞당긴 것이라, 첫 묶음에서는 더 안 나온다. 비율은 그대로다.
## 이어진 줄에 부품이 없으면 1초마다 다시 보고, 그 전에 첫 묶음의 하나가 나오면 그만둔다.
func _turn_first(bag: Bag) -> void:
	_turn_nearest(bag, bag.opener, _cells_to_assembler(bag.opener, bag.mask))


## 어떤 종류를 처음 가르치면 그 판별기를 곧 지나갈 하나를 앞당겨 이상품으로 바꾼다.
## 그냥 두면 다음 이상품이 줄을 다 지나오는 데 4분 넘게 걸려서, 가르친 보람을 못 본다.
## 다 만든 인터폰을 먼저 찾는다. 부품을 바꾸면 배운 사람의 조립기 눈금이 더 오른다.
func _show_lesson(filter: Building) -> void:
	for bag: Bag in _bags.values():
		if bag.mask != filter.taught or not bag.started or bag.opener < 0:
			continue
		var phones := _cells_to(Kind.PHONE, bag.mask, [filter.id])
		var goals: Array[int] = [filter.id]
		for b: Building in buildings.values():
			if b.role == _Role.MACHINE and b.need.has(bag.opener) and b.taint < _taint_limit:
				var next := building_at(out_cell(b))
				if next != null and phones.has(next.id):
					goals.append(b.id)
		for one: Array in [[Kind.PHONE, phones], [bag.opener, _cells_to(bag.opener, bag.mask, goals)], [bag.kind, _cells_to(bag.kind, bag.mask, [filter.id])]]:
			var left: Dictionary = one[1]
			left.erase(filter.id)  # 이미 판별기 위에 있는 것은 두고, 걸어 들어오는 것을 바꾼다.
			if _turn_nearest(bag, one[0], left):
				break


## left(건물 id -> 남은 칸 수)에서 가장 앞선 kind 하나를 이상품으로 바꾼다. 바꿨으면 true
func _turn_nearest(bag: Bag, kind: int, left: Dictionary) -> bool:
	var first: Item = null
	var least := 0
	for it: Item in items.values():
		if it.kind != kind or it.mask != 0 or it.reversing:
			continue
		var b := building_at(it.cell)
		if not left.has(b.id):
			continue
		var far: int = left[b.id] * UNITS - it.pos
		if first == null or far < least or (far == least and it.id < first.id):
			first = it
			least = far
	if first == null:
		return false
	first.mask = bag.mask
	if first.mask & ~_seen_odd:
		_note_odd(first)
	bag.slot = -1
	bag.early = false
	return true


## 이 부품이 물들지 않은 조립기에 닿을 수 있는 칸들.
func _cells_to_assembler(kind: int, mask: int) -> Dictionary:
	var goals: Array[int] = []
	for b: Building in buildings.values():
		if b.role == _Role.MACHINE and b.need.has(kind) and b.taint < _taint_limit:
			goals.append(b.id)
	return _cells_to(kind, mask, goals)


## 이 물건이 goals에 닿을 수 있는 칸들. 건물 id -> 남은 칸 수. 끊긴 토막과 고리는 안 들어간다.
func _cells_to(kind: int, mask: int, goals: Array[int]) -> Dictionary:
	var probe := Item.new()
	probe.kind = kind
	probe.mask = mask
	var into := {}                        # 받는 건물 id -> 그리로 보내는 건물들
	var line := goals.duplicate()
	for b: Building in buildings.values():
		var ways: Array[int] = []
		match b.role:
			_Role.BELT, _Role.TUNNEL:
				ways = [b.dir]
			_Role.FILTER:
				ways = [filter_side_dir(b) if mask & b.taught else b.dir]
			_Role.SPLITTER:
				ways = [0, 1, 2, 3]
		for d in ways:
			var to := (_exit_edge(b) if b.reach > 0 else b.cell) + DIRS[d]
			var t := building_at(to)
			if t != null and not _is_mouth(t, to - DIRS[d], d) and _takes(t, probe, (d + 2) & 3):
				if not into.has(t.id):
					into[t.id] = [] as Array[int]
				(into[t.id] as Array[int]).append(b.id)
	var left := {}
	for id in line:
		left[id] = 0
	while not line.is_empty():
		var id: int = line.pop_front()
		for from: int in into.get(id, []):
			if not left.has(from):
				left[from] = left[id] + 1 + (buildings[from] as Building).reach
				line.append(from)
	return left


## 이상한 것만 받는다. 값이 차면 기계를 하나 고른다. 값은 받을 때마다 오른다.
func _give_back(it: Item) -> void:
	_given[it.kind] += 1
	back.total += 1
	back.held += 1
	_events.append({"type": &"gave_back", "item_id": it.id, "mask": it.mask, "held": back.held, "price": back.price})
	if back.held < back.price:
		return
	back.held = 0
	back.paid += 1
	back.price += int(_balance["back_door"]["step"])
	_choices_left += 1
	pending_choice = true
	_events.append({"type": &"choice_offered", "from": &"back"})


func _truck_leaves() -> void:
	var index: int = truck.index
	records.append({
		"index": index, "loaded": truck.loaded, "quota": truck.quota, "ticks": tick - int(truck.since),
		"weird": houses.slice(_house_base, _house_base + int(truck.loaded)).count(HOUSE_WEIRD), "tick": tick,
	})
	for i in range(truck.loaded, truck.quota):
		houses[_house_base + i] = HOUSE_EMPTY
	_house_base += truck.quota
	_events.append({
		"type": &"truck_left", "index": index, "loaded": truck.loaded, "quota": truck.quota,
		"full": truck.loaded >= truck.quota, "ticks": tick - int(truck.since),
	})
	var block := _house_base / HOUSES_PER_BLOCK - 1
	if not is_overtime() and block >= 0 and (block + 1) * HOUSES_PER_BLOCK > _house_base - int(truck.quota):  # 이 트럭으로 한 동이 다 찼다.
		var mine := houses.slice(block * HOUSES_PER_BLOCK, (block + 1) * HOUSES_PER_BLOCK)
		_events.append({"type": &"block_done", "block": block, "weird": mine.count(HOUSE_WEIRD), "empty": mine.count(HOUSE_EMPTY)})
	truck.ticks_left = _TICK_NONE
	var kind := &"tainted" if _is_overrun() else &"short" if falls_short() else &"clean"
	if index + 1 != night_trucks() if not is_overtime() else kind == &"clean":
		_give_reward(reward_spec(index))
		truck.state = &"away"
		truck.ticks_to_next = truck_spec(index).gap
		return
	truck.state = &"done"
	truck.ticks_to_next = 0
	_ending = StringName("over_" + kind) if is_overtime() else kind
	_events.append({"type": &"ended", "kind": _ending, "weird": weird_houses()})


func _give_reward(reward: Dictionary) -> void:
	var given: Array[StringName] = []
	for key: String in reward["items"]:
		for i in int(reward["items"][key]):
			_stock_add(StringName(key), 0, 0)
			given.append(StringName(key))
	if not given.is_empty():
		_events.append({"type": &"reward", "items": given})
		_fill_plans()
	if int(reward["choices"]) > 0:
		_choices_left += int(reward["choices"])
		pending_choice = true
		_events.append({"type": &"choice_offered", "from": &"truck"})


# ---------------------------------------------------------------- 놓기와 치우기

func _new_building(type: StringName, cell: Vector2i, dir: int) -> Building:
	var b := Building.new()
	b.type = type
	b.cell = cell
	b.dir = dir
	b.size = _size_of(type)
	b.role = _ROLES[type]
	if b.role == _Role.MACHINE:
		b.need = _machine_specs[type].need
		b.makes = _machine_specs[type].makes
	elif b.role == _Role.SOURCE:
		b.makes = _source_specs[type].makes
	b.duration = _duration_of(b)
	if b.role == _Role.SOURCE:
		b.progress = b.duration - 1  # 벨트를 잇자마자 첫 물건이 나온다.
	return b


## 바닥에 놓는다. 깔려서 없어진 자리들을 돌려준다. 되돌릴 때 다시 잡아 준다.
func _put_on_floor(b: Building, tell := true) -> Array[Dictionary]:
	buildings[b.id] = b
	b.duration = _duration_of(b)
	for at in cells_of(b):
		_grid[at.y * COLS + at.x] = b
	_order_dirty = true
	if tell:
		_events.append({"type": &"placed", "id": b.id, "what": b.type, "cell": b.cell, "dir": b.dir})
	var covered: Array[Dictionary] = []
	for at in cells_of(b) if not plans.is_empty() else covered:
		var p := plan_at(at)
		if not p.is_empty():
			covered.append(p)
			_drop_plan(p)
	return covered


## 차지한 칸들. 지하 벨트는 입구와 출구 두 칸이고 사이는 비어 있다.
func cells_of(b: Building) -> Array[Vector2i]:
	return _cells_at(b.cell, b.size, b.dir, b.reach)


static func _cells_at(cell: Vector2i, size: Vector2i, dir: int, reach: int) -> Array[Vector2i]:
	if reach > 0:
		return [cell, cell + DIRS[dir] * reach]
	var out: Array[Vector2i] = []
	for y in size.y:
		for x in size.x:
			out.append(cell + Vector2i(x, y))
	return out


## 바닥에서 들어내기만 한다.
func _lift(b: Building) -> void:
	buildings.erase(b.id)
	for at in cells_of(b):
		_grid[at.y * COLS + at.x] = null
	_order_dirty = true


func _take_off_floor(b: Building) -> void:
	_clear_contents(b)
	_lift(b)
	if not FREE.has(b.type):
		_stock_add(b.type, b.taint, b.taught)
	_events.append({"type": &"removed", "id": b.id, "what": b.type, "cell": b.cell})


## 위와 안에 있던 것을 전부 버린 것으로 센다.
func _clear_contents(b: Building) -> void:
	for it in b.lane:
		items.erase(it.id)
		_trashed[it.kind] += 1
	b.lane.clear()
	_drop_reversing(b)
	if b.out_item != null:
		_trashed[b.out_item.kind] += 1
		b.out_item = null
	_drop_buffer(b)


func _drop_buffer(b: Building) -> void:
	for kind: int in b.in_buf:
		_trashed[kind] += (b.in_buf[kind] as Array).size()
	b.in_buf.clear()
	b.in_ids.clear()
	b.progress = 0


func _take_from_floor(it: Item) -> void:
	items.erase(it.id)
	if it.reversing:
		_reversing.erase(it)
		it.reversing = false
	else:
		var b := building_at(it.cell)
		b.lane.erase(it)
		if b.role == _Role.TESTER:
			b.progress = 0
	it.trail.clear()
	it.cell = NOWHERE


func _turn(b: Building, dir: int) -> void:
	b.dir = dir
	for it in b.lane:
		if b.role == _Role.FILTER:
			_route_filter(b, it)
		elif b.role != _Role.SPLITTER:
			it.to_dir = dir
	_order_dirty = true
	_events.append({"type": &"rotated", "id": b.id, "dir": dir})


func _flip(b: Building) -> void:
	b.flipped = not b.flipped
	for it in b.lane:
		_route_filter(b, it)
	_order_dirty = true
	_events.append({"type": &"flipped", "id": b.id, "flipped": b.flipped})


func _stock_add(type: StringName, taint: int, taught: int) -> void:
	if FREE.has(type):
		return
	var stock: Array = inventory[type]
	stock.append(taint)
	stock.sort()
	if type == &"filter":
		if taught == 0:
			stored_filters.push_front(0)
		else:
			stored_filters.append(taught)


## 바닥과 보관함을 합쳐 몇 대인지.
func _count_of(type: StringName) -> int:
	var count := (inventory.get(type, []) as Array).size()
	for b: Building in buildings.values():
		count += int(b.type == type)
	return count


func _stock_take(b: Building) -> void:
	b.taint = (inventory[b.type] as Array).pop_front()
	if b.type == &"filter":
		b.taught = stored_filters.pop_back()


func _known_lessons() -> int:
	var known := 0
	for b: Building in buildings.values():
		known |= b.taught
	return known


func _lesson_from(mask: int) -> int:
	var known := _known_lessons()
	for bit: int in [TALK, NOSHADOW, REVERSE]:
		if mask & bit and not known & bit:
			return bit
	return mask & -mask


func _undo_one(r: Dictionary) -> bool:
	match r.what:
		&"remove":
			return _undo_remove(r)
		&"move":
			return _undo_move(r)
		&"plan":
			var p := _plan_with(r.plan)
			if p.is_empty():
				return false  # 그 사이 지워졌다.
			_drop_plan(p)
			return true
		&"unplan":
			return _put_back_plans(r)
	var b: Building = buildings.get(r.id)
	if b == null:
		return false  # 그 사이 폐기했다.
	match r.what:
		&"place":
			_take_off_floor(b)
			_put_back_plans(r)
		&"rotate":
			_turn(b, r.dir)
		&"flip":
			_flip(b)
	return true


## 깔려서 없어졌거나 지운 자리를 다시 잡는다. 그 사이 막힌 자리는 그냥 둔다.
func _put_back_plans(r: Dictionary) -> bool:
	var any := false
	for p: Dictionary in r.get("plans", []):
		if _floor_reason(p.cell, _size_of(p.type)) == "" and _plan_over(Rect2i(p.cell, _size_of(p.type))) == null:
			_add_plan(p)
			any = true
	return any


func _undo_move(r: Dictionary) -> bool:
	var group: Array[Building] = []
	var held: Array[Dictionary] = []
	var spots: Array[Vector3i] = []
	for i in (r.ids as Array).size():
		if buildings.has(r.ids[i]):
			group.append(buildings[r.ids[i]])
			spots.append(r.from[i])
	for old: Dictionary in r.held:
		var p := _plan_with(old.id)
		if not p.is_empty():
			held.append(p)
			spots.append(Vector3i(old.cell.x, old.cell.y, old.dir))
	if spots.is_empty() or _shift_reason(group, held, spots) != "":
		return false
	_carry(group, held, spots)
	_put_back_plans(r)
	return true


func _undo_remove(r: Dictionary) -> bool:
	var type: StringName = r.type
	if _spot_reason(type, r.cell, r.dir, r.reach) != "":
		return false
	var b := _new_building(type, r.cell, r.dir)
	b.reach = r.reach
	if not FREE.has(type):
		var stock: Array = inventory[type]
		if stock.is_empty():
			return false
		# 치울 때의 눈금과 같은 것을 다시 꺼낸다. 그 기계를 이미 폐기했으면 남은 것 가운데 적은 것이다.
		b.taint = stock.pop_at(maxi(stock.find(r.taint), 0))
		if type == &"filter":
			b.taught = stored_filters.pop_at(maxi(stored_filters.rfind(r.taught), 0))
	b.id = r.id
	b.flipped = r.flipped
	_put_on_floor(b)
	return true


## 바닥만 보고 못 놓는 까닭. 지하 벨트는 들어가는 칸과 나오는 칸을 다 본다.
func _spot_reason(type: StringName, cell: Vector2i, dir: int, reach: int) -> String:
	if type != &"tunnel":
		return _floor_reason(cell, _size_of(type))
	if reach < REACH_MIN or reach > REACH_MAX:
		return "지하 벨트는 네 칸까지 이어져요"
	var reason := _floor_reason(cell + DIRS[posmod(dir, 4)] * reach, Vector2i.ONE)
	return reason if reason != "" else _floor_reason(cell, Vector2i.ONE)


func _floor_reason(cell: Vector2i, size: Vector2i) -> String:
	if cell.x < 0 or cell.y < 0 or cell.x + size.x > COLS or cell.y + size.y > ROWS:
		return "공장 밖이에요"
	for y in size.y:
		for x in size.x:
			if _grid[(cell.y + y) * COLS + cell.x + x] != null:
				return "다른 게 놓여 있어요"
	return ""


func _fixed_reason(b: Building) -> String:
	if b == null:
		return "여기엔 아무것도 없어요"
	return "이건 옮길 수 없어요" if _is_fixed(b.type) else ""


# ---------------------------------------------------------------- 도는 순서

## 물건이 나가는 쪽(아래쪽)부터 돌게 줄을 세운다. 그래야 꽉 찬 줄도 한 틱에 다 같이 움직인다.
## 고리는 번호가 작은 것에서 끊는다.
func _rebuild_order() -> void:
	_order_dirty = false
	_order.clear()
	_workers.clear()
	var ids := buildings.keys()
	ids.sort()
	for b: Building in buildings.values():
		var to := out_cell(b)
		b.ahead = to.y * COLS + to.x if to.x >= 0 and to.y >= 0 and to.x < COLS and to.y < ROWS else -1
	var seen := {}
	for root: int in ids:
		if seen.has(root):
			continue
		seen[root] = true
		var stack: Array[Building] = [buildings[root]]
		var ways: Array = [_ways_out(buildings[root])]
		while not stack.is_empty():
			var next: Array = ways[-1]
			if next.is_empty():
				var done: Building = stack.pop_back()
				ways.pop_back()
				_order.append(done)
				if done.role == _Role.MACHINE or done.role == _Role.SOURCE:
					_workers.append(done)
				continue
			var t := building_at(next.pop_back())
			if t != null and not seen.has(t.id):
				seen[t.id] = true
				stack.append(t)
				ways.append(_ways_out(t))


func _ways_out(b: Building) -> Array[Vector2i]:
	match b.role:
		_Role.TRASH, _Role.GATE, _Role.BACK:
			return []
		_Role.SPLITTER:
			var out: Array[Vector2i] = []
			for d in 4:
				var t := building_at(b.cell + DIRS[d])
				if t != null and not (t.role == _Role.BELT and t.cell + DIRS[t.dir] == b.cell):
					out.append(b.cell + DIRS[d])
			return out
		_Role.FILTER:
			return [b.cell + DIRS[b.dir], b.cell + DIRS[filter_side_dir(b)]]
	return [out_cell(b)]


# ---------------------------------------------------------------- 작은 것들

## 나가는 변에서 완성품이 나오는 안쪽 칸.
func _exit_edge(b: Building) -> Vector2i:
	if b.reach > 0:
		return b.cell + DIRS[b.dir] * b.reach
	if b.size == Vector2i.ONE:
		return b.cell
	match b.dir:
		0:
			return b.cell + Vector2i(1, 1)
		1:
			return b.cell + Vector2i(0, 1)
		2:
			return b.cell
	return b.cell + Vector2i(1, 0)


static func _zeros() -> PackedInt32Array:
	var out := PackedInt32Array()
	out.resize(_KIND_COUNT)
	return out


static func _size_of(type: StringName) -> Vector2i:
	return Vector2i(2, 2) if _ROLES[type] == _Role.MACHINE else Vector2i.ONE


static func _is_fixed(type: StringName) -> bool:
	return _ROLES[type] in [_Role.SOURCE, _Role.GATE, _Role.BACK]


func _to_cell(value: Variant) -> Vector2i:
	if value is Array:
		return Vector2i(int(value[0]), int(value[1]))
	return value


func _log(entry: Dictionary) -> void:
	var line := {"tick": tick}
	line.merge(entry)
	command_log.append(line)


func _no(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason}


func _state(state: StringName, reason: String = "") -> Dictionary:
	return {"state": state, "reason": reason}


## 나가려는데 못 나가는 물건의 이유.
func _stuck_status(it: Item, from: Vector2i, d: int) -> Dictionary:
	var t := building_at(from + DIRS[d])
	var side := (d + 2) & 3
	if t == null:
		return _state(&"blocked", "출구 쪽이 끊겼어요")
	if _is_mouth(t, from, d):
		return _state(&"blocked", "지하 벨트 출구예요" if t.reach > 0 else "기계 출구예요")
	if _takes(t, it, side):
		return _state(&"blocked", "앞이 꽉 찼어요")
	match t.role:
		_Role.GATE:
			if it.kind != Kind.PHONE:
				return _state(&"blocked", "인터폰만 실을 수 있어요")
			if not it.tested:
				return _state(&"blocked", "시험대를 먼저 지나야 해요")
			return _state(&"wait", "다음 트럭을 기다려요")
		_Role.MACHINE:
			return _state(&"blocked", "이 기계는 %s 안 받아요" % _topic(it.kind))
		_Role.BACK:
			return _state(&"blocked", "멀쩡한 건 안 받아요" if back.open else "뒷문이 아직 잠겨 있어요")
		_Role.BELT, _Role.TUNNEL:
			return _state(&"blocked", "앞 벨트 방향이 반대예요")
		_Role.TESTER:
			if it.kind != Kind.PHONE:
				return _state(&"blocked", "시험대는 인터폰만 받아요")
	return _state(&"blocked", "여기로는 못 들어가요")


func _subject(names: Array[String]) -> String:
	var last := names[-1]
	var head := "".join(names.slice(0, -1).map(func(n: String) -> String: return n + _josa(n, "과 ", "와 ")))
	return head + last + _josa(last, "이", "가")


func _topic(kind: int) -> String:
	return KIND_NAMES[kind] + _josa(KIND_NAMES[kind], "은", "는")


func _josa(word: String, with_final: String, without_final: String) -> String:
	return with_final if (word.unicode_at(word.length() - 1) - 0xAC00) % 28 != 0 else without_final
