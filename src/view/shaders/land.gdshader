shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// 공장 둘레의 땅. 길과 인도, 단지 안마당, 축대를 자리로 그리고 가로등 빛을 셈해 얹는다.
// 화면을 넓게 덮으므로 등 계산에 맡기지 않고 밤하늘 빛까지 여기서 셈한다.
#include "res://src/view/shaders/night.gdshaderinc"
#include "res://src/view/shaders/cut.gdshaderinc"
uniform sampler2D cloud : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D speck : filter_linear_mipmap_anisotropic, repeat_enable;
const int ROADS = 10;
uniform vec4 roads[ROADS];     // 0이면 x쪽 길, 1이면 z쪽 길 / 가운데 / 반 폭 / 0 윗동네, 1 아랫길
uniform vec4 spans[ROADS];     // 길이 놓인 처음과 끝, 가로등 색(0 주황, 1 푸른 흰빛)
uniform vec4 lots[4];          // 포장한 단지 마당(x0, z0, x1, z1)
uniform vec3 tower_light = vec3(0.0);   // 세 동의 창빛 정도
uniform sampler2D windows_101 : filter_nearest, repeat_disable;
uniform sampler2D windows_102 : filter_nearest, repeat_disable;
uniform sampler2D windows_103 : filter_nearest, repeat_disable;
varying vec3 w;
varying vec3 wn;

