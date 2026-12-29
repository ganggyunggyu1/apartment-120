// 자리가 정해진 작은 등(천장 형광등 여덟, 뒷벽 갓등 다섯, 트럭 길 벽등 셋, 앞마당 가로등 아홉, 101동 창빛)이 비추는 빛과 앞에서 받치는 빛.
// 등을 하나씩 따로 두면 화소마다 등 수만큼 비싼 계산을 해서, 그림자 없는 것은 여기서 한 번에 셈한다.
global uniform float pool_level;
global uniform float lamp_level;
global uniform float lamp_flick;
// 불 켜진 집이 많을수록 밝아지는 아파트 앞 빛. 다섯 층씩 셋
global uniform vec3 tower_glow;
// 0~1. 물든 기계가 늘어 공장이 식은 정도. 갓등이 하나씩 나가고 남은 빛이 푸르스름해진다
global uniform float mood;

const vec3 POOL_COLOR = vec3(0.80, 0.96, 1.0);
const vec3 POOL_COLD = vec3(0.46, 0.72, 0.86);
const vec3 LAMP_COLOR = vec3(1.0, 0.520, 0.195);
const vec3 STREET_COLOR = vec3(1.0, 0.474, 0.130);
const vec3 GLOW_COLOR = vec3(1.0, 0.591, 0.238);
const float WALL_X[5] = { -0.9, 4.55, 9.15, 14.7, 18.9 };
// 갓등이 나가는 차례(이 값을 넘으면 꺼진다). 가운데 등은 끝까지 남는다
const float WALL_OUT[5] = { 0.30, 0.62, 2.0, 0.16, 0.82 };

float bulb(vec3 to, vec3 n, float reach, float fall) {
	float d2 = max(dot(to, to), 0.02);
	float q = max(1.0 - d2 * d2 / (reach * reach * reach * reach), 0.0);
	return max(dot(n, to) * inversesqrt(d2), 0.0) * q * q * pow(d2, -0.5 * fall);
}

vec3 pool_light(vec3 w, vec3 n) {
	vec3 sum = vec3(0.0);
	if (w.y > 3.3) {
		// 땅에 앉는 밤하늘 빛(night.gdshaderinc의 NIGHT)이 땅 가까이 있는 물건에도 앉는다. 환기통과 난간이 새까맣지 않게 한다
		sum += vec3(0.150, 0.200, 0.290) * 0.55 * (0.55 + 0.45 * n.y) * (1.0 - smoothstep(4.0, 5.6, w.y));
		// 앞마당: 가장 가까운 가로등 둘
		if (w.y < 6.7 && w.z > -4.6 && w.z < 0.5) {
			float k = (w.x + 6.0) / 4.0;
			for (int i = 0; i < 2; i++) {
				float at = clamp(floor(k) + float(i), 0.0, 8.0) * 4.0 - 6.0;
				vec3 to = vec3(at, 4.40, -2.12) - w;
				if (dot(to, to) < 5.2) sum += STREET_COLOR * (w.y > 3.75 ? 0.22 : 0.62) * bulb(to, n, 2.3, 1.2);
			}
		}
		if (w.x > 3.0 && w.x < 17.0 && w.z > -3.4) {
			for (int i = 0; i < 3; i++) {
				vec3 to = vec3(10.0, 5.0 + float(i) * 2.64, -1.2) - w;
				sum += GLOW_COLOR * 0.26 * tower_glow[i] * bulb(to, n, 6.4, 1.0);
			}
		}
		return sum;
	}
	// 앞에서 받치는 서늘한 빛. 기계 앞면이 까맣게 죽지 않게 한다
	sum += vec3(0.118, 0.170, 0.206) * (0.30 + 0.70 * pool_level / 9.0) * max(dot(n, vec3(0.322, 0.221, 0.920)), 0.0);
	// 천장 형광등: 네 줄 두 칸의 둥근 빛. 그림자는 해 노릇을 하는 등이 만들고 이것은 그늘 속을 받친다
	vec4 dx = (vec4(w.x) - vec4(2.6, 7.6, 12.6, 17.6)) / 2.5;
	vec2 dz = (vec2(w.z) - vec2(3.0, 9.0)) / 2.3;
	float pools = dot(exp(-dx * dx), vec4(1.0)) * dot(exp(-dz * dz), vec2(1.0));
	sum += mix(POOL_COLOR, POOL_COLD, mood) * pools * (0.35 + 0.65 * max(n.y, 0.0)) * 0.030 * pool_level * (1.0 - 0.62 * mood);
	if (w.z < -0.80 && n.z > 0.1 && w.x < 20.4) {
		// 턱에 달린 형광등이 벽 윗부분과 표지를 훑는다
		sum += mix(POOL_COLOR, POOL_COLD, mood) * n.z * exp(-(3.05 - w.y) * (3.05 - w.y) * 0.75) * 0.058 * pool_level * (1.0 - 0.7 * mood);
	}
	if (w.z < 4.6) {
		// 갓등: 벽에서 조금 나와 아래와 벽 쪽을 비춘다
		for (int i = 0; i < 5; i++) {
			if (i == 2) continue;
			vec3 to = vec3(WALL_X[i], 2.26, -0.62) - w;
			if (dot(to, to) > 27.0) continue;
			float out_ = 1.0 - smoothstep(WALL_OUT[i] - 0.03, WALL_OUT[i], mood);
			vec3 l = normalize(to);
			float cone = 1.0 - pow(clamp((1.0 - dot(l, vec3(0.0, 0.951, 0.309))) / 0.53, 0.0, 1.0), 0.8);
			sum += LAMP_COLOR * 8.5 * lamp_level * out_ * (i == 3 ? lamp_flick : 1.0) * cone * bulb(to, n, 5.2, 1.25);
		}
	}
	if (w.x > 18.0) {
		for (int i = 0; i < 3; i++) {
			vec3 to = vec3(23.2, 2.15, 2.0 + float(i) * 4.2) - w;
			if (dot(to, to) > 14.4) continue;
			sum += vec3(1.0, 0.68, 0.38) * 1.25 * lamp_level * bulb(to, n, 3.8, 1.2);
		}
		if (w.z < -1.5) {
			// 굴 안
			float d = (w.z + 2.9) / 2.3;
			float near = abs(d - clamp(round(d), -2.0, 0.0));
			sum += LAMP_COLOR * 0.50 * lamp_level * exp(-near * near * 7.0) * smoothstep(-8.6, -3.2, w.z);
		}
	}
	return sum;
}
