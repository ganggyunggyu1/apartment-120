shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// 등 아래에 떠다니는 먼지. 자리는 정점에서 흘려보낸다. INSTANCE_CUSTOM: 처음 자리(xyz 0~1)와 저마다 다른 값
uniform float level = 1.0;
const vec3 LOW = vec3(-2.4, 0.35, -1.0);
const vec3 SIZE = vec3(25.8, 3.0, 13.6);
varying float bright;
void vertex() {
	float s = INSTANCE_CUSTOM.w;
	vec3 way = vec3(0.012 + 0.010 * s, 0.006 * (s - 0.35), 0.006) * TIME;
	vec3 at = LOW + SIZE * fract(INSTANCE_CUSTOM.xyz + way / SIZE * 4.0 + 0.012 * sin(TIME * 0.21 + INSTANCE_CUSTOM.zxy * 40.0));
	vec4 dx = (vec4(at.x) - vec4(2.6, 7.6, 12.6, 17.6)) / 2.2;
	vec2 dz = (vec2(at.z) - vec2(2.4, 8.4)) / 2.0;
	float pool = dot(exp(-dx * dx), vec4(1.0)) * dot(exp(-dz * dz), vec2(1.0));
	vec3 rim = (at - LOW) / SIZE;
	rim = smoothstep(vec3(0.0), vec3(0.06), rim) * smoothstep(vec3(0.0), vec3(0.06), 1.0 - rim);
	bright = (0.10 + pool) * rim.x * rim.y * rim.z * (0.55 + 0.45 * sin(TIME * (0.5 + s) + s * 40.0));
	vec4 v = VIEW_MATRIX * vec4(at, 1.0);
	float size = max(min(0.008 + 0.010 * s, -v.z * 0.0030), -v.z * 0.00055);
	bright *= pow(min((0.008 + 0.010 * s) / size, 1.0), 2.0);
	v.xy += VERTEX.xy * size;
	POSITION = PROJECTION_MATRIX * v;
}
void fragment() {
	float d = length(UV * 2.0 - 1.0);
	ALBEDO = vec3(0.86, 0.95, 1.0) * (1.0 - smoothstep(0.2, 1.0, d)) * bright * level * 0.55;
}
