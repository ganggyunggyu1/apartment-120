shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;
// 기계의 겉. surface에 벗겨진 칠과 녹물, 마름모 철판, 흐르는 화면, 그리고 물든 정도(rot 0~3)를 더한다.
// 1은 얼룩, 2는 얼룩이 넓어지고 색이 빠짐, 3은 숯처럼 그을고 자홍 실금이 진다. 모양과 이름표는 끝까지 알아볼 수 있다.
#include "res://src/view/shaders/surface.gdshaderinc"
uniform float clock = 0.0;
instance uniform float rot : hint_range(0.0, 3.0) = 0.0;
instance uniform float beat : hint_range(0.0, 2.0) = 1.0;

vec2 side_of(out float upright) {
	vec3 w = abs(ln);
	upright = 1.0 - smoothstep(0.5, 0.8, w.y);
	if (w.y >= max(w.x, w.z)) return lp.xz;
	return w.x > w.z ? lp.zy : lp.xy;
}

vec2 hash2(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453);
}

// 갈라진 금까지의 거리
float crack_at(vec2 p) {
	vec2 base = floor(p);
	vec2 f = fract(p);
	float near = 9.0;
	float next = 9.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 o = vec2(float(x), float(y));
			vec2 d = o + hash2(base + o) * 0.9 - f;
			float l = dot(d, d);
			if (l < near) { next = near; near = l; }
			else if (l < next) next = l;
		}
	}
	return sqrt(next) - sqrt(near);
}

void vertex() {
	lp = VERTEX;
	ln = NORMAL;
	ink = COLOR;
	mat3 m = mat3(MODELVIEW_MATRIX);
	bx = normalize(m[0]);
	by = normalize(m[1]);
	bz = normalize(m[2]);
}

