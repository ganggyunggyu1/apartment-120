shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;
// 뒷문 상자 앞의 판. 칸 하나가 물건 하나고, 받은 만큼 채워진다. 다 차면 새 기계가 온다.
uniform int held = 0;
uniform int price = 6;
uniform float lit = 0.0;
varying vec3 at;

void vertex() { at = VERTEX; }

void fragment() {
	vec2 q = vec2(at.x / 0.70 + 0.5, 0.5 - at.y / 0.165);
	int rows = price > 24 ? 3 : (price > 9 ? 2 : 1);
	int cols = (price + rows - 1) / rows;
	vec2 g = q * vec2(float(cols), float(rows));
	int id = int(g.y) * cols + int(g.x);
	vec2 f = abs(fract(g) - 0.5);
	vec2 cell = vec2(0.70 / float(cols), 0.165 / float(rows));
	vec2 gap = (0.5 - f) * cell;
	float edge = min(gap.x, gap.y);
	float w = max(fwidth(at.x), 0.0008);
	float box = smoothstep(0.007, 0.007 + w, edge);
	float core = smoothstep(0.013, 0.013 + w, edge);
	bool there = id < price;
	bool done = id < held;
	float ink = there ? (done ? box : (box - core) * 0.55) : 0.0;
	ALBEDO = mix(vec3(0.010), vec3(0.80, 0.74, 0.58), ink);
	EMISSION = vec3(0.80, 0.70, 0.48) * ink * 0.35 * lit;
	ROUGHNESS = 0.8;
}
