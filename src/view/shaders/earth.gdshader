shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;
// 잘라 낸 흙. 높이에 따라 겉흙, 황토, 마사토, 자갈, 바위로 바뀐다. 위를 보는 면은 잔디다.
#include "res://src/view/shaders/pool.gdshaderinc"
uniform sampler2D cloud : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D speck : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D scratch : filter_linear_mipmap, repeat_enable;
uniform sampler2D n_cast : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D n_rough : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float top = 3.55;
instance uniform float gone : hint_range(0.0, 1.0) = 0.0;
varying vec3 w;
varying vec3 wn;

void vertex() {
	w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

vec3 lin(vec3 c) { return pow(c, vec3(2.2)); }

void fragment() {
	if (gone > 0.0) {
		float dd = fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715))));
		if (dd < gone) discard;
	}
	vec3 c;
	vec3 n = normalize(wn);
	float rough = 0.95;
	if (n.y > 0.7 && w.y < top - 0.6) {
		// 벽을 걷어 낸 자리: 삽으로 고른 맨흙
		vec2 p = w.xz;
		float a = texture(cloud, p * 0.09).r;
		float b = texture(speck, p * 0.6).r;
		float d = texture(cloud, p * 0.42).r;
		float g = texture(speck, p * 1.7 + 0.2).r;
		c = mix(lin(vec3(0.27, 0.21, 0.17)), lin(vec3(0.42, 0.33, 0.26)), smoothstep(0.3, 0.7, a * 0.6 + d * 0.4)) * (0.45 + 0.75 * b);
		// 자갈과 젖은 자리
		c = mix(c, lin(vec3(0.47, 0.44, 0.40)) * (0.5 + g), smoothstep(0.66, 0.74, g) * 0.8);
		c *= mix(1.0, 0.55, smoothstep(0.52, 0.66, d));
		rough = mix(0.95, 0.55, smoothstep(0.56, 0.70, d));
		vec2 nm = texture(n_rough, p * 0.7).xy * 2.0 - 1.0;
		n = normalize(vec3(nm.x * 0.5, 1.0, nm.y * 0.5));
	} else if (n.y > 0.7) {
		vec2 p = w.xz;
		float a = texture(cloud, p * 0.06).r;
		float b = texture(speck, p * 0.55).r;
		float d = texture(cloud, p * 0.6).r;
		c = mix(lin(vec3(0.24, 0.29, 0.17)), lin(vec3(0.41, 0.42, 0.24)), smoothstep(0.3, 0.7, a * 0.6 + b * 0.5));
		c = mix(c, lin(vec3(0.50, 0.42, 0.28)), smoothstep(0.60, 0.72, a * 0.7 + d * 0.35));
		c *= 0.45 + 0.9 * b;
		vec2 nm = texture(n_rough, p * 0.8).xy * 2.0 - 1.0;
		n = normalize(vec3(nm.x * 0.6, 1.0, nm.y * 0.6));
	} else {
		vec2 p = vec2(abs(n.x) > 0.5 ? w.z : w.x, w.y);
		float wave = (texture(cloud, vec2(p.x * 0.028, 0.2)).r - 0.5) * 1.3 + (texture(cloud, vec2(p.x * 0.13, 0.7)).r - 0.5) * 0.30;
		float depth = top - w.y + wave * smoothstep(0.1, 0.8, top - w.y);
		float big = texture(cloud, p * vec2(0.10, 0.22)).r;
		float mid = texture(cloud, p * vec2(0.45, 0.7)).r;
		float fine = texture(speck, p * 0.7).r;
		float grit = texture(speck, p * 1.9 + 0.3).r;
		vec3 loam = lin(vec3(0.26, 0.19, 0.14)) * (0.7 + 0.6 * mid);
		vec3 clay = lin(vec3(0.53, 0.35, 0.25)) * (0.70 + 0.5 * big);
		vec3 sand = lin(vec3(0.60, 0.49, 0.37)) * (0.62 + 0.5 * mid + 0.25 * fine);
		vec3 gravel = lin(vec3(0.46, 0.40, 0.34)) * (0.45 + 1.0 * grit);
		vec3 rock = lin(vec3(0.36, 0.35, 0.35)) * (0.55 + 0.7 * big);
		c = loam;
		c = mix(c, clay, smoothstep(0.26, 0.34, depth));
		c = mix(c, sand, smoothstep(1.35, 1.55, depth));
		c = mix(c, gravel, smoothstep(2.9, 3.05, depth) * (1.0 - smoothstep(3.7, 3.85, depth)));
		c = mix(c, lin(vec3(0.43, 0.31, 0.24)) * (0.6 + 0.7 * mid), smoothstep(3.7, 3.85, depth));
		float deep = smoothstep(5.0, 5.2, depth);
		c = mix(c, rock, deep);
		// 층마다 가는 결
		float seam = sin((depth + big * 0.22) * 26.0) * 0.5 + 0.5;
		c *= mix(1.0, 0.80 + 0.32 * seam, 0.6);
		float crack = smoothstep(0.35, 0.8, texture(scratch, p * vec2(0.12, 0.2)).r) * deep;
		c *= 1.0 - 0.7 * crack;
		// 삽과 톱이 지나간 자국
		c *= 0.86 + 0.28 * texture(cloud, vec2(p.x * 1.4 + p.y * 0.5, p.y * 0.08)).r;
		vec2 nm = (texture(n_rough, p * 0.55).xy * 2.0 - 1.0) * 0.55 + (texture(n_cast, p * 1.6).xy * 2.0 - 1.0) * 0.45;
		vec3 t = abs(n.x) > 0.5 ? vec3(0, 0, 1) : vec3(1, 0, 0);
		n = normalize(n + t * nm.x + vec3(0, 1, 0) * nm.y);
	}
	ALBEDO = c;
	ROUGHNESS = rough;
	SPECULAR = 0.25;
	EMISSION = pool_light(w, n) * c;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}
