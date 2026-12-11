shader_type canvas_item;

uniform vec4 sprite_region;
uniform float flame_phase = 0.0;
varying vec4 sprite_tint;

void vertex() {
	sprite_tint = COLOR;
}

void fragment() {
	vec2 local = (UV - sprite_region.xy) / sprite_region.zw;
	// Confine the sway to the upper flame, with a stationary base and stone ring.
	float height = clamp(1.0 - local.y / 0.53, 0.0, 1.0);
	float flame = 1.0 - smoothstep(0.16, 0.24, abs(local.x - 0.5));
	float motion = sin(flame_phase + local.y * 8.0) + 0.40 * sin(flame_phase * 2.0 - local.y * 11.0);
	vec2 offset = vec2(0.095 * motion * height * flame * sprite_region.z, 0.0);
	COLOR = texture(TEXTURE, UV - offset) * sprite_tint;
}
