extends RefCounted
## 도구와 물건의 이름과 그림. 기계와 물건은 실제 모형을 찍은 그림(assets/icons, tools/icon_shots.gd가 만든다)이고,
## 돌리기나 멈춤처럼 모형이 없는 것만 선으로 그린다. 선 그림은 box 안을 0~1로 보고 그린다.

const TOOL_NAMES := {
	&"belt": "벨트", &"molder": "사출기", &"winder": "권선기", &"assembler": "조립기",
	&"tester": "시험대", &"splitter": "분배기", &"filter": "판별기", &"trash": "폐기구",
	&"source_pellet": "알갱이 투입구", &"source_wire": "구리선 투입구", &"gate": "출하구",
	&"tunnel": "지하 벨트", &"back_door": "뒷문",
}
const ODD_NAMES := {
	FactorySim.TALK: "말하는 것", FactorySim.NOSHADOW: "그림자 없는 것", FactorySim.REVERSE: "거꾸로 가는 것",
}


const FOLDER := "res://assets/icons/%s.png"
const ITEM_PICTURES: Array[StringName] = [&"pellet", &"wire", &"case", &"speaker", &"phone"]

static var _pictures: Dictionary = {}


## 실제 모형을 찍은 그림. 없으면 null
static func picture(name: StringName) -> Texture2D:
	if _pictures.has(name):
		return _pictures[name]
	var path := FOLDER % name
	var image: Image = null
	if ResourceLoader.exists(path):
		image = (load(path) as Texture2D).get_image()
	elif FileAccess.file_exists(path):  # 아직 가져오기를 안 한 폴더
		image = Image.load_from_file(ProjectSettings.globalize_path(path))
	var out: Texture2D = null
	if image != null and not image.is_empty():
		if image.is_compressed():
			image.decompress()
		image.generate_mipmaps()  # 384로 찍어 50쯤으로 줄여 쓴다. 이게 없으면 가는 선이 부서진다.
		out = ImageTexture.create_from_image(image)
	_pictures[name] = out
	return out


## 그림을 box에 맞춰 그린다. 그리는 노드의 texture_filter는 밉맵을 켜 둔다. 그림이 없으면 선으로 그린다.
static func paint(on: CanvasItem, name: StringName, box: Rect2, tint := Color.WHITE) -> void:
	var shot := picture(name)
	if shot != null:
		on.draw_texture_rect(shot, box, false, tint)
	elif ITEM_PICTURES.has(name):
		draw_item(on, ITEM_PICTURES.find(name), box, Color("ece3cd") * tint)
	else:
		draw_tool(on, name, box.grow(-box.size.x * .12), Color("ece3cd") * tint)


static func draw_tool(on: CanvasItem, type: StringName, box: Rect2, ink: Color, width := 2.0) -> void:
	var line := func(points: Array) -> void:
		on.draw_polyline(_scaled(box, points), ink, width, true)
	var ring := func(x: float, y: float, r: float) -> void:
		on.draw_arc(box.position + box.size * Vector2(x, y), r * box.size.x, 0, TAU, 40, ink, width, true)
	match type:
		&"belt":
			line.call([[0, .2], [1, .2]])
			line.call([[0, .8], [1, .8]])
			line.call([[.2, .34], [.36, .5], [.2, .66]])
			line.call([[.5, .34], [.66, .5], [.5, .66]])
		&"tunnel":
			line.call([[0, .5], [.2, .5], [.34, .78], [.66, .78], [.8, .5], [1, .5]])
			line.call([[.16, .3], [.16, .16], [.84, .16], [.84, .3]])
			line.call([[.88, .38], [1, .5], [.88, .62]])
		&"back_door":
			line.call([[.2, .94], [.2, .06], [.8, .06], [.8, .94], [.2, .94]])
			line.call([[.66, .5], [.66, .58]])
		&"molder":
			line.call([[.06, .06], [.94, .06], [.94, .94], [.06, .94], [.06, .06]])
			line.call([[.3, .06], [.42, .34], [.58, .34], [.7, .06]])
			line.call([[.28, .52], [.72, .52], [.72, .8], [.28, .8], [.28, .52]])
		&"winder":
			line.call([[.06, .06], [.94, .06], [.94, .94], [.06, .94], [.06, .06]])
			ring.call(.5, .5, .3)
			ring.call(.5, .5, .19)
			ring.call(.5, .5, .07)
		&"assembler":
			line.call([[.06, .06], [.94, .06], [.94, .94], [.06, .94], [.06, .06]])
			line.call([[.26, .26], [.74, .26], [.74, .74], [.26, .74], [.26, .26]])
			line.call([[.4, .36], [.4, .64]])
			line.call([[.54, .4], [.64, .4]])
			line.call([[.54, .5], [.64, .5]])
			line.call([[.54, .6], [.64, .6]])
		&"tester":
			line.call([[.1, .92], [.9, .92]])
			line.call([[.2, .92], [.2, .36], [.52, .36], [.52, .92]])
			for r: float in [.16, .28, .4]:
				on.draw_arc(box.position + box.size * Vector2(.5, .36), r * box.size.x, -PI * .42, PI * .08, 16, ink, width, true)
		&"splitter":
			line.call([[0, .5], [.36, .5], [.64, .18], [1, .18]])
			line.call([[.36, .5], [.64, .82], [1, .82]])
			line.call([[.86, .06], [1, .18], [.86, .3]])
			line.call([[.86, .7], [1, .82], [.86, .94]])
		&"filter":
			line.call([[0, .32], [1, .32]])
			line.call([[.86, .2], [1, .32], [.86, .44]])
			line.call([[.42, .1], [.64, .32], [.42, .54], [.2, .32], [.42, .1]])
			line.call([[.42, .54], [.42, 1]])
			line.call([[.3, .86], [.42, 1], [.54, .86]])
		&"trash":
			line.call([[.08, .34], [.08, .94], [.92, .94], [.92, .34]])
			line.call([[.5, .02], [.5, .66]])
			line.call([[.32, .48], [.5, .66], [.68, .48]])
		&"remove":
			line.call([[.18, .18], [.82, .82]])
			line.call([[.82, .18], [.18, .82]])
		&"rotate":
			on.draw_arc(box.get_center(), box.size.x * .36, -PI * .35, PI * 1.25, 32, ink, width, true)
			line.call([[.5, .02], [.68, .18], [.5, .32]])
		&"undo":
			line.call([[.3, .12], [.08, .34], [.3, .56]])
			line.call([[.08, .34], [.66, .34]])
			on.draw_arc(box.position + box.size * Vector2(.66, .59), box.size.x * .25, -PI * .5, PI * .5, 20, ink, width, true)
			line.call([[.66, .84], [.36, .84]])
		&"pause":
			line.call([[.32, .14], [.32, .86]])
			line.call([[.68, .14], [.68, .86]])
		&"play":
			line.call([[.26, .12], [.84, .5], [.26, .88], [.26, .12]])


