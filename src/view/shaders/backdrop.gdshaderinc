// 밤하늘과 아주 먼 도시. 지평선에 도시 불빛이 부옇게 비치고, 그 앞에 먼 동네의 실루엣이 선다.
#include "res://src/view/shaders/night.gdshaderinc"

vec3 backdrop(vec3 way, vec3 eye, vec2 seed) {
	const vec3 HIGH = vec3(0.0022, 0.0046, 0.0105);
	float y = way.y;
	vec3 c = mix(HAZE * 1.15, HIGH, smoothstep(-0.01, 0.42, y));
	// 큰 도시 쪽 하늘이 조금 더 밝다
	float turn = atan(way.x, -way.z);
	float city = 0.5 + 0.5 * cos(turn - 0.55);
	c += vec3(0.030, 0.0185, 0.0115) * exp(-max(y, 0.0) * 9.0) * (0.35 + 0.65 * city * city);
	// 새벽: 위는 푸르게 옅어지고 지평선에 누런 띠가 선다
	c += dawn * (vec3(0.014, 0.026, 0.050) + vec3(0.105, 0.080, 0.062) * exp(-max(y, 0.0) * 5.0) * (0.45 + 0.55 * city));
	if (y > -0.02 && y < 0.085) {
		for (int k = 0; k < 2; k++) {
			float size = k == 0 ? 0.030 : 0.044;
			float u = turn / size + float(k) * 7.3;
			float id = floor(u);
			float f = fract(u);
			float h = hash1(id + float(k) * 31.0);
			float tall = (k == 0 ? 0.030 : 0.018) * (0.35 + h * h * 1.5);
			float gap = step(0.10, f) * step(f, 0.96) * step(0.18, hash1(id * 1.9 + 4.0));
			float in_b = gap * (1.0 - smoothstep(tall - 0.0007, tall + 0.0007, y));
			vec3 mass = mix(HAZE * 0.75, HAZE * 0.42, float(k)) + dawn * vec3(0.018, 0.024, 0.034);
			vec2 q = vec2(f * 9.0, y * (k == 0 ? 620.0 : 500.0));
			vec2 wid = floor(q);
			float lit = step(hash2(wid + id * 3.7), 0.13) * step(0.25, fract(q.x)) * step(0.35, fract(q.y));
			mass += lit * mix(vec3(0.20, 0.13, 0.065), vec3(0.13, 0.16, 0.17), step(0.6, hash2(wid * 1.3 + id)));
			c = mix(c, mass, in_b);
		}
	}
	// 별은 높은 데 드문드문
	if (y > 0.16) {
		vec2 s = vec2(turn * 40.0, y * 60.0);
		vec2 sid = floor(s);
		float star = step(0.972, hash2(sid)) * exp(-dot(fract(s) - 0.5, fract(s) - 0.5) * 90.0);
		c += vec3(0.32, 0.36, 0.42) * star * smoothstep(0.16, 0.5, y) * hash1(sid.x + sid.y * 7.0) * (1.0 - dawn);
	}
	// 어두운 데서 띠가 지지 않게
	c += (fract(sin(dot(seed, vec2(12.9898, 78.233))) * 43758.5453) - 0.5) * 0.0016;
	return max(c, vec3(0.0));
}