void vertex() {
	w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

float band(float d, float half_width, float aa) { return 1.0 - smoothstep(half_width - aa, half_width + aa, abs(d)); }

// 물에 비친 시선이 동 앞면과 만나는 층과 호수. Tower.xf와 home_at의 축척을 쓴다.
float window_image(vec2 p, vec2 ray) {
	int block = p.x < 4.2 ? 1 : (p.x > 15.9 ? 2 : 0);
	vec2 center = block == 0 ? vec2(10.0, -3.25) : (block == 1 ? vec2(-1.6, -4.35) : vec2(21.8, -4.55));
	float sn = block == 0 ? 0.0 : (block == 1 ? 0.173648 : -0.173648);
	float cs = block == 0 ? 1.0 : 0.984808;
	mat2 local = mat2(vec2(cs, sn), vec2(-sn, cs));
	vec2 d = local * (p - center);
	vec2 v = local * ray;
	float h = (d.y + 0.129) / max(-v.y, 0.01);
	float x = d.x + v.x * h + 4.972;
	float pair = floor(x / 2.486);
	float side = step(1.243, x - pair * 2.486);
	float dx = x - pair * 2.486 - side * 1.386 - 0.418;
	float row = (h - 0.242) / 0.528;
	ivec2 cell = ivec2(int(pair * 2.0 + side), int(floor(row)));
	if (x < 0.0 || x >= 9.944 || row < 0.0 || row >= 15.0 || v.y >= 0.0) return 0.0;
	float b = block == 0 ? texelFetch(windows_101, cell, 0).r :
		(block == 1 ? texelFetch(windows_102, cell, 0).r : texelFetch(windows_103, cell, 0).r);
	return b * (1.0 - smoothstep(0.025, 0.22, abs(dx))) * (1.0 - smoothstep(0.20, 0.50, abs(fract(row) - 0.5)));
}

float streak(vec2 offset, vec2 axis) {
	vec2 d = vec2(dot(offset, vec2(-axis.y, axis.x)), dot(offset, axis));
	return exp(-dot(d * d, vec2(58.0, 0.48)));
}

void fragment() {
	if (!FRONT_FACING) {
		ALBEDO = vec3(0.0006);
	} else {
		if (blocks_pit(w, CAMERA_POSITION_WORLD)) discard;
		vec2 p = w.xz;
		float aa = max(fwidth(p.x) + fwidth(p.y), 0.001) * 0.7;
		float big = texture(cloud, p * 0.031).r;
		float mid = texture(cloud, p * 0.21 + 0.3).r;
		float fine = texture(speck, p * 0.9).r;
		vec3 c;
		vec3 n = normalize(wn);
		vec3 glow = vec3(0.0);
		vec3 night = NIGHT + dawn * vec3(0.26, 0.31, 0.38);
		if (n.y < 0.5) {
			// 축대: 비스듬히 맞물린 견치돌
			vec2 q = vec2(w.x, w.y) / 0.62;
			vec2 r = vec2(q.x + q.y, q.x - q.y) * 0.7071;
			vec2 id = floor(r);
			vec2 f = abs(fract(r) - 0.5);
			float edge = max(f.x, f.y);
			float groove = smoothstep(0.42, 0.49, edge);
			c = vec3(0.115, 0.118, 0.118) * (0.62 + 0.55 * hash2(id) + 0.5 * (fine - 0.5)) * (1.0 - 0.72 * groove);
			c *= 0.55 + 0.45 * smoothstep(-2.4, 3.2, w.y);
			float damp = smoothstep(0.52, 0.70, texture(cloud, vec2(w.x * 0.19, w.y * 0.05)).r);
			c *= 1.0 - 0.45 * damp;
			// 아랫길 가로등이 돌에 번진다
			float k = (w.x - LAMP_GAP * 0.5) / LAMP_GAP;
			float dx = (k - round(k)) * LAMP_GAP;
			glow = SODIUM * 1.3 * exp(-dx * dx * 0.30 - (w.y + 1.0) * (w.y + 1.0) * 0.20);
			ALBEDO = c * (night * 0.45 + glow);
		} else {
			float lower = step(w.y, 0.0);
			// 바탕: 겨울 잔디와 흙
			c = mix(vec3(0.030, 0.034, 0.022), vec3(0.052, 0.046, 0.030), smoothstep(0.35, 0.65, big * 0.6 + mid * 0.45)) * (0.55 + 0.85 * fine);
			vec2 ray = (p - CAMERA_POSITION_WORLD.xz) / max(0.5, CAMERA_POSITION_WORLD.y - w.y);
			vec2 axis = ray / max(length(ray), 0.01);
			float water = smoothstep(0.31, 0.52, mid * 0.38 + big * 0.62);
			vec2 ripple = vec2(fine - 0.5, mid - 0.5) * 0.035;
			vec3 mirror = vec3(0.0);
			float paved = 0.0;
			// 단지 마당
			for (int i = 0; i < 4; i++) {
				vec2 lo = lots[i].xy;
				vec2 hi = lots[i].zw;
				float inside = min(min(p.x - lo.x, hi.x - p.x), min(p.y - lo.y, hi.y - p.y));
				float on = smoothstep(-aa, aa, inside) * (1.0 - lower);
				vec3 yard = vec3(0.048, 0.051, 0.054) * (0.72 + 0.5 * mid + 0.4 * (fine - 0.5));
				float curb = band(inside - 0.04, 0.045, aa);
				yard = mix(yard, vec3(0.13), curb);
				c = mix(c, yard, on);
				paved = max(paved, on);
			}
			float road_on = 0.0;
			for (int i = 0; i < ROADS; i++) {
				vec4 r = roads[i];
				if (r.z <= 0.0 || abs(r.w - lower) > 0.5) continue;
				float along = r.x < 0.5 ? p.x : p.y;
				float side = (r.x < 0.5 ? p.y : p.x) - r.y;
				if (along < spans[i].x || along > spans[i].y) continue;
				float d = abs(side);
				if (d > r.z + 5.0) continue;
				float on = 1.0 - smoothstep(r.z - aa, r.z + aa, d);
				float walk = (1.0 - smoothstep(r.z + 0.75 - aa, r.z + 0.75 + aa, d)) * (1.0 - on) * (1.0 - road_on);
				vec3 tar = vec3(0.026, 0.028, 0.031) * (0.70 + 0.5 * mid + 0.5 * (fine - 0.5));
				// 바퀴가 다닌 자리는 반들거린다
				float lane = r.z > 2.4 ? 1.12 : r.z;
				float wheel = band(abs(fract(d / lane) - 0.5) - 0.26, 0.10, 0.08);
				tar *= 1.0 + 0.25 * wheel;
				vec3 white = vec3(0.30, 0.30, 0.28);
				float dash = step(fract(along / 2.2), 0.45);
				float yellow = r.z > 2.4 ? max(band(d - 0.055, 0.022, aa), 0.0) : band(side, 0.022, aa);
				float marks = 0.0;
				if (r.z > 2.4) marks = max(band(d - lane, 0.022, aa) * dash, band(d - lane * 2.0, 0.022, aa) * dash);
				marks = max(marks, band(d - r.z + 0.16, 0.018, aa));
				// 차로마다 두 줄과 길가에만 물이 고인다. 차선은 반사 위에 그린다.
				float rut = abs(abs(fract(d / lane) - 0.5) - 0.26);
				float wet = max(1.0 - smoothstep(0.005, 0.024, rut),
					1.0 - smoothstep(0.004, 0.018, abs((r.z - d) / lane - 0.054)));
				float film = wet * (0.55 + 0.45 * water);
				tar *= 1.0 - 0.16 * film;
				mirror *= 1.0 - on;
				tar = mix(tar, white, marks * 0.8);
				tar = mix(tar, vec3(0.34, 0.20, 0.03), yellow * 0.8);
				c = mix(c, vec3(0.085, 0.084, 0.082) * (0.7 + 0.6 * mid), walk);
				c = mix(c, tar, on);
				road_on = max(road_on, on);
				// 가로등: 길 양쪽에 번갈아 선다
				float k = round((along - LAMP_GAP * 0.5) / LAMP_GAP);
				for (int j = 0; j < 2; j++) {
					float kk = j == 0 ? k : k + (along > k * LAMP_GAP + LAMP_GAP * 0.5 ? 1.0 : -1.0);
					float s = mod(kk, 2.0) < 0.5 ? 1.0 : -1.0;
					vec2 to = vec2(along - kk * LAMP_GAP - LAMP_GAP * 0.5, side - s * (r.z - 0.25));
					float q = dot(to, to);
					vec2 delta = (r.x < 0.5 ? to : to.yx) + ray * 1.87 + ripple;
					float stripe = streak(delta, axis) + 0.55 * streak((r.x < 0.5 ? to : to.yx) + ripple, axis);
					mirror += SODIUM * stripe * film * on * (1.0 - max(marks, yellow)) * 0.58;
					glow += mix(SODIUM * 2.6, MERCURY * 1.15, spans[i].z) * (exp(-q * 0.55) + 0.30 * exp(-q * 0.13));
				}
			}
			// 납품한 집의 창빛이 동 앞마당에 번진다
			if (lower < 0.5) {
				vec3 dx = (vec3(p.x) - vec3(10.0, -1.6, 21.8)) / 5.2;
				vec3 dz = (vec3(p.y) - vec3(-2.6, -3.6, -3.8)) / 1.5;
				glow += vec3(1.0, 0.60, 0.26) * dot(tower_light, exp(-dx * dx * dx * dx - dz * dz)) * 0.9;
				// 앞마당 가로등
				float kx = clamp(round((p.x + 6.0) / 4.0), 0.0, 8.0) * 4.0 - 6.0;
				vec2 to = vec2(p.x - kx, p.y + 2.42);
				if (p.y > -6.4 && p.y < -1.9 && paved > 0.0) {
					vec2 bulb = vec2(p.x, p.y + 2.102) + ray * 1.045 + ripple;
					bulb.x -= clamp(round((bulb.x + 6.0) / 4.0), 0.0, 8.0) * 4.0 - 6.0;
					mirror += SODIUM * (0.42 * streak(bulb, axis) + 0.10 * streak(to + ripple, axis));
					vec2 door = p + ray * 0.396 + ripple - vec2(10.0, -3.18);
					door.x -= clamp(round(door.x / 2.486 - 0.5), -2.0, 1.0) * 2.486 + 1.243;
					mirror += vec3(1.0, 0.64, 0.32) * 0.68 * streak(door, axis);
					vec2 image = p + ripple;
					float windows = window_image(image, ray) * 0.40;
					windows += window_image(image + axis * 0.18, ray) * 0.32;
					windows += window_image(image + axis * 0.36, ray) * 0.18;
					windows += window_image(image + axis * 0.54, ray) * 0.10;
					mirror += vec3(1.0, 0.57, 0.24) * 0.48 * windows;
					mirror *= water * paved * (1.0 - road_on);
				}
				glow += SODIUM * 1.25 * (exp(-dot(to, to) * 1.6) + 0.35 * exp(-dot(to, to) * 0.35));
			}
			ALBEDO = c * (night + glow) + mirror;
		}
	}
}
