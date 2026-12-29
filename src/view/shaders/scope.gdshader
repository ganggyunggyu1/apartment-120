shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;
// 시험대의 파형 화면. 말하는 동안 왼쪽에서 오른쪽으로 목소리가 그려진다.
// 멀쩡한 말은 "누구세요?" 네 마디 봉우리, 다른 말은 길고 봉우리 자리가 다르다. 색은 똑같다.
uniform float clock = 0.0;
instance uniform float said : hint_range(0.0, 1.0) = 0.0;   // 0이면 조용함, 1이면 다 말했음
instance uniform float words : hint_range(0.0, 8.0) = 0.0;  // 0이면 멀쩡한 말, 1 이상이면 다른 말의 번호
instance uniform float power : hint_range(0.0, 1.0) = 1.0;
varying vec3 at;

float bump(float x, float c, float w) { return exp(-pow((x - c) / w, 2.0)); }

float loud(float x) {
	if (words < 0.5) return 0.55 * bump(x, 0.17, 0.055) + 0.80 * bump(x, 0.33, 0.06) + 0.62 * bump(x, 0.50, 0.05) + 1.0 * bump(x, 0.70, 0.085);
	float s = words * 1.7;
	float v = 0.0;
	for (int i = 0; i < 7; i++) {
		float f = float(i);
		v += (0.45 + 0.5 * fract(sin(f * 7.3 + s) * 41.7)) * bump(x, 0.08 + f * 0.135 + 0.04 * sin(f * 3.1 + s), 0.032 + 0.018 * fract(f * 0.37 + s));
	}
	return min(v, 1.0);
}

void vertex() { at = VERTEX; }

void fragment() {
	vec2 q = vec2(at.x / 0.44 + 0.5, at.y / 0.225);
	float px = max(fwidth(q.x), 0.0005);
	float py = max(fwidth(q.y), 0.0005);
	vec2 g = abs(fract(q * vec2(8.0, 4.0) + vec2(0.0, 0.5)) - 0.5);
	float grid = max(1.0 - smoothstep(0.0, px * 8.0, 0.5 - g.x), 1.0 - smoothstep(0.0, py * 4.0, 0.5 - g.y)) * 0.16;
	float pen = said * 1.04;
	float shown = said > 0.001 ? 1.0 - smoothstep(pen - 0.004, pen + px, q.x) : 0.0;
	float h = shown * loud(q.x) * (0.62 + 0.38 * sin(q.x * 190.0) * sin(q.x * 71.0));
	h = h * 0.44 + 0.018 + 0.012 * sin(q.x * 60.0 + clock * 9.0) * (1.0 - shown);
	float wave = 1.0 - smoothstep(h, h + py * 1.5, abs(q.y));
	float head = said > 0.001 && said < 0.999 ? 1.0 - smoothstep(0.0, 0.010 + px, abs(q.x - pen)) : 0.0;
	vec3 green = vec3(0.16, 0.95, 0.38);
	ALBEDO = vec3(0.004, 0.012, 0.007);
	EMISSION = green * power * (0.035 + grid * 0.35 + wave * 1.5 + head * 0.9);
	ROUGHNESS = 0.12;
}
