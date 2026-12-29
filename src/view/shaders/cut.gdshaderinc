// 카메라와 공장 사이를 막는 땅을 걷어 내는 식. 이 점을 지나는 눈길이 공장 구덩이로 들어가면 참이다.
const vec3 PIT_LOW = vec3(-2.7, -0.42, -1.6);
const vec3 PIT_HIGH = vec3(23.75, 3.30, 13.1);

bool blocks_pit(vec3 at, vec3 eye) {
	vec3 way = at - eye;
	vec3 inv = 1.0 / (way + vec3(1e-5));
	vec3 a = (PIT_LOW - eye) * inv;
	vec3 b = (PIT_HIGH - eye) * inv;
	vec3 lo = min(a, b);
	vec3 hi = max(a, b);
	float near = max(max(lo.x, lo.y), lo.z);
	float far = min(min(hi.x, hi.y), hi.z);
	// 이 점(1.0)보다 뒤에서 구덩이를 지난다
	return far > max(near, 1.004);
}
