shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// 등에서 비스듬히 내려오는 옅은 빛줄기. 먼지 낀 공기가 밝아 보이는 만큼만 더하고 바닥에 닿기 전에 스러진다.
uniform sampler2D cloud : filter_linear_mipmap, repeat_enable;
instance uniform float gone : hint_range(0.0, 1.0) = 0.0;
instance uniform float glow = 1.0;
instance uniform vec3 tint = vec3(0.70, 0.92, 1.0);
varying vec3 w;
void vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float side = abs(UV.x * 2.0 - 1.0);
	float down = clamp(UV.y, 0.0, 1.0);   // 가장자리 픽셀에서는 1을 조금 넘기도 한다. 음수의 거듭제곱은 검은 점이 된다
	float dust = texture(cloud, vec2(w.x * 0.055 + TIME * 0.0050, down * 0.22 - TIME * 0.0035 + w.z * 0.02)).r;
	float edge = 1.0 - smoothstep(mix(0.72, 0.25, down), 1.0, side);
	float a = edge * pow(1.0 - down, 1.6) * smoothstep(0.0, 0.05, down);
	ALBEDO = tint * a * smoothstep(0.30, 0.80, dust) * 0.050 * glow * (1.0 - gone);
}
