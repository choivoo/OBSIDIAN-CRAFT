shader_type spatial;
render_mode unshaded, blend_mix, cull_back, depth_draw_never;
uniform float progress = 0.0;
varying vec3 p;
float hash(vec2 q) { return fract(sin(dot(q, vec2(41.3, 289.1))) * 9973.1); }
void vertex() { p = VERTEX + 0.5; }
void fragment() {
	vec3 a = abs(p - 0.5);
	vec2 uv = a.x > a.y && a.x > a.z ? p.zy : (a.y > a.z ? p.xz : p.xy);
	vec2 g = floor(uv * 16.0);
	float line = min(abs(g.x - 7.5 + (hash(vec2(g.y, 1.0)) - 0.5) * 6.0), abs(g.y - 7.5 + (hash(vec2(g.x, 2.0)) - 0.5) * 6.0));
	float d = max(abs(g.x - 7.5), abs(g.y - 7.5)) / 8.0;
	float on = step(line, 1.1) * step(d, progress * 1.15) + step(hash(g), progress * 0.22);
	ALBEDO = vec3(0.02);
	ALPHA = clamp(on, 0.0, 1.0) * 0.6;
}
