shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;
// 창틀과 베란다. 그 집에 불이 켜지면 창에 가까운 면이 따뜻하게 물든다.
#include "res://src/view/shaders/surface.gdshaderinc"
instance uniform float gone : hint_range(0.0, 1.0) = 0.0;
varying vec4 data;

void vertex() {
	data = INSTANCE_CUSTOM;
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
	Skin s = make_skin(vec2(UV.x, fract(UV.y + data.z)), 0.0);
	float detail = 1.0 - smoothstep(0.045, 0.14, fwidth(lp.y));
	float streak = texture(cloud, vec2(lp.x * 4.1 + data.z * 7.0, lp.y * 0.43)).r;
	float sill = lp.x < 0.45 ? 0.19 : 0.33;
	float below = step(lp.y, sill) * smoothstep(0.0, 0.14, lp.y - sill + 0.24);
	float runoff = smoothstep(0.48, 0.71, streak) * below;
	float seam = 1.0 - smoothstep(0.01, 0.043, abs(lp.y - 0.038));
	float recess = 1.0 - smoothstep(-0.18, 0.19, lp.z);
	float rail = (1.0 - smoothstep(0.01, 0.09, abs(lp.y - 0.24))) * step(lp.x, 0.46);
	float unit = (1.0 - smoothstep(0.15, 0.31, abs(lp.x - 0.72))) * (1.0 - smoothstep(0.18, 0.36, lp.y)) * step(data.z, 47.5 / 251.0);
	float shadow = recess * (0.26 * rail + 0.33 * smoothstep(0.68, 0.96, lp.y)) + 0.55 * unit;
	s.albedo *= 1.0 - detail * min(0.78, shadow + 0.41 * seam + 0.36 * runoff);
	ALBEDO = s.albedo;
	NORMAL = s.normal;
	ROUGHNESS = clamp(s.rough, 0.04, 1.0);
	METALLIC = s.metal;
	SPECULAR = s.spec;
	// 창(가운데 -0.24, 0.5)에서 새어 나온 빛
	vec3 to = vec3(-0.24, 0.52, -0.235) - lp;
	float near = 1.0 / (1.0 + 9.0 * dot(to, to));
	float face = clamp(dot(normalize(ln), normalize(to)) * 0.8 + 0.25, 0.0, 1.0) * step(-0.19, lp.z + 0.02);
	vec3 warm = data.z > 0.80 ? vec3(0.80, 0.95, 0.92) : vec3(1.0, 0.66, 0.32);
	EMISSION = s.emit + s.albedo * warm * near * face * data.y * 2.6;
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	EMISSION += pool_light(wp, (INV_VIEW_MATRIX * vec4(s.normal, 0.0)).xyz) * s.albedo * (1.0 - 0.6 * s.metal);
}
