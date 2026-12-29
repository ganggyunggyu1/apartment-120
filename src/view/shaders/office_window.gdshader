shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;
// 사무실 창. 간유리 너머 누런 불 앞을 윤 반장이 서성인다. clock은 공장 시계라 멈추면 같이 선다.
instance uniform float gone : hint_range(0.0, 1.0) = 0.0;
uniform float clock = 0.0;
uniform float level = 1.0;
uniform vec2 size = vec2(1.36, 0.90);

float blob(vec2 p, vec2 r) { return length(p / r) - 1.0; }
float hash(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5453); }

void fragment() {
	if (gone > 0.0) {
		float dd = fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715))));
		if (dd < gone) discard;
	}
	vec2 p = (UV - 0.5) * size * vec2(1.0, -1.0);
	// 천장 등 하나와 벽의 칠판, 낮은 장
	vec3 c = vec3(1.0, 0.60, 0.26) * (0.42 + 0.75 * exp(-dot(p - vec2(-0.30, 0.42), p - vec2(-0.30, 0.42)) * 5.0));
	vec2 b = abs(p - vec2(0.47, 0.12)) - vec2(0.20, 0.13);
	c *= mix(0.55, 1.0, smoothstep(-0.01, 0.02, max(b.x, b.y)));
	c *= mix(0.42, 1.0, smoothstep(-0.02, 0.02, p.y + 0.30 + 0.05 * step(0.1, fract(p.x * 3.1))));
	// 서성이기: 8초 걷고 6초 서서 내다본다
	float t = mod(clock, 28.0);
	float x = t < 8.0 ? mix(-0.42, 0.26, smoothstep(0.0, 8.0, t)) : (t < 14.0 ? 0.26 : (t < 22.0 ? mix(0.26, -0.42, smoothstep(14.0, 22.0, t)) : -0.42));
	bool walks = t < 8.0 || (t > 14.0 && t < 22.0);
	float bob = walks ? 0.010 * abs(sin(clock * 3.6)) : 0.003 * sin(clock * 1.1);
	vec2 q = (p - vec2(x, -0.30 + bob)) / 1.38;
	float head = blob(q - vec2(0.0, 0.335), vec2(0.075, 0.098));
	// 안전모 챙
	float cap = max(blob(q - vec2(0.0, 0.365), vec2(0.108, 0.095)), -(q.y - 0.355) * 8.0);
	vec2 bq = abs(q - vec2(0.0, -0.02)) - vec2(0.130 - 0.10 * max(q.y - 0.10, 0.0), 0.185);
	float body = (length(max(bq, 0.0)) + min(max(bq.x, bq.y), 0.0) - 0.062) * 9.0;
	body = min(body, (length(max(abs(q - vec2(0.0, 0.235)) - vec2(0.030, 0.05), 0.0)) - 0.012) * 9.0);
	float arm = 9.0;
	if (!walks && t < 14.0) {
		// 종이컵을 들어 한 모금
		float lift = smoothstep(9.0, 10.0, t) * (1.0 - smoothstep(12.0, 13.0, t));
		vec2 hand = mix(vec2(0.20, 0.02), vec2(0.10, 0.29), lift);
		arm = min(blob(q - hand, vec2(0.045, 0.05)), blob(q - mix(vec2(0.18, 0.02), vec2(0.17, 0.13), lift), vec2(0.055, 0.12)));
	}
	float d = min(min(head, cap), min(body, arm));
	float soft = 0.16;
	c *= mix(0.055, 1.0, smoothstep(-soft, soft, d));
	// 반쯤 내린 블라인드와 간유리
	float slat = smoothstep(0.30, 0.5, abs(fract(p.y * 26.0) - 0.5));
	c *= mix(1.0, 0.45 + 0.55 * slat, step(0.27, p.y));
	c *= 0.93 + 0.10 * hash(floor(UV * vec2(190.0, 110.0)));
	c *= 0.80 + 0.20 * smoothstep(0.0, 0.05, min(size.x * 0.5 - abs(p.x), size.y * 0.5 - abs(p.y)));
	ALBEDO = c * 1.9 * level;
}
