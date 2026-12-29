shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;
// 둘레 동네의 건물. 상자 하나에 층과 창을 셈해 그린다. 창빛은 우리 세 동보다 어둡고 드문드문하다.
// INSTANCE_CUSTOM: x 집집마다 다른 값, y 불 켜진 비율, z 종류(0 아파트, 1 상가, 2 민무늬, 3 뒷문으로 보낸 동), w 사라진 정도
// 아파트의 z는 0~0.49까지 쓴다. 켜진 집 가운데 이상한 집의 비율(0.49면 모두)이다. 그런 집은 불 꺼진 창가에 누가 서 있다
#include "res://src/view/shaders/night.gdshaderinc"
uniform float sent = 0.0;          // 뒷문으로 보낸 수. 먼 동의 창이 이만큼 켜진다
uniform float level = 1.0;
varying flat vec4 data;
varying flat vec3 size;
varying vec3 lp;
varying flat vec3 ln;
varying flat vec3 wn;

void vertex() {
	data = INSTANCE_CUSTOM;
	size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	lp = (VERTEX + vec3(0.0, 0.5, 0.0)) * size;
	ln = NORMAL;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	if (data.w > 0.0) {
		float dd = fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715))));
		if (dd < data.w) discard;
	}
	float seed = data.x;
	int kind = int(data.z + 0.5);
	float tone = hash1(seed * 3.1);
	vec3 wall = mix(vec3(0.165, 0.150, 0.128), vec3(0.120, 0.135, 0.145), tone) * (0.8 + 0.4 * hash1(seed * 7.7));
	vec3 c = wall;
	vec3 glow = vec3(0.0);
	float rough = 0.9;
	if (ln.y > 0.5) {
		// 옥상: 둘레 턱과 방수 칠
		vec2 e = size.xz * 0.5 - abs(lp.xz);
		c = mix(vec3(0.060, 0.082, 0.076) * (0.75 + 0.5 * hash1(seed * 5.3)), wall * 1.3, step(min(e.x, e.y), 0.09));
		// 도시 불빛을 받은 하늘이 옥상에도 앉는다. 위에서 내려다봐도 새까만 판이 되지 않는다
		glow = c * vec3(0.105, 0.140, 0.195);
	} else if (kind != 2) {
		bool front = abs(ln.z) > 0.5;
		float along = front ? lp.x + size.x * 0.5 : lp.z + size.z * 0.5;
		float width = front ? size.x : size.z;
		float tall = kind == 1 ? 0.62 : 0.50;
		float wide = kind == 1 ? 0.80 : 0.62;
		float n = max(floor(width / wide), 1.0);
		wide = width / n;
		vec2 g = vec2(along / wide, lp.y / tall);
		vec2 id = floor(g);
		vec2 f = fract(g);
		vec2 px = fwidth(g);
		float far = smoothstep(0.45, 1.1, max(px.x, px.y));
		float detail = 1.0 - smoothstep(0.08, 0.29, max(px.x, px.y));
		float joint = 1.0 - smoothstep(0.012, 0.055 + px.y, min(f.y, 1.0 - f.y));
		float drip = hash2(vec2(floor(g.x * 17.0), id.y + seed)) * (1.0 - smoothstep(0.0, 0.12, abs(abs(f.x - 0.5) - 0.34)));
		c *= 1.0 - detail * (0.36 * joint + 0.33 * drip * step(f.y, 0.29));
		float floors = floor(size.y / tall + 0.01);
		bool has = front || kind == 1;
		if (has && id.y < floors) {
			vec2 q = abs(f - vec2(0.5, 0.54)) - (kind == 1 ? vec2(0.42, 0.27) : vec2(0.36, 0.25));
			vec2 sm = smoothstep(px, -px, q);
			float pane = sm.x * sm.y;
			float side_id = ln.x * 13.0 + ln.z * 29.0;
			float r = hash2(id + vec2(seed * 91.0, side_id));
			float lit = step(r, data.y);
			if (kind == 3) {
				float order = mod((id.y * n + id.x) * 47.0 + 13.0, 101.0);
				lit = ln.z > 0.5 ? step(order, sent - 0.5) : 0.0;
			}
			float pick = hash2(id * 1.7 + seed);
			vec3 lamp = mix(vec3(1.0, 0.66, 0.34), vec3(0.95, 0.90, 0.72), step(0.55, pick));
			lamp = mix(lamp, vec3(0.62, 0.86, 1.0), step(0.84, pick));
			if (kind == 3) lamp = vec3(0.50, 0.72, 0.70);
			float curtain = 0.45 + 0.55 * smoothstep(0.0, 0.10, abs(f.x - 0.5) - 0.10 * hash1(r * 31.0));
			float b = lit * (0.35 + 0.65 * hash1(r * 77.0)) * (kind == 3 ? 1.6 : 0.85);
			glow = lamp * pane * b * curtain;
			glow = mix(glow, lamp * b * 0.42, far);
			if (kind == 0 && data.z > 0.0 && lit > 0.5 && hash2(id * 3.1 + seed * 5.0) < data.z * 2.05) {
				vec2 m = (f - vec2(0.5, 0.52)) * vec2(wide, tall);
				float man = min(length(m - vec2(0.0, 0.050)) - 0.034, max(abs(m.x) - 0.064, m.y - 0.010));
				vec3 dim = vec3(0.30, 0.42, 0.47) * 0.42;
				glow = mix(dim * pane * (1.0 - 0.94 * smoothstep(0.006, -0.006, man)), dim * 0.30, far);
			}
			c = mix(c, vec3(0.012, 0.016, 0.020), pane * (1.0 - far * 0.5));
			rough = mix(rough, 0.25, pane);
			// 베란다 턱이 층마다 가로줄을 만든다
			float sill = smoothstep(0.17, 0.10, f.y) * (1.0 - far);
			c = mix(c, wall * 1.35, sill);
			if (kind == 0 && mod(id.x, 4.0) > 2.5) c *= 0.82;
		}
		if (kind == 1 && front && lp.y < 0.75) {
			// 1층 가게 불과 간판. 반은 문을 닫았다
			float w = 1.45;
			float cell = floor(along / w);
			float u = fract(along / w);
			float shop = hash2(vec2(cell, seed * 17.0));
			float open_ = step(0.52, shop);
			vec3 sign_c = shop < 0.66 ? vec3(0.95, 0.22, 0.10) : (shop < 0.80 ? vec3(0.10, 0.62, 0.42) : vec3(0.95, 0.80, 0.50));
			float board = step(0.50, lp.y) * step(lp.y, 0.70) * step(0.05, u) * step(u, 0.95);
			float letters = step(0.55, lp.y) * step(lp.y, 0.65) * step(0.2, u) * step(u, 0.8) * step(0.35, fract(u * 9.0)) * (1.0 - smoothstep(0.02, 0.10, fwidth(along)));
			float pane = step(0.06, lp.y) * step(lp.y, 0.45) * step(0.08, u) * step(u, 0.92) * step(0.10, fract(u * 3.0));
			float depth = 0.45 + 0.55 * smoothstep(0.05, 0.45, lp.y);
			c = mix(c * 0.6, vec3(0.03), pane);
			glow = open_ * (board * mix(sign_c * 0.75, vec3(1.3, 1.25, 1.1), letters) + pane * depth * vec3(1.0, 0.74, 0.44) * (0.35 + 0.5 * hash1(shop * 31.0)));
		}
		if (!front && kind == 0) {
			// 옆벽의 색 띠
			float y = size.y - lp.y;
			c = mix(c, mix(vec3(0.14, 0.07, 0.035), vec3(0.03, 0.09, 0.08), step(0.5, tone)), step(1.2, y) * step(y, 1.45));
		}
	}
	// 아래쪽에는 길의 불빛이 옅게 닿는다
	float street = exp(-lp.y * 1.5);
	// 구름에 되비친 도시 불빛. 창이 꺼진 벽도 층이 읽힌다
	glow += c * (vec3(0.118, 0.170, 0.206) * max(dot(wn, vec3(0.322, 0.221, 0.920)), 0.0) + dawn * vec3(0.24, 0.30, 0.37));
	ALBEDO = c;
	ROUGHNESS = rough;
	SPECULAR = 0.3;
	EMISSION = glow * level + (kind == 2 ? vec3(0.0) : c * SODIUM * street * 0.9);
}
