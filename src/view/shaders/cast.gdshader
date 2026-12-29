shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
stencil_mode read, write, compare_not_equal, 7;
// 벨트 위 물건의 그림자. 물건 모양 그대로 해가 비추는 쪽으로 눕힌다. 이상품을 가려내는 단서라 실제보다 조금 길고 짙다.
uniform vec2 lean = vec2(0.72, 0.58);
uniform float stretch = 1.55;
uniform float plane = 0.363;
uniform float dark = 0.95;

void vertex() {
	vec4 w = MODEL_MATRIX * vec4(VERTEX, 1.0);
	// 경사로를 내려가는 물건은 그림자도 그 자리로 내려간다
	float floor_y = min(plane, MODEL_MATRIX[3].y + 0.012);
	w.xz += lean * max(w.y - floor_y, 0.0) * stretch;
	w.y = floor_y;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * w;
}

void fragment() {
	ALBEDO = vec3(0.002, 0.003, 0.004);
	ALPHA = dark;
}
