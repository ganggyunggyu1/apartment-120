shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back, unshaded, shadows_disabled, fog_disabled;
// 미리보기의 맨 앞 겉만 남기려고 먼저 깊이만 적는다. 색은 뒤이어 그리는 재질이 칠한다.
void fragment() {
	ALBEDO = vec3(0.0);
	ALPHA = 0.0;
}
