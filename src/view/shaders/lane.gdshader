shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;
// 트럭 길. 기름때 앉은 어두운 콘크리트에 바퀴 자국이 닳아 있고, 배수로 쪽은 젖어 벽등이 길게 비친다.
#include "res://src/view/shaders/pool.gdshaderinc"
uniform sampler2D cloud : filter_linear_mipmap, repeat_enable;
uniform sampler2D speck : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D scratch : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D n_cast : hint_normal, filter_linear_mipmap, repeat_enable;
instance uniform float gone : hint_range(0.0, 1.0) = 0.0;
varying vec3 w;

void vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

float line(float d, float width, float aa) { return 1.0 - smoothstep(width - aa, width + aa, abs(d)); }

void fragment() {
	if (gone > 0.0 && fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715)))) < gone) discard;
	vec2 p = w.xz;
	float aa = max(fwidth(p.x), fwidth(p.y));
	float big = texture(cloud, p * 0.09 + 0.21).r;
	float mid = texture(cloud, p * 0.31 + 0.7).r;
	float fine = texture(speck, p * 1.1).r;
	float cut = texture(scratch, vec2(p.x * 0.5, p.y * 0.12)).r;
	vec3 c = vec3(0.056, 0.058, 0.060) * (0.62 + 0.30 * big + 0.22 * mid + 0.42 * fine);
	float rough = 0.74 + 0.14 * (fine - 0.5);
	// 바퀴가 다닌 두 줄은 닳아서 조금 밝고 매끈하다
	vec2 lane = vec2(p.x) - vec2(20.89, 22.21);
	lane += 0.05 * (big - 0.5);
	float track = dot(exp(-lane * lane / 0.030), vec2(1.0));
	c = mix(c, vec3(0.078, 0.078, 0.076) * (0.75 + 0.5 * fine), track * 0.45);
	c *= 1.0 - 0.40 * track * smoothstep(0.35, 0.8, cut);
	rough -= 0.16 * track;
	// 서 있는 트럭 아래로 떨어진 기름
	vec2 park = (p - vec2(21.55, 4.0)) / vec2(0.75, 2.2);
	float oil = exp(-dot(park, park)) * smoothstep(0.42, 0.60, mid * 0.6 + big * 0.4);
	c *= 1.0 - 0.62 * oil;
	rough = mix(rough, 0.24, oil);
	// 판 이음매
	float joint = line(abs(fract(p.y / 3.6 + 0.4) - 0.5) * 3.6, 0.010, aa);
	c *= 1.0 - 0.55 * joint;
	// 배수로 쪽 물기
	float wet = smoothstep(0.47, 0.58, mid * 0.45 + big * 0.35 + 0.22 * smoothstep(21.6, 23.5, p.x)) * step(p.y, 13.0);
	c *= 1.0 - 0.45 * wet;
	rough = mix(rough, 0.07, wet);
	vec2 nm = (texture(n_cast, p * 1.7).xy * 2.0 - 1.0) * 0.10 * (1.0 - 0.9 * wet);
	vec3 n = normalize(vec3(nm.x, 1.0, nm.y));
	ALBEDO = c;
	ROUGHNESS = clamp(rough, 0.05, 1.0);
	SPECULAR = 0.45;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	vec3 glow = pool_light(w, n) * c;
	// 젖은 바닥에 비친 벽등 셋
	vec3 look = normalize(w - CAMERA_POSITION_WORLD);
	vec3 back = reflect(look, normalize(vec3(nm.x, 1.0, nm.y)));
	if (back.x > 0.02) {
		vec3 hit = w + back * ((23.50 - w.x) / back.x);
		float blur = 0.05 + 0.75 * rough;
		float sum = 0.0;
		for (int i = 0; i < 3; i++) {
			vec2 off = max(abs(vec2(hit.y - 2.29, hit.z - (i == 0 ? 2.0 : (i == 1 ? 6.4 : 10.4)))) - vec2(0.05, 0.22), 0.0);
			sum += exp(-dot(off, off) / (blur * blur));
		}
		float fresnel = 0.035 + 0.5 * pow(1.0 - clamp(back.y, 0.0, 1.0), 5.0);
		glow += vec3(1.0, 0.66, 0.30) * sum * fresnel * mix(0.10, 1.0, wet) * 3.2 * lamp_level;
	}
	EMISSION = glow;
}
