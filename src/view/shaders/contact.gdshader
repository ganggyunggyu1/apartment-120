shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// 기계가 바닥에 닿는 자리의 옅은 그늘
uniform vec2 half_size = vec2(0.9);
uniform float spread = 0.32;
uniform float strength = 0.55;
varying vec2 p;
void vertex() { p = VERTEX.xz; }
void fragment() {
	vec2 q = abs(p) - half_size;
	float d = length(max(q, vec2(0.0)));
	float a = 1.0 - clamp(d / spread, 0.0, 1.0);
	ALBEDO = vec3(0.012, 0.022, 0.026);
	ALPHA = a * a * strength;
}
