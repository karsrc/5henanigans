shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;

void fragment() {
	vec2 uv = SCREEN_UV;
	float noise = fract(sin(floor(uv.y * 60.0) * 12.34 + TIME * 15.0) * 43758.54);
	float tear = step(0.92, noise);
	float shift_amount = 0.005;
	uv.x += tear * shift_amount * sin(TIME * 60.0);

	float r = texture(screen_tex, uv + vec2(shift_amount * tear, 0.0)).r;
	float g = texture(screen_tex, uv).g;
	float b = texture(screen_tex, uv - vec2(shift_amount * tear, 0.0)).b;

	vec3 final_color = vec3(r, g, b);
	float grayscale = dot(final_color, vec3(0.299, 0.587, 0.114));
	final_color = mix(final_color, vec3(grayscale), 0.4 + (tear * 0.4));

	COLOR = vec4(final_color, 1.0);
}
