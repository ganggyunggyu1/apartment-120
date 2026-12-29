shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// 창밖 풍경. 15층 × 8집 아파트가 진행 표시다. 집마다 상태는 homes 텍스처에서 읽는다.
// homes: R은 상태(0 아직, 1 정상, 2 이상, 3 빈집) × 60/255, G는 불 밝기, B는 집마다 다른 값
uniform sampler2D homes : filter_nearest, repeat_disable;
uniform vec2 origin = vec2(6.58, 0.86);   // 아파트 왼쪽 아래(월드 x, y)
uniform float floor_h = 0.25;
uniform float house_w = 0.80;
uniform float stair_w = 0.15;
uniform float mood = 0.0;                 // 1이면 물든 결말의 창밖
varying vec2 w;

float box(vec2 p, vec2 a, vec2 b, vec2 aa) {
	vec2 lo = smoothstep(a - aa, a + aa, p);
	vec2 hi = 1.0 - smoothstep(b - aa, b + aa, p);
	return lo.x * lo.y * hi.x * hi.y;
}
float hash(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5453); }

void vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xy; }

void fragment() {
	vec2 aa = max(fwidth(w), vec2(0.0005)) * 0.6;
	float up = (w.y - 0.7) / 4.2;
	// 밤하늘: 청록 검정에서 지평선의 뿌연 불빛까지
	vec3 c = mix(vec3(0.062, 0.092, 0.094), vec3(0.010, 0.021, 0.026), smoothstep(-0.05, 0.80, up));
	// 멀리 선 동들. 아직 아무도 안 산다. (왼쪽, 오른쪽, 높이, 밝기)
	const vec4 far[7] = vec4[7](
		vec4(3.2, 4.55, 1.9, 0.6), vec4(12.6, 14.3, 2.15, 0.6), vec4(15.9, 17.2, 2.5, 0.6),
		vec4(4.72, 6.05, 3.55, 1.0), vec4(13.95, 15.05, 3.25, 1.0), vec4(16.05, 17.4, 3.75, 1.0), vec4(3.3, 4.1, 2.9, 1.0));
	for (int i = 0; i < 7; i++) {
		vec4 f = far[i];
		float block = box(w, vec2(f.x, 0.0), vec2(f.y, f.z), aa);
		block = max(block, box(w, vec2(mix(f.x, f.y, 0.35), 0.0), vec2(mix(f.x, f.y, 0.6), f.z + 0.10), aa));
		vec2 cell = (w - f.xy * vec2(1.0, 0.0)) / vec2(0.19, 0.145);
		float pane = box(fract(cell), vec2(0.16, 0.30), vec2(0.84, 0.78), aa / vec2(0.19, 0.145)) * step(w.y, f.z - 0.05);
		vec3 face = mix(vec3(0.044, 0.066, 0.069), vec3(0.030, 0.049, 0.053), f.w);
		c = mix(c, face * (1.0 - 0.38 * pane), block);
	}
	// 공사 중인 크레인
	float crane = box(w, vec2(15.32, 0.0), vec2(15.36, 4.15), aa);
	crane = max(crane, box(w, vec2(14.35, 4.02), vec2(16.6, 4.06), aa));
	float wire = abs((w.y - 4.05) - 0.30 * max(0.0, 1.0 - abs(w.x - 15.34) / 0.95));
	crane = max(crane, (1.0 - smoothstep(0.010, 0.010 + aa.y, wire)) * step(abs(w.x - 15.34), 0.95));
	c = mix(c, vec3(0.012, 0.022, 0.026), clamp(crane, 0.0, 1.0));

	// ---- 우리 아파트
	float pair_w = house_w * 2.0 + stair_w;
	vec2 b = w - origin;
	float width = pair_w * 4.0;
	float height = floor_h * 15.0;
	vec3 wall = vec3(0.110, 0.142, 0.143);
	float body = box(b, vec2(-0.10, -0.6), vec2(width + 0.10, height + 0.07), aa);
	float roof = max(box(b, vec2(pair_w * 0.72, height), vec2(pair_w * 1.28, height + 0.20), aa),
		box(b, vec2(pair_w * 2.72, height), vec2(pair_w * 3.28, height + 0.20), aa));
	c = mix(c, wall * 0.62, roof);
	c = mix(c, wall, body);
	c = mix(c, wall * 1.28, box(b, vec2(-0.13, height + 0.03), vec2(width + 0.13, height + 0.075), aa));
	if (b.x > 0.0 && b.x < width && b.y > 0.0 && b.y < height) {
		float pair = floor(b.x / pair_w);
		float x = b.x - pair * pair_w;
		float fy = b.y / floor_h;
		float story = floor(fy);
		float v = fract(fy);
		float av = aa.y / floor_h;
		if (x > house_w && x < house_w + stair_w) {
			// 계단실
			float s = (x - house_w) / stair_w;
			c = wall * 0.74;
			c = mix(c, vec3(0.022, 0.034, 0.037), box(vec2(s, fract(fy + 0.5)), vec2(0.25, 0.30), vec2(0.75, 0.72), vec2(aa.x / stair_w, av)));
		} else {
			float right = step(house_w, x);
			float u = (x - right * (house_w + stair_w)) / house_w;
			u = mix(u, 1.0 - u, right);     // 두 집은 계단을 두고 마주 본다
			float au = aa.x / house_w;
			vec2 a2 = vec2(au, av);
			vec2 uv = vec2(u, v);
			vec4 home = texelFetch(homes, ivec2(int(pair) * 2 + int(right), int(story)), 0);
			float state = floor(home.r * 255.0 / 60.0 + 0.5);
			float bright = home.g;
			float rnd = home.b;
			// 층 사이 띠와 난간
			c = wall * (1.0 + 0.10 * smoothstep(0.93, 0.97, v));
			float big = box(uv, vec2(0.08, 0.22), vec2(0.70, 0.86), a2);
			float small = box(uv, vec2(0.78, 0.36), vec2(0.93, 0.80), a2);
			vec3 dark = vec3(0.018, 0.031, 0.035) * (0.85 + 0.4 * rnd);
			vec3 pane = dark;
			vec3 pane2 = dark;
			// 켜진 집: 형광등이나 백열등. 커튼을 친 정도가 집마다 다르다.
			vec3 warm = mix(vec3(1.0, 0.72, 0.36), vec3(0.93, 0.88, 0.62), step(0.45, rnd));
			float curtain = smoothstep(0.0, 0.02, abs(u - 0.39) - mix(0.10, 0.30, fract(rnd * 7.0)));
			vec3 lit = warm * mix(1.0, 0.66, curtain) * (0.90 + 0.18 * v);
			pane = mix(pane, lit, bright);
			pane2 = mix(pane2, warm * 0.55, bright * step(0.35, fract(rnd * 13.0)));
			if (state > 1.5 && state < 2.5) {
				// 불 꺼진 창가에 서서 공장을 보는 사람. 유리만 바깥 빛에 희미하다.
				vec3 glass = vec3(0.150, 0.215, 0.220);
				pane = mix(mix(pane, glass, 1.0 - bright), lit, bright);
				vec2 m = vec2((u - 0.39) * house_w, (v - 0.22) * floor_h);
				float s = floor_h * 0.64;
				float head = 1.0 - smoothstep(0.0, aa.x * 1.6, length((m - vec2(0.0, s * 0.80)) * vec2(1.0, 0.86)) - s * 0.135);
				float sh = abs(m.x);
				float torso = (1.0 - smoothstep(s * 0.225, s * 0.225 + aa.x * 1.6, sh + max(0.0, (m.y - s * 0.50)) * 0.75)) * (1.0 - smoothstep(s * 0.64, s * 0.64 + aa.y * 1.6, m.y));
				float man = clamp(max(head, torso), 0.0, 1.0);
				pane = mix(pane, vec3(0.002, 0.005, 0.006), man * (1.0 - bright * 0.4));
			}
			if (state > 2.5) {
				// 빈집: 새 유리에 붙인 테이프가 그대로다
				vec2 m = vec2((u - 0.39) / 0.31, (v - 0.54) / 0.32);
				float tape = 1.0 - smoothstep(0.07, 0.07 + av * 3.0, min(abs(m.x - m.y), abs(m.x + m.y)));
				pane = mix(vec3(0.006, 0.010, 0.012), wall * 1.25, tape * 0.9);
			}
			// 창살
			float mull = 1.0 - smoothstep(0.006, 0.006 + au, abs(fract((u - 0.08) / 0.155 + 0.5) - 0.5) * 0.155);
			pane *= 1.0 - 0.45 * mull * step(2.5 * au, 0.06);
			c = mix(c, pane, big);
			c = mix(c, pane2, small);
			// 베란다 난간
			float rail = box(uv, vec2(0.05, 0.10), vec2(0.73, 0.22), a2);
			c = mix(c, wall * 0.78, rail);
			float edge = 1.0 - smoothstep(0.012, 0.012 + au, u);
			c = mix(c, wall * 0.80, edge);
		}
	}
	// 앞에 선 나무와 가로등 불빛
	float tree = 0.16 * sin(w.x * 5.1) + 0.10 * sin(w.x * 11.7 + 1.0) + 0.05 * sin(w.x * 23.0);
	float leaf = 1.0 - smoothstep(0.0, 0.02, w.y - (0.70 + tree * 0.5));
	c = mix(c, vec3(0.007, 0.014, 0.015), leaf);
	ALBEDO = c;
}
