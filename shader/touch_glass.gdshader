shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;
uniform float blur : hint_range(0.0, 16.0) = 4.0;
uniform float refraction = 0.03;
uniform float tint_amount : hint_range(0.0, 1.0) = 0.3;

void fragment() {
	vec4 tint = COLOR;
	vec2 from_center = UV * 2.0 - 1.0;
	float distance_to_center = length(from_center);
	float edge = fwidth(distance_to_center);
	float mask = 1.0 - smoothstep(1.0 - edge, 1.0, distance_to_center);
	vec2 bend = from_center * pow(distance_to_center, 3.0) * refraction;
	vec2 size = vec2(textureSize(screen_texture, 0));
	float lod = max(log2(max(blur, 1.0)), 0.0);
	vec4 col = vec4(0.0);
	float total = 0.0;
	
	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			vec2 offset = vec2(float(x), float(y)) * (blur * 2.0 / size);
			float weight = exp(-float(x * x + y * y) / 2.0);
			col += textureLod(screen_texture, SCREEN_UV - bend + offset, lod) * weight;
			total += weight;
		}
	}
	
	col /= total;
	float rim = smoothstep(0.75, 1.0, distance_to_center) * 0.2;
	COLOR = vec4(mix(col.rgb, tint.rgb, tint_amount) + rim, mask * tint.a);
}
