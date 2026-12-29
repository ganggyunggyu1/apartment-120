extends RefCounted
## 저장 파일. now.sav는 이어 하기, truck_1.sav~truck_9.sav는 그 트럭이 막 들어왔을 때, truck_10.sav는 정상 납품으로 끝나 야근을 시작할 수 있을 때다.
##
## 파일은 [표시 4바이트] 뒤에 머리와 몸이 차례로 있고, 저마다 [길이][sha256][내용]이다. 목록에 보일 때는 머리만 읽는다.
## 잘렸거나 한 글자라도 바뀐 파일은 풀기 전에 걸러 낸다. 객체는 넣지 않고, 읽을 때도 객체를 풀지 않는다.

const VERSION := 1
const NOW := "now"
const TRUCKS := 9
## 야근을 시작하는 저장점. 야근 트럭마다는 안 남긴다. 처음부터 다시 해야 최고 기록끼리 견줄 수 있다
const OVERTIME := TRUCKS + 1
## 자동으로 적는 사이(초)
const EVERY := 60.0
const MARK := "120S"
const HASH_BYTES := 32
const BROKEN := "저장 파일이 깨져서 못 열어요"
const OLD := "버전이 달라서 이 판은 이어할 수 없어요"
## 앞 판이 남긴 파일의 지문. 숫자가 조금 바뀌었거나 저장하는 이름이 늘기만 했으면 여기 적고 이어 하게 한다(FactorySim.OLD_MARKS, SAVE_LATER).
const OLD_STAMPS: Array[Dictionary] = [
	{"version": 1, "balance": "a0b61928af3b7f0e9e7296321465bfe1", "shape": 2606390442},
	{"version": 1, "balance": "bca81f61f09cedf9d467e06a310bb30b", "shape": 3253004358},  # 야근을 더하기 앞
]

var folder := "user://save"
## 검사할 때는 끈다. 끄면 읽지도 적지도 않는다
var keeps := true
## 이 판의 번호. 트럭마다의 저장점이 어느 판의 것인지 가린다. 앞 판에서 남은 저장에는 없어서 0이다
var run := 0
## 마지막으로 읽은 파일을 못 쓰는 까닭. 파일이 없거나 멀쩡하면 ""
var why := ""


## 이어 하기 파일을 쓴다. chapter가 1~10이면 그 자리에도 쓴다. 다 썼으면 true
func save(sim: FactorySim, play: Dictionary, easy: bool, chapter := 0) -> bool:
	if not keeps:
		return false
	var top := _stamp()
	top.merge({
		"saved_at": int(Time.get_unix_time_from_system()),
		"truck": maxi(int(sim.truck.index) + 1, OVERTIME if sim.is_overtime() else 1), "over": sim.is_overtime(),
		"houses": sim.filled_houses(), "weird": sim.weird_houses(), "anomalies": sim.anomalies_on(), "easy": easy, "tick": sim.tick, "run": run,
	})
	var bytes := _pack(top, {"sim": sim.to_dict(), "play": play})
	var ok := swap_in(_path(NOW), bytes)
	return (swap_in(_path("truck_%d" % chapter), bytes) if chapter > 0 else true) and ok


## {head, sim, play}. 없거나 못 쓰는 파일이면 빈 사전이고 까닭은 why에 있다.
func read(name: String) -> Dictionary:
	var file := _open(name)
	if file == null:
		return {}
	var top := _head_of(file)
	if why != "":
		return {}
	var body := _take(file)
	if not body.has_all(["sim", "play"]):
		why = BROKEN
		return {}
	return {"head": top, "sim": body.sim, "play": body.play}


## 머리만 읽는다. 못 쓰는 파일이면 빈 사전
func head(name: String) -> Dictionary:
	var file := _open(name)
	var out := _head_of(file) if file != null else {}
	return out if why == "" else {}


## 이어 할 것의 머리. 없으면 빈 사전
func now_head() -> Dictionary:
	return head(NOW)


## 트럭 골라서 이어 하기에 보일 것 [{chapter, head, mine}]. mine은 지금 판(run)의 저장점인지
func chapters() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for n in range(1, OVERTIME + 1):
		var one := head("truck_%d" % n)
		if not one.is_empty():
			out.append({"chapter": n, "head": one, "mine": int(one.get("run", 0)) == run})
	return out


## 저장점 가운데 가장 나중에 적은 것. 없으면 빈 사전
func last_chapter() -> Dictionary:
	var out := {}
	for one in chapters():
		if out.is_empty() or int(one.head.get("saved_at", 0)) >= int(out.head.get("saved_at", 0)):
			out = one
	return out


