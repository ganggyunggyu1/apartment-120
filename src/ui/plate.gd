extends StyleBox
## 네 귀를 조금 깎은 명판. 글자판의 모든 판이 이 모양 하나를 쓴다.

var fill := Color.BLACK
var line := Color.TRANSPARENT
var cut := 5.0
var width := 1.0


static func make(p_fill: Color, p_line := Color.TRANSPARENT, pad_x := 0.0, pad_y := 0.0, p_cut := 5.0) -> StyleBox:
	var out := new()
	out.fill = p_fill
	out.line = p_line
	out.cut = p_cut
	out.content_margin_left = pad_x
	out.content_margin_right = pad_x
	out.content_margin_top = pad_y
	out.content_margin_bottom = pad_y
	return out


## 깎은 네모의 여덟 점
static func outline(rect: Rect2, c: float) -> PackedVector2Array:
	var a := rect.position
	var b := rect.end
	return PackedVector2Array([
		Vector2(a.x + c, a.y), Vector2(b.x - c, a.y), Vector2(b.x, a.y + c), Vector2(b.x, b.y - c),
		Vector2(b.x - c, b.y), Vector2(a.x + c, b.y), Vector2(a.x, b.y - c), Vector2(a.x, a.y + c),
	])


func _draw(to: RID, rect: Rect2) -> void:
	var c := minf(cut, minf(rect.size.x, rect.size.y) * .5)
	if fill.a > 0.0:
		RenderingServer.canvas_item_add_polygon(to, outline(rect, c), PackedColorArray([fill]))
	if line.a > 0.0:
		var edge := outline(rect.grow(-width * .5), c - width * .2)
		edge.append(edge[0])
		RenderingServer.canvas_item_add_polyline(to, edge, PackedColorArray([line]), width, true)


func _get_draw_rect(rect: Rect2) -> Rect2:
	return rect


## 노드가 직접 그릴 때
static func draw_on(on: CanvasItem, rect: Rect2, p_fill: Color, p_line := Color.TRANSPARENT, c := 5.0, w := 1.0) -> void:
	if p_fill.a > 0.0:
		on.draw_colored_polygon(outline(rect, c), p_fill)
	if p_line.a > 0.0:
		var edge := outline(rect.grow(-w * .5), c)
		edge.append(edge[0])
		on.draw_polyline(edge, p_line, w, true)