void fragment() {
	vec3 up = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	float lift = dot(normalize(NORMAL), up);
	Skin s = make_skin(UV, lift);
	int kind = int(ink.a * 255.0 + 0.5) / 8;
	float upright;
	vec2 q = side_of(upright);
	vec2 p = q + vec2(UV.y * 7.31, UV.y * 3.17);
	float mid = texture(cloud, p * 1.4 + 0.3).r;
	float fine = texture(speck, p * 1.1).r;
	if (kind == 0) {
		// 벗겨진 칠: 바랜 테두리, 붉은 밑칠, 드러난 쇠의 차례로 파고든다
		float v = UV.x * 0.46 + mid * 0.50 + fine * 0.30;
		float pale = smoothstep(0.80, 0.86, v);
		float primer = smoothstep(0.865, 0.885, v);
		float bare = smoothstep(0.925, 0.945, v);
		// 긴 녹물
		float run = texture(speck, vec2(p.x * 1.7, p.y * 0.07 + 0.4)).r;
		float wet = smoothstep(0.52, 0.80, run) * upright * smoothstep(0.35, 0.75, mid);
		s.albedo *= mix(vec3(1.0), vec3(0.60, 0.47, 0.34), wet * 0.55);
		s.albedo = mix(s.albedo, s.albedo * 1.30 + 0.015, max(pale * 0.55, UV.x * 0.22) * (1.0 - primer));
		s.albedo = mix(s.albedo, vec3(0.085, 0.040, 0.028), primer);
		s.albedo = mix(s.albedo, vec3(0.115, 0.108, 0.104) * (0.6 + 0.8 * fine), bare);
		s.metal = mix(s.metal * (1.0 - primer), 0.75, bare);
		s.rough = mix(mix(s.rough, 0.85, primer), 0.48, bare);
	} else if (kind == 16) {
		// 마름모가 돋은 철판
		vec2 g = q * 13.0;
		vec2 id = floor(g);
		vec2 f = fract(g) - 0.5;
		float flip = mod(id.x + id.y, 2.0) * 2.0 - 1.0;
		vec2 r = vec2(f.x + f.y * flip, f.y - f.x * flip) * 0.7071;
		float w = clamp(length(fwidth(g)), 0.02, 1.0);
		float bump = 1.0 - smoothstep(0.75, 0.75 + w * 3.0, length(r / vec2(0.40, 0.13)));
		bump *= 1.0 - smoothstep(0.35, 0.9, w);
		vec3 base = to_linear(ink.rgb);
		s.albedo = base * (0.55 + 0.5 * mid) + bump * 0.075 * (0.5 + mid);
		s.metal = 0.55;
		s.rough = 0.46 + 0.22 * fine - 0.12 * bump;
		s.spec = 0.5;
	} else if (kind == 17) {
		// 초록 화면. 글자 줄이 위로 흐른다.
		vec2 g = q * vec2(34.0, 30.0) + vec2(0.0, -floor(clock * 2.0));
		vec2 id = floor(g);
		float row = hash2(vec2(7.0, id.y)).x;
		float cell_on = step(0.34, hash2(vec2(floor(id.x * 0.5), id.y)).x) * step(abs(fract(g.y) - 0.5), 0.30) * step(0.18, row);
		float w = clamp(length(fwidth(g)) * 0.8, 0.0, 1.0);
		float lit = mix(cell_on, 0.42, smoothstep(0.5, 1.0, w));
		vec3 base = to_linear(ink.rgb);
		s.albedo = base * 0.05;
		s.emit = base * (0.16 + 1.9 * lit) * glow;
		s.rough = 0.12;
		s.metal = 0.0;
	} else if (kind == 18) {
		// 달군 쇠
		s.albedo = vec3(0.03, 0.012, 0.008);
		s.emit = to_linear(ink.rgb) * (1.6 + 0.35 * sin(clock * 2.1 + lp.x * 9.0)) * glow;
		s.rough = 0.7;
	}
	if (rot > 0.001) {
		float one = clamp(rot, 0.0, 1.0);
		float two = clamp(rot - 1.0, 0.0, 1.0);
		float three = clamp(rot - 2.0, 0.0, 1.0);
		vec2 stain = lp.xz * 0.5 + vec2(lp.y * 0.7, -lp.y * 0.6);
		float spread = texture(cloud, stain * 0.42 + 0.21).r * 0.74 + texture(cloud, stain * 1.7).r * 0.30;
		float level = mix(1.15, mix(0.590, 0.545, two), one);
		float blot = smoothstep(level, level + 0.035, spread);
		float ring = smoothstep(level - 0.075, level, spread) * (1.0 - blot);
		// 두 칸: 색이 빠져 뼛빛이 된다
		float grey = dot(s.albedo, vec3(0.30, 0.59, 0.11));
		s.albedo = mix(s.albedo, vec3(0.92, 0.90, 0.98) * (grey * 1.05 + 0.055 * smoothstep(0.02, 0.12, grey)), two * 0.95);
		s.emit *= 1.0 - 0.6 * two;
		// 한 칸부터: 번진 얼룩
		s.albedo = mix(s.albedo, vec3(0.060, 0.012, 0.034), ring * 0.75);
		s.albedo = mix(s.albedo, vec3(0.012, 0.007, 0.011), blot * 0.94);
		s.metal *= 1.0 - blot;
		s.rough = mix(s.rough, 0.42, blot);
		s.emit *= 1.0 - blot * 0.9;
		if (three > 0.0) {
			// 물듦: 숯이 되고 큰 판에 금이 간다. 이름표와 화면, 노란 팔과 바퀴 같은 특징은 덜 타서 무슨 기계인지 알아본다.
			float spare = kind == 5 || kind == 17 ? 0.75 : (kind == 0 ? 0.0 : 0.25);
			vec3 coal = s.albedo * 0.17 + vec3(0.012, 0.009, 0.011) * (0.6 + 0.8 * mid);
			s.albedo = mix(s.albedo, coal, three * (1.0 - spare));
			s.rough = mix(s.rough, 0.62 + 0.25 * fine, three * (1.0 - spare));
			s.metal *= 1.0 - 0.8 * three;
			vec3 burn = vec3(1.0, 0.012, 0.22);
			s.emit = mix(s.emit, burn * dot(s.emit, vec3(0.5)), three * (kind == 17 ? 0.0 : 0.85));
			if (kind == 0 || kind == 1 || kind == 16) {
				vec2 c = stain * 4.6 + (vec2(texture(cloud, p * 0.8).r, texture(cloud, p * 0.8 + 0.5).r) - 0.5) * 1.8;
				float w = max(length(fwidth(c)), 0.001);
				float d = crack_at(c);
				// 금마다 굵기가 다르고 군데군데 끊긴다
				float some = smoothstep(0.50, 0.68, texture(cloud, stain * 0.8 + 0.4).r * 0.75 + mid * 0.25);
				float line = (1.0 - smoothstep(0.012, 0.022 + w * 0.7, d)) * some;
				s.emit += burn * line * three * (0.6 + 1.3 * beat) / (1.0 + w * 3.0);
				s.emit += burn * three * some * 0.045 * (0.4 + beat) * smoothstep(0.22, 0.0, d);
			}
		}
	}
	ALBEDO = s.albedo;
	NORMAL = s.normal;
	ROUGHNESS = clamp(s.rough, 0.04, 1.0);
	METALLIC = s.metal;
	SPECULAR = s.spec;
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	EMISSION = s.emit + pool_light(wp, (INV_VIEW_MATRIX * vec4(s.normal, 0.0)).xyz) * s.albedo * (1.0 - 0.6 * s.metal);
}
