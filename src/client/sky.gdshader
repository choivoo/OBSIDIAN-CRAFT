shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
uniform vec3 top_color : source_color;
uniform vec3 horizon : source_color;
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform float night = 0.0;
uniform float cloud = 1.0;
uniform float clock = 0.0;
uniform vec3 cloud_color : source_color = vec3(1.0);
varying vec3 dir;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void vertex() { dir = VERTEX; }
void fragment() {
	vec3 d = normalize(dir);
	vec3 c = mix(horizon, top_color, smoothstep(0.0, 0.5, d.y));
	// square sun and moon, blocky stars
	vec3 r = normalize(cross(sun_dir, vec3(0.0, 0.0, 1.0)));
	vec2 q = vec2(dot(d, r), d.z);
	float s = dot(d, sun_dir);
	if (s > 0.0 && max(abs(q.x), abs(q.y)) < 0.075) c = vec3(1.0, 0.93, 0.62);
	else if (s > 0.0) c += vec3(1.0, 0.6, 0.25) * pow(s, 24.0) * 0.35 * (1.0 - night);
	if (s < 0.0 && max(abs(q.x), abs(q.y)) < 0.055) c = mix(vec3(0.75, 0.72, 0.95), vec3(0.55, 0.48, 0.8), step(0.6, hash(floor(q * 90.0))));
	if (night > 0.0 && d.y > 0.0) {
		vec2 g = floor(d.xz / (d.y + 0.35) * 90.0);
		c += vec3(step(0.9955, hash(g))) * night * 0.8 * smoothstep(0.02, 0.3, d.y);
	}
	if (d.y > 0.04 && cloud > 0.0) {
		vec2 g = floor((d.xz / d.y * 9.0 + vec2(clock * 0.03, 0.0)));
		vec2 f = floor(g / 3.0);
		float n = hash(f) * 0.65 + hash(floor(g / 2.0) + 7.0) * 0.35;
		c = mix(c, cloud_color, step(1.0 - 0.42 * cloud, n) * 0.7 * smoothstep(0.04, 0.25, d.y));
	}
	ALBEDO = c;
}
