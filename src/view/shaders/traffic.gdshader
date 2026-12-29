shader_type spatial;
render_mode cull_back, unshaded;
// 멀리 지나가는 차. 자리는 정점에서 흘려보낸다(칸마다 셈하지 않는다).
// 마디의 x쪽이 가는 쪽, 원점이 길 처음. INSTANCE_CUSTOM: x 처음 자리(0~1), y 빠르기(칸/초), z 길이, w 색
#include "res://src/view/shaders/night.gdshaderinc"
#include "res://src/view/shaders/cut.gdshaderinc"
varying vec3 tint;
varying vec3 at;
varying flat float hue;

void vertex() {
	float s = fract(INSTANCE_CUSTOM.x + TIME * INSTANCE_CUSTOM.y / INSTANCE_CUSTOM.z) * INSTANCE_CUSTOM.z;
	VERTEX.x += s;
	tint = COLOR.rgb;
	hue = INSTANCE_CUSTOM.w;
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (at.y > 1.0 && blocks_pit(at, CAMERA_POSITION_WORLD)) discard;
	vec3 body = mix(vec3(0.030, 0.034, 0.040), vec3(0.055, 0.050, 0.045), hue);
	if (tint.r > 0.9 && tint.g > 0.9) ALBEDO = vec3(1.0, 0.92, 0.72) * 3.2;
	else if (tint.r > 0.9) ALBEDO = vec3(1.0, 0.10, 0.03) * 2.2;
	else ALBEDO = body * (0.4 + tint.b);
}
