shader_type spatial;
render_mode unshaded, shadows_disabled;
// 형광등 알. 나간 등은 끝만 벌겋게 남는다.
instance uniform float gone : hint_range(0.0, 1.0) = 0.0;
instance uniform float glow = 1.0;
varying float along;
void vertex() { along = abs(VERTEX.x) / 0.70; }
void fragment() {
	if (gone > 0.5) discard;
	vec3 on = vec3(0.82, 0.96, 1.0) * (0.10 + 3.6 * glow);
	vec3 off = vec3(0.055, 0.060, 0.062) + vec3(0.9, 0.18, 0.05) * smoothstep(0.90, 1.0, along) * 0.5;
	ALBEDO = mix(off, on, smoothstep(0.0, 0.25, glow));
}
