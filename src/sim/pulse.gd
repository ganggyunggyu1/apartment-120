extends RefCounted
## 공장의 맥박. 1초마다 살펴 분당 대수, 이번 트럭 예상, 모자란 기계를 말한다. 계산(FactorySim)은 건드리지 않는다.

const Sim := preload("res://src/sim/factory_sim.gd")
const SPAN := 60            ## 최근 몇 초를 보는지
const SURE := 20            ## 이만큼은 지켜봐야 말한다. 이어 한 직후에 한 대만 보고 "1분에 20대"라고 하지 않는다
const OFTEN := 35           ## 이 비율(%)보다 자주 그러면 그렇다고 친다
const HUNGRY := 50          ## 가장 굶는 조립기가 이 비율(%)보다 오래 기다리면 모자란 것이다
const BUSY := 85            ## 이 비율(%)보다 오래 돌면 더는 못 만든다고 친다
const MAKER := {Sim.Kind.CASE: &"molder", Sim.Kind.SPEAKER: &"winder"}
const FEED := {Sim.Kind.CASE: Sim.Kind.PELLET, Sim.Kind.SPEAKER: Sim.Kind.WIRE}

var sim: Sim
var _marks: Array[Dictionary] = []      # 1초마다 한 장. {made, lost, busy: {id: 0/1}, lack: {id: [kind]}, stuck: {id: 1}, test: 0/1}


func _init(of: Sim) -> void:
	sim = of


## 1초에 한 번 부른다.
func sample() -> void:
	var book := sim.ledger()
	var mark := {"made": book.created[4], "lost": book.trashed[4] + book.given[4] + book.swallowed[4] + book.uncounted[4],
		"busy": {}, "lack": {}, "stuck": {}, "test": {}}
	for b: Sim.Building in sim.buildings.values():
		if b.role == 1:
			mark.busy[b.id] = int(b.out_item == null and (b.progress > 0 or b.taint >= 3))
			if b.out_item != null:
				mark.stuck[b.id] = 1
			elif b.taint < 3:
				var lack := []
				for kind: int in b.need:
					if sim._stock_of(b, kind) < b.need[kind]:
						lack.append(kind)
				mark.lack[b.id] = lack
		elif b.type == &"tester":
			mark.test[b.id] = int(not b.lane.is_empty() and b.progress < b.duration)
	_marks.append(mark)
	if _marks.size() > SPAN + 1:
		_marks.pop_front()


## 분당 대수와 예상을 말해도 될 만큼 지켜봤는지.
func is_sure() -> bool:
	return _marks.size() >= SURE


## 최근 1분에 쓸 수 있게 만든 인터폰. 1분이 안 됐으면 비례로 늘려 센다.
func per_minute() -> float:
	if _marks.size() < 2:
		return 0.0
	var a := _marks[0]
	var b := _marks[-1]
	return maxf((b.made - a.made - (b.lost - a.lost)) * 60.0 / (_marks.size() - 1), 0.0)


## 이번 트럭이 떠날 때 실려 있을 대수. 제한이 없으면 -1.
func forecast() -> int:
	return mini(sim.truck.quota, reach())


## 트럭이 다 차도 안 떠난다고 쳤을 때 실릴 대수. 얼마나 넉넉한지 볼 때 쓴다. 제한이 없으면 -1.
func reach() -> int:
	if sim.truck.state != &"loading" or sim.truck.ticks_left < 0:
		return -1
	var ready := 0
	for it: Sim.Item in sim.items.values():
		ready += int(it.kind == 4 and not it.reversing and not it.calm)  # 판별기가 골라낸 것은 안 실린다
	for b: Sim.Building in sim.buildings.values():
		ready += int(b.out_item != null and b.out_item.kind == 4)
	return sim.truck.loaded + ready + int(per_minute() * maxi(sim.truck.ticks_left - 100, 0) / 1200.0)


## 무엇이 모자란지. {what: 종류 또는 재료 이름, why}
func neck(with_blank := true) -> Dictionary:
	if with_blank and sim.seen_odd() != 0:  # 아직 가르칠 것이 없었으면 비어 있어도 괜찮다
		for b: Sim.Building in sim.buildings.values():
			if b.type == &"filter" and b.taught == 0:
				return {"what": b.type, "why": "blank", "id": b.id}
	if not is_sure():
		return {}
	for kind: int in MAKER:  # 앞 기계가 물들었으면 뒤를 아무리 바꿔도 다시 물든다. 그것부터 말한다.
		for b: Sim.Building in sim.buildings.values():
			if b.type == MAKER[kind] and b.taint >= 3:
				var ahead := sim.building_at(sim.out_cell(b))
				if ahead != null and sim._cells_to_assembler(kind, Sim.TALK).has(ahead.id):
					return {"what": b.type, "why": "tainted", "id": b.id}
	var asm := _of(&"assembler")
	if asm.is_empty():  # 조립기가 다 물들었어도 앞의 물든 기계부터 말한다. 조립기만 갈면 곧 다시 물든다.
		var all := {}
		for b: Sim.Building in sim.buildings.values():
			if b.role == 1 and b.taint >= 3 and not all.has(b.type):
				all[b.type] = {"what": b.type, "why": "tainted", "id": b.id}
		for type: StringName in [&"molder", &"winder", &"assembler"]:
			if all.has(type):
				return all[type]
		return {}
	# 시험대가 막히면 뒤에서 무엇을 늘려도 소용없다. 물든 조립기가 막힌 것도 센다.
	var tests := _of(&"tester")
	if not tests.is_empty() and _share("test", tests) >= BUSY:
		for b: Sim.Building in sim.buildings.values():
			var one: Array[int] = [b.id]
			if b.type == &"assembler" and _share("stuck", one) >= OFTEN:
				return {"what": &"tester", "why": "busy"}
	var worst := -1
	var most := HUNGRY - 1
	for kind: int in MAKER:
		for id in asm:
			var one: Array[int] = [id]
			var share := _share("lack", one, kind)
			if share > most:
				most = share
				worst = kind
	if worst >= 0:
		var makers := _of(MAKER[worst])
		if makers.is_empty():
			return {"what": MAKER[worst], "why": "none"}
		if _share("lack", makers, FEED[worst]) >= OFTEN:
			return {"what": "raw", "kind": FEED[worst], "why": "raw"}
		if _share("stuck", makers) >= OFTEN:
			return {"what": "line", "kind": worst, "why": "line"}
		return {"what": MAKER[worst], "why": "busy"}
	if _share("stuck", asm) >= OFTEN:
		return {"what": "ahead", "why": "full"}
	if _share("busy", asm) >= BUSY:
		return {"what": &"assembler", "why": "busy"}
	return {}


func _of(type: StringName) -> Array[int]:
	var out: Array[int] = []
	for b: Sim.Building in sim.buildings.values():
		if b.type == type and (b.role != 1 or b.taint < 3):
			out.append(b.id)
	return out


## 그 기계들이 최근 1분 동안 그랬던 비율(%). 여럿이면 평균이다.
func _share(what: String, ids: Array[int], kind := -1) -> int:
	var hit := 0
	var all := 0
	for m in _marks:
		for id in ids:
			if not (m.busy.has(id) or m.test.has(id)):
				continue
			all += 1
			if what == "lack":
				hit += int((m.lack.get(id, []) as Array).has(kind))
			else:
				hit += int(m[what].get(id, 0))
	return hit * 100 / maxi(all, 1)
