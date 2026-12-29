shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;
// 아파트 창. 유리 너머 방을 실제 깊이로 비춘다(판 한 장으로 방 상자를 셈한다).
// INSTANCE_CUSTOM: x 상태(0 아직, 1 정상, 2 이상, 3 빈집), y 불 밝기, z 집마다 다른 값, w 물든 결말 정도
instance uniform float gone : hint_range(0.0, 1.0) = 0.0;
uniform float power = 1.0;
varying vec4 data;
varying vec3 ray;
varying vec3 at;
varying vec2 half_size;

void vertex() {
	data = INSTANCE_CUSTOM;
	at = VERTEX;
	half_size = UV2;
	mat3 m = mat3(MODEL_MATRIX);
	vec3 eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	ray = VERTEX - eye;
}

float hash(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5453); }

void fragment() {
	if (gone > 0.0) {
		float dd = fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715))));
		if (dd < gone) discard;
	}
	float state = floor(data.x + 0.5);
	float bright = data.y;
	float rnd = fract(data.z + UV2.x * 3.7);
	vec2 q = UV * 2.0 - 1.0;                   // 창 안 자리 -1~1, 위가 +
	vec3 d = normalize(ray);
	// 방: 창보다 조금 넓고 깊이 1.1
	vec3 room = vec3(half_size.x * 1.25, 0.42, 1.1);
	vec3 p = vec3(q.x * half_size.x, q.y * half_size.y - 0.02, 0.0);
	vec3 inv = 1.0 / (abs(d) + 1e-4);
	float tx = (room.x - p.x * sign(d.x)) * inv.x;
	float ty = (room.y - p.y * sign(d.y)) * inv.y;
	float tz = room.z * inv.z;
	float t = min(tx, min(ty, tz));
	vec3 h = p + d * t;
	vec3 warm = mix(vec3(1.0, 0.62, 0.27), vec3(1.0, 0.84, 0.58), step(0.42, rnd));
	if (rnd > 0.80) warm = vec3(0.86, 0.96, 0.92);      // 형광등을 켠 집
	vec3 paper = mix(vec3(0.80, 0.72, 0.58), vec3(0.70, 0.74, 0.66), fract(rnd * 5.3));
	float shade = 1.0;
	vec3 wall = paper;
	if (t == tz) {
		shade = 0.85;
		float door = step(abs(h.x - room.x * (rnd - 0.5)), 0.12) * step(h.y, 0.18);
		wall = mix(wall, vec3(0.36, 0.22, 0.13), door);
		float frame = step(abs(h.x + room.x * 0.45), 0.11) * step(abs(h.y - 0.10), 0.075);
		wall = mix(wall, vec3(0.30, 0.34, 0.36), frame);
	} else if (t == ty) {
		if (d.y > 0.0) {
			// 천장과 둥근 등
			float lamp = 1.0 - smoothstep(0.10, 0.16, length(vec2(h.x, h.z + 0.5)));
			wall = vec3(0.95, 0.92, 0.84) + lamp * 7.0;
		} else {
			wall = vec3(0.42, 0.27, 0.15);
			shade = 0.6;
		}
	} else shade = 0.66;
	float fall = 1.15 / (1.0 + 1.6 * dot(h - vec3(0.0, 0.40, -0.5), h - vec3(0.0, 0.40, -0.5)));
	vec3 inner = wall * warm * shade * fall;
	// 세간: 낮은 장과 텔레비전
	float sofa = step(h.y, -0.18) * step(abs(h.x - 0.2), 0.35) * step(h.z, -0.55);
	inner *= 1.0 - 0.55 * sofa;
	// 커튼
	float open = mix(0.30, 0.95, fract(rnd * 7.0));
	float cx = abs(q.x);
	float cloth = smoothstep(open, open + 0.02, cx);
	float fold = 0.72 + 0.28 * sin(q.x * half_size.x * 90.0);
	vec3 veil = mix(vec3(0.95, 0.80, 0.55), vec3(0.88, 0.62, 0.50), fract(rnd * 3.0)) * warm * fold * 0.75;
	inner = mix(inner, veil, cloth * 0.92);
	// 집마다 등 세기가 다르고, 작은 방은 꺼 둔 집이 많다. 드물게 텔레비전만 켜 둔 집도 있다
	float lively = fract(data.z * 13.7);
	float shine = mix(0.42, 1.12, lively * lively * 0.5 + lively * 0.5);
	if (UV2.x < 0.4 && fract(data.z * 5.1) > 0.48) shine = 0.05;
	vec3 light = inner * bright * 2.3 * power * shine;
	if (UV2.x > 0.4 && fract(data.z * 29.3) > 0.90) {
		float tv = 0.62 + 0.38 * sin(TIME * 1.7 + data.z * 60.0) * sin(TIME * 4.3 + data.z * 90.0);
		light = (inner * 0.30 + vec3(0.16, 0.30, 0.52) * tv * (0.5 + 0.5 * wall.g) * fall) * bright * 1.3 * power;
	}
	vec3 dark = vec3(0.010, 0.013, 0.016);
	ALBEDO = dark;
	vec3 glow = light;
	if (state > 1.5 && state < 2.5 && UV2.x > 0.4) {
		// 불 꺼진 창가에 서서 공장을 보는 사람. 방 안쪽 문틈 빛에 윤곽만 뜬다.
		vec2 m = vec2(p.x + d.x / -d.z * 0.10, p.y + d.y / -d.z * 0.10 + 0.31);
		float back = (0.30 + 0.70 * exp(-3.0 * m.x * m.x)) * (1.0 - bright);
		vec3 haze = vec3(0.16, 0.20, 0.23) * back;
		float s = 0.47;
		float head = 1.0 - smoothstep(0.0, 0.008, length((m - vec2(0.0, s * 0.86)) * vec2(1.0, 0.84)) - s * 0.135);
		float body = (1.0 - smoothstep(s * 0.24, s * 0.24 + 0.010, abs(m.x) + max(0.0, m.y - s * 0.52) * 0.75)) * (1.0 - smoothstep(s * 0.68, s * 0.68 + 0.010, m.y));
		haze *= 1.0 - max(head, body) * 0.97;
		glow = mix(haze, light, bright);
	}
	if (state > 2.5) {
		// 빈집: 새 유리에 붙인 테이프가 그대로다
		float tape = 1.0 - smoothstep(0.055, 0.075, min(abs(q.x - q.y), abs(q.x + q.y)));
		ALBEDO = mix(dark, vec3(0.52, 0.48, 0.38), tape);
		glow = vec3(0.0);
	}
	EMISSION = glow;
	ROUGHNESS = 0.07;
	SPECULAR = 0.55;
	METALLIC = 0.0;
}
