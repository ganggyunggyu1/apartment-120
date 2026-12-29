shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, unshaded, shadows_disabled, fog_disabled;
// 자리만 잡아 둔 것. 도면처럼 모서리와 윤곽만 크림색 선으로 남긴다.
uniform vec4 line : source_color = vec4(0.945, 0.906, 0.792, 1.0);
uniform float strong = 1.0;
varying float rubber;
varying float edge;

void vertex() {
	rubber = UV2.x;
	edge = rubber > 0.5 ? 0.0 : clamp(UV.x, 0.0, 1.0);
}

void fragment() {
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.2);
	float a = 0.13 + 0.62 * edge + 0.30 * rim;
	if (rubber > 0.5) {
		// 벨트 고무에는 흐르는 쪽 화살표 하나만
		float x = fract(UV.y) - 0.5 + abs(UV.x) * 0.22;
		float w = max(fwidth(UV.y), 0.002);
		a = 0.10 + 0.55 * (1.0 - smoothstep(0.05, 0.05 + w, abs(x - 0.10))) * step(abs(UV.x), 0.62);
	}
	ALBEDO = line.rgb;
	ALPHA = clamp(a * strong, 0.0, 1.0);
}
