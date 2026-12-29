shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// 불꽃. 날아가는 쪽으로 길쭉하다. INSTANCE_CUSTOM.x는 밝기, y는 뜨거운 정도
varying vec4 data;
void vertex() { data = INSTANCE_CUSTOM; }
void fragment() {
	float a = pow(max(0.0, 1.0 - abs(UV.x * 2.0 - 1.0)), 2.0) * pow(max(0.0, 1.0 - abs(UV.y * 2.0 - 1.0)), 1.0);
	ALBEDO = mix(vec3(1.0, 0.32, 0.06), vec3(1.0, 0.86, 0.55), data.y) * data.x * a * 6.0;
}
