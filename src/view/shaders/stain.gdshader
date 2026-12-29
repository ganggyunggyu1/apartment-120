shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, shadows_disabled, fog_disabled;
// 눈금이 찬 기계 둘레의 바닥. 그을음이 번지고, 다 물들면 자홍빛이 두세 칸까지 스민다.
uniform sampler2D cloud : filter_linear_mipmap, repeat_enable;
instance uniform float rot : hint_range(0.0, 3.0) = 0.0;
instance uniform float beat : hint_range(0.0, 2.0) = 1.0;
varying vec3 at;
varying vec2 w;

void vertex() {
	at = VERTEX;
	w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 q = max(abs(at.xz) - vec2(0.80), vec2(0.0));
	float d = length(q);
	float n = texture(cloud, w * 0.21).r * 0.7 + texture(cloud, w * 0.77 + 0.3).r * 0.3;
	float one = clamp(rot, 0.0, 1.0);
	float two = clamp(rot - 1.0, 0.0, 1.0);
	float three = clamp(rot - 2.0, 0.0, 1.0);
	// 그을음은 가장자리가 너덜너덜하다
	float far = 0.25 * one + 0.20 * two + 0.60 * three;
	float soot = 1.0 - smoothstep(far * 0.35, far + 0.02, d + (n - 0.5) * (0.30 + 1.1 * far));
	soot *= 0.40 * one + 0.20 * two + 0.26 * three;
	// 빛은 거리의 제곱으로 옅어진다
	float reach = 2.60;
	float fall = max(1.0 - d / reach, 0.0);
	float lit = fall * fall * three * (0.55 + 0.45 * beat) * (0.55 + 0.9 * n);
	// 갈라진 틈처럼 뻗는 실금
	float vein = abs(texture(cloud, w * 0.33 + 0.5).r - 0.5);
	float vw = max(fwidth(vein), 0.0005);
	float line = (1.0 - smoothstep(0.002, 0.003 + vw * 1.1, vein)) * (1.0 - smoothstep(0.0, 0.75, d + (n - 0.5) * 0.6)) * three;
	vec3 burn = vec3(1.0, 0.014, 0.25);
	ALBEDO = burn * (lit * 0.17 + line * 0.22 * (0.5 + 0.7 * beat));
	ALPHA = clamp(soot, 0.0, 0.9);
}
