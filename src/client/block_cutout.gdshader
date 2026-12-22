shader_type spatial;
render_mode unshaded, cull_disabled;
#include "res://src/client/block_common.gdshaderinc"
void fragment() {
	vec4 t = texture(tiles, vec3(UV, floor(v_layer + 0.5)));
	if (t.a < 0.4) discard;
	ALBEDO = mix(tinted(t) * v_light, fog_color, v_fog);
}
