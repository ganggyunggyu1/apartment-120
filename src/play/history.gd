extends RefCounted
## 손놀림째 되돌리고 다시 한다. 끌어 놓은 벨트 한 줄이나 옮긴 열 대가 한 손놀림이다.
## 명령 하나하나를 되돌리고 다시 하는 것은 sim이 하고, 여기서는 손놀림이 시작된 깊이만 적어 둔다.

var sim: FactorySim
var _undo := PackedInt32Array()   # 손놀림마다 시작할 때의 sim.undo_depth()
var _redo := PackedInt32Array()   # 되돌린 손놀림마다 되돌리기 전의 sim.redo_depth()
var _from := -1


func setup(of: FactorySim) -> void:
	sim = of
	_undo.clear()
	_redo.clear()
	_from = -1


## 손놀림을 시작한다.
func begin() -> void:
	_from = sim.undo_depth()


## 손놀림이 끝났다. 바뀐 것이 있을 때만 한 묶음으로 친다. 바뀌었으면 true
func end() -> bool:
	var changed := _from >= 0 and sim.undo_depth() > _from
	if changed:
		_undo.append(_from)
		_redo.clear()
	_from = -1
	return changed


## 하다가 막힌 손놀림을 없던 일로 한다.
func cancel() -> void:
	if _from >= 0 and sim.undo_depth() > _from:
		sim.undo_to(_from)
		_redo.clear()
	_from = -1


## 되돌릴 수 없는 일(버리기)을 했다. 그 앞을 다시 하면 어긋나니 다시 하기를 지운다.
func forget_redo() -> void:
	_redo.clear()


func undo() -> bool:
	while not _undo.is_empty():
		var depth := _pop(_undo)
		var before := sim.redo_depth()
		if sim.undo_to(depth).ok:
			_redo.append(before)
			return true
	return false


## 그 사이 자리가 막힌 것은 건너뛴다. 하나도 못 했으면 false
func redo() -> bool:
	while not _redo.is_empty():
		var depth := _pop(_redo)
		var before := sim.undo_depth()
		if sim.redo_to(depth).ok:
			_undo.append(before)
			return true
	return false


func can_undo() -> bool:
	return not _undo.is_empty()


func can_redo() -> bool:
	return not _redo.is_empty()


static func _pop(from: PackedInt32Array) -> int:
	var last := from[-1]
	from.resize(from.size() - 1)
	return last


## 저장한 판을 이어 해도 손놀림째 되돌릴 수 있게 남긴다.
func to_dict() -> Dictionary:
	return {"undo": _undo.duplicate(), "redo": _redo.duplicate()}


func from_dict(d: Dictionary) -> void:
	_undo = d.get("undo", PackedInt32Array())
	_redo = d.get("redo", PackedInt32Array())
