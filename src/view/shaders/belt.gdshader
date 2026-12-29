shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;
// 바닥에 놓인 컨베이어. INSTANCE_CUSTOM.x는 놓인 시각이라 놓는 순간 쿵 내려앉는다.
#include "res://src/view/shaders/belt_core.gdshaderinc"
uniform float now = 100.0;

void vertex() {
	float t = clamp((now - INSTANCE_CUSTOM.x) / 0.30, 0.0, 1.0);
	lp = VERTEX;
	float fall = max(0.0, 1.0 - t * 1.9);
	float hop = t > 0.526 ? sin((t - 0.526) / 0.474 * 3.14159) * 0.035 : 0.0;
	VERTEX.y += fall * fall * 0.7 + hop;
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
	else s = make_skin(UV, step(0.9, ln.y));
	ALBEDO = s.albedo;
	NORMAL = s.normal;
	ROUGHNESS = clamp(s.rough, 0.04, 1.0);
	METALLIC = s.metal;
	SPECULAR = s.spec;
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	EMISSION = s.emit + pool_light(wp, (INV_VIEW_MATRIX * vec4(s.normal, 0.0)).xyz) * s.albedo * (1.0 - 0.6 * s.metal);
}
