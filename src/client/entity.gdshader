shader_type spatial;
render_mode unshaded;
uniform float light = 1.0;
uniform vec3 tint = vec3(1.0);
uniform float flash = 0.0;
uniform vec3 fog_color : source_color = vec3(0.6, 0.75, 0.95);
uniform float fog_start = 60.0;
uniform float fog_end = 90.0;
varying float shade;
void vertex() {
	vec3 n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	shade = 0.62 + 0.38 * n.y * step(0.0, n.y) + 0.12 * abs(n.x) - 0.25 * step(n.y, -0.5);
}
void fragment() {
	vec3 c = COLOR.rgb * shade * light * tint;
	c = mix(c, vec3(0.9, 0.1, 0.1), flash * 0.6);
	ALBEDO = mix(c, fog_color, clamp((length(VERTEX) - fog_start) / (fog_end - fog_start), 0.0, 1.0));
}
