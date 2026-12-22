shader_type spatial;
render_mode unshaded, cull_disabled;
// Box creatures: pattern sheet R = brightness, G = blend towards the second colour.
uniform sampler2D skins : filter_nearest, repeat_disable;
uniform float light = 1.0;
uniform vec3 tint = vec3(1.0);
uniform float flash = 0.0;
uniform vec3 fog_color : source_color = vec3(0.6, 0.75, 0.95);
uniform float fog_start = 60.0;
uniform float fog_end = 90.0;
varying float shade;
varying vec3 col2;
varying flat float pat;
void vertex() {
	vec3 n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	shade = 0.8 + 0.2 * max(n.y, 0.0) + 0.08 * abs(n.x) - 0.25 * step(n.y, -0.5);
	// UV2 = (pattern + 16 * red, green * 256 + blue) of the second colour, 8 bits each
	float px = floor(UV2.x + 0.5);
	float gb = floor(UV2.y + 0.5);
	pat = mod(px, 16.0);
	col2 = vec3(floor(px / 16.0), floor(gb / 256.0), mod(gb, 256.0)) / 255.0;
}
void fragment() {
	ivec2 cell = ivec2(mod(floor(UV * 16.0), 16.0));
	vec2 t = texelFetch(skins, ivec2(int(pat + 0.5) * 16 + cell.x, cell.y), 0).rg;
	vec3 c = mix(COLOR.rgb, col2, t.g) * (t.r * 1.27) * shade * light * tint;
	c = mix(c, vec3(0.9, 0.1, 0.1), flash * 0.6);
	ALBEDO = mix(c, fog_color, clamp((length(VERTEX) - fog_start) / (fog_end - fog_start), 0.0, 1.0));
}
