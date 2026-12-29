shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;
#include "res://src/view/shaders/surface.gdshaderinc"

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
