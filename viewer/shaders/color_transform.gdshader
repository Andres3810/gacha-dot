shader_type canvas_item;
render_mode unshaded, blend_mix;

uniform vec4 color_mul = vec4(1.0);
uniform vec4 color_add = vec4(0.0);
uniform bool straight_alpha = false;
uniform bool use_mask = false;
uniform sampler2D mask_coverage : filter_nearest, repeat_disable;
uniform bool geometry_mask = false;
uniform int mask_count = 1;
uniform sampler2D mask_second : filter_nearest, repeat_disable;
uniform sampler2D mask_third : filter_nearest, repeat_disable;
uniform int region_mode = 0;
uniform sampler2D region_mask : filter_linear_mipmap, repeat_disable;
uniform vec3 region_u;
uniform vec3 region_v;

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	// The filtered sample is associated; ColorTransform operates on straight RGB.
	if (!straight_alpha) tex.rgb = tex.a > 0.0 ? tex.rgb / tex.a : vec3(0.0);
	vec4 out_col = clamp(tex * color_mul + color_add / 255.0, 0.0, 1.0);
	if (geometry_mask) out_col.a = min(1.0, out_col.a * 127.5);
	if (region_mode != 0) {
		vec3 p = vec3(UV / TEXTURE_PIXEL_SIZE, 1.0);
		vec2 at = vec2(dot(region_u, p), dot(region_v, p));
		float area = texture(region_mask, at).a;
		out_col.a *= region_mode == 1 ? area : 1.0 - area;
	}
	if (use_mask) {
		out_col.a *= texture(mask_coverage, SCREEN_UV).a;
		if (mask_count >= 2) out_col.a *= texture(mask_second, SCREEN_UV).a;
		if (mask_count == 3) out_col.a *= texture(mask_third, SCREEN_UV).a;
	}
	COLOR = out_col.a <= 0.0 ? vec4(0.0) : out_col;
}
