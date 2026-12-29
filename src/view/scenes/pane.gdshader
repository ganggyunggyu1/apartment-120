shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx, shadows_disabled;
// 복도 쪽 부엌 창의 젖빛 유리. 안쪽 불빛과 창턱의 그릇 그림자, 지나가는 사람이 흐리게 비친다.
uniform vec3 tone : source_color = vec3(1.0, 0.74, 0.44);
uniform float level = 1.0;            // 방 불 밝기. 0이면 꺼진 집
uniform vec3 who = vec3(0.5, 0.0, 0.0); // 비치는 사람: 자리(0~1), 유리에 가까운 정도(0~1), 진하기(0~1)
uniform float ratio = 1.5;
uniform float seed = 0.0;

float blob(vec2 p, vec2 at, vec2 size, float soft) {
	return 1.0 - smoothstep(1.0 - soft, 1.0 + soft, length((p - at) / size));
}

float slab(vec2 p, vec2 at, vec2 half_, float soft) {
	vec2 d = abs(p - at) - half_;
	return 1.0 - smoothstep(-soft, soft, max(d.x, d.y));
}

float hash(float n) { return fract(sin(n * 91.7 + seed * 13.1) * 43758.5453); }

void fragment() {
	vec2 p = vec2((UV.x - 0.5) * ratio, 1.0 - UV.y);
	// 젖빛 무늬가 빛을 잘게 흔든다. 멀어서 무늬가 화소보다 잘면 지운다
	vec2 g = p * 210.0;
	float fine = 1.0 - smoothstep(0.5, 2.2, length(fwidth(g)));
	vec2 cell = vec2(sin(g.x + sin(g.y * 0.7) * 0.9), sin(g.y + cos(g.x * 0.6) * 0.9)) * fine;
	vec2 q = p + cell * 0.004;
	float lamp = exp(-2.6 * length((q - vec2(0.18 * ratio * (hash(1.0) - 0.5), 1.08)) * vec2(0.75, 1.0)));
	float room = 0.16 + 2.1 * lamp * lamp + 0.55 * lamp;
	// 찬장과 창턱의 그릇. 유리에서 떨어진 만큼 흐리다
	float dim = slab(q, vec2(ratio * 0.30, 0.90), vec2(ratio * 0.17, 0.16), 0.07) * 0.42;
	for (int i = 0; i < 4; i++) {
		float n = float(i);
		vec2 at = vec2(ratio * (-0.42 + 0.27 * n + 0.09 * hash(n + 3.0)), 0.0);
		float tall = 0.10 + 0.20 * hash(n + 7.0);
		dim = max(dim, slab(q, at + vec2(0.0, tall * 0.5), vec2(0.035 + 0.05 * hash(n + 11.0), tall * 0.5), 0.022) * 0.66);
	}
	room *= 1.0 - dim;
	// 사람
	float soft = mix(0.32, 0.08, who.y);
	vec2 m = q - vec2((who.x - 0.5) * ratio, 0.0);
	float head = blob(m, vec2(0.0, 0.735), vec2(0.100, 0.130), soft);
	float neck = slab(m, vec2(0.0, 0.58), vec2(0.045, 0.10), 0.02 + soft * 0.12);
	float slope = 0.545 - 0.42 * abs(m.x) - 1.3 * m.x * m.x; // 어깨가 내려가는 선
	float edge = 0.02 + soft * 0.16;
	float body = (1.0 - smoothstep(slope - edge, slope + edge, m.y)) * (1.0 - smoothstep(0.235 - edge, 0.235 + edge, abs(m.x)));
	float shape = 1.0 - (1.0 - head) * (1.0 - neck) * (1.0 - body);
	room = mix(room, 0.055, shape * who.z * mix(0.80, 0.97, who.y));
	vec3 light = tone * room * level;
	ALBEDO = vec3(0.030, 0.036, 0.040);
	EMISSION = light * (0.94 + 0.10 * cell.x * cell.y);
	ROUGHNESS = 0.55;
	SPECULAR = 0.12;
	NORMAL = normalize(NORMAL + TANGENT * cell.x * 0.05 + BINORMAL * cell.y * 0.05);
}
