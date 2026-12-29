shader_type spatial;
render_mode cull_disabled, unshaded, blend_add, depth_draw_never, shadows_disabled;
// 차 앞 길바닥에 깔리는 불빛
#include "res://src/view/shaders/cut.gdshaderinc"
varying vec3 at;
void vertex() {
	VERTEX.x += fract(INSTANCE_CUSTOM.x + TIME * INSTANCE_CUSTOM.y / INSTANCE_CUSTOM.z) * INSTANCE_CUSTOM.z;
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	if (at.y > 1.0 && blocks_pit(at, CAMERA_POSITION_WORLD)) discard;
	float far = UV.x;
	float side = abs(UV.y * 2.0 - 1.0) / (0.35 + 0.65 * far);
	ALBEDO = vec3(1.0, 0.86, 0.62) * (1.0 - far) * (1.0 - far) * smoothstep(1.0, 0.2, side) * 0.16;
}
