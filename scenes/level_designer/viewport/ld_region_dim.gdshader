shader_type canvas_item;

uniform sampler2D screen_texture: hint_screen_texture, filter_linear;
uniform float strength: hint_range(0.0, 1.0) = 0.0;
uniform vec3 shade: source_color = vec3(0.07, 0.09, 0.12);

void fragment() {
	vec3 color = texture(screen_texture, SCREEN_UV).rgb;
	float grey = dot(color, vec3(0.299, 0.587, 0.114));
	color = mix(color, vec3(grey), strength);
	COLOR = vec4(mix(color, shade, strength * 0.55), 1.0);
}
