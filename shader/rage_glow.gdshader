shader_type canvas_item;

uniform vec4 glow_color : source_color = vec4(1.0, 0.22, 0.16, 1.0);
uniform float strength : hint_range(0.0, 1.0) = 0.38;
uniform float pulse_speed : hint_range(0.0, 20.0) = 7.0;
uniform float shake : hint_range(0.0, 4.0) = 0.0;
uniform float shake_speed : hint_range(0.0, 90.0) = 45.0;

void vertex() {
	if (shake > 0.0) {
		float t = TIME * shake_speed;
		vec2 wobble = vec2(
			sin(t) + sin(t * 1.7 + 1.3) * 0.6,
			sin(t * 1.3 + 2.1) + sin(t * 2.3 + 0.4) * 0.5
		) / 1.6;
		VERTEX += wobble * shake;
	}
}

void fragment() {
	vec4 color = COLOR;
	float pulse = 0.8 + 0.2 * sin(TIME * pulse_speed);
	color.rgb = mix(color.rgb, glow_color.rgb, strength * pulse);
	color.rgb += glow_color.rgb * 0.15 * pulse;
	COLOR = color;
}
