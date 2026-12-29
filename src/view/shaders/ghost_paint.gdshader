shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, shadows_disabled;
// 놓기 전에 미리 보는 기계. 놓을 수 없으면 어두운 빗금이다. 색이 아니라 무늬로 알린다.
#include "res://src/view/shaders/surface.gdshaderinc"
uniform float good = 1.0;

void vertex() {
	lp = VERTEX;
	ln = NORMAL;
	ink = COLOR;
	mat3 m = mat3(MODELVIEW_MATRIX);
	bx = normalize(m[0]);
	by = normalize(m[1]);
	bz = normalize(m[2]);
}

void fragment() {
	Skin s = make_skin(UV, 0.0);
	float hatch = step(0.5, fract((FRAGCOORD.x + FRAGCOORD.y) / 14.0));
	ALBEDO = good > 0.5 ? mix(s.albedo, vec3(0.90, 0.82, 0.58), 0.30) : mix(vec3(0.015, 0.015, 0.017), s.albedo * 0.35 + 0.05, hatch);
	EMISSION = good > 0.5 ? s.albedo * 0.30 + vec3(0.05, 0.045, 0.03) : vec3(0.0);
	NORMAL = s.normal;
	METALLIC = s.metal * 0.5;
	ROUGHNESS = 0.7;
	ALPHA = good > 0.5 ? 0.80 : 0.92;
}
