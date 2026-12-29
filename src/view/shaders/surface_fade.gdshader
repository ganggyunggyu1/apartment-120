shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;
#include "res://src/view/shaders/surface.gdshaderinc"
// 카메라를 막는 벽을 지울 때 쓴다. 0이면 다 보이고 1이면 없다.
instance uniform float gone : hint_range(0.0, 1.0) = 0.0;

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
	if (gone > 0.0) {
		float d = fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715))));
		if (d < gone) discard;
	}
	vec3 up = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	Skin s = make_skin(UV, dot(normalize(NORMAL), up));
	ALBEDO = s.albedo;
	NORMAL = s.normal;
	ROUGHNESS = clamp(s.rough, 0.04, 1.0);
	METALLIC = s.metal;
	SPECULAR = s.spec;
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	EMISSION = s.emit + pool_light(wp, (INV_VIEW_MATRIX * vec4(s.normal, 0.0)).xyz) * s.albedo * (1.0 - 0.6 * s.metal);
}
