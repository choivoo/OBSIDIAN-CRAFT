uniform sampler2DArray tiles : source_color, filter_nearest_mipmap, repeat_enable;
uniform vec3 tints[256];
uniform float day = 1.0;
uniform vec3 sky_tint : source_color = vec3(1.0);
uniform vec3 fog_color : source_color = vec3(0.6, 0.75, 0.95);
uniform float fog_start = 60.0;
uniform float fog_end = 90.0;
uniform float clock = 0.0;
uniform float wind = 1.0;
uniform float gamma = 0.0;
varying vec3 v_light;
varying float v_fog;
varying flat float v_layer;
varying flat vec3 v_tint;

// UV2 = (texture layer, kind + 8 * (frames - 1)); kind: 0 plain, 1 glowing, 2 water, 3 swaying plant
void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float flag = floor(UV2.y + 0.5);
	float frames = floor(flag / 8.0) + 1.0;
	float kind = mod(flag, 8.0);
	if (kind > 1.5 && kind < 2.5) VERTEX.y += sin(clock * 1.7 + w.x * 0.9 + w.z * 1.3) * 0.035 - 0.035;
	if (kind > 2.5 && UV.y < 0.5) VERTEX.xz += vec2(sin(clock * 1.9 + w.x * 0.7 + w.z), cos(clock * 1.4 + w.z * 0.8)) * 0.05 * wind;
	float s = COLOR.r * COLOR.r * day;
	float b = COLOR.g * COLOR.g;
	vec3 l = max(sky_tint * s, vec3(1.0, 0.82, 0.58) * b * 1.1) + vec3(0.012, 0.012, 0.018);
	l = mix(l, vec3(1.0), gamma);
	if (kind > 0.5 && kind < 1.5) l = max(l, vec3(0.95));
	v_light = l * COLOR.b * COLOR.b;
	v_layer = floor(UV2.x + 0.5) + floor(mod(clock * 5.0, frames));
	int ti = int(COLOR.a * 255.0 + 0.5);
	v_tint = tints[ti];
	v_fog = clamp((length((VIEW_MATRIX * vec4(w, 1.0)).xyz) - fog_start) / (fog_end - fog_start), 0.0, 1.0);
}
// texels stored with alpha around 0.7 are multiplied by the biome tint
vec3 tinted(vec4 t) { return t.rgb * mix(v_tint, vec3(1.0), smoothstep(0.78, 0.92, t.a)); }
