shader_type spatial;
render_mode cull_disabled, unshaded, depth_draw_never, shadows_disabled, fog_disabled;
// 화면 맨 뒤에 까는 밤하늘 한 장. 공장 불을 꺼도 바깥 하늘은 그대로 있게 환경 하늘과 따로 그린다.
#include "res://src/view/shaders/backdrop.gdshaderinc"
varying vec3 way;

void vertex() {
	POSITION = vec4(VERTEX.xy, 0.0, 1.0);
	vec4 v = INV_PROJECTION_MATRIX * vec4(VERTEX.xy, 0.5, 1.0);
	way = mat3(INV_VIEW_MATRIX) * (v.xyz / v.w);
}

void fragment() {
	ALBEDO = backdrop(normalize(way), CAMERA_POSITION_WORLD, SCREEN_UV);
}
