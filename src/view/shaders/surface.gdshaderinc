// 모든 모형이 같이 쓰는 겉. 색은 꼭짓점 색, 재질은 꼭짓점 색의 알파(번호*8+4)로 고른다.
// UV.x는 모서리 정도, UV.y는 조각마다 다른 값.
#include "res://src/view/shaders/pool.gdshaderinc"
uniform sampler2D cloud : filter_linear_mipmap, repeat_enable;
uniform sampler2D speck : filter_linear_mipmap, repeat_enable;
uniform sampler2D scratch : filter_linear_mipmap, repeat_enable;
uniform sampler2D n_cast : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D n_rough : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float wear = 0.6;
uniform float grime = 0.8;
uniform float tex_scale = 1.0;
uniform float glow = 1.0;
uniform float dim = 1.0;

varying vec3 lp;
varying vec3 ln;
varying vec4 ink;
varying flat vec3 bx;
varying flat vec3 by;
varying flat vec3 bz;

struct Skin {
	vec3 albedo;
	vec3 normal;
	float rough;
	float metal;
	float spec;
	vec3 emit;
};

vec3 to_linear(vec3 c) { return pow(c, vec3(2.2)); }

Skin make_skin(vec2 uv, float up) {
	Skin s;
	int kind = int(ink.a * 255.0 + 0.5) / 8;
	vec3 w = abs(ln);
	vec2 p;
	vec3 t; vec3 b;
	if (w.y >= max(w.x, w.z)) { p = lp.xz; t = vec3(1,0,0); b = vec3(0,0,1); }
	else if (w.x > w.z) { p = lp.zy; t = vec3(0,0,1); b = vec3(0,1,0); }
	else { p = lp.xy; t = vec3(1,0,0); b = vec3(0,1,0); }
	p = p * tex_scale + vec2(uv.y * 7.31, uv.y * 3.17);
	float big = texture(cloud, p * 0.33).r;
	float mid = texture(cloud, p * 1.4 + 0.3).r;
	float fine = texture(speck, p * 1.1).r;
	float cut = texture(scratch, p * 0.6).r;
	vec3 base = to_linear(ink.rgb) * (0.94 + 0.12 * uv.y);
	vec2 nm = vec2(0.0);
	s.emit = vec3(0.0);
	s.spec = 0.5;
	s.metal = 0.0;
	s.rough = 0.5;
	float dirt = smoothstep(0.42, 0.82, big * 0.65 + mid * 0.45) * grime;
	if (kind == 0) {
		// 칠한 철판: 긁힌 데와 모서리에서 쇠가 드러난다
		nm = (texture(n_cast, p * 1.6).xy * 2.0 - 1.0) * 0.16;
		float chip = smoothstep(0.80, 0.90, uv.x * 0.42 + mid * 0.42 + fine * 0.26) * wear;
		float line = smoothstep(0.35, 0.8, cut) * wear * 0.55;
		float bare = clamp(chip + line * smoothstep(0.5, 0.65, big), 0.0, 1.0);
		vec3 c = base * (0.90 + 0.22 * big);
		c = mix(c, c * vec3(0.50, 0.43, 0.34), dirt * 0.55);
		c = mix(c, base * 1.18 + 0.01, line * 0.35);
		s.rough = mix(0.40, 0.66, dirt) + 0.14 * (fine - 0.5);
		s.metal = bare * 0.85;
		s.albedo = mix(c, vec3(0.30, 0.27, 0.24) * (0.7 + 0.6 * fine), bare);
		s.rough = mix(s.rough, 0.42, bare);
		nm += (vec2(dFdx(bare), dFdy(bare))) * 0.4;
	} else if (kind == 1) {
		// 주물
		nm = (texture(n_cast, p * 3.0).xy * 2.0 - 1.0) * 0.42;
		float rub = smoothstep(0.72, 0.92, uv.x * 0.5 + mid * 0.5) * wear;
		s.albedo = mix(base * (0.72 + 0.5 * mid), vec3(0.36), rub * 0.7);
		s.metal = 0.35 + 0.5 * rub;
		s.rough = 0.62 - 0.2 * rub + 0.2 * (fine - 0.5);
	} else if (kind == 2) {
		// 갈아 낸 쇠
		float brush = texture(speck, p * vec2(0.35, 9.0)).r;
		nm = vec2(0.0, (brush - 0.5) * 0.12) + (texture(n_cast, p * 1.1).xy * 2.0 - 1.0) * 0.07;
		s.albedo = base * (0.82 + 0.30 * brush) * (1.0 - 0.35 * dirt);
		s.metal = 1.0 - 0.45 * dirt;
		s.rough = 0.30 + 0.16 * brush + 0.25 * dirt - 0.10 * cut;
	} else if (kind == 3) {
		s.albedo = base * (0.95 + 0.1 * big);
		s.metal = 1.0;
		s.rough = 0.12 + 0.10 * big + 0.16 * dirt + 0.1 * cut;
	} else if (kind == 4) {
		// 구리
		s.albedo = base * (0.80 + 0.40 * mid);
		s.metal = 1.0;
		s.rough = 0.26 + 0.16 * fine;
	} else if (kind == 5) {
		// 플라스틱
		nm = (texture(n_cast, p * 4.0).xy * 2.0 - 1.0) * 0.05;
		s.albedo = base * (0.95 + 0.10 * big) * (1.0 - 0.30 * dirt);
		s.rough = 0.36 + 0.10 * fine + 0.2 * dirt;
	} else if (kind == 6) {
		// 고무
		nm = (texture(n_cast, p * 5.0).xy * 2.0 - 1.0) * 0.22;
		s.albedo = base * (0.80 + 0.40 * mid);
		s.rough = 0.80 + 0.15 * (fine - 0.5);
		s.spec = 0.35;
	} else if (kind == 7) {
		s.albedo = base * 0.6;
		s.rough = 0.05 + 0.08 * big;
		s.spec = 0.8;
	} else if (kind == 8) {
		s.albedo = base * 0.5;
		s.emit = base * 4.0 * glow;
	} else if (kind == 9) {
		s.albedo = base * (0.86 + 0.24 * mid) * (1.0 - 0.35 * dirt);
		nm = (texture(n_cast, p * 2.4).xy * 2.0 - 1.0) * 0.14;
		s.rough = 0.86;
		s.spec = 0.3;
	} else if (kind == 10) {
		// 나무
		vec2 q = w.x > 0.7 ? p.yx : p;
		float g = texture(cloud, q * vec2(0.22, 3.6)).r;
		float g2 = texture(speck, q * vec2(0.10, 2.2)).r;
		s.albedo = base * mix(0.55, 1.18, g * 0.6 + g2 * 0.5) * (1.0 - 0.4 * dirt);
		nm = vec2(0.0, (g2 - 0.5) * 0.35);
		s.rough = 0.72;
		s.spec = 0.35;
	} else if (kind == 11) {
		// 시멘트
		nm = (texture(n_rough, p * 0.9).xy * 2.0 - 1.0) * 0.13 + (texture(n_cast, p * 2.0).xy * 2.0 - 1.0) * 0.10;
		s.albedo = base * (0.70 + 0.42 * big + 0.16 * fine);
		s.albedo *= mix(vec3(1.0), vec3(0.62, 0.55, 0.46), dirt * 0.6);
		s.rough = 0.90;
		s.spec = 0.3;
	} else if (kind == 12) {
		// 빗금 경고띠
		float d = fract((p.x + p.y) * 4.5 / tex_scale);
		float aa = fwidth((p.x + p.y) * 4.5 / tex_scale);
		float stripe = smoothstep(0.5 - aa, 0.5 + aa, d) * (1.0 - smoothstep(1.0 - aa, 1.0, d));
		float worn = smoothstep(0.62, 0.80, mid * 0.6 + fine * 0.4 + 0.1) * wear;
		s.albedo = mix(base, vec3(0.014), stripe) * (0.85 + 0.3 * big);
		s.albedo = mix(s.albedo, vec3(0.13, 0.12, 0.11), worn * 0.6);
		s.rough = 0.5 + 0.3 * worn;
	} else if (kind == 13) {
		// 잎과 풀
		s.albedo = base * (0.45 + 0.75 * fine + 0.35 * mid);
		nm = (texture(n_rough, p * 2.0).xy * 2.0 - 1.0) * 0.5;
		s.rough = 0.92;
		s.spec = 0.2;
	} else if (kind == 14) {
		s.albedo = base;
		s.rough = 0.75;
	} else {
		s.albedo = base;
		s.rough = 0.15;
	}
	// 위로 향한 면에는 먼지가 앉는다
	float dust = smoothstep(0.75, 1.0, up) * smoothstep(0.45, 0.75, big) * grime * 0.16;
	s.albedo = mix(s.albedo, vec3(0.34, 0.30, 0.24), dust * (1.0 - s.metal * 0.6));
	s.rough = mix(s.rough, 0.85, dust * 1.5);
	s.albedo *= dim;
	vec3 n = normalize(ln + t * nm.x + b * nm.y);
	s.normal = normalize(bx * n.x + by * n.y + bz * n.z);
	return s;
}
