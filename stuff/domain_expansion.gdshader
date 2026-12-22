shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture, filter_nearest;
uniform float expand_progress : hint_range(0.0, 1.6) = 0.0;
uniform float domain_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float pulse : hint_range(0.0, 1.0) = 0.0;
uniform vec4 primary_color : source_color = vec4(0.85, 0.08, 0.12, 1.0);
uniform vec4 dark_color : source_color = vec4(0.04, 0.01, 0.03, 1.0);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash(i + vec2(0.0, 0.0)), hash(i + vec2(1.0, 0.0)), u.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 centered = (uv - vec2(0.5)) * vec2(1.777, 1.0);
	float dist = length(centered);

	float inside = 1.0 - smoothstep(expand_progress - 0.05, expand_progress, dist);
	float ring = smoothstep(expand_progress - 0.08, expand_progress - 0.02, dist) *
		(1.0 - smoothstep(expand_progress - 0.02, expand_progress + 0.04, dist));

	// Subtle chromatic pulse on sure-hit triggers
	vec2 chroma_offset = vec2(pulse * 0.006 * (uv.x - 0.5), 0.0);
	vec3 col;
	col.r = texture(screen_texture, uv + chroma_offset).r;
	col.g = texture(screen_texture, uv).g;
	col.b = texture(screen_texture, uv - chroma_offset).b;

	// Atmospheric Domain color grade (keeps center readable, deepens shadows & edges)
	float lum = dot(col, vec3(0.299, 0.587, 0.114));
	vec3 graded = mix(dark_color.rgb, col * 1.12, smoothstep(0.08, 0.72, lum));
	graded = mix(graded, graded * (vec3(0.72) + primary_color.rgb * 0.55), 0.45);

	// Animated cursed energy mist & rising embers around the perimeter
	float n1 = noise(uv * vec2(12.0, 8.0) + vec2(0.0, TIME * 0.9));
	float n2 = noise(uv * vec2(26.0, 18.0) - vec2(TIME * 0.4, -TIME * 1.6));
	float aura_veins = smoothstep(0.55, 0.85, n1 * 0.6 + n2 * 0.4);
	float edge = smoothstep(0.28, 0.92, dist);

	vec3 domain_col = graded;
	domain_col = mix(domain_col, dark_color.rgb, edge * 0.65);
	domain_col += primary_color.rgb * aura_veins * edge * (0.55 + pulse * 0.45);

	// Expanding barrier edge glow
	vec3 final_col = mix(col, domain_col, inside * domain_intensity);
	final_col += primary_color.rgb * ring * 1.35 * domain_intensity;
	final_col += primary_color.rgb * pulse * 0.12 * inside * domain_intensity;

	COLOR = vec4(final_col, 1.0);
}
