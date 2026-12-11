shader_type canvas_item;

uniform sampler2D shore_samples : filter_linear, repeat_disable;
uniform sampler2D land_samples : filter_linear, repeat_disable;
uniform sampler2D coast_atlas : source_color, filter_nearest, repeat_disable;
uniform vec2 sample_origin;
uniform vec2 view_origin;
uniform vec2 view_size;
uniform float texture_period = 8.0;
uniform float water_row;
uniform float deep_water_row;
uniform float wet_sand_row;
uniform float dry_sand_row;
uniform float plains_row;
uniform float tropics_row;

varying vec4 terrain_tint;

void vertex() {
	terrain_tint = COLOR;
}

vec3 surface_color(vec2 world, float row) {
	vec2 phase = fract(world / texture_period);
	int span = textureSize(coast_atlas, 0).x;
	ivec2 pixel = clamp(ivec2(phase * float(span)), ivec2(0), ivec2(span - 1));
	// Address within the swatch before adding the row offset, so a wrap cannot sample another material.
	return texelFetch(coast_atlas, pixel + ivec2(0, int(row) * span), 0).rgb;
}

float edge_coverage(float band) {
	return smoothstep(0.01, 0.21, band) * (1.0 - smoothstep(0.79, 0.99, band));
}

vec3 shore_color(vec2 world, vec2 bands) {
	float ripples = sin(world.x * 4.1 + world.y * 2.8) * sin(world.y * 1.7 - world.x * 1.1);
	float shoreline = bands.r + ripples * 0.036;
	vec3 water = surface_color(world, water_row);
	vec3 wet_sand = surface_color(world, wet_sand_row);
	vec3 dry_sand = surface_color(world, dry_sand_row);
	vec3 sand = mix(wet_sand, dry_sand, smoothstep(0.32, 0.68, bands.g));
	vec3 color = mix(water, sand, smoothstep(0.32, 0.69, shoreline));
	float foam = 1.0 - smoothstep(0.023, 0.068, abs(shoreline - 0.43));
	float broken_foam = mix(0.37, 0.78, smoothstep(-0.65, 0.45, ripples));
	return mix(color, vec3(0.89, 0.94, 0.83), foam * broken_foam);
}

void fragment() {
	vec2 local = view_origin + UV * view_size;
	vec2 uv = local / vec2(textureSize(shore_samples, 0));
	vec3 bands = texture(shore_samples, uv).rgb;
	float water_edge = edge_coverage(bands.r);
	float sand_edge = edge_coverage(bands.g) * smoothstep(0.89, 0.99, bands.r);
	float shore_edge = max(water_edge, sand_edge);
	float water = 1.0 - bands.r;
	// Land contributes no depth sample. Renormalize against water near the shore.
	float shallow = clamp(bands.b / max(water, 0.001), 0.0, 1.0);
	float depth_edge = edge_coverage(shallow) * smoothstep(0.85, 0.99, water);

	vec3 land = texture(land_samples, uv).rgb;
	float land_sum = land.r + land.g + land.b;
	float strongest = max(land.r, max(land.g, land.b));
	// An unrepresented material contributes zero. Fade the blend near those tiles.
	float land_edge = smoothstep(0.01, 0.22, land_sum - strongest) * smoothstep(0.65, 0.97, land_sum);
	float coverage = max(max(shore_edge, land_edge), depth_edge);
	if (coverage <= 0.001) {
		discard;
	}

	vec2 world = sample_origin + local;
	vec3 color = vec3(0.0);
	if (shore_edge > 0.0) {
		color += shore_color(world, bands.rg) * shore_edge;
	}
	if (depth_edge > 0.0) {
		vec3 deep_water = surface_color(world, deep_water_row);
		vec3 shallow_water = surface_color(world, water_row);
		color += mix(deep_water, shallow_water, smoothstep(0.13, 0.87, shallow)) * depth_edge;
	}
	if (land_edge > 0.0) {
		vec3 sand = surface_color(world, dry_sand_row);
		vec3 plains = surface_color(world, plains_row);
		vec3 tropics = surface_color(world, tropics_row);
		color += (sand * land.r + plains * land.g + tropics * land.b) * (land_edge / land_sum);
	}
	COLOR = vec4(color / (shore_edge + land_edge + depth_edge), coverage) * terrain_tint;
}
