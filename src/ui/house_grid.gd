extends Control
## 360집을 세 동으로 나눠 그린다. 동마다 15층, 한 층 8집이고 아래층부터 찬다. 결말 화면에서 쓴다.
## 야근은 트럭 한 대가 한 동이다. 여덟 대씩 느니 뒤로 갈수록 한 층씩 높다.
## 두 집씩 붙어 계단을 같이 쓰는 아파트라 창도 두 칸씩 붙인다.

const Kit := preload("res://src/ui/ui_kit.gd")
const COLS := 8
const FLOORS := 15
const PANE := Vector2(15, 10)
const PITCH := Vector2(17, 13)
const STAIRS := 6.0            ## 두 집마다 끼는 틈
const BLOCK_WIDTH := PITCH.x * COLS + STAIRS * 3 - 2
const GAP := 44.0
const FOOT := 26.0             ## 동 이름이 들어가는 자리

const SHOWN := 5               ## 야근은 마지막 다섯 대까지만 그린다. 더 많으면 앞의 것을 뺀다

var houses := PackedInt32Array()
var _blocks: Array[Dictionary] = []   ## {name, from(첫 집 번호), homes(집 수)}


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(BLOCK_WIDTH * 3 + GAP * 2, PITCH.y * FLOORS + FOOT)


## 첫 밤의 360집
func show_night(all: PackedInt32Array) -> void:
	houses = all
	_blocks.clear()
	for i in maxi(ceili(all.size() / float(FactorySim.HOUSES_PER_BLOCK)), 1):
		_blocks.append({"name": "%d동" % (101 + i), "from": i * FactorySim.HOUSES_PER_BLOCK, "homes": COLS * FLOORS})
	queue_redraw()


## 야근 트럭들. from은 야근의 첫 집 번호, trucks는 [{index, quota}]
func show_overtime(all: PackedInt32Array, from: int, trucks: Array[Dictionary]) -> void:
	houses = all
	_blocks.clear()
	for t in trucks:
		_blocks.append({"name": "%d번" % (int(t.index) + 1), "from": from, "homes": int(t.quota)})
		from += int(t.quota)
	_blocks = _blocks.slice(-SHOWN)
	queue_redraw()


## 넷이 넘으면 폭에 맞게, 열다섯 층을 넘으면 높이에 맞게 줄인다.
func shrink() -> float:
	var out := minf(1.0, custom_minimum_size.x / ((BLOCK_WIDTH + GAP) * _blocks.size() - GAP))
	for one in _blocks:
		out = minf(out, FLOORS / ceilf(one.homes / float(COLS)))
	return out


func _draw() -> void:
	var scale := shrink()
	var ground := PITCH.y * FLOORS  # 바닥선은 늘 같은 높이다.
	for i in _blocks.size():
		draw_set_transform(Vector2((BLOCK_WIDTH + GAP) * i * scale, ground * (1.0 - scale)), 0.0, Vector2.ONE * scale)
		_draw_block(_blocks[i].from, _blocks[i].homes)
		draw_set_transform(Vector2((BLOCK_WIDTH + GAP) * i * scale, 0))
		draw_rect(Rect2(-6, ground + 1, BLOCK_WIDTH * scale + 12, 1), Color(Kit.CREAM_SOFT, .5))
		Kit.write(self, _blocks[i].name, 0, ground + 15, 15, Kit.CREAM_SOFT, false, true, HORIZONTAL_ALIGNMENT_CENTER, BLOCK_WIDTH * scale)
	draw_set_transform(Vector2.ZERO)


## 한 동. from은 그 동의 첫 집 번호
func _draw_block(from: int, homes: int) -> void:
	for i in homes:
		var col := i % COLS
		var at := Vector2(col * PITCH.x + (col / 2) * STAIRS, (FLOORS - 1 - i / COLS) * PITCH.y)
		var color := Color(Kit.CREAM, .08)
		match houses[from + i] if from + i < houses.size() else FactorySim.HOUSE_NONE:
			FactorySim.HOUSE_OK:
				color = Kit.CREAM
			FactorySim.HOUSE_WEIRD:
				color = Kit.GAUGE
			FactorySim.HOUSE_EMPTY:
				color = Color(Kit.CREAM, .17)
		draw_rect(Rect2(at, PANE), color)
