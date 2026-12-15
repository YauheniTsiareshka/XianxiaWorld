shader_type canvas_item;

// Atlas UVs are shared by all four sprites. Confine the shimmer to the stream.
uniform vec4 frame;
void fragment() {
	vec2 p = (UV - frame.xy) / frame.zw;
	float wet = smoothstep(0.06, 0.26, COLOR.b - COLOR.r);
	float stream = (1.0 - smoothstep(0.05, 0.103, abs(p.x - 0.51))) * step(0.12, p.y) * step(p.y, 0.85);
	float phase = p.y * 64.0 - TIME * 13.0 + sin(p.x * 144.0) * 2.0;
	float light = sin(phase) * 0.17 + sin(phase * 2.4 + p.x * 29.0) * 0.1;
	float ripple = sin(length((p - vec2(0.5, 0.85)) * vec2(0.45, 1.0)) * 210.0 - TIME * 6.0);
	COLOR.rgb += wet * (stream * light + step(0.85, p.y) * ripple * 0.13) * vec3(0.85, 0.96, 1.0);
}
