shader_type spatial;
render_mode cull_back;
// 모든 모형이 같이 쓰는 칠. 색은 꼭짓점 색, 재질은 꼭짓점 색의 알파로 고른다.
// 1.0 무광 플라스틱과 칠한 철판, 0.8 반광, 0.6 쇠와 구리, 0.4 어두운 유리, 0.2 스스로 밝은 것

uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform float grain_scale = 0.9;
uniform float grain_amount = 0.08;
uniform float glow = 1.0;
uniform float dim = 1.0;

varying vec3 local_pos;
varying vec3 local_normal;
varying vec4 ink;

void vertex() {
	local_pos = VERTEX;
	local_normal = NORMAL;
	ink = COLOR;
}

void fragment() {
	vec3 w = abs(local_normal);
	vec2 uv = w.y >= max(w.x, w.z) ? local_pos.xz : (w.x > w.z ? local_pos.zy : local_pos.xy);
	float g = texture(grain, uv * grain_scale).r - 0.5;
	vec3 base = pow(ink.rgb, vec3(2.2));
	ALBEDO = base * (1.0 + g * grain_amount * 2.0) * dim;
	float m = ink.a;
	if (m > 0.9) {
		ROUGHNESS = 0.86; SPECULAR = 0.28; METALLIC = 0.0;
	} else if (m > 0.7) {
		ROUGHNESS = 0.5; SPECULAR = 0.4; METALLIC = 0.0;
	} else if (m > 0.5) {
		ROUGHNESS = 0.46; SPECULAR = 0.5; METALLIC = 0.55;
	} else if (m > 0.3) {
		ROUGHNESS = 0.18; SPECULAR = 0.5; METALLIC = 0.0;
	} else {
		ROUGHNESS = 0.6; METALLIC = 0.0;
		EMISSION = base * glow;
	}
}

// 원근이 없는 카메라는 어디서나 같은 쪽을 본다. 기본 계산은 화면 가운데에서 멀수록 보는 쪽이 기울어서
// 같은 물건이 자리에 따라 번쩍인다. 그러면 멀쩡한 물건이 이상해 보이므로 보는 쪽을 하나로 고정한다.
void light() {
	const vec3 v = vec3(0.0, 0.0, 1.0);
	float nl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	DIFFUSE_LIGHT += nl * ATTENUATION * LIGHT_COLOR / PI;
	vec3 h = normalize(LIGHT + v);
	float nh = clamp(dot(NORMAL, h), 0.0, 1.0);
	float nv = clamp(dot(NORMAL, v), 0.001, 1.0);
	float lh = clamp(dot(LIGHT, h), 0.0, 1.0);
	float a = ROUGHNESS * ROUGHNESS;
	float k = nh * nh * (a * a - 1.0) + 1.0;
	float spread = a * a / (PI * k * k);
	float shade = 0.5 / (mix(2.0 * nl * nv, nl + nv, a) + 0.0001);
	vec3 f0 = mix(vec3(0.025), ALBEDO, METALLIC);
	vec3 f = f0 + (1.0 - f0) * pow(1.0 - lh, 5.0);
	SPECULAR_LIGHT += min(nl * spread * shade, 2.0) * f * ATTENUATION * LIGHT_COLOR * SPECULAR_AMOUNT;
}
