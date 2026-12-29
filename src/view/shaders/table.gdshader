shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;
// 모형을 올린 탁자. 멀어지면 배경에 녹아들어 지평선이 없다.
uniform vec3 near_color : source_color = vec3(0.17, 0.15, 0.14);
#include "res://src/view/shaders/backdrop.gdshaderinc"
uniform float level = 1.0;
uniform sampler2D speck : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cloud : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 w;
void vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float d = length((w.xz - vec2(10.5, 0.5)) * vec2(0.85, 1.0));
	float f = smoothstep(14.0, 52.0, d);
	float g = texture(speck, w.xz * vec2(0.04, 0.9)).r * 0.6 + texture(cloud, w.xz * vec2(0.02, 0.25)).r * 0.6;
	ALBEDO = near_color * (0.65 + 0.5 * g) * (1.0 - f);
	ROUGHNESS = 0.42 + 0.2 * g;
	SPECULAR = 0.35 * (1.0 - f);
	EMISSION = backdrop(normalize(w - CAMERA_POSITION_WORLD), CAMERA_POSITION_WORLD, SCREEN_UV) * 0.36 * f * level;
}
