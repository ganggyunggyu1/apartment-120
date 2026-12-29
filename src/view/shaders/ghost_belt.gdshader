shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, shadows_disabled;
// 놓기 전에 미리 보는 컨베이어
#include "res://src/view/shaders/belt_core.gdshaderinc"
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
	Skin s;
	if (UV2.x > 0.5) s = rubber_skin(UV, UV2);
	else s = make_skin(UV, 0.0);
	float hatch = step(0.5, fract((FRAGCOORD.x + FRAGCOORD.y) / 14.0));
	ALBEDO = good > 0.5 ? mix(s.albedo, vec3(0.90, 0.80, 0.52), 0.35) : mix(vec3(0.02, 0.02, 0.02), s.albedo * 0.5, hatch);
	EMISSION = good > 0.5 ? s.albedo * 0.35 + vec3(0.05, 0.045, 0.03) : vec3(0.0);
	NORMAL = s.normal;
	ROUGHNESS = 0.8;
	ALPHA = good > 0.5 ? 0.82 : 0.90;
}
