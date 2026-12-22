shader_type spatial;
render_mode unshaded, cull_back, blend_mix, depth_draw_opaque;
#include "res://src/client/block_common.gdshaderinc"
void fragment() {
	vec4 t = tile(tiles, UV, floor(v_layer + 0.5), dFdx(UV), dFdy(UV));
	ALPHA = mix(t.a, 1.0, v_fog);
	ALBEDO = mix(t.rgb * v_tint * v_light, fog_color, v_fog);
}
