shader_type spatial;
render_mode unshaded, shadows_disabled;
// 둘레 동네의 먼 나무. 땅(land)처럼 밤하늘 빛과 가로등 빛을 여기서 셈한다. 등 계산에 맡기면 새까만 덩어리가 된다.
// INSTANCE_CUSTOM: x와 y 가장 가까운 가로등이 있는 쪽(세계 x, z), z 그 빛의 세기, w 등 색(0 주황, 1 푸른 흰빛)
#include "res://src/view/shaders/night.gdshaderinc"
const float LEAVES = 11.0;                         // 한 칸에 잎 뭉치가 이만큼
varying vec3 w;
varying vec3 ln;
varying vec3 wn;
varying float high;
varying flat vec4 lamp;
varying flat float turned;

void vertex() {
	w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	ln = NORMAL;
	wn = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	high = VERTEX.y;
	lamp = INSTANCE_CUSTOM;
	turned = smoothstep(0.55, 0.95, hash1(floor(MODEL_MATRIX[3].x * 7.0) + MODEL_MATRIX[3].z));
}

void fragment() {
	vec3 c = pow(COLOR.rgb, vec3(2.2));
	vec3 n = normalize(wn);
	if (COLOR.a > 0.38) {    // 잎은 재질 13번, 줄기는 10번(mesh_kit.gd)
		// 겉을 잎 뭉치로 나눈다. 뭉치마다 밝기와 기울기가 다르고, 덩어리의 가장자리에서는 군데군데 빠진다
		vec3 a = abs(ln);
		vec2 g = (a.y > max(a.x, a.z) ? w.xz : (a.x > a.z ? w.zy : w.xy)) * LEAVES;
		vec2 mine = floor(g);
		float least = 9.0;
		for (int j = -1; j <= 1; j++) {
			for (int i = -1; i <= 1; i++) {
				vec2 id = floor(g) + vec2(float(i), float(j));
				vec2 to = id + vec2(hash2(id), hash2(id + 17.3)) - g;
				float d = dot(to, to);
				if (d < least) { least = d; mine = id; }
			}
		}
		float near = 1.0 - smoothstep(0.45, 1.3, max(fwidth(g.x), fwidth(g.y)));
		vec3 r = mix(vec3(0.5), vec3(hash2(mine + 5.1), hash2(mine + 9.7), hash2(mine + 3.3)), near);
		if (dot(n, normalize(CAMERA_POSITION_WORLD - w)) < 0.70 * r.y) discard;
		n = normalize(n + (r - 0.5) * 1.1);
		c = mix(c, c * vec3(2.3, 1.20, 0.75), turned * (0.6 + 0.4 * r.x));
		c *= (0.45 + 1.35 * r.x) * mix(0.85, 1.25 - 1.1 * least, near) * (0.60 + 0.70 * smoothstep(0.60, 1.55, high));
	}
	vec3 sky = NIGHT * (0.60 + 0.55 * n.y) + dawn * vec3(0.26, 0.31, 0.38) * (0.65 + 0.35 * n.y);
	float side = clamp(dot(n, normalize(vec3(lamp.x, 0.30, lamp.y))) * 0.62 + 0.38, 0.0, 1.0);
	ALBEDO = c * (sky + mix(SODIUM * 2.6, MERCURY * 1.15, lamp.w) * lamp.z * side * side);
}
