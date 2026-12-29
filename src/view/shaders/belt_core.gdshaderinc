// 컨베이어. 쇠틀은 surface와 같은 겉이고, UV2.x가 1인 곳은 흐르는 고무다.
// 고무의 UV.x는 폭(-1~1), UV.y는 흐르는 쪽 거리(칸). UV2.y는 꺾인 쪽(왼쪽에서 오면 1, 오른쪽이면 -1). UV2.x가 2면 아래로 돌아오는 고무.
#include "res://src/view/shaders/surface.gdshaderinc"
uniform float travel = 0.0;
// 바닥보다 확실히 어두운 청록. 화살표는 굵고 밝다. 흑백으로 봐도 바닥, 벨트, 물건이 갈려야 한다.
uniform vec3 rubber : source_color = vec3(0.135, 0.232, 0.240);
uniform vec3 mark : source_color = vec3(0.86, 0.79, 0.60);

const float SLOPE = 0.24;

float chevron(float d, float side, float w) {
	float k = d + side * SLOPE;
	return smoothstep(0.0, w, k - 0.015) * (1.0 - smoothstep(0.0, w, k - 0.135)) * (1.0 - smoothstep(0.60, 0.60 + max(w, 0.02), side));
}

Skin rubber_skin(vec2 uv, vec2 kind) {
	Skin s;
	float side = abs(uv.x);
	float along = uv.y;
	float cross_x = uv.x;
	float w = max(fwidth(uv.y), 0.001);
	float band = 0.0;
	vec3 flow = vec3(1.0, 0.0, 0.0);
	if (abs(kind.y) > 0.5) {
		vec2 q = vec2(0.5 - lp.x, lp.z * kind.y + 0.5);
		float ang = atan(q.y, q.x);
		cross_x = (length(q) - 0.5) / 0.36;
		side = abs(cross_x);
		along = ang / 1.5707963;
		w = max(fwidth(along), 0.001);
		flow = vec3(sin(ang), 0.0, cos(ang) * kind.y);
	}
	// 꺾인 벨트도 같은 식이라 칸이 바뀌는 자리에서 화살표가 안 끊긴다
	float v = along - travel + side * SLOPE;
	band = chevron(fract(v * 2.0) * 0.5 - side * SLOPE, side, w);
	float run = along - travel;
	// 고무 겉의 잔 골, 물건이 지나간 자국, 얼룩
	vec2 p = vec2(run * 0.5, cross_x * 0.18);
	float big = texture(cloud, p * vec2(1.0, 2.0)).r;
	float fine = texture(speck, p * 2.6).r;
	float cut = texture(scratch, vec2(run * 0.25, cross_x * 0.5)).r;
	float rib_w = clamp(w * 9.0, 0.0, 1.0);
	float rib = sin(run * 6.2831853 * 14.0) * (1.0 - rib_w);
	vec3 c = rubber * (0.62 + 0.55 * big + 0.18 * fine);
	float track = smoothstep(0.75, 0.25, side);
	c = mix(c, c * 1.30 + 0.003, track * 0.55);
	// 칠한 화살표. 닳은 데가 조금 있을 뿐 어디서나 읽힌다.
	float worn = smoothstep(0.24, 0.50, big * 0.6 + fine * 0.5);
	c = mix(c, mark * (0.50 + 0.16 * big), band * mix(0.66, 0.95, worn));
	// 양쪽 가는 줄. 물건 그림자가 이 줄을 끊어서 그림자가 있는지 멀리서도 보인다.
	float sw = max(fwidth(cross_x), 0.004);
	float line = smoothstep(0.745 - sw, 0.745, side) * (1.0 - smoothstep(0.855, 0.855 + sw, side));
	c = mix(c, mark * (0.40 + 0.14 * big), line * mix(0.70, 0.95, worn));
	c = mix(c, vec3(0.10), cut * 0.10);
	// 가장자리는 틀 그늘에 묻힌다
	c *= mix(1.0, 0.40, smoothstep(0.90, 1.0, side));
	// 칸마다 이은 자리
	float seam = abs(fract(run / 4.0 + 0.5) - 0.5) * 4.0;
	c *= 1.0 - 0.45 * (1.0 - smoothstep(0.012, 0.012 + w, seam));
	s.albedo = c;
	s.rough = mix(0.80, 0.62, track * big) + 0.1 * (fine - 0.5);
	s.metal = 0.0;
	s.spec = 0.22;
	s.emit = vec3(0.0);
	vec3 n = normalize(ln + flow * rib * 0.16 + vec3((fine - 0.5) * 0.10, 0.0, (big - 0.5) * 0.10));
	if (kind.x > 1.5) { n = ln; s.albedo *= 0.6; }
	s.normal = normalize(bx * n.x + by * n.y + bz * n.z);
	return s;
}
