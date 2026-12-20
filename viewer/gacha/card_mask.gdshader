shader_type canvas_item;
render_mode unshaded;

uniform vec4 color_mul = vec4(1.0);
uniform vec4 color_add = vec4(0.0);
uniform sampler2D outer_mask : filter_linear, repeat_disable;
uniform sampler2D inner_mask : filter_linear, repeat_disable;
uniform vec3 outer_u;
uniform vec3 outer_v;
uniform vec3 inner_u;
uniform vec3 inner_v;
uniform int mask_count = 0;

float coverage(sampler2D stencil, vec2 p) {
	if (any(lessThan(p, vec2(0.0))) || any(greaterThan(p, vec2(1.0)))) return 0.0;
	// Both audited card stencils encode full geometric coverage as alpha 2/255.
	return min(texture(stencil, p).a * 127.5, 1.0);
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	if (tex.a > 0.0) tex.rgb /= tex.a;
	vec4 value = clamp(tex * color_mul + color_add / 255.0, vec4(0.0), vec4(1.0));
	vec3 source = vec3(UV, 1.0);
	if (mask_count > 0) value.a *= coverage(outer_mask, vec2(dot(outer_u, source), dot(outer_v, source)));
	if (mask_count > 1) value.a *= coverage(inner_mask, vec2(dot(inner_u, source), dot(inner_v, source)));
	COLOR = value;
}
