uniform sampler2DArray tiles : source_color, filter_nearest_mipmap, repeat_enable;
uniform float day = 1.0;
uniform vec3 sky_tint : source_color = vec3(1.0);
uniform vec3 fog_color : source_color = vec3(0.6, 0.75, 0.95);
uniform float fog_start = 60.0;
uniform float fog_end = 90.0;
uniform float clock = 0.0;
varying vec3 v_light;
varying float v_fog;
varying flat float v_layer;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (UV2.y > 1.5) VERTEX.y += sin(clock * 1.7 + w.x * 0.9 + w.z * 1.3) * 0.035 - 0.035;
	float s = COLOR.r * COLOR.r * day;
	float b = COLOR.g * COLOR.g;
	vec3 l = max(sky_tint * s, vec3(1.0, 0.82, 0.58) * b * 1.1) + vec3(0.012, 0.012, 0.018);
	if (UV2.y > 0.5 && UV2.y < 1.5) l = max(l, vec3(0.95));
	v_light = l * COLOR.b * COLOR.b;
	v_layer = UV2.x;
	v_fog = clamp((length((VIEW_MATRIX * vec4(w, 1.0)).xyz) - fog_start) / (fog_end - fog_start), 0.0, 1.0);
}