func new_run() -> void:
	run = randi_range(1, 0x7fffffff)


## 판이 끝났다. 이어 하기만 지우고 트럭마다의 저장점은 남긴다.
func finish() -> void:
	if keeps and FileAccess.file_exists(_path(NOW)):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_path(NOW)))


## 읽은 것으로 공장을 되살린다. 못 이으면 null이고 까닭은 why에 있다.
func revive(data: Dictionary) -> FactorySim:
	var top: Dictionary = data.head
	var sim := FactorySim.new(SimScenario.load_balance(SimScenario.BALANCE_PATH, top.easy), 1994, top.anomalies)
	why = sim.save_problem(data.sim)
	return sim if why == "" and sim.from_dict(data.sim) else null


# ---------------------------------------------------------------- 파일

## 옆에 다 쓰고 나서 이름을 바꾼다. 쓰다가 꺼져도 앞의 파일이 남는다. 설정도 이것으로 쓴다.
static func swap_in(path: String, bytes: PackedByteArray) -> bool:
	var real := ProjectSettings.globalize_path(path)
	DirAccess.make_dir_recursive_absolute(real.get_base_dir())
	var file := FileAccess.open(real + ".new", FileAccess.WRITE)
	if file == null:
		return false
	var ok := file.store_buffer(bytes)
	file.flush()
	ok = ok and file.get_error() == OK
	file.close()
	if ok:
		return DirAccess.rename_absolute(real + ".new", real) == OK
	DirAccess.remove_absolute(real + ".new")  # 디스크가 찼다. 앞의 파일은 그대로다.
	return false


func _path(name: String) -> String:
	return "%s/%s.sav" % [folder, name]


## 이 판이 쓴 파일인지 가리는 것. 하나라도 다르면 이어 하지 않는다. shape는 계산이 저장하는 이름들의 지문이다.
static func _stamp() -> Dictionary:
	return {
		"version": VERSION, "balance": SimScenario.balance_mark(),
		"shape": hash([FactorySim.SAVE_PLAIN, FactorySim.SAVE_ITEM, FactorySim.SAVE_BUILDING, FactorySim.SAVE_BAG]),
	}


static func _pack(top: Dictionary, body: Dictionary) -> PackedByteArray:
	return MARK.to_ascii_buffer() + _part(top) + _part(body)


## [길이][sha256][내용]
static func _part(what: Dictionary) -> PackedByteArray:
	var bytes := var_to_bytes(what)
	var size := PackedByteArray([0, 0, 0, 0])
	size.encode_u32(0, bytes.size())
	return size + _hash(bytes) + bytes


static func _hash(bytes: PackedByteArray) -> PackedByteArray:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(bytes)
	return h.finish()


func _open(name: String) -> FileAccess:
	why = ""
	if not keeps or not FileAccess.file_exists(_path(name)):
		return null
	var file := FileAccess.open(_path(name), FileAccess.READ)
	if file == null or file.get_buffer(MARK.length()) != MARK.to_ascii_buffer():
		why = BROKEN
		return null
	return file


## 머리를 읽고 이 판에서 쓸 수 있는지 본다. 못 쓰면 why를 채운다.
func _head_of(file: FileAccess) -> Dictionary:
	var top := _take(file)
	if why != "":
		return {}
	var body_at := file.get_position()
	if body_at + 4 + HASH_BYTES > file.get_length() or body_at + 4 + HASH_BYTES + file.get_32() != file.get_length():  # 쓰다 만 파일
		why = BROKEN
		return {}
	file.seek(body_at)
	var now := _stamp()
	var fits := func(stamp: Dictionary) -> bool: return top.has_all(stamp.keys()) and stamp.keys().all(func(key: String) -> bool: return top[key] == stamp[key])
	if not fits.call(now) and not OLD_STAMPS.any(fits):
		why = OLD
	return top


## 한 덩어리를 읽는다. 잘렸거나 바뀌었으면 why를 채우고 빈 사전을 준다.
func _take(file: FileAccess) -> Dictionary:
	var size := file.get_32() if file.get_position() + 4 + HASH_BYTES <= file.get_length() else -1
	if size >= 0 and file.get_position() + HASH_BYTES + size <= file.get_length():
		var stamp := file.get_buffer(HASH_BYTES)
		var bytes := file.get_buffer(size)
		if _hash(bytes) == stamp:
			var out: Variant = bytes_to_var(bytes)
			if out is Dictionary:
				return out
	why = BROKEN
	return {}
