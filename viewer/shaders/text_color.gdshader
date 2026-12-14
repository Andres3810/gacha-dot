shader_type canvas_item;
render_mode unshaded;
uniform vec4 color_mul = vec4(1.0);
uniform vec4 color_add = vec4(0.0);
uniform bool use_mask = false;
uniform int mask_count = 1;
uniform sampler2D mask_coverage : filter_nearest, repeat_disable;
uniform sampler2D mask_second : filter_nearest, repeat_disable;
uniform sampler2D mask_third : filter_nearest, repeat_disable;
varying vec4 glyph_color;
void vertex() { glyph_color = COLOR; }
void fragment() {
	float coverage = texture(TEXTURE, UV).a;
	vec4 tint = clamp(glyph_color * color_mul + color_add / 255.0, 0.0, 1.0);
	if (use_mask) {
		coverage *= texture(mask_coverage, SCREEN_UV).a;
		if (mask_count >= 2) coverage *= texture(mask_second, SCREEN_UV).a;
		if (mask_count == 3) coverage *= texture(mask_third, SCREEN_UV).a;
	}
	COLOR = vec4(tint.rgb, tint.a * coverage);
}
