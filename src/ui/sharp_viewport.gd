extends TextureRect
## 3D를 화면의 한 구역에 그린다. 창 크기가 달라져도 실제 픽셀 수에 맞춰 그려 흐려지지 않는다.
## 화소가 아주 많은 화면(맥북 3024×1964, 4K)에서는 ENOUGH만큼만 그리고 늘려 맞춘다. 글자는 늘 제 크기로 그린다.

## 이만큼이면 충분히 또렷하다. 맥북 화면을 다 그리면 한 장에 30ms가 넘는다.
const ENOUGH := 1920.0 * 1200.0

var viewport := SubViewport.new()
## 글자 화면 좌표 1이 실제로 몇 픽셀인지
var pixels := 1.0
## 설정의 화질. 1이면 ENOUGH까지, .5면 가로세로 그 절반, 1보다 크면 화면의 화소를 다 그린다
var quality := 1.0


func _init() -> void:
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_SCALE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_4X
	# 늘린 그림을 날카롭게 다듬지 않는다. 다듬으면 벨트 가장자리와 전선에 톱니와 밝은 테가 생긴다
	viewport.fsr_sharpness = 2.0
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.handle_input_locally = false
	add_child(viewport)
	texture = viewport.get_texture()


func _process(_delta: float) -> void:
	fit()


func fit() -> void:
	if not is_inside_tree():
		return
	pixels = get_viewport().get_final_transform().get_scale().x
	var want := Vector2i((size * pixels).round()).max(Vector2i(2, 2))
	if viewport.size != want:
		viewport.size = want
	var part := 1.0 if quality > 1.0 else minf(1.0, sqrt(ENOUGH / (want.x * want.y))) * quality
	if not is_equal_approx(viewport.scaling_3d_scale, part):
		viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if part < 1.0 else Viewport.SCALING_3D_MODE_BILINEAR
		viewport.scaling_3d_scale = part


## 글자 화면 좌표를 이 구역 안의 픽셀로.
func to_inside(p: Vector2) -> Vector2:
	return (p - global_position) * pixels


func to_outside(p: Vector2) -> Vector2:
	return p / pixels + global_position
