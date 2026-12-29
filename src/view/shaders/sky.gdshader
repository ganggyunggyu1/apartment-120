shader_type sky;
// 밤하늘. 카메라에는 밤 도시의 하늘이 보이고, 둘레빛과 쇠에 비치는 그림은 공장 천장의 형광등과 갓등을 흉내 낸다.
#include "res://src/view/shaders/backdrop.gdshaderinc"
uniform float ambient = 1.0;

float panel(vec3 d, vec3 to, vec3 up, vec2 size, float soft) {
	vec3 side = normalize(cross(up, to));
	vec3 top = cross(to, side);
	float z = dot(d, to);
	if (z <= 0.0) return 0.0;
	vec2 p = vec2(dot(d, side), dot(d, top)) / z;
	vec2 q = smoothstep(size + soft, size - soft, abs(p));
	return q.x * q.y;
}

void sky() {
	float y = EYEDIR.y;
	if (AT_CUBEMAP_PASS) {
		vec3 c = mix(vec3(0.105, 0.120, 0.135), vec3(0.150, 0.205, 0.265), smoothstep(-0.3, 0.6, y));
		// 천장 형광등 두 줄, 왼쪽 위의 넓은 빛, 앞에서 드는 서늘한 빛, 뒷벽 갓등
		c += vec3(0.86, 0.97, 1.0) * 5.0 * panel(EYEDIR, normalize(vec3(0.05, 1.0, -0.30)), vec3(0, 0, 1), vec2(1.1, 0.045), 0.03);
		c += vec3(0.86, 0.97, 1.0) * 4.0 * panel(EYEDIR, normalize(vec3(0.05, 1.0, 0.35)), vec3(0, 0, 1), vec2(1.1, 0.045), 0.03);
		c += vec3(0.95, 0.96, 0.90) * 3.2 * panel(EYEDIR, normalize(vec3(-0.55, 0.75, -0.35)), vec3(0, 0, 1), vec2(0.50, 0.26), 0.12);
		c += vec3(0.50, 0.68, 0.88) * 1.7 * panel(EYEDIR, normalize(vec3(0.75, 0.42, 0.55)), vec3(0, 1, 0), vec2(0.34, 0.60), 0.14);
		c += vec3(1.0, 0.66, 0.34) * 2.4 * panel(EYEDIR, normalize(vec3(-0.15, 0.24, -1.0)), vec3(0, 1, 0), vec2(1.3, 0.07), 0.06);
		COLOR = c * ambient;
	} else {
		COLOR = backdrop(EYEDIR, POSITION, SCREEN_UV);
	}
}
