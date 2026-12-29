shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;
// 김, 먼지. INSTANCE_CUSTOM: x 진하기, y 씨앗, z 밝기, w 자홍 정도(-1이면 흙먼지)
uniform sampler2D cloud : filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
varying vec4 data;
void vertex() {
	data = INSTANCE_CUSTOM;
	float size = length(MODEL_MATRIX[0].xyz);
	float a = data.y * 6.283;
	vec2 q = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * VERTEX.xy * size;
	vec3 at = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz + vec3(q, 0.0);
	VERTEX = at;
}
void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float r = length(q);
	float n = texture(cloud, UV * 0.55 + data.yy * 3.0).r;
	float a = smoothstep(1.0, 0.15, r + (0.5 - n) * 0.9) * data.x;
	float d = texture(depth_tex, SCREEN_UV).r;
	vec4 p = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	float gap = VERTEX.z - p.z / p.w;
	a *= clamp(gap / 0.14, 0.0, 1.0);
	vec3 c = mix(vec3(0.62, 0.58, 0.52), vec3(0.95, 0.10, 0.45), max(data.w, 0.0));
	c = mix(c, vec3(0.70, 0.53, 0.34), max(-data.w, 0.0));
	ALBEDO = c * data.z * (0.7 + 0.5 * n);
	ALPHA = a;
}
