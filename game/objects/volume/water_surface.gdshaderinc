#ifdef WATER_SCREEN_READ
uniform sampler2D screen_texture : hint_screen_texture, filter_linear;
#endif
uniform sampler2D surface_data : filter_nearest;
uniform sampler2D surface_heights : filter_nearest;
uniform vec4 fill_color : source_color = vec4(1.0);
uniform int surface_count = 0;
uniform float column_size = 4.0;
uniform float corner_taper = 8.0;
uniform float headroom = 0.0;
uniform sampler2D band_texture : filter_nearest, repeat_enable;
uniform ivec4 band_rect;
uniform float band_scroll = 0.0;
uniform sampler2D deform_texture : repeat_enable, filter_nearest;
uniform float deform_strength = 0.003;
uniform float deform_scale = 0.003;
uniform float deform_speed = 0.06;
uniform float ripple_amplitude = 1.0;
uniform float ripple_wavelength = 32.0;
uniform float ripple_speed = 1.0;
global uniform float world_time;

varying vec2 local;
varying flat vec2 offset;

void vertex() {
	local = VERTEX;
	offset = round(MODEL_MATRIX[3].xy);
}

void fragment() {
	vec4 tint = COLOR;
	COLOR = fill_color * tint;
	vec2 pixel = floor(local) + 0.5;
	int front = 1000000;
	int back = -1000000;
	int corner = -1;
	float front_along = 0.0;
	float back_along = 0.0;
	float corner_along = 0.0;
	float nearest = 1000000.0;
	bool inside = UV.x < 0.5;
	for (int row = 0; row < surface_count; row++) {
		vec4 header = texelFetch(surface_data, ivec2(0, row), 0);
		bool horizontal = header.r < 1.5;
		vec2 point = horizontal ? pixel : pixel.yx;
		if (point.x < header.b - float(band_rect.w) || point.x >= header.a + float(band_rect.w)) {
			continue;
		}
		
		float column = (clamp(point.x, header.b, header.a - 0.5) - header.g) / column_size;
		ivec2 at = ivec2(int(floor(column)) + 1, row);
		vec4 a = texelFetch(surface_data, at, 0);
		vec4 b = texelFetch(surface_data, at + ivec2(1, 0), 0);
		float rest = mix(a.r, b.r, fract(column));
		float side = mod(header.r, 2.0) < 0.5 ? -1.0 : 1.0;
		float reach = side * (rest - point.y);
		if (reach < -headroom) {
			continue;
		}
		
		float x = point.x + (horizontal ? offset.x : offset.y);
		float ripple = sin((x / ripple_wavelength + world_time * ripple_speed) * TAU) * ripple_amplitude;
		float taper = clamp(min(point.x - header.b, header.a - point.x) / corner_taper, 0.0, 1.0);
		float wave_a = texelFetch(surface_heights, at, 0).r;
		float wave = mix(wave_a, texelFetch(surface_heights, at + ivec2(1, 0), 0).r, fract(column));
		float edge = floor(rest - side * (wave + ripple) * taper + 0.5);
		int row_depth = int(side * (edge - floor(point.y))) - (side > 0.0 ? 1 : 0);
		bool own = point.x >= header.b && point.x < header.a;
		if (own && abs(reach) < nearest) {
			nearest = abs(reach);
			inside = reach >= 0.0;
		}
		if (!own) {
			if (row_depth > corner && row_depth <= band_rect.w) {
				corner = row_depth;
				corner_along = x;
			}
		} else if (reach >= 0.0) {
			if (row_depth < front) {
				front = row_depth;
				front_along = x;
			}
		} else if (row_depth > back) {
			back = row_depth;
			back_along = x;
		}
	}
	
	bool behind = inside
			? front == 1000000 && back > -1000000
			: back > -1000000 || front == 1000000;
	int depth = behind ? back : front;
	float along = behind ? back_along : front_along;
	if (corner >= 0 && corner < depth) {
		depth = corner;
		along = corner_along;
	}
	
	if (depth < 0) {
		discard;
	}
	
	if (depth < band_rect.w) {
		int u = int(mod(floor(along) + floor(world_time * band_scroll), float(band_rect.z)));
		COLOR = texelFetch(band_texture, band_rect.xy + ivec2(u, depth), 0) * tint;
	}
	
#ifdef WATER_SCREEN_READ
	vec2 deform_uv = (local + offset) * deform_scale + vec2(world_time * deform_speed, 0.0);
	vec2 warp = (texture(deform_texture, deform_uv).rg - 0.5) * 2.0 * deform_strength;
	vec3 under = texture(screen_texture, SCREEN_UV + warp).rgb;
	COLOR = vec4(mix(under, COLOR.rgb, COLOR.a), 1.0);
#endif
}
