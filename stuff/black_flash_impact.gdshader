shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture, filter_nearest;

void fragment() {
	vec3 c = texture(screen_texture, SCREEN_UV).rgb;
	vec3 inverted = vec3(1.0) - c;
	inverted.r = min(inverted.r * 1.8, 1.0);
	inverted.g *= 0.2;
	inverted.b *= 0.2;
	COLOR = vec4(inverted, 1.0);
}
