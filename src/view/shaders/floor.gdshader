shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;
// 공장 바닥. 0~20 × 0~12가 놓을 수 있는 자리(닦은 콩자갈)이고, 바깥은 벗겨진 녹색 에폭시 통로다.
#include "res://src/view/shaders/pool.gdshaderinc"
uniform sampler2D stone : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cloud : filter_linear_mipmap, repeat_enable;
uniform sampler2D speck : filter_linear_mipmap, repeat_enable;
uniform sampler2D scratch : filter_linear_mipmap, repeat_enable;
uniform sampler2D n_cast : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D n_rough : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec3 epoxy : source_color;
uniform vec3 paint : source_color;
uniform vec2 cells = vec2(20.0, 12.0);
uniform float grid_on = 0.0;           // 0 평소, 1 도구를 들었을 때의 흰 칸줄
uniform sampler2D footprint : filter_linear, repeat_disable;
uniform float tubes[8];                // 천장 형광등의 밝기
varying vec3 w;

void vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

float line(float d, float width, float aa) { return 1.0 - smoothstep(width - aa, width + aa, abs(d)); }
float hash(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5453); }
vec3 lin(vec3 c) { return pow(c, vec3(2.2)); }

void fragment() {
	vec2 p = w.xz;
	vec2 aa = max(fwidth(p), vec2(0.0005));
	float a1 = max(aa.x, aa.y);
	float big = texture(cloud, p * 0.041).r;
	float mid = texture(cloud, p * 0.17 + 0.3).r;
	float small = texture(cloud, p * 0.9).r;
	float fine = texture(speck, p * 0.8).r;
	float cut = texture(scratch, p * 0.21).r;
	vec2 q = max(-p, p - cells);
	float outside = max(q.x, q.y);
	float inside = 1.0 - smoothstep(0.0, 0.01, outside - 0.02);

	// 콩자갈. 네 칸짜리 판마다 무늬 자리를 달리해 되풀이가 안 보인다
	vec2 slab = floor(p / 4.0);
	vec2 sp = p * 0.5 + vec2(hash(slab), hash(slab + 3.0)) * 7.0;
	vec4 st = textureGrad(stone, sp, dFdx(p) * 0.5, dFdy(p) * 0.5);
	vec3 c = lin(st.rgb) * vec3(0.70, 0.71, 0.68);
	c *= 0.80 + 0.34 * big + 0.12 * mid;
	c *= 0.95 + 0.10 * hash(slab + 9.0);
	// 때가 앉아 누렇게 뜬 자리와 닳아 반들거리는 길
	c = mix(c, c * vec3(0.74, 0.69, 0.60), smoothstep(0.52, 0.78, mid * 0.6 + big * 0.5) * 0.65);
	float polish = smoothstep(0.42, 0.68, big * 0.5 + small * 0.5);
	float rough = 0.50 - 0.20 * polish + 0.10 * (fine - 0.5) - 0.05 * st.a;
	vec2 nm = (texture(n_rough, p * 0.42).xy * 2.0 - 1.0) * 0.045 + (texture(n_cast, p * 1.3).xy * 2.0 - 1.0) * 0.035;
	c = mix(c, c * 1.25, cut * 0.14);

	// 기름 자국과 손수레 바퀴 자국
	float oil = smoothstep(0.62, 0.74, texture(cloud, p * 0.075 + vec2(0.61, 0.13)).r * 0.75 + small * 0.3);
	c *= mix(1.0, 0.50, oil * 0.8);
	rough = mix(rough, 0.69, oil);
	float track = smoothstep(0.62, 0.85, texture(scratch, p * vec2(0.055, 0.12) + 0.37).r) * inside;
	c *= 1.0 - 0.34 * track;

	float enamel = 1.0 - smoothstep(0.32, 0.46, mid * 0.46 + small * 0.34 + fine * 0.20 + cut * 0.25);
	c *= mix(vec3(1.0), vec3(0.74, 0.91, 0.84), enamel);
	rough = mix(rough, 0.25, enamel * (1.0 - oil) * 0.75);

	// 판 이음매(네 칸)와 칸 표시. 평소에는 네 귀퉁이의 짧은 십자만 보인다
	vec2 g4 = abs(fract(p / 4.0 + 0.5) - 0.5) * 4.0;
	float seam = max(line(g4.x, 0.014, aa.x), line(g4.y, 0.014, aa.y)) * inside;
	c = mix(c, vec3(0.17, 0.135, 0.075) * (0.7 + 0.5 * fine), seam * 0.75);
	vec2 f = abs(fract(p - 0.5) - 0.5);
	float width = mix(0.010, 0.014, grid_on);
	float grid = max(line(f.x, width, aa.x), line(f.y, width, aa.y)) * inside;
	float tick = max(line(f.x, 0.011, aa.x) * step(f.y, 0.085), line(f.y, 0.011, aa.y) * step(f.x, 0.085)) * inside;
	c *= 1.0 - 0.16 * grid * (1.0 - grid_on);
	c = mix(c, vec3(0.40, 0.42, 0.42), tick * 0.45 * (1.0 - grid_on));

	// 바깥 통로: 녹색 에폭시가 닳아 시멘트가 드러난다
	vec3 cement = vec3(0.105, 0.108, 0.104) * (0.66 + 0.34 * big + 0.26 * mid + 0.2 * fine);
	float coat = smoothstep(0.70, 0.60, mid * 0.55 + small * 0.30 + fine * 0.22);
	vec3 green = epoxy * vec3(0.50, 0.56, 0.56) * (0.80 + 0.35 * big + 0.12 * fine) * mix(1.0, 0.62, smoothstep(0.55, 0.8, mid));
	c = mix(mix(cement, green, coat), c, inside);
	rough = mix(mix(0.80, 0.34 + 0.22 * mid, coat), rough, inside);

	// 작업 구역 테두리: 두 번 칠한 안전색
	float border = line(outside - 0.12, 0.055, a1);
	float worn = smoothstep(0.70, 0.52, small * 0.55 + fine * 0.45 + mid * 0.1);
	border *= mix(0.25, 1.0, worn);
	c = mix(c, paint * (0.70 + 0.3 * big), border * 0.92);
	rough = mix(rough, 0.55, border);

	vec2 contact = texture(footprint, (p + 1.0) / (cells + 2.0)).rg;
	float shade = smoothstep(0.12, 0.67, contact.r);
	c *= 1.0 - shade * 0.64;
	ALBEDO = c;
	ROUGHNESS = clamp(rough, 0.10, 1.0);
	SPECULAR = 0.45;
	vec3 n = normalize(vec3(nm.x, 1.0, nm.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	vec3 glow = pool_light(w, n) * c;
	// 닦은 바닥에 길게 비친 형광등. 조명 여덟 곳의 중심과 낮게 잡은 가상 반사면을 쓴다
	vec2 ray = (p - CAMERA_POSITION_WORLD.xz) / max(CAMERA_POSITION_WORLD.y, 0.3);
	float finish = mix(0.55 * coat, 0.78 + 0.22 * polish, inside) * (1.0 - 0.85 * smoothstep(0.57, 0.77, cut)) * (1.0 - oil) * (1.0 - track);
	float blur = 0.043 + 0.115 * (1.0 - finish) + a1;
	vec2 hit = p + ray * 2.55 + nm * 0.75;
	vec2 lamp = clamp(round((hit - vec2(2.6, 0.65)) / vec2(4.36, 8.35)), vec2(0.0), vec2(3.0, 1.0));
	vec2 off = max(abs(hit - vec2(2.6, 0.65) - lamp * vec2(4.36, 8.35)) - vec2(1.52, 0.024), vec2(0.0));
	float q2 = dot(off, off) / (blur * blur);
	float bar = 0.88 * exp(-q2) + 0.12 * exp(-q2 * 0.085);
	float on = tubes[int(lamp.x) * 2 + int(lamp.y)];
	vec3 shine = mix(POOL_COLOR, POOL_COLD, mood) * bar * on * 3.5;
	vec2 wall = p + ray * 2.26 + nm * 2.0;
	if (abs(wall.y + 0.62) < 2.0) {
		int i = int(step(1.825, wall.x) + step(6.85, wall.x) + step(11.925, wall.x) + step(16.8, wall.x));
		vec2 delta = (wall - vec2(WALL_X[i], -0.62)) / (blur + 0.14);
		float lit = 1.0 - smoothstep(WALL_OUT[i] - 0.03, WALL_OUT[i], mood);
		float r2 = dot(delta, delta);
		shine += LAMP_COLOR * lit * lamp_level * (i == 3 ? lamp_flick : 1.0) * (0.68 * exp(-r2) + 0.18 * exp(-r2 * 0.12));
	}
	float machine = texture(footprint, (p + ray * 0.68 + 1.0) / (cells + 2.0)).g;
	shine += vec3(0.055, 0.13, 0.105) * machine * lamp_level;
	float mask = (1.0 - shade) * (1.0 - max(border, max(grid, tick)) * 0.92) * (1.0 - grid_on * 0.81);
	glow += shine * mask * (0.025 + 0.975 * finish);
	// 도구를 들면 흰 칸줄
	glow += vec3(0.86, 0.93, 0.95) * grid * grid_on * 0.17;
	EMISSION = glow;
}