## 이상의 종류. 말풍선, 그림자 없는 네모, 되돌아가는 화살표
static func draw_odd(on: CanvasItem, kind: int, box: Rect2, ink: Color, width := 1.6) -> void:
	match kind:
		FactorySim.TALK:
			on.draw_polyline(_scaled(box, [[0, .05], [1, .05], [1, .7], [.5, .7], [.2, 1], [.2, .7], [0, .7], [0, .05]]), ink, width, true)
		FactorySim.NOSHADOW:
			on.draw_polyline(_scaled(box, [[.15, .0], [.85, .0], [.85, .6], [.15, .6], [.15, .0]]), ink, width, true)
			on.draw_polyline(_scaled(box, [[0, .95], [.28, .95]]), ink, width, true)
			on.draw_polyline(_scaled(box, [[.72, .95], [1, .95]]), ink, width, true)
		FactorySim.REVERSE:
			on.draw_polyline(_scaled(box, [[1, .15], [1, .75], [.05, .75]]), ink, width, true)
			on.draw_polyline(_scaled(box, [[.35, .45], [.05, .75], [.35, 1.05]]), ink, width, true)


static func draw_item(on: CanvasItem, kind: int, box: Rect2, ink: Color, width := 2.0) -> void:
	var line := func(points: Array) -> void:
		on.draw_polyline(_scaled(box, points), ink, width, true)
	var ring := func(x: float, y: float, r: float) -> void:
		on.draw_arc(box.position + box.size * Vector2(x, y), r * box.size.x, 0, TAU, 32, ink, width, true)
	match kind:
		FactorySim.Kind.PELLET:
			line.call([[.1, .24], [.9, .24], [.98, .5], [.9, .84], [.1, .84], [.02, .5], [.1, .24]])
			for at: Array in [[.28, .42], [.5, .4], [.72, .42], [.38, .62], [.62, .62]]:
				ring.call(at[0], at[1], .055)
		FactorySim.Kind.WIRE:
			for r: float in [.42, .32, .22]:
				ring.call(.5, .5, r)
			line.call([[.4, .04], [.4, .3], [.6, .3], [.6, .04]])
		FactorySim.Kind.CASE:
			line.call([[.04, .1], [.96, .1], [.96, .9], [.04, .9], [.04, .1]])
			line.call([[.16, .22], [.42, .22], [.42, .78], [.16, .78], [.16, .22]])
			line.call([[.54, .22], [.84, .22], [.84, .78], [.54, .78], [.54, .22]])
		FactorySim.Kind.SPEAKER:
			ring.call(.5, .5, .46)
			ring.call(.5, .5, .36)
			ring.call(.5, .5, .13)
		FactorySim.Kind.PHONE:
			line.call([[.04, .1], [.96, .1], [.96, .9], [.04, .9], [.04, .1]])
			line.call([[.17, .2], [.41, .2], [.41, .36], [.34, .42], [.34, .58], [.41, .64], [.41, .8], [.17, .8], [.17, .2]])
			for y: float in [.28, .43, .58]:
				for x: float in [.57, .69, .81]:
					ring.call(x, y, .022)
			line.call([[.55, .75], [.83, .75]])


static func _scaled(box: Rect2, points: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p: Array in points:
		out.append(box.position + box.size * Vector2(p[0], p[1]))
	return out
